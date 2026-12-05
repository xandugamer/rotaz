import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

enum NavigationPhase {
  idle,
  routePreview,
  navigating,
  arrived,
}

enum VoiceGender {
  female,
  male;

  String get label {
    switch (this) {
      case VoiceGender.female:
        return 'Feminina';
      case VoiceGender.male:
        return 'Masculina';
    }
  }

  IconData get icon {
    switch (this) {
      case VoiceGender.female:
        return Icons.record_voice_over_rounded;
      case VoiceGender.male:
        return Icons.spatial_audio_off_rounded;
    }
  }
}

class DriverAccount {
  const DriverAccount({
    required this.userId,
    required this.email,
    required this.displayName,
    required this.accessToken,
    this.points = 0,
    this.reportsCount = 0,
  });

  final String userId;
  final String email;
  final String displayName;
  final String accessToken;
  final int points;
  final int reportsCount;

  DriverAccount copyWith({
    String? displayName,
    int? points,
    int? reportsCount,
  }) {
    return DriverAccount(
      userId: userId,
      email: email,
      displayName: displayName ?? this.displayName,
      accessToken: accessToken,
      points: points ?? this.points,
      reportsCount: reportsCount ?? this.reportsCount,
    );
  }

  Map<String, dynamic> toJson() => {
        'userId': userId,
        'email': email,
        'displayName': displayName,
        'accessToken': accessToken,
        'points': points,
        'reportsCount': reportsCount,
      };

  factory DriverAccount.fromJson(Map<String, dynamic> json) {
    return DriverAccount(
      userId: (json['userId'] as String?) ?? '',
      email: (json['email'] as String?) ?? '',
      displayName: (json['displayName'] as String?) ?? 'Motorista',
      accessToken: (json['accessToken'] as String?) ?? '',
      points: (json['points'] as num?)?.toInt() ?? 0,
      reportsCount: (json['reportsCount'] as num?)?.toInt() ?? 0,
    );
  }
}

class LiveTrafficCell {
  const LiveTrafficCell({
    required this.location,
    required this.avgSpeedKmh,
    required this.driversCount,
    required this.congestionLevel,
  });

  final LatLng location;
  final double avgSpeedKmh;
  final int driversCount;
  final String congestionLevel; // stopped, heavy, moderate, free

  Color get color {
    switch (congestionLevel) {
      case 'stopped':
        return const Color(0xFFDC2626);
      case 'heavy':
        return const Color(0xFFF97316);
      case 'moderate':
        return const Color(0xFFFACC15);
      default:
        return const Color(0xFF22C55E);
    }
  }
}

enum VoiceMode {
  full,
  alertsOnly,
  muted;

  String get label {
    switch (this) {
      case VoiceMode.full:
        return 'Voz ligada';
      case VoiceMode.alertsOnly:
        return 'Só alertas';
      case VoiceMode.muted:
        return 'Sem som';
    }
  }

  IconData get icon {
    switch (this) {
      case VoiceMode.full:
        return Icons.volume_up_rounded;
      case VoiceMode.alertsOnly:
        return Icons.notifications_active_rounded;
      case VoiceMode.muted:
        return Icons.volume_off_rounded;
    }
  }

  VoiceMode get next {
    switch (this) {
      case VoiceMode.full:
        return VoiceMode.alertsOnly;
      case VoiceMode.alertsOnly:
        return VoiceMode.muted;
      case VoiceMode.muted:
        return VoiceMode.full;
    }
  }
}

enum AlertType {
  traffic,
  police,
  speedCamera,
  accident,
  hazard,
  flood,
  stoppedCar,
  roadwork;

  String get label {
    switch (this) {
      case AlertType.traffic:
        return 'Trânsito';
      case AlertType.police:
        return 'Polícia';
      case AlertType.speedCamera:
        return 'Radar';
      case AlertType.accident:
        return 'Acidente';
      case AlertType.hazard:
        return 'Perigo / Buraco';
      case AlertType.flood:
        return 'Alagamento';
      case AlertType.stoppedCar:
        return 'Carro parado';
      case AlertType.roadwork:
        return 'Obra na via';
    }
  }

  String get voiceWarning {
    switch (this) {
      case AlertType.traffic:
        return 'Atenção! Trânsito intenso à frente.';
      case AlertType.police:
        return 'Atenção! Polícia à frente.';
      case AlertType.speedCamera:
        return 'Atenção! Radar à frente.';
      case AlertType.accident:
        return 'Atenção! Acidente à frente. Reduza a velocidade.';
      case AlertType.hazard:
        return 'Cuidado! Buraco na pista à frente.';
      case AlertType.flood:
        return 'Cuidado! Alagamento à frente.';
      case AlertType.stoppedCar:
        return 'Atenção! Carro parado na via à frente.';
      case AlertType.roadwork:
        return 'Atenção! Obra na pista à frente.';
    }
  }

  /// Mensagem falada contextual com distância arredondada e limite de velocidade (PT-BR).
  String buildVoiceAlert({
    double? distanceMeters,
    int? speedLimitKmh,
    bool immediate = false,
  }) {
    final distPhrase = (!immediate && distanceMeters != null && distanceMeters >= 90)
        ? ' em ${(distanceMeters / 50).round() * 50} metros'
        : (immediate ? ' logo à frente' : '');

    switch (this) {
      case AlertType.speedCamera:
        final limitText = speedLimitKmh != null
            ? '. Limite de $speedLimitKmh quilômetros por hora.'
            : '. Reduza a velocidade.';
        return immediate
            ? 'Atenção! Radar logo à frente$limitText'
            : 'Atenção! Radar à frente$distPhrase$limitText';
      case AlertType.police:
        return immediate
            ? 'Polícia logo à frente.'
            : 'Atenção! Polícia à frente$distPhrase.';
      case AlertType.hazard:
        return immediate
            ? 'Cuidado! Buraco na pista logo à frente.'
            : 'Cuidado! Buraco na pista à frente$distPhrase.';
      case AlertType.accident:
        return immediate
            ? 'Atenção! Acidente logo à frente. Reduza a velocidade.'
            : 'Atenção! Acidente à frente$distPhrase. Reduza a velocidade.';
      case AlertType.flood:
        return immediate
            ? 'Cuidado! Alagamento logo à frente.'
            : 'Cuidado! Alagamento à frente$distPhrase.';
      case AlertType.traffic:
        return 'Atenção! Trânsito parado à frente$distPhrase.';
      case AlertType.stoppedCar:
        return 'Atenção! Carro parado na via à frente$distPhrase.';
      case AlertType.roadwork:
        return 'Atenção! Obra na pista à frente$distPhrase.';
    }
  }

  String get reportedConfirmationVoice {
    switch (this) {
      case AlertType.speedCamera:
        return 'Alerta de radar enviado.';
      case AlertType.police:
        return 'Alerta de polícia enviado.';
      case AlertType.hazard:
        return 'Alerta de buraco na pista enviado.';
      case AlertType.accident:
        return 'Alerta de acidente enviado.';
      case AlertType.flood:
        return 'Alerta de alagamento enviado.';
      case AlertType.traffic:
        return 'Alerta de trânsito enviado.';
      case AlertType.stoppedCar:
        return 'Alerta de carro parado enviado.';
      case AlertType.roadwork:
        return 'Alerta de obra na via enviado.';
    }
  }

  bool get isCriticalVoiceAlert {
    return this == AlertType.speedCamera ||
        this == AlertType.police ||
        this == AlertType.hazard ||
        this == AlertType.accident ||
        this == AlertType.flood;
  }

  IconData get icon {
    switch (this) {
      case AlertType.traffic:
        return Icons.traffic_rounded;
      case AlertType.police:
        return Icons.local_police_rounded;
      case AlertType.speedCamera:
        return Icons.speed_rounded;
      case AlertType.accident:
        return Icons.car_crash_rounded;
      case AlertType.hazard:
        return Icons.warning_amber_rounded;
      case AlertType.flood:
        return Icons.flood_rounded;
      case AlertType.stoppedCar:
        return Icons.directions_car_filled_rounded;
      case AlertType.roadwork:
        return Icons.construction_rounded;
    }
  }

  Color get color {
    switch (this) {
      case AlertType.traffic:
        return const Color(0xFFEF4444);
      case AlertType.police:
        return const Color(0xFF38BDF8);
      case AlertType.speedCamera:
        return const Color(0xFFF97316);
      case AlertType.accident:
        return const Color(0xFFF43F5E);
      case AlertType.hazard:
        return const Color(0xFFFACC15);
      case AlertType.flood:
        return const Color(0xFF0EA5E9);
      case AlertType.stoppedCar:
        return const Color(0xFFA855F7);
      case AlertType.roadwork:
        return const Color(0xFFFB923C);
    }
  }
}

class PlaceResult {
  const PlaceResult({
    required this.name,
    required this.subtitle,
    required this.latitude,
    required this.longitude,
    this.category = '',
  });

  final String name;
  final String subtitle;
  final double latitude;
  final double longitude;
  final String category;

  LatLng get latLng => LatLng(latitude, longitude);

  Map<String, dynamic> toJson() => {
        'name': name,
        'subtitle': subtitle,
        'latitude': latitude,
        'longitude': longitude,
        'category': category,
      };

  factory PlaceResult.fromJson(Map<String, dynamic> json) {
    return PlaceResult(
      name: (json['name'] as String?) ?? 'Destino',
      subtitle: (json['subtitle'] as String?) ?? '',
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      category: (json['category'] as String?) ?? '',
    );
  }
}

class RouteStep {
  const RouteStep({
    required this.instructionPt,
    required this.streetName,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.maneuverLocation,
    required this.maneuverType,
    required this.modifier,
    required this.icon,
    this.exitNumber,
  });

  final String instructionPt;
  final String streetName;
  final double distanceMeters;
  final double durationSeconds;
  final LatLng maneuverLocation;
  final String maneuverType;
  final String modifier;
  final IconData icon;
  final int? exitNumber;
}

class NavRoute {
  const NavRoute({
    required this.id,
    required this.label,
    required this.points,
    required this.totalDistanceMeters,
    required this.totalDurationSeconds,
    required this.steps,
    this.isFastest = false,
  });

  final String id;
  final String label;
  final List<LatLng> points;
  final double totalDistanceMeters;
  final double totalDurationSeconds;
  final List<RouteStep> steps;
  final bool isFastest;
}

class RoadAlert {
  const RoadAlert({
    required this.id,
    required this.type,
    required this.location,
    required this.createdAt,
    required this.expiresAt,
    this.upvotes = 1,
    this.downvotes = 0,
    this.description = '',
    this.isFixedCamera = false,
    this.speedLimitKmh,
  });

  final String id;
  final AlertType type;
  final LatLng location;
  final DateTime createdAt;
  final DateTime expiresAt;
  final int upvotes;
  final int downvotes;
  final String description;
  final bool isFixedCamera;
  final int? speedLimitKmh;

  bool get isExpired =>
      !isFixedCamera && DateTime.now().isAfter(expiresAt);

  RoadAlert copyWith({
    int? upvotes,
    int? downvotes,
    DateTime? expiresAt,
  }) {
    return RoadAlert(
      id: id,
      type: type,
      location: location,
      createdAt: createdAt,
      expiresAt: expiresAt ?? this.expiresAt,
      upvotes: upvotes ?? this.upvotes,
      downvotes: downvotes ?? this.downvotes,
      description: description,
      isFixedCamera: isFixedCamera,
      speedLimitKmh: speedLimitKmh,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.name,
        'lat': location.latitude,
        'lon': location.longitude,
        'createdAt': createdAt.toIso8601String(),
        'expiresAt': expiresAt.toIso8601String(),
        'upvotes': upvotes,
        'downvotes': downvotes,
        'description': description,
        'isFixedCamera': isFixedCamera,
        'speedLimitKmh': speedLimitKmh,
      };

  factory RoadAlert.fromJson(Map<String, dynamic> json) {
    final typeName = (json['type'] as String?) ?? 'hazard';
    final type = AlertType.values.firstWhere(
      (e) => e.name == typeName,
      orElse: () => AlertType.hazard,
    );
    return RoadAlert(
      id: (json['id'] as String?) ?? '${json.hashCode}',
      type: type,
      location: LatLng(
        (json['lat'] as num).toDouble(),
        (json['lon'] as num).toDouble(),
      ),
      createdAt: DateTime.tryParse('${json['createdAt']}') ?? DateTime.now(),
      expiresAt: DateTime.tryParse('${json['expiresAt']}') ??
          DateTime.now().add(const Duration(minutes: 45)),
      upvotes: (json['upvotes'] as num?)?.toInt() ?? 1,
      downvotes: (json['downvotes'] as num?)?.toInt() ?? 0,
      description: (json['description'] as String?) ?? '',
      isFixedCamera: (json['isFixedCamera'] as bool?) ?? false,
      speedLimitKmh: (json['speedLimitKmh'] as num?)?.toInt(),
    );
  }
}
