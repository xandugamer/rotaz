import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/nav_models.dart';

/// Fetches real fixed speed cameras & local road speed limits from
/// OpenStreetMap Overpass API (100% free, open data) and persists
/// Waze-style collaborative alerts.
class RoadIntelligenceService {
  static const _overpassUrl = 'https://overpass-api.de/api/interpreter';
  static const _alertsKey = 'rotaz_community_alerts_v1';

  /// Fetches real fixed speed cameras (`highway=speed_camera`) around [center].
  Future<List<RoadAlert>> fetchNearbySpeedCameras(
    LatLng center, {
    int radiusMeters = 8000,
  }) async {
    try {
      final query = '''
[out:json][timeout:8];
node["highway"="speed_camera"](around:$radiusMeters,${center.latitude.toStringAsFixed(4)},${center.longitude.toStringAsFixed(4)});
out body 40;
''';
      final resp = await http
          .post(
            Uri.parse(_overpassUrl),
            headers: const {
              'User-Agent': 'RotaZNavigationApp/1.0',
              'Content-Type': 'application/x-www-form-urlencoded',
            },
            body: {'data': query},
          )
          .timeout(const Duration(seconds: 9));

      if (resp.statusCode != 200) return const [];
      final decoded = jsonDecode(utf8.decode(resp.bodyBytes))
          as Map<String, dynamic>;
      final elements = (decoded['elements'] as List<dynamic>?) ?? [];
      final now = DateTime.now();

      return elements.whereType<Map<String, dynamic>>().map((el) {
        final tags = (el['tags'] as Map<String, dynamic>?) ?? {};
        final maxSpeedRaw = (tags['maxspeed'] ?? '').toString();
        final speedLimit = int.tryParse(
          RegExp(r'\d+').firstMatch(maxSpeedRaw)?.group(0) ?? '',
        );
        return RoadAlert(
          id: 'osm_cam_${el['id']}',
          type: AlertType.speedCamera,
          location: LatLng(
            (el['lat'] as num).toDouble(),
            (el['lon'] as num).toDouble(),
          ),
          createdAt: now,
          expiresAt: now.add(const Duration(days: 30)),
          upvotes: 10,
          description: speedLimit != null
              ? 'Radar fixo • Limite $speedLimit km/h'
              : 'Radar fixo de velocidade (OSM)',
          isFixedCamera: true,
          speedLimitKmh: speedLimit,
        );
      }).toList();
    } catch (_) {
      return const [];
    }
  }

  /// Queries the nearest road's `maxspeed` tag from OpenStreetMap Overpass.
  Future<int?> fetchRoadSpeedLimit(LatLng pos) async {
    try {
      final query = '''
[out:json][timeout:6];
way["highway"]["maxspeed"](around:45,${pos.latitude.toStringAsFixed(5)},${pos.longitude.toStringAsFixed(5)});
out tags 3;
''';
      final resp = await http
          .post(
            Uri.parse(_overpassUrl),
            headers: const {
              'User-Agent': 'RotaZNavigationApp/1.0',
              'Content-Type': 'application/x-www-form-urlencoded',
            },
            body: {'data': query},
          )
          .timeout(const Duration(seconds: 7));
      if (resp.statusCode != 200) return null;
      final data = jsonDecode(utf8.decode(resp.bodyBytes))
          as Map<String, dynamic>;
      final elements = (data['elements'] as List<dynamic>?) ?? [];
      for (final el in elements) {
        if (el is! Map<String, dynamic>) continue;
        final tags = (el['tags'] as Map<String, dynamic>?) ?? {};
        final raw = (tags['maxspeed'] ?? '').toString();
        final parsed = int.tryParse(
          RegExp(r'\d+').firstMatch(raw)?.group(0) ?? '',
        );
        if (parsed != null && parsed >= 20 && parsed <= 130) {
          return parsed;
        }
      }
    } catch (_) {}
    return null;
  }

  Future<List<RoadAlert>> loadCommunityAlerts() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_alertsKey);
      if (raw == null || raw.isEmpty) return const [];
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => RoadAlert.fromJson(e as Map<String, dynamic>))
          .where((a) => !a.isExpired)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveCommunityAlerts(List<RoadAlert> alerts) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final persistable =
          alerts.where((a) => !a.isFixedCamera && !a.isExpired).toList();
      await prefs.setString(
        _alertsKey,
        jsonEncode(persistable.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }
}
