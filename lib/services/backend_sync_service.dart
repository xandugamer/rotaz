import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/backend_config.dart';
import '../models/nav_models.dart';

/// Pure-HTTP Supabase client (GoTrue Auth + PostgREST + RPC) for the free
/// RotaZ backend: driver accounts, live community alerts, and traffic telemetry.
class BackendSyncService {
  static const _urlKey = 'rotaz_supabase_url_v1';
  static const _anonKey = 'rotaz_supabase_anon_v1';
  static const _accountKey = 'rotaz_driver_account_v1';
  static const _telemetryEnabledKey = 'rotaz_telemetry_enabled_v1';

  String _baseUrl = BackendConfig.defaultSupabaseUrl;
  String _apiKey = BackendConfig.defaultSupabaseAnonKey;
  DriverAccount? _account;
  bool _telemetryEnabled = true;
  late final String _sessionId =
      'drv_${DateTime.now().millisecondsSinceEpoch}_${Random().nextInt(9999)}';

  String get supabaseUrl => _baseUrl;
  String get supabaseAnonKey => _apiKey;
  DriverAccount? get account => _account;
  bool get telemetryEnabled => _telemetryEnabled;

  bool get isConfigured =>
      _baseUrl.trim().startsWith('http') && _apiKey.trim().length >= 20;

  Map<String, String> _headers({bool useAuth = true}) {
    final headers = <String, String>{
      'apikey': _apiKey,
      'Content-Type': 'application/json',
    };
    final hasUserToken =
        useAuth && _account != null && _account!.accessToken.isNotEmpty;
    if (hasUserToken) {
      headers['Authorization'] = 'Bearer ${_account!.accessToken}';
    } else if (!_apiKey.startsWith('sb_publishable_')) {
      // Legacy JWT anon key (eyJ...) also goes in Authorization; new sb_publishable_ keys must only use apikey.
      headers['Authorization'] = 'Bearer $_apiKey';
    }
    return headers;
  }

  static String normalizeBaseUrl(String raw) {
    return raw
        .trim()
        .replaceAll(RegExp(r'/+$'), '')
        .replaceAll(RegExp(r'/rest/v1$'), '')
        .replaceAll(RegExp(r'/+$'), '');
  }

  Future<void> initialize() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedUrl = prefs.getString(_urlKey);
      final savedKey = prefs.getString(_anonKey);
      if (savedUrl != null && savedUrl.isNotEmpty) {
        _baseUrl = normalizeBaseUrl(savedUrl);
      }
      if (savedKey != null && savedKey.isNotEmpty) _apiKey = savedKey.trim();
      _telemetryEnabled = prefs.getBool(_telemetryEnabledKey) ?? true;

      final rawAcc = prefs.getString(_accountKey);
      if (rawAcc != null && rawAcc.isNotEmpty) {
        _account = DriverAccount.fromJson(
          jsonDecode(rawAcc) as Map<String, dynamic>,
        );
      }
    } catch (_) {}
  }

  Future<void> saveBackendCredentials(String url, String anonKey) async {
    _baseUrl = normalizeBaseUrl(url);
    _apiKey = anonKey.trim();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_urlKey, _baseUrl);
      await prefs.setString(_anonKey, _apiKey);
    } catch (_) {}
  }

  Future<void> setTelemetryEnabled(bool enabled) async {
    _telemetryEnabled = enabled;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_telemetryEnabledKey, enabled);
    } catch (_) {}
  }

  Future<bool> testConnection() async {
    if (!isConfigured) return false;
    try {
      final uri = Uri.parse('$_baseUrl/rest/v1/road_alerts?select=id&limit=1');
      final resp = await http
          .get(uri, headers: _headers(useAuth: false))
          .timeout(const Duration(seconds: 7));
      return resp.statusCode >= 200 && resp.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  Future<DriverAccount> signUp({
    required String email,
    required String password,
    required String displayName,
  }) async {
    if (!isConfigured) {
      throw StateError('Configure primeiro a URL e a Anon Key do Supabase.');
    }
    final uri = Uri.parse('$_baseUrl/auth/v1/signup');
    final resp = await http
        .post(
          uri,
          headers: _headers(useAuth: false),
          body: jsonEncode({
            'email': email.trim(),
            'password': password,
            'data': {'display_name': displayName.trim()},
          }),
        )
        .timeout(const Duration(seconds: 10));

    final body = jsonDecode(utf8.decode(resp.bodyBytes));
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      final msg = body is Map
          ? (body['msg'] ?? body['error_description'] ?? 'Falha ao cadastrar')
          : 'Falha ao cadastrar';
      throw StateError('$msg');
    }

    final map = body as Map<String, dynamic>;
    final user = (map['user'] as Map<String, dynamic>?) ?? map;
    final token = (map['access_token'] as String?) ?? '';
    final acc = DriverAccount(
      userId: (user['id'] as String?) ?? '',
      email: (user['email'] as String?) ?? email.trim(),
      displayName: displayName.trim().isNotEmpty
          ? displayName.trim()
          : email.split('@').first,
      accessToken: token,
    );
    _account = acc;
    await _persistAccount(acc);
    return acc;
  }

  Future<DriverAccount> signIn({
    required String email,
    required String password,
  }) async {
    if (!isConfigured) {
      throw StateError('Configure primeiro a URL e a Anon Key do Supabase.');
    }
    final uri = Uri.parse('$_baseUrl/auth/v1/token?grant_type=password');
    final resp = await http
        .post(
          uri,
          headers: _headers(useAuth: false),
          body: jsonEncode({
            'email': email.trim(),
            'password': password,
          }),
        )
        .timeout(const Duration(seconds: 10));

    final body = jsonDecode(utf8.decode(resp.bodyBytes));
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      final msg = body is Map
          ? (body['error_description'] ?? body['msg'] ?? 'E-mail ou senha inválidos')
          : 'E-mail ou senha inválidos';
      throw StateError('$msg');
    }

    final map = body as Map<String, dynamic>;
    final user = (map['user'] as Map<String, dynamic>?) ?? {};
    final meta = (user['user_metadata'] as Map<String, dynamic>?) ?? {};
    final acc = DriverAccount(
      userId: (user['id'] as String?) ?? '',
      email: (user['email'] as String?) ?? email.trim(),
      displayName: (meta['display_name'] as String?) ?? email.split('@').first,
      accessToken: (map['access_token'] as String?) ?? '',
    );
    _account = acc;
    await _persistAccount(acc);
    await refreshProfileStats();
    return _account!;
  }

  Future<void> signOut() async {
    _account = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_accountKey);
    } catch (_) {}
  }

  Future<void> refreshProfileStats() async {
    if (!isConfigured || _account == null || _account!.userId.isEmpty) return;
    try {
      final uri = Uri.parse(
        '$_baseUrl/rest/v1/profiles?id=eq.${_account!.userId}&select=display_name,points,reports_count',
      );
      final resp = await http
          .get(uri, headers: _headers())
          .timeout(const Duration(seconds: 6));
      if (resp.statusCode == 200) {
        final list = jsonDecode(utf8.decode(resp.bodyBytes)) as List<dynamic>;
        if (list.isNotEmpty && list.first is Map<String, dynamic>) {
          final p = list.first as Map<String, dynamic>;
          _account = _account!.copyWith(
            displayName: p['display_name'] as String?,
            points: (p['points'] as num?)?.toInt(),
            reportsCount: (p['reports_count'] as num?)?.toInt(),
          );
          await _persistAccount(_account!);
        }
      }
    } catch (_) {}
  }

  Future<List<RoadAlert>> fetchCloudAlertsNear(LatLng center) async {
    if (!isConfigured) return const [];
    try {
      final minLat = (center.latitude - 0.25).toStringAsFixed(4);
      final maxLat = (center.latitude + 0.25).toStringAsFixed(4);
      final minLon = (center.longitude - 0.25).toStringAsFixed(4);
      final maxLon = (center.longitude + 0.25).toStringAsFixed(4);
      final uri = Uri.parse(
        '$_baseUrl/rest/v1/road_alerts'
        '?lat=gte.$minLat&lat=lte.$maxLat&lon=gte.$minLon&lon=lte.$maxLon'
        '&order=created_at.desc&limit=80',
      );
      final resp = await http
          .get(uri, headers: _headers())
          .timeout(const Duration(seconds: 7));
      if (resp.statusCode != 200) return const [];
      final list = jsonDecode(utf8.decode(resp.bodyBytes)) as List<dynamic>;
      return list.whereType<Map<String, dynamic>>().map((row) {
        final typeName = (row['type'] as String?) ?? 'hazard';
        final type = AlertType.values.firstWhere(
          (e) => e.name == typeName,
          orElse: () => AlertType.hazard,
        );
        return RoadAlert(
          id: (row['id'] as String?) ?? '${row.hashCode}',
          type: type,
          location: LatLng(
            (row['lat'] as num).toDouble(),
            (row['lon'] as num).toDouble(),
          ),
          createdAt:
              DateTime.tryParse('${row['created_at']}')?.toLocal() ?? DateTime.now(),
          expiresAt: DateTime.tryParse('${row['expires_at']}')?.toLocal() ??
              DateTime.now().add(const Duration(minutes: 45)),
          upvotes: (row['upvotes'] as num?)?.toInt() ?? 1,
          downvotes: (row['downvotes'] as num?)?.toInt() ?? 0,
          description: (row['description'] as String?) ?? '',
        );
      }).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> publishAlert(RoadAlert alert) async {
    if (!isConfigured || alert.isFixedCamera) return;
    try {
      final uri = Uri.parse('$_baseUrl/rest/v1/road_alerts');
      await http
          .post(
            uri,
            headers: {
              ..._headers(),
              'Prefer': 'resolution=merge-duplicates',
            },
            body: jsonEncode({
              'id': alert.id,
              'type': alert.type.name,
              'lat': alert.location.latitude,
              'lon': alert.location.longitude,
              'description': alert.description,
              'upvotes': alert.upvotes,
              'downvotes': alert.downvotes,
              'reporter_id': _account?.userId.isNotEmpty == true
                  ? _account!.userId
                  : null,
              'expires_at': alert.expiresAt.toUtc().toIso8601String(),
            }),
          )
          .timeout(const Duration(seconds: 7));

      // Award +10 driver points when signed in
      if (_account != null && _account!.userId.isNotEmpty) {
        final nextPts = _account!.points + 10;
        final nextReports = _account!.reportsCount + 1;
        _account = _account!.copyWith(
          points: nextPts,
          reportsCount: nextReports,
        );
        await _persistAccount(_account!);
        await http
            .patch(
              Uri.parse('$_baseUrl/rest/v1/profiles?id=eq.${_account!.userId}'),
              headers: _headers(),
              body: jsonEncode({
                'points': nextPts,
                'reports_count': nextReports,
                'updated_at': DateTime.now().toUtc().toIso8601String(),
              }),
            )
            .timeout(const Duration(seconds: 5));
      }
    } catch (_) {}
  }

  Future<void> syncAlertVotes(RoadAlert alert) async {
    if (!isConfigured || alert.isFixedCamera) return;
    try {
      final uri = Uri.parse('$_baseUrl/rest/v1/road_alerts?id=eq.${alert.id}');
      await http
          .patch(
            uri,
            headers: _headers(),
            body: jsonEncode({
              'upvotes': alert.upvotes,
              'downvotes': alert.downvotes,
              'expires_at': alert.expiresAt.toUtc().toIso8601String(),
            }),
          )
          .timeout(const Duration(seconds: 6));
    } catch (_) {}
  }

  Future<void> sendTelemetryPing({
    required LatLng position,
    required double speedKmh,
    required double heading,
  }) async {
    if (!isConfigured || !_telemetryEnabled) return;
    try {
      final uri = Uri.parse('$_baseUrl/rest/v1/telemetry_pings');
      await http
          .post(
            uri,
            headers: _headers(),
            body: jsonEncode({
              'user_id': _account?.userId.isNotEmpty == true
                  ? _account!.userId
                  : null,
              'session_id': _sessionId,
              'lat': position.latitude,
              'lon': position.longitude,
              'speed_kmh': double.parse(speedKmh.toStringAsFixed(1)),
              'heading': double.parse(heading.toStringAsFixed(1)),
            }),
          )
          .timeout(const Duration(seconds: 6));
    } catch (_) {}
  }

  Future<List<LiveTrafficCell>> fetchLiveTrafficNear(LatLng center) async {
    if (!isConfigured) return const [];
    try {
      final uri = Uri.parse('$_baseUrl/rest/v1/rpc/get_live_traffic_near');
      final resp = await http
          .post(
            uri,
            headers: _headers(),
            body: jsonEncode({
              'center_lat': center.latitude,
              'center_lon': center.longitude,
              'radius_deg': 0.15,
            }),
          )
          .timeout(const Duration(seconds: 7));
      if (resp.statusCode != 200) return const [];
      final list = jsonDecode(utf8.decode(resp.bodyBytes)) as List<dynamic>;
      return list.whereType<Map<String, dynamic>>().map((m) {
        return LiveTrafficCell(
          location: LatLng(
            (m['grid_lat'] as num).toDouble(),
            (m['grid_lon'] as num).toDouble(),
          ),
          avgSpeedKmh: (m['avg_speed_kmh'] as num).toDouble(),
          driversCount: (m['drivers_count'] as num).toInt(),
          congestionLevel: (m['congestion_level'] as String?) ?? 'free',
        );
      }).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> _persistAccount(DriverAccount acc) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_accountKey, jsonEncode(acc.toJson()));
    } catch (_) {}
  }
}
