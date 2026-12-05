# Backend Gratuito do RotaZ (Supabase)

Este backend oferece **usuários (Auth), alertas colaborativos em tempo real e telemetria de trânsito ao vivo** usando o plano **100% gratuito do Supabase** (500 MB PostgreSQL, 50.000 usuários ativos/mês, Realtime WebSockets e liberado para uso comercial).

## Como colocar no ar em 5 minutos

1. Acesse **[supabase.com](https://supabase.com)** e crie uma conta gratuita.
2. Clique em **New Project**, escolha um nome (ex.: `rotaz-prod`), defina uma senha forte e selecione a região **South America (São Paulo)** para menor latência no Brasil.
3. No menu lateral esquerdo, abra **SQL Editor** → **New query**.
4. Copie todo o conteúdo do arquivo [`supabase_schema.sql`](./supabase_schema.sql) e clique em **Run**.
5. No menu **Project Settings → API**, copie dois valores:
   - **Project URL** (ex.: `https://abcdefgh.supabase.co`)
   - **anon public key** (chave pública segura protegida por RLS)
6. Conecte no app **RotaZ** de uma das duas formas:
   - **Direto pelo celular**: abra o app → toque no ícone de **Configurações / Conta** no topo → cole a **URL** e a **Anon Key** → toque em **Conectar**.
   - **Fixo no código para produção**: edite `lib/config/backend_config.dart` e preencha `defaultSupabaseUrl` e `defaultSupabaseAnonKey`.

## O que o backend faz automaticamente
- **Usuários e Perfis (`profiles`)**: cadastro/login por e-mail e senha com criação automática de perfil, nome de motorista e pontuação estilo Waze.
- **Alertas da Comunidade (`road_alerts`)**: todos os motoristas conectados veem os alertas de polícia, radar, trânsito, acidente, buraco e alagamento reportados na região e podem votar *"Ainda está lá"* / *"Não está mais"*.
- **Telemetria de Trânsito (`telemetry_pings` + RPC `get_live_traffic_near`)**: enquanto o motorista dirige acima de 5 km/h (com telemetria ativada), o app envia pings leves a cada 15s e calcula trechos lentos/parados com base na velocidade média dos carros conectados nos últimos 10 minutos.
