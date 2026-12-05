-- ============================================================================
-- RotaZ — Backend Gratuito no Supabase (PostgreSQL + Auth + Realtime)
-- Cole este arquivo INTEIRO no SQL Editor do Supabase (sem nada selecionado)
-- e clique em Run. Pode ser executado novamente com segurança (idempotente).
-- ============================================================================

-- 1. Perfis de motoristas (vinculado automaticamente ao auth.users)
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default 'Motorista RotaZ',
  avatar_color text not null default '#33CCFF',
  points integer not null default 0,
  reports_count integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.profiles enable row level security;

drop policy if exists "Perfis visíveis para usuários autenticados" on public.profiles;
create policy "Perfis visíveis para usuários autenticados"
  on public.profiles for select
  using (true);

drop policy if exists "Usuário edita apenas o próprio perfil" on public.profiles;
create policy "Usuário edita apenas o próprio perfil"
  on public.profiles for update
  using (auth.uid() = id);

drop policy if exists "Usuário cria o próprio perfil" on public.profiles;
create policy "Usuário cria o próprio perfil"
  on public.profiles for insert
  with check (auth.uid() = id);

-- Trigger para criar o perfil automaticamente no cadastro
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer set search_path = public
as $$
begin
  insert into public.profiles (id, display_name)
  values (
    new.id,
    coalesce(new.raw_user_meta_data->>'display_name', split_part(new.email, '@', 1))
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute procedure public.handle_new_user();

-- ============================================================================
-- 2. Alertas colaborativos em tempo real (estilo Waze)
-- ============================================================================
create table if not exists public.road_alerts (
  id text primary key,
  type text not null,
  lat double precision not null,
  lon double precision not null,
  description text not null default '',
  upvotes integer not null default 1,
  downvotes integer not null default 0,
  reporter_id uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default (now() + interval '45 minutes')
);

create index if not exists idx_road_alerts_active
  on public.road_alerts (expires_at desc, lat, lon);

alter table public.road_alerts enable row level security;

drop policy if exists "Todos podem ler alertas ativos" on public.road_alerts;
create policy "Todos podem ler alertas ativos"
  on public.road_alerts for select
  using (expires_at > now());

drop policy if exists "Qualquer motorista pode reportar alertas" on public.road_alerts;
create policy "Qualquer motorista pode reportar alertas"
  on public.road_alerts for insert
  with check (true);

drop policy if exists "Qualquer motorista pode votar em alertas" on public.road_alerts;
create policy "Qualquer motorista pode votar em alertas"
  on public.road_alerts for update
  using (true);

-- ============================================================================
-- 3. Telemetria anônima de velocidade e trânsito ao vivo
-- ============================================================================
create table if not exists public.telemetry_pings (
  id bigserial primary key,
  user_id uuid references auth.users(id) on delete set null,
  session_id text not null,
  lat double precision not null,
  lon double precision not null,
  speed_kmh double precision not null,
  heading double precision not null default 0,
  created_at timestamptz not null default now()
);

create index if not exists idx_telemetry_recent
  on public.telemetry_pings (created_at desc, lat, lon);

alter table public.telemetry_pings enable row level security;

drop policy if exists "Motoristas podem enviar telemetria" on public.telemetry_pings;
create policy "Motoristas podem enviar telemetria"
  on public.telemetry_pings for insert
  with check (true);

drop policy if exists "Leitura de telemetria agregada recente" on public.telemetry_pings;
create policy "Leitura de telemetria agregada recente"
  on public.telemetry_pings for select
  using (created_at > now() - interval '15 minutes');

-- Função RPC para consultar congestionamento ao vivo próximo a uma coordenada
create or replace function public.get_live_traffic_near(
  center_lat double precision,
  center_lon double precision,
  radius_deg double precision default 0.15
)
returns table (
  grid_lat double precision,
  grid_lon double precision,
  avg_speed_kmh double precision,
  drivers_count bigint,
  congestion_level text
)
language sql
stable
as $$
  select
    round((lat * 500)::numeric)::double precision / 500.0 as grid_lat,
    round((lon * 500)::numeric)::double precision / 500.0 as grid_lon,
    round(avg(speed_kmh)::numeric, 1)::double precision as avg_speed_kmh,
    count(distinct session_id) as drivers_count,
    case
      when avg(speed_kmh) < 12 then 'stopped'
      when avg(speed_kmh) < 28 then 'heavy'
      when avg(speed_kmh) < 45 then 'moderate'
      else 'free'
    end as congestion_level
  from public.telemetry_pings
  where created_at > now() - interval '10 minutes'
    and lat between (center_lat - radius_deg) and (center_lat + radius_deg)
    and lon between (center_lon - radius_deg) and (center_lon + radius_deg)
  group by 1, 2
  limit 200;
$$;

grant usage on schema public to anon, authenticated;

grant select on public.profiles to anon, authenticated;
grant insert, update on public.profiles to authenticated;

grant select, insert, update on public.road_alerts to anon, authenticated;

grant select, insert on public.telemetry_pings to anon, authenticated;
grant usage, select on sequence public.telemetry_pings_id_seq to anon, authenticated;

grant execute on function public.get_live_traffic_near(double precision, double precision, double precision)
  to anon, authenticated;

-- Habilita Realtime para alertas colaborativos (sem falhar se já estiver adicionado)
do $$
begin
  if not exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'road_alerts'
  ) then
    alter publication supabase_realtime add table public.road_alerts;
  end if;
end $$;
