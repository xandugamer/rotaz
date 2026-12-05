import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/nav_models.dart';
import '../services/backend_sync_service.dart';
import '../services/geocoding_service.dart';
import '../services/road_intelligence_service.dart';
import '../services/routing_service.dart';
import '../services/voice_guidance_service.dart';

class NavigationController extends ChangeNotifier {
  NavigationController({
    GeocodingService? geocodingService,
    RoutingService? routingService,
    RoadIntelligenceService? roadService,
    VoiceGuidanceService? voiceService,
    BackendSyncService? backendService,
  })  : _geocoding = geocodingService ?? GeocodingService(),
        _routing = routingService ?? RoutingService(),
        _roadService = roadService ?? RoadIntelligenceService(),
        _voice = voiceService ?? VoiceGuidanceService(),
        _backend = backendService ?? BackendSyncService();

  final GeocodingService _geocoding;
  final RoutingService _routing;
  final RoadIntelligenceService _roadService;
  final VoiceGuidanceService _voice;
  final BackendSyncService _backend;

  static const LatLng defaultSaoPaulo = LatLng(-23.5505, -46.6333);

  // High-frequency live telemetry notifiers (keeps full UI/map rebuilds at zero)
  final ValueNotifier<LatLng> positionNotifier =
      ValueNotifier<LatLng>(defaultSaoPaulo);
  final ValueNotifier<double> headingNotifier = ValueNotifier<double>(0.0);
  final ValueNotifier<double> speedKmhNotifier = ValueNotifier<double>(0.0);
  final ValueNotifier<int> navProgressNotifier = ValueNotifier<int>(0);

  NavigationPhase _phase = NavigationPhase.idle;
  VoiceMode _voiceMode = VoiceMode.full;
  bool _followUser = true;
  bool _headingUp = true;
  bool _is3DMode = true;
  bool _isDarkMap = true;
  bool _isSimulating = false;
  bool _isCalculatingRoute = false;
  bool _hasGpsFix = false;
  int? _speedLimitKmh;
  String? _statusMessage;

  List<LiveTrafficCell> _liveTrafficCells = const [];
  Timer? _cloudSyncTimer;
  DateTime? _lastTelemetryPingAt;

  PlaceResult? _destination;
  PlaceResult? _homePlace;
  PlaceResult? _workPlace;
  List<PlaceResult> _recentPlaces = const [];

  List<NavRoute> _routes = const [];
  int _selectedRouteIndex = 0;
  int _currentStepIndex = 0;
  double _distanceToNextStepMeters = 0;
  double _remainingDistanceMeters = 0;
  double _remainingDurationSeconds = 0;

  static const _voiceAlertsPrefKey = 'rotaz_voice_alerts_enabled_v1';

  List<RoadAlert> _alerts = const [];
  RoadAlert? _activeProximityAlert;
  double? _activeProximityDistanceMeters;
  final Set<String> _announcedAlertIds = {};
  final Set<String> _closeAnnouncedAlertIds = {};
  final Set<String> _dismissedAlertIds = {};
  bool _voiceAlertsEnabled = true;
  DateTime? _lastOverspeedSpokenAt;

  StreamSubscription<Position>? _gpsSub;
  Timer? _simTimer;
  int _simPointIndex = 0;
  double _simSegmentFraction = 0.0;
  DateTime? _lastRecalcAt;
  DateTime? _lastSpeedLimitCheckAt;
  bool _disposed = false;
  int _routeReqToken = 0;

  // Getters
  NavigationPhase get phase => _phase;
  VoiceMode get voiceMode => _voiceMode;
  bool get voiceAlertsEnabled => _voiceAlertsEnabled;
  VoiceGender get voiceGender => _voice.gender;
  String? get selectedVoiceName => _voice.selectedVoiceName;
  List<VoiceOption> get availablePtVoices => _voice.availablePtVoices;
  bool get followUser => _followUser;
  bool get headingUp => _headingUp;
  bool get is3DMode => _is3DMode;
  bool get isDarkMap => _isDarkMap;
  bool get isSimulating => _isSimulating;
  bool get isCalculatingRoute => _isCalculatingRoute;
  bool get hasGpsFix => _hasGpsFix;
  int? get speedLimitKmh => _speedLimitKmh;
  String? get statusMessage => _statusMessage;

  bool get isBackendConfigured => _backend.isConfigured;
  String get backendUrl => _backend.supabaseUrl;
  String get backendAnonKey => _backend.supabaseAnonKey;
  DriverAccount? get driverAccount => _backend.account;
  bool get telemetryEnabled => _backend.telemetryEnabled;
  List<LiveTrafficCell> get liveTrafficCells => _liveTrafficCells;

  LatLng get currentPosition => positionNotifier.value;
  double get currentHeading => headingNotifier.value;
  double get currentSpeedKmh => speedKmhNotifier.value;

  PlaceResult? get destination => _destination;
  PlaceResult? get homePlace => _homePlace;
  PlaceResult? get workPlace => _workPlace;
  List<PlaceResult> get recentPlaces => _recentPlaces;

  List<NavRoute> get routes => _routes;
  int get selectedRouteIndex => _selectedRouteIndex;
  NavRoute? get activeRoute =>
      _routes.isNotEmpty && _selectedRouteIndex < _routes.length
          ? _routes[_selectedRouteIndex]
          : null;

  int get currentStepIndex => _currentStepIndex;
  RouteStep? get currentStep {
    final route = activeRoute;
    if (route == null || route.steps.isEmpty) return null;
    final idx = _currentStepIndex.clamp(0, route.steps.length - 1);
    return route.steps[idx];
  }

  RouteStep? get nextStepAfterCurrent {
    final route = activeRoute;
    if (route == null || _currentStepIndex + 1 >= route.steps.length) {
      return null;
    }
    return route.steps[_currentStepIndex + 1];
  }

  double get distanceToNextStepMeters => _distanceToNextStepMeters;
  double get remainingDistanceMeters => _remainingDistanceMeters;
  double get remainingDurationSeconds => _remainingDurationSeconds;
  DateTime get estimatedArrival => DateTime.now()
      .add(Duration(seconds: _remainingDurationSeconds.round()));

  List<RoadAlert> get alerts => _alerts.where((a) => !a.isExpired).toList();
  RoadAlert? get activeProximityAlert => _activeProximityAlert;
  double? get activeProximityDistanceMeters => _activeProximityDistanceMeters;

  bool get isOverSpeedLimit =>
      _speedLimitKmh != null && currentSpeedKmh > (_speedLimitKmh! + 5);

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> initialize() async {
    await _voice.initialize();
    await _backend.initialize();
    try {
      final prefs = await SharedPreferences.getInstance();
      _voiceAlertsEnabled = prefs.getBool(_voiceAlertsPrefKey) ?? true;
    } catch (_) {}
    _homePlace = await _geocoding.loadHome();
    _workPlace = await _geocoding.loadWork();
    _recentPlaces = await _geocoding.loadRecents();
    final savedAlerts = await _roadService.loadCommunityAlerts();
    _alerts = savedAlerts;
    _safeNotify();

    await _startLocationTracking();
    _loadNearbyCameras(currentPosition);
    _startCloudSyncLoop();
  }

  void _startCloudSyncLoop() {
    _cloudSyncTimer?.cancel();
    if (_backend.isConfigured) {
      _syncCloudData();
    }
    _cloudSyncTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (_disposed || !_backend.isConfigured) return;
      _syncCloudData();
    });
  }

  Future<void> _syncCloudData() async {
    if (!_backend.isConfigured) return;
    final center = currentPosition;
    final results = await Future.wait<dynamic>([
      _backend.fetchCloudAlertsNear(center),
      _backend.fetchLiveTrafficNear(center),
    ]);
    if (_disposed) return;

    final cloudAlerts = results[0] as List<RoadAlert>;
    final traffic = results[1] as List<LiveTrafficCell>;
    bool changed = false;

    if (cloudAlerts.isNotEmpty) {
      final byId = <String, RoadAlert>{
        for (final a in _alerts.where((e) => !e.isExpired)) a.id: a,
      };
      for (final ca in cloudAlerts) {
        byId[ca.id] = ca;
      }
      _alerts = byId.values.toList();
      changed = true;
    }
    if (traffic.isNotEmpty || _liveTrafficCells.isNotEmpty) {
      _liveTrafficCells = traffic;
      changed = true;
    }
    if (changed) {
      _safeNotify();
    }
  }

  void _maybeSendTelemetry(LatLng pos, double speedKmh, double heading) {
    if (!_backend.isConfigured || !_backend.telemetryEnabled) return;
    if (speedKmh < 5.0) return;
    final now = DateTime.now();
    if (_lastTelemetryPingAt != null &&
        now.difference(_lastTelemetryPingAt!).inSeconds < 15) {
      return;
    }
    _lastTelemetryPingAt = now;
    _backend.sendTelemetryPing(
      position: pos,
      speedKmh: speedKmh,
      heading: heading,
    );
  }

  Future<void> _startLocationTracking() async {
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (enabled) {
        var perm = await Geolocator.checkPermission();
        if (perm == LocationPermission.denied) {
          perm = await Geolocator.requestPermission();
        }
        if (perm == LocationPermission.whileInUse ||
            perm == LocationPermission.always) {
          try {
            final initial = await Geolocator.getCurrentPosition(
              locationSettings: const LocationSettings(
                accuracy: LocationAccuracy.high,
                timeLimit: Duration(seconds: 8),
              ),
            );
            _applyGpsFix(initial);
          } catch (_) {}

          _gpsSub?.cancel();
          _gpsSub = Geolocator.getPositionStream(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.bestForNavigation,
              distanceFilter: 4,
            ),
          ).listen(
            (pos) {
              if (!_isSimulating) {
                _applyGpsFix(pos);
              }
            },
            onError: (_) {},
          );
          return;
        }
      }
    } catch (_) {}

    // Fallback to approximate IP location if GPS is unavailable (e.g. desktop)
    try {
      final resp = await http
          .get(Uri.parse('https://get.geojs.io/v1/ip/geo.json'))
          .timeout(const Duration(seconds: 5));
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        final lat = double.tryParse('${data['latitude']}');
        final lon = double.tryParse('${data['longitude']}');
        if (lat != null && lon != null && !_disposed) {
          positionNotifier.value = LatLng(lat, lon);
          _hasGpsFix = true;
          _safeNotify();
        }
      }
    } catch (_) {}
  }

  void _applyGpsFix(Position pos) {
    if (_disposed) return;
    final nextPos = LatLng(pos.latitude, pos.longitude);
    final prevPos = positionNotifier.value;
    final moved = RoutingService.distanceMeters(prevPos, nextPos);

    positionNotifier.value = nextPos;
    final speedKmh = max(0.0, pos.speed * 3.6);
    speedKmhNotifier.value = speedKmh < 1.5 ? 0.0 : speedKmh;

    if (pos.heading.isFinite && pos.heading >= 0 && speedKmh > 4) {
      headingNotifier.value = pos.heading;
    } else if (moved > 6) {
      headingNotifier.value = RoutingService.bearingDegrees(prevPos, nextPos);
    }

    if (!_hasGpsFix) {
      _hasGpsFix = true;
      _safeNotify();
    }

    _checkRoadSpeedLimit(nextPos);
    _checkProximityAlerts(nextPos);
    _checkOverspeedVoice(speedKmh);
    _maybeSendTelemetry(nextPos, speedKmh, headingNotifier.value);

    if (_phase == NavigationPhase.navigating) {
      _updateActiveNavigationProgress(nextPos, allowRecalc: true);
    }
  }

  Future<void> _loadNearbyCameras(LatLng center) async {
    final cameras = await _roadService.fetchNearbySpeedCameras(center);
    if (_disposed || cameras.isEmpty) return;
    final existingIds = _alerts.map((a) => a.id).toSet();
    final merged = [
      ..._alerts,
      ...cameras.where((c) => !existingIds.contains(c.id)),
    ];
    _alerts = merged;
    _safeNotify();
  }

  Future<void> _checkRoadSpeedLimit(LatLng pos) async {
    final now = DateTime.now();
    if (_lastSpeedLimitCheckAt != null &&
        now.difference(_lastSpeedLimitCheckAt!).inSeconds < 25) {
      return;
    }
    _lastSpeedLimitCheckAt = now;
    final limit = await _roadService.fetchRoadSpeedLimit(pos);
    if (_disposed || limit == null) return;
    if (_speedLimitKmh != limit) {
      _speedLimitKmh = limit;
      _safeNotify();
    }
  }

  Future<List<PlaceResult>> searchPlaces(String query) {
    return _geocoding.searchPlaces(query, biasCenter: currentPosition);
  }

  Future<PlaceResult> reverseGeocode(LatLng point) {
    return _geocoding.reverseGeocode(point);
  }

  Future<void> saveAsHome(PlaceResult place) async {
    _homePlace = place;
    await _geocoding.saveHome(place);
    _safeNotify();
  }

  Future<void> saveAsWork(PlaceResult place) async {
    _workPlace = place;
    await _geocoding.saveWork(place);
    _safeNotify();
  }

  Future<void> planRouteTo(PlaceResult dest) async {
    final token = ++_routeReqToken;
    stopSimulation();
    _destination = dest;
    _isCalculatingRoute = true;
    _statusMessage = null;
    _safeNotify();

    await _geocoding.addRecent(dest);
    _recentPlaces = await _geocoding.loadRecents();

    try {
      final calculated = await _routing.fetchRoutes(
        origin: currentPosition,
        destination: dest.latLng,
      );
      if (_disposed || token != _routeReqToken) return;

      _routes = calculated;
      _selectedRouteIndex = 0;
      _currentStepIndex = 0;
      final primary = calculated.first;
      _remainingDistanceMeters = primary.totalDistanceMeters;
      _remainingDurationSeconds = primary.totalDurationSeconds;
      _distanceToNextStepMeters =
          primary.steps.isNotEmpty ? primary.steps.first.distanceMeters : 0;
      _phase = NavigationPhase.routePreview;
      _followUser = false;
      _isCalculatingRoute = false;
      _safeNotify();

      _loadNearbyCameras(dest.latLng);
    } catch (e) {
      if (_disposed || token != _routeReqToken) return;
      _isCalculatingRoute = false;
      _statusMessage = e.toString().replaceFirst('Bad state: ', '');
      _safeNotify();
    }
  }

  void selectRoute(int index) {
    if (index < 0 || index >= _routes.length) return;
    _selectedRouteIndex = index;
    final route = _routes[index];
    _remainingDistanceMeters = route.totalDistanceMeters;
    _remainingDurationSeconds = route.totalDurationSeconds;
    _distanceToNextStepMeters =
        route.steps.isNotEmpty ? route.steps.first.distanceMeters : 0;
    _safeNotify();
  }

  void startNavigation({bool simulated = false}) {
    final route = activeRoute;
    if (route == null || route.points.isEmpty) return;

    _phase = NavigationPhase.navigating;
    _followUser = true;
    _headingUp = true;
    _currentStepIndex = route.steps.length > 1 ? 1 : 0;
    _announcedAlertIds.clear();
    _closeAnnouncedAlertIds.clear();
    _dismissedAlertIds.clear();
    _statusMessage = null;
    _safeNotify();

    final firstStep = currentStep;
    if (firstStep != null) {
      _voice.speak(
        'Iniciando navegação. ${firstStep.instructionPt}.',
        mode: _voiceMode,
        dedupeKey: 'start_nav',
      );
    }

    if (simulated) {
      _startSimulation(route);
    }
  }

  void _startSimulation(NavRoute route) {
    stopSimulation();
    _isSimulating = true;
    _simPointIndex = 0;
    _simSegmentFraction = 0.0;
    positionNotifier.value = route.points.first;
    _speedLimitKmh ??= 60;

    // Em modo DEMO, posiciona 2 alertas temporários ao longo da rota para o usuário
    // testar imediatamente os avisos por voz (radar, buraco/polícia) na prática.
    if (route.points.length >= 6) {
      final now = DateTime.now();
      final radarIdx = (route.points.length * 0.30).round().clamp(1, route.points.length - 2);
      final policeIdx = (route.points.length * 0.62).round().clamp(1, route.points.length - 2);
      final demoAlerts = [
        RoadAlert(
          id: 'demo_alert_radar',
          type: AlertType.speedCamera,
          location: route.points[radarIdx],
          createdAt: now,
          expiresAt: now.add(const Duration(minutes: 20)),
          description: 'Radar fixo • Limite 60 km/h',
          speedLimitKmh: 60,
        ),
        RoadAlert(
          id: 'demo_alert_hazard',
          type: AlertType.hazard,
          location: route.points[policeIdx],
          createdAt: now,
          expiresAt: now.add(const Duration(minutes: 20)),
          description: 'Buraco na pista reportado',
        ),
      ];
      _alerts = [
        ...demoAlerts,
        ..._alerts.where((a) => !a.id.startsWith('demo_alert_')),
      ];
    }
    _safeNotify();

    // Smooth 10Hz simulated drive at ~58 km/h along the real OSRM polyline
    const tickMs = 120;
    const simSpeedMps = 16.5; // ~59 km/h
    const stepAdvanceMeters = simSpeedMps * (tickMs / 1000.0);

    _simTimer = Timer.periodic(const Duration(milliseconds: tickMs), (_) {
      if (_disposed || !_isSimulating || _phase != NavigationPhase.navigating) {
        stopSimulation();
        return;
      }

      final pts = route.points;
      if (_simPointIndex >= pts.length - 1) {
        _finishArrival();
        return;
      }

      var remainingAdvance = stepAdvanceMeters;
      while (remainingAdvance > 0 && _simPointIndex < pts.length - 1) {
        final a = pts[_simPointIndex];
        final b = pts[_simPointIndex + 1];
        final segLen = max(0.5, RoutingService.distanceMeters(a, b));
        final distLeftInSeg = segLen * (1.0 - _simSegmentFraction);

        if (remainingAdvance >= distLeftInSeg) {
          remainingAdvance -= distLeftInSeg;
          _simPointIndex++;
          _simSegmentFraction = 0.0;
        } else {
          _simSegmentFraction += remainingAdvance / segLen;
          remainingAdvance = 0;
        }
      }

      if (_simPointIndex >= pts.length - 1) {
        positionNotifier.value = pts.last;
        _finishArrival();
        return;
      }

      final a = pts[_simPointIndex];
      final b = pts[_simPointIndex + 1];
      final lat = a.latitude + (b.latitude - a.latitude) * _simSegmentFraction;
      final lon = a.longitude + (b.longitude - a.longitude) * _simSegmentFraction;
      final pos = LatLng(lat, lon);

      positionNotifier.value = pos;
      headingNotifier.value = RoutingService.bearingDegrees(a, b);
      // Slight realistic speed variation between 52 and 62 km/h
      speedKmhNotifier.value = 56.0 + sin(_simPointIndex * 0.4) * 5.0;

      _checkProximityAlerts(pos);
      _updateActiveNavigationProgress(pos, allowRecalc: false);
    });
  }

  void stopSimulation() {
    _simTimer?.cancel();
    _simTimer = null;
    if (_isSimulating) {
      _isSimulating = false;
      speedKmhNotifier.value = 0.0;
      _alerts = _alerts.where((a) => !a.id.startsWith('demo_alert_')).toList();
      if (_activeProximityAlert?.id.startsWith('demo_alert_') == true) {
        _activeProximityAlert = null;
        _activeProximityDistanceMeters = null;
      }
      _safeNotify();
    }
  }

  void _updateActiveNavigationProgress(
    LatLng pos, {
    required bool allowRecalc,
  }) {
    final route = activeRoute;
    if (route == null || route.steps.isEmpty) return;

    // 1. Check arrival at destination (< 35m)
    final destPos = route.points.last;
    final distToDest = RoutingService.distanceMeters(pos, destPos);
    if (distToDest < 35) {
      _finishArrival();
      return;
    }

    // 2. Advance step index when passing maneuver waypoint (< 30m)
    while (_currentStepIndex < route.steps.length - 1) {
      final step = route.steps[_currentStepIndex];
      final d = RoutingService.distanceMeters(pos, step.maneuverLocation);
      if (d < 32) {
        _currentStepIndex++;
        final next = route.steps[_currentStepIndex];
        _voice.speak(
          next.instructionPt,
          mode: _voiceMode,
          dedupeKey: 'step_now_$_currentStepIndex',
        );
      } else {
        break;
      }
    }

    final step = route.steps[_currentStepIndex];
    _distanceToNextStepMeters =
        RoutingService.distanceMeters(pos, step.maneuverLocation);

    // 3. Spoken advance warnings at 350m and 120m
    if (_distanceToNextStepMeters <= 380 && _distanceToNextStepMeters > 220) {
      _voice.speak(
        'Em ${RoutingService.formatDistancePt(_distanceToNextStepMeters)}, ${step.instructionPt}',
        mode: _voiceMode,
        dedupeKey: 'step_350_$_currentStepIndex',
      );
    } else if (_distanceToNextStepMeters <= 130 &&
        _distanceToNextStepMeters > 35) {
      _voice.speak(
        'Em ${RoutingService.formatDistancePt(_distanceToNextStepMeters)}, ${step.instructionPt}',
        mode: _voiceMode,
        dedupeKey: 'step_120_$_currentStepIndex',
      );
    }

    // 4. Compute remaining distance & duration
    double remDist = _distanceToNextStepMeters;
    double remDur = step.distanceMeters > 0
        ? step.durationSeconds *
            (_distanceToNextStepMeters / step.distanceMeters).clamp(0.0, 1.5)
        : 0;
    for (var i = _currentStepIndex + 1; i < route.steps.length; i++) {
      remDist += route.steps[i].distanceMeters;
      remDur += route.steps[i].durationSeconds;
    }
    _remainingDistanceMeters = max(distToDest, remDist);
    _remainingDurationSeconds = max(10, remDur);

    // 5. Off-route auto-recalculation (real GPS only)
    if (allowRecalc && !_isCalculatingRoute) {
      final offDist = RoutingService.distanceToPolylineMeters(pos, route.points);
      final now = DateTime.now();
      final canRecalc = _lastRecalcAt == null ||
          now.difference(_lastRecalcAt!).inSeconds >= 12;
      if (offDist > 75 && canRecalc && _destination != null) {
        _lastRecalcAt = now;
        _recalculateActiveRoute();
      }
    }

    if (!_disposed) {
      navProgressNotifier.value++;
    }
  }

  Future<void> _recalculateActiveRoute() async {
    final dest = _destination;
    if (dest == null) return;
    _voice.speak(
      'Recalculando rota.',
      mode: _voiceMode,
      isAlert: true,
      dedupeKey: 'recalc_${DateTime.now().minute}',
    );
    try {
      final fresh = await _routing.fetchRoutes(
        origin: currentPosition,
        destination: dest.latLng,
      );
      if (_disposed || _phase != NavigationPhase.navigating) return;
      _routes = fresh;
      _selectedRouteIndex = 0;
      _currentStepIndex = fresh.first.steps.length > 1 ? 1 : 0;
      _safeNotify();
    } catch (_) {}
  }

  void _finishArrival() {
    stopSimulation();
    _phase = NavigationPhase.arrived;
    _remainingDistanceMeters = 0;
    _remainingDurationSeconds = 0;
    _voice.speak(
      'Você chegou ao seu destino: ${_destination?.name ?? "destino"}.',
      mode: _voiceMode,
      isAlert: true,
      dedupeKey: 'arrived',
    );
    _safeNotify();
  }

  void cancelNavigation() {
    stopSimulation();
    _voice.stop();
    _phase = NavigationPhase.idle;
    _routes = const [];
    _destination = null;
    _activeProximityAlert = null;
    _followUser = true;
    _safeNotify();
  }

  void _checkProximityAlerts(LatLng pos) {
    RoadAlert? closest;
    double closestDist = 550.0; // warn within 550m

    for (final alert in alerts) {
      if (_dismissedAlertIds.contains(alert.id)) continue;
      final d = RoutingService.distanceMeters(pos, alert.location);
      if (d < closestDist) {
        closestDist = d;
        closest = alert;
      }
    }

    final changed = _activeProximityAlert?.id != closest?.id ||
        (_activeProximityDistanceMeters != null &&
            (closestDist - _activeProximityDistanceMeters!).abs() > 25);

    _activeProximityAlert = closest;
    _activeProximityDistanceMeters = closest != null ? closestDist : null;

    if (closest != null && _voiceAlertsEnabled) {
      final limit = closest.speedLimitKmh ?? _speedLimitKmh;
      if (!_announcedAlertIds.contains(closest.id)) {
        _announcedAlertIds.add(closest.id);
        final msg = closest.type.buildVoiceAlert(
          distanceMeters: closestDist,
          speedLimitKmh: closest.type == AlertType.speedCamera ? limit : null,
          immediate: closestDist < 120,
        );
        _voice.speak(
          msg,
          mode: _voiceMode,
          isAlert: true,
          dedupeKey: 'alert_far_${closest.id}',
        );
      } else if (closest.type.isCriticalVoiceAlert &&
          closestDist <= 140 &&
          !_closeAnnouncedAlertIds.contains(closest.id)) {
        _closeAnnouncedAlertIds.add(closest.id);
        final msg = closest.type.buildVoiceAlert(
          speedLimitKmh: closest.type == AlertType.speedCamera ? limit : null,
          immediate: true,
        );
        _voice.speak(
          msg,
          mode: _voiceMode,
          isAlert: true,
          dedupeKey: 'alert_near_${closest.id}',
        );
      }
    }

    if (changed) _safeNotify();
  }

  void _checkOverspeedVoice(double speedKmh) {
    if (!_voiceAlertsEnabled || _speedLimitKmh == null) return;
    if (speedKmh <= _speedLimitKmh! + 8) return;
    final now = DateTime.now();
    if (_lastOverspeedSpokenAt != null &&
        now.difference(_lastOverspeedSpokenAt!).inSeconds < 45) {
      return;
    }
    _lastOverspeedSpokenAt = now;
    _voice.speak(
      'Atenção! Você está acima do limite de $_speedLimitKmh quilômetros por hora.',
      mode: _voiceMode,
      isAlert: true,
      dedupeKey: 'overspeed_${_speedLimitKmh}_${now.minute}',
    );
  }

  /// Reports a new community alert right at the driver's current position
  /// (or slightly ahead along the route during active navigation).
  Future<void> reportAlert(AlertType type, {String description = ''}) async {
    final now = DateTime.now();
    final alert = RoadAlert(
      id: 'user_${now.millisecondsSinceEpoch}',
      type: type,
      location: currentPosition,
      createdAt: now,
      expiresAt: now.add(const Duration(minutes: 45)),
      upvotes: 1,
      description: description.isNotEmpty
          ? description
          : '${type.label} reportado agora pela comunidade',
    );

    _alerts = [alert, ..._alerts];
    // Evita anunciar o próprio alerta recém-enviado no mesmo segundo
    _announcedAlertIds.add(alert.id);
    _closeAnnouncedAlertIds.add(alert.id);
    await _roadService.saveCommunityAlerts(_alerts);
    _backend.publishAlert(alert);
    if (_voiceAlertsEnabled) {
      _voice.speak(
        type.reportedConfirmationVoice,
        mode: _voiceMode,
        isAlert: true,
        dedupeKey: 'reported_${alert.id}',
      );
    }
    _statusMessage = 'Alerta "${type.label}" enviado para a comunidade!';
    _safeNotify();
  }

  Future<void> voteAlert(String alertId, {required bool stillThere}) async {
    final updated = <RoadAlert>[];
    RoadAlert? modified;
    for (final a in _alerts) {
      if (a.id != alertId) {
        updated.add(a);
        continue;
      }
      if (stillThere) {
        modified = a.copyWith(
          upvotes: a.upvotes + 1,
          expiresAt: DateTime.now().add(const Duration(minutes: 45)),
        );
        updated.add(modified);
      } else {
        final nextDown = a.downvotes + 1;
        modified = a.copyWith(downvotes: nextDown);
        if (!a.isFixedCamera && nextDown >= 2 && nextDown >= a.upvotes) {
          continue;
        }
        updated.add(modified);
      }
    }
    _alerts = updated;
    _dismissedAlertIds.add(alertId);
    if (_activeProximityAlert?.id == alertId) {
      _activeProximityAlert = null;
      _activeProximityDistanceMeters = null;
    }
    await _roadService.saveCommunityAlerts(_alerts);
    if (modified != null) {
      _backend.syncAlertVotes(modified);
    }
    _safeNotify();
  }

  void toggleVoiceMode() {
    _voiceMode = _voiceMode.next;
    _safeNotify();
  }

  Future<void> setVoiceGender(VoiceGender gender) async {
    await _voice.setGender(gender);
    _safeNotify();
  }

  Future<void> setSpecificVoice(VoiceOption option) async {
    await _voice.setSpecificVoice(option);
    _safeNotify();
  }

  Future<void> testVoiceSample() async {
    await _voice.speakTestSample();
  }

  Future<void> setVoiceAlertsEnabled(bool enabled) async {
    _voiceAlertsEnabled = enabled;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_voiceAlertsPrefKey, enabled);
    } catch (_) {}
    _safeNotify();
  }

  Future<void> testVoiceAlertSample() async {
    await _voice.speak(
      'Atenção! Radar à frente em 300 metros. Limite de 60 quilômetros por hora. Polícia e buraco na pista reportados à frente.',
      mode: VoiceMode.full,
      isAlert: true,
    );
  }

  void toggle3DMode() {
    _is3DMode = !_is3DMode;
    _safeNotify();
  }

  Future<bool> connectBackend(String url, String anonKey) async {
    await _backend.saveBackendCredentials(url, anonKey);
    final ok = await _backend.testConnection();
    if (ok) {
      _startCloudSyncLoop();
      _statusMessage = 'Conectado ao backend Supabase com sucesso!';
    }
    _safeNotify();
    return ok;
  }

  Future<void> signUpDriver({
    required String email,
    required String password,
    required String displayName,
  }) async {
    await _backend.signUp(
      email: email,
      password: password,
      displayName: displayName,
    );
    _statusMessage = 'Conta criada! Bem-vindo ao RotaZ.';
    _safeNotify();
  }

  Future<void> signInDriver({
    required String email,
    required String password,
  }) async {
    await _backend.signIn(email: email, password: password);
    _statusMessage = 'Login realizado com sucesso!';
    _safeNotify();
  }

  Future<void> signOutDriver() async {
    await _backend.signOut();
    _safeNotify();
  }

  Future<void> setTelemetryEnabled(bool enabled) async {
    await _backend.setTelemetryEnabled(enabled);
    _safeNotify();
  }

  void toggleDarkMap() {
    _isDarkMap = !_isDarkMap;
    _safeNotify();
  }

  void toggleHeadingUp() {
    _headingUp = !_headingUp;
    _followUser = true;
    _safeNotify();
  }

  void setFollowUser(bool follow) {
    if (_followUser == follow) return;
    _followUser = follow;
    _safeNotify();
  }

  void dismissStatus() {
    _statusMessage = null;
    _safeNotify();
  }

  @override
  void dispose() {
    _disposed = true;
    _gpsSub?.cancel();
    _simTimer?.cancel();
    _cloudSyncTimer?.cancel();
    _voice.stop();
    positionNotifier.dispose();
    headingNotifier.dispose();
    speedKmhNotifier.dispose();
    navProgressNotifier.dispose();
    super.dispose();
  }
}
