import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/nav_models.dart';

/// Free, commercial-friendly OpenStreetMap geocoding & POI search via Photon
/// (with Nominatim fallback) plus Home/Work/Recents local persistence.
class GeocodingService {
  static const _homeKey = 'rotaz_home_place_v1';
  static const _workKey = 'rotaz_work_place_v1';
  static const _recentsKey = 'rotaz_recent_places_v1';

  Future<List<PlaceResult>> searchPlaces(
    String query, {
    LatLng? biasCenter,
  }) async {
    final trimmed = query.trim();
    if (trimmed.length < 2) return const [];

    // 1. Primary: Photon (Komoot/OSM) — fast, location-biased, zero API key
    try {
      final params = <String, String>{
        'q': trimmed,
        'limit': '8',
      };
      if (biasCenter != null) {
        params['lat'] = biasCenter.latitude.toStringAsFixed(4);
        params['lon'] = biasCenter.longitude.toStringAsFixed(4);
      }
      final uri = Uri.https('photon.komoot.io', '/api/', params);
      final resp = await http.get(
        uri,
        headers: const {'User-Agent': 'RotaZNavigationApp/1.0'},
      ).timeout(const Duration(seconds: 7));

      if (resp.statusCode == 200) {
        final decoded = jsonDecode(utf8.decode(resp.bodyBytes))
            as Map<String, dynamic>;
        final features = (decoded['features'] as List<dynamic>?) ?? [];
        final results = <PlaceResult>[];
        for (final f in features) {
          if (f is! Map<String, dynamic>) continue;
          final geom = f['geometry'] as Map<String, dynamic>?;
          final coords = geom?['coordinates'] as List<dynamic>?;
          if (coords == null || coords.length < 2) continue;
          final lon = (coords[0] as num).toDouble();
          final lat = (coords[1] as num).toDouble();

          final props = (f['properties'] as Map<String, dynamic>?) ?? {};
          final name = (props['name'] ??
                  props['street'] ??
                  props['city'] ??
                  'Local')
              .toString()
              .trim();
          final street = (props['street'] ?? '').toString().trim();
          final house = (props['housenumber'] ?? '').toString().trim();
          final district = (props['district'] ?? '').toString().trim();
          final city = (props['city'] ?? '').toString().trim();
          final state = (props['state'] ?? '').toString().trim();

          final streetLine =
              [street, house].where((s) => s.isNotEmpty).join(', ');
          final subParts = <String>[
            if (streetLine.isNotEmpty && streetLine != name) streetLine,
            if (district.isNotEmpty && district != name) district,
            if (city.isNotEmpty && city != name) city,
            if (state.isNotEmpty) state,
          ];

          results.add(
            PlaceResult(
              name: name,
              subtitle: subParts.join(' • '),
              latitude: lat,
              longitude: lon,
              category: (props['osm_value'] ?? '').toString(),
            ),
          );
        }
        if (results.isNotEmpty) return results;
      }
    } catch (_) {
      // Fall through to Nominatim
    }

    // 2. Fallback: Nominatim OpenStreetMap
    try {
      final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
        'q': trimmed,
        'format': 'json',
        'limit': '8',
        'addressdetails': '1',
        'accept-language': 'pt-BR',
      });
      final resp = await http.get(
        uri,
        headers: const {'User-Agent': 'RotaZNavigationApp/1.0'},
      ).timeout(const Duration(seconds: 7));
      if (resp.statusCode == 200) {
        final list = jsonDecode(utf8.decode(resp.bodyBytes)) as List<dynamic>;
        return list.map((item) {
          final m = item as Map<String, dynamic>;
          final display = (m['display_name'] ?? '').toString();
          final parts = display.split(',').map((e) => e.trim()).toList();
          final title = (m['name']?.toString().isNotEmpty == true)
              ? m['name'].toString()
              : (parts.isNotEmpty ? parts.first : 'Local');
          final subtitle =
              parts.length > 1 ? parts.skip(1).take(3).join(', ') : '';
          return PlaceResult(
            name: title,
            subtitle: subtitle,
            latitude: double.parse('${m['lat']}'),
            longitude: double.parse('${m['lon']}'),
          );
        }).toList();
      }
    } catch (_) {}

    return const [];
  }

  Future<PlaceResult> reverseGeocode(LatLng point) async {
    try {
      final uri = Uri.https('nominatim.openstreetmap.org', '/reverse', {
        'lat': point.latitude.toStringAsFixed(5),
        'lon': point.longitude.toStringAsFixed(5),
        'format': 'json',
        'accept-language': 'pt-BR',
      });
      final resp = await http.get(
        uri,
        headers: const {'User-Agent': 'RotaZNavigationApp/1.0'},
      ).timeout(const Duration(seconds: 6));
      if (resp.statusCode == 200) {
        final data = jsonDecode(utf8.decode(resp.bodyBytes))
            as Map<String, dynamic>;
        final addr = (data['address'] as Map<String, dynamic>?) ?? {};
        final road = (addr['road'] ??
                addr['pedestrian'] ??
                addr['suburb'] ??
                addr['city'] ??
                'Ponto no mapa')
            .toString();
        final number = (addr['house_number'] ?? '').toString();
        final city = (addr['city'] ?? addr['town'] ?? addr['municipality'] ?? '')
            .toString();
        final state = (addr['state'] ?? '').toString();
        final name = number.isNotEmpty ? '$road, $number' : road;
        final sub = [city, state].where((s) => s.isNotEmpty).join(' • ');
        return PlaceResult(
          name: name,
          subtitle: sub,
          latitude: point.latitude,
          longitude: point.longitude,
        );
      }
    } catch (_) {}

    return PlaceResult(
      name:
          '${point.latitude.toStringAsFixed(4)}, ${point.longitude.toStringAsFixed(4)}',
      subtitle: 'Ponto selecionado no mapa',
      latitude: point.latitude,
      longitude: point.longitude,
    );
  }

  Future<PlaceResult?> loadHome() => _loadSingle(_homeKey);
  Future<PlaceResult?> loadWork() => _loadSingle(_workKey);

  Future<void> saveHome(PlaceResult place) => _saveSingle(_homeKey, place);
  Future<void> saveWork(PlaceResult place) => _saveSingle(_workKey, place);

  Future<List<PlaceResult>> loadRecents() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_recentsKey);
      if (raw == null || raw.isEmpty) return const [];
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => PlaceResult.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> addRecent(PlaceResult place) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final current = await loadRecents();
      final deduped = current
          .where((e) => e.name.toLowerCase() != place.name.toLowerCase())
          .toList();
      final updated = [place, ...deduped].take(10).toList();
      await prefs.setString(
        _recentsKey,
        jsonEncode(updated.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  Future<PlaceResult?> _loadSingle(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) return null;
      return PlaceResult.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> _saveSingle(String key, PlaceResult place) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, jsonEncode(place.toJson()));
    } catch (_) {}
  }
}
