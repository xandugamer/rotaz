import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../models/nav_models.dart';

/// Open-source driving router using OSRM (supports main + alternative routes,
/// full polyline geometry, and Portuguese turn-by-turn maneuver translation).
class RoutingService {
  static const _osrmBase = 'https://router.project-osrm.org';
  static const Distance _geoDistance = Distance();

  Future<List<NavRoute>> fetchRoutes({
    required LatLng origin,
    required LatLng destination,
  }) async {
    final coordPath =
        '${origin.longitude.toStringAsFixed(5)},${origin.latitude.toStringAsFixed(5)};'
        '${destination.longitude.toStringAsFixed(5)},${destination.latitude.toStringAsFixed(5)}';

    final uri = Uri.parse(
      '$_osrmBase/route/v1/driving/$coordPath'
      '?overview=full&geometries=geojson&steps=true&alternatives=true',
    );

    final resp = await http.get(
      uri,
      headers: const {'User-Agent': 'RotaZNavigationApp/1.0'},
    ).timeout(const Duration(seconds: 12));

    if (resp.statusCode != 200) {
      throw StateError('Não foi possível calcular a rota agora (HTTP ${resp.statusCode}).');
    }

    final data = jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
    final routesRaw = (data['routes'] as List<dynamic>?) ?? [];
    if (routesRaw.isEmpty) {
      throw StateError('Nenhuma rota rodoviária encontrada para este destino.');
    }

    final parsed = <NavRoute>[];
    for (var idx = 0; idx < routesRaw.length; idx++) {
      final r = routesRaw[idx] as Map<String, dynamic>;
      final geom = r['geometry'] as Map<String, dynamic>;
      final coords = (geom['coordinates'] as List<dynamic>?) ?? [];
      final points = coords
          .whereType<List<dynamic>>()
          .where((c) => c.length >= 2)
          .map((c) => LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()))
          .toList();

      final legs = (r['legs'] as List<dynamic>?) ?? [];
      final steps = <RouteStep>[];
      for (final leg in legs) {
        if (leg is! Map<String, dynamic>) continue;
        final rawSteps = (leg['steps'] as List<dynamic>?) ?? [];
        for (final s in rawSteps) {
          if (s is! Map<String, dynamic>) continue;
          final maneuver = (s['maneuver'] as Map<String, dynamic>?) ?? {};
          final locList = (maneuver['location'] as List<dynamic>?) ?? [];
          final loc = locList.length >= 2
              ? LatLng(
                  (locList[1] as num).toDouble(),
                  (locList[0] as num).toDouble(),
                )
              : origin;
          final type = (maneuver['type'] ?? 'continue').toString();
          final modifier = (maneuver['modifier'] ?? 'straight').toString();
          final exitNum = (maneuver['exit'] as num?)?.toInt();
          final streetName = (s['name'] ?? '').toString().trim();

          final translated = translateManeuver(
            type: type,
            modifier: modifier,
            streetName: streetName,
            exitNumber: exitNum,
          );

          steps.add(
            RouteStep(
              instructionPt: translated.text,
              streetName: streetName.isNotEmpty ? streetName : 'Via sem nome',
              distanceMeters: ((s['distance'] as num?) ?? 0).toDouble(),
              durationSeconds: ((s['duration'] as num?) ?? 0).toDouble(),
              maneuverLocation: loc,
              maneuverType: type,
              modifier: modifier,
              icon: translated.icon,
              exitNumber: exitNum,
            ),
          );
        }
      }

      parsed.add(
        NavRoute(
          id: 'route_$idx',
          label: idx == 0 ? 'Rota mais rápida' : 'Alternativa ${idx + 1}',
          points: points,
          totalDistanceMeters: ((r['distance'] as num?) ?? 0).toDouble(),
          totalDurationSeconds: ((r['duration'] as num?) ?? 0).toDouble(),
          steps: steps,
          isFastest: idx == 0,
        ),
      );
    }

    return parsed;
  }

  static ({String text, IconData icon}) translateManeuver({
    required String type,
    required String modifier,
    required String streetName,
    int? exitNumber,
  }) {
    final via = streetName.isNotEmpty ? ' na $streetName' : '';
    final paraVia = streetName.isNotEmpty ? ' para $streetName' : '';

    switch (type) {
      case 'depart':
        return (
          text: streetName.isNotEmpty
              ? 'Siga pela $streetName'
              : 'Inicie o trajeto',
          icon: Icons.navigation_rounded,
        );
      case 'arrive':
        return (
          text: 'Você chegou ao seu destino',
          icon: Icons.flag_rounded,
        );
      case 'roundabout':
      case 'rotary':
      case 'roundabout turn':
        final exitStr = exitNumber != null ? 'a $exitNumberª saída' : 'a saída';
        return (
          text: 'Na rotatória, pegue $exitStr$paraVia',
          icon: Icons.roundabout_right_rounded,
        );
      case 'merge':
        return (
          text: 'Entre$via',
          icon: Icons.merge_rounded,
        );
      case 'on ramp':
      case 'off ramp':
        return (
          text: modifier.contains('left')
              ? 'Pegue o acesso à esquerda$paraVia'
              : 'Pegue o acesso à direita$paraVia',
          icon: modifier.contains('left')
              ? Icons.ramp_left_rounded
              : Icons.ramp_right_rounded,
        );
      case 'fork':
        return (
          text: modifier.contains('left')
              ? 'Mantenha-se à esquerda$via'
              : 'Mantenha-se à direita$via',
          icon: modifier.contains('left')
              ? Icons.fork_left_rounded
              : Icons.fork_right_rounded,
        );
      default:
        break;
    }

    switch (modifier) {
      case 'uturn':
        return (
          text: 'Faça o retorno$via',
          icon: Icons.u_turn_left_rounded,
        );
      case 'sharp left':
        return (
          text: 'Vire acentuadamente à esquerda$via',
          icon: Icons.turn_sharp_left_rounded,
        );
      case 'left':
        return (
          text: 'Vire à esquerda$via',
          icon: Icons.turn_left_rounded,
        );
      case 'slight left':
        return (
          text: 'Vire levemente à esquerda$via',
          icon: Icons.turn_slight_left_rounded,
        );
      case 'sharp right':
        return (
          text: 'Vire acentuadamente à direita$via',
          icon: Icons.turn_sharp_right_rounded,
        );
      case 'right':
        return (
          text: 'Vire à direita$via',
          icon: Icons.turn_right_rounded,
        );
      case 'slight right':
        return (
          text: 'Vire levemente à direita$via',
          icon: Icons.turn_slight_right_rounded,
        );
      default:
        return (
          text: streetName.isNotEmpty
              ? 'Siga em frente na $streetName'
              : 'Siga em frente',
          icon: Icons.straight_rounded,
        );
    }
  }

  static double distanceMeters(LatLng a, LatLng b) {
    return _geoDistance.as(LengthUnit.Meter, a, b);
  }

  static double bearingDegrees(LatLng from, LatLng to) {
    final lat1 = from.latitude * pi / 180;
    final lat2 = to.latitude * pi / 180;
    final dLon = (to.longitude - from.longitude) * pi / 180;
    final y = sin(dLon) * cos(lat2);
    final x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(dLon);
    final brng = atan2(y, x) * 180 / pi;
    return (brng + 360) % 360;
  }

  /// Minimum distance in meters from [point] to any segment of [polyline].
  static double distanceToPolylineMeters(LatLng point, List<LatLng> polyline) {
    if (polyline.isEmpty) return double.infinity;
    if (polyline.length == 1) return distanceMeters(point, polyline.first);
    var minDist = double.infinity;
    for (var i = 0; i < polyline.length; i++) {
      final d = distanceMeters(point, polyline[i]);
      if (d < minDist) minDist = d;
    }
    return minDist;
  }

  static String formatDistancePt(double meters) {
    if (meters < 1000) {
      final rounded = (meters / 10).round() * 10;
      return '${max(10, rounded)} m';
    }
    final km = meters / 1000.0;
    return km >= 10
        ? '${km.toStringAsFixed(0)} km'
        : '${km.toStringAsFixed(1).replaceAll('.', ',')} km';
  }

  static String formatDurationPt(double seconds) {
    final mins = max(1, (seconds / 60).round());
    if (mins < 60) return '$mins min';
    final h = mins ~/ 60;
    final m = mins % 60;
    return m == 0 ? '${h}h' : '${h}h ${m}min';
  }
}
