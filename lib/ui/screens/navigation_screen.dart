import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';

import '../../models/nav_models.dart';
import '../../services/routing_service.dart';
import '../../state/navigation_controller.dart';
import '../theme/rotaz_theme.dart';
import '../widgets/destination_search_sheet.dart';
import '../widgets/proximity_alert_card.dart';
import '../widgets/report_alert_sheet.dart';
import '../widgets/settings_account_sheet.dart';
import '../widgets/speedometer_widget.dart';
import '../widgets/turn_banner.dart';

/// Matriz GPU (invert + hue-rotate 180° + ajuste carbono) que transforma tiles
/// PNG pré-renderizados do OpenStreetMap em um mapa tático Carbono Obsidiana
/// a 60 FPS sem rasterização vetorial na CPU.
const List<double> _obsidianDarkTileMatrix = <double>[
  0.506, -1.259, -0.127, 0.0, 232.0,
  -0.374, -0.379, -0.127, 0.0, 236.0,
  -0.374, -1.259, 0.753, 0.0, 242.0,
  0.0, 0.0, 0.0, 1.0, 0.0,
];

class NavigationScreen extends StatefulWidget {
  const NavigationScreen({
    super.key,
    required this.controller,
  });

  final NavigationController controller;

  @override
  State<NavigationScreen> createState() => _NavigationScreenState();
}

class _NavigationScreenState extends State<NavigationScreen> {
  final MapController _mapController = MapController();
  bool _mapReady = false;
  NavigationPhase _lastPhase = NavigationPhase.idle;
  DateTime? _lastCameraMoveAt;

  @override
  void initState() {
    super.initState();
    widget.controller.positionNotifier.addListener(_onLivePositionUpdated);
    widget.controller.headingNotifier.addListener(_onLivePositionUpdated);
  }

  @override
  void dispose() {
    widget.controller.positionNotifier.removeListener(_onLivePositionUpdated);
    widget.controller.headingNotifier.removeListener(_onLivePositionUpdated);
    _mapController.dispose();
    super.dispose();
  }

  void _onLivePositionUpdated({bool force = false}) {
    if (!_mapReady || !mounted) return;
    final c = widget.controller;
    if (!c.followUser) return;

    final now = DateTime.now();
    if (!force &&
        _lastCameraMoveAt != null &&
        now.difference(_lastCameraMoveAt!).inMilliseconds < 180) {
      return;
    }
    _lastCameraMoveAt = now;

    final targetZoom = c.phase == NavigationPhase.navigating ? 16.5 : 15.2;
    final targetRotation =
        (c.phase == NavigationPhase.navigating && c.headingUp)
            ? -c.currentHeading
            : 0.0;

    try {
      _mapController.moveAndRotate(
        c.currentPosition,
        targetZoom,
        targetRotation,
      );
    } catch (_) {}
  }

  void _fitRouteBounds(NavRoute route) {
    if (!_mapReady || route.points.length < 2) return;
    try {
      final bounds = LatLngBounds.fromPoints(route.points);
      _mapController.rotate(0);
      _mapController.fitCamera(
        CameraFit.bounds(
          bounds: bounds,
          padding: const EdgeInsets.fromLTRB(44, 110, 44, 270),
        ),
      );
    } catch (_) {}
  }

  void _openSearch({
    SearchIntent intent = SearchIntent.navigate,
    String initialQuery = '',
  }) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DestinationSearchSheet(
        controller: widget.controller,
        intent: intent,
        initialQuery: initialQuery,
      ),
    );
  }

  void _openReportSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => ReportAlertSheet(
        onReport: (type) => widget.controller.reportAlert(type),
      ),
    );
  }

  void _openSettingsSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SettingsAccountSheet(controller: widget.controller),
    );
  }

  void _openStepsSheet(NavRoute route) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: RotaZTheme.surfaceDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.65,
          minChildSize: 0.4,
          maxChildSize: 0.9,
          builder: (_, sc) => ListView.separated(
            controller: sc,
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 28),
            itemCount: route.steps.length + 1,
            separatorBuilder: (_, _) => const Divider(
              height: 1,
              color: RotaZTheme.borderHairline,
            ),
            itemBuilder: (_, idx) {
              if (idx == 0) {
                return const Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: Text(
                    'MANOBRAS DO TRAJETO',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.2,
                      color: RotaZTheme.brandVolt,
                    ),
                  ),
                );
              }
              final step = route.steps[idx - 1];
              final active = idx - 1 == widget.controller.currentStepIndex;
              return ListTile(
                contentPadding: const EdgeInsets.symmetric(vertical: 4),
                leading: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: active
                        ? RotaZTheme.brandVolt
                        : Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    step.icon,
                    color: active ? Colors.black : RotaZTheme.iceWhite,
                    size: 20,
                  ),
                ),
                title: Text(
                  step.instructionPt,
                  style: TextStyle(
                    fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                    fontSize: 13.5,
                  ),
                ),
                subtitle: Text(
                  RoutingService.formatDistancePt(step.distanceMeters),
                  style: TextStyle(
                    fontSize: 12,
                    color: RotaZTheme.brandVolt.withValues(alpha: 0.85),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  void _inspectAlertMarker(RoadAlert alert) {
    final dist = RoutingService.distanceMeters(
      widget.controller.currentPosition,
      alert.location,
    );
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(16),
        child: ProximityAlertCard(
          alert: alert,
          distanceMeters: dist,
          onVoteStillThere: () {
            Navigator.of(ctx).pop();
            widget.controller.voteAlert(alert.id, stillThere: true);
          },
          onVoteGone: () {
            Navigator.of(ctx).pop();
            widget.controller.voteAlert(alert.id, stillThere: false);
          },
        ),
      ),
    );
  }

  Future<void> _onMapLongPress(TapPosition _, LatLng point) async {
    final place = await widget.controller.reverseGeocode(point);
    if (!mounted) return;
    await widget.controller.planRouteTo(place);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;

    return AnimatedBuilder(
      animation: c,
      builder: (context, _) {
        if (c.phase == NavigationPhase.routePreview &&
            _lastPhase != NavigationPhase.routePreview &&
            c.activeRoute != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && c.activeRoute != null) {
              _fitRouteBounds(c.activeRoute!);
            }
          });
        }
        _lastPhase = c.phase;

        final is3DActive =
            c.is3DMode && c.phase != NavigationPhase.routePreview;

        return Scaffold(
          backgroundColor:
              c.isDarkMap ? RotaZTheme.bgDark : const Color(0xFFDDE3EC),
          body: Stack(
            fit: StackFit.expand,
            children: [
              // 1. Mapa 60 FPS GPU-accelerated (OpenStreetMap PNG + Shader Carbono + 3D suave)
              Positioned.fill(
                child: TweenAnimationBuilder<double>(
                  duration: const Duration(milliseconds: 340),
                  curve: Curves.easeOutCubic,
                  tween: Tween<double>(end: is3DActive ? 1.0 : 0.0),
                  builder: (_, t, child) {
                    if (t < 0.01) return child!;
                    final matrix = Matrix4.identity()
                      ..setEntry(3, 2, 0.00125)
                      ..rotateX(-0.56 * t);
                    return Transform(
                      alignment: const Alignment(0.0, 0.36),
                      transform: matrix,
                      filterQuality: FilterQuality.low,
                      child: Transform.scale(
                        scale: 1.0 + 0.18 * t,
                        alignment: Alignment.center,
                        filterQuality: FilterQuality.low,
                        child: child,
                      ),
                    );
                  },
                  child: RepaintBoundary(
                    child: FlutterMap(
                      mapController: _mapController,
                      options: MapOptions(
                        initialCenter: c.currentPosition,
                        initialZoom: 15.2,
                        minZoom: 3.0,
                        maxZoom: 19.0,
                        backgroundColor: c.isDarkMap
                            ? RotaZTheme.bgDark
                            : const Color(0xFFE5EAF2),
                        onMapReady: () {
                          _mapReady = true;
                          _onLivePositionUpdated(force: true);
                        },
                        onPositionChanged: (camera, hasGesture) {
                          if (hasGesture && c.followUser) {
                            c.setFollowUser(false);
                          }
                        },
                        onLongPress: _onMapLongPress,
                      ),
                      children: [
                        TileLayer(
                          urlTemplate:
                              'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'com.rotaz.navigation',
                          keepBuffer: 2,
                          panBuffer: 1,
                          tileBuilder: c.isDarkMap
                              ? (_, tileWidget, _) => ColorFiltered(
                                    colorFilter: const ColorFilter.matrix(
                                      _obsidianDarkTileMatrix,
                                    ),
                                    child: tileWidget,
                                  )
                              : null,
                        ),

                        // Células de Trânsito ao Vivo (telemetria Supabase)
                        if (c.liveTrafficCells.isNotEmpty)
                          CircleLayer(
                            circles: c.liveTrafficCells.map((cell) {
                              return CircleMarker(
                                point: cell.location,
                                radius: 85,
                                useRadiusInMeter: true,
                                color: cell.color.withValues(alpha: 0.32),
                                borderColor: cell.color.withValues(alpha: 0.78),
                                borderStrokeWidth: 1.5,
                              );
                            }).toList(),
                          ),

                        // Rotas (Volt Elétrico de alto contraste)
                        if (c.routes.isNotEmpty)
                          PolylineLayer(
                            polylines: _buildRoutePolylines(c),
                          ),

                        // Alertas Colaborativos e Radares
                        if (c.alerts.isNotEmpty)
                          MarkerLayer(
                            markers: c.alerts.map((alert) {
                              return Marker(
                                point: alert.location,
                                width: 38,
                                height: 38,
                                child: GestureDetector(
                                  onTap: () => _inspectAlertMarker(alert),
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: RotaZTheme.bgDark,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: alert.type.color,
                                        width: 2,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black
                                              .withValues(alpha: 0.5),
                                          blurRadius: 6,
                                        ),
                                      ],
                                    ),
                                    child: Icon(
                                      alert.type.icon,
                                      color: alert.type.color,
                                      size: 18,
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),

                        // Destino + Cursor Vetorial do Veículo (isolado em ValueListenable)
                        ValueListenableBuilder<LatLng>(
                          valueListenable: c.positionNotifier,
                          builder: (_, pos, _) {
                            return ValueListenableBuilder<double>(
                              valueListenable: c.headingNotifier,
                              builder: (_, heading, _) {
                                final puckAngle =
                                    (c.phase == NavigationPhase.navigating &&
                                            c.headingUp)
                                        ? 0.0
                                        : heading * pi / 180;
                                return MarkerLayer(
                                  markers: [
                                    if (c.destination != null)
                                      Marker(
                                        point: c.destination!.latLng,
                                        width: 42,
                                        height: 42,
                                        child: Container(
                                          alignment: Alignment.center,
                                          child: const Icon(
                                            Icons.flag_rounded,
                                            color: RotaZTheme.signalCoral,
                                            size: 36,
                                          ),
                                        ),
                                      ),
                                    Marker(
                                      point: pos,
                                      width: 48,
                                      height: 48,
                                      child: Transform.rotate(
                                        angle: puckAngle,
                                        child: Container(
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: RotaZTheme.brandVolt
                                                .withValues(alpha: 0.18),
                                            border: Border.all(
                                              color: RotaZTheme.brandVolt
                                                  .withValues(alpha: 0.65),
                                              width: 1.5,
                                            ),
                                          ),
                                          child: Center(
                                            child: Container(
                                              width: 28,
                                              height: 28,
                                              decoration: BoxDecoration(
                                                color: RotaZTheme.brandVolt,
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                                border: Border.all(
                                                  color: RotaZTheme.bgDark,
                                                  width: 2,
                                                ),
                                              ),
                                              child: const Icon(
                                                Icons.navigation_rounded,
                                                color: RotaZTheme.bgDark,
                                                size: 18,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                              },
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // Vinheta sutil de horizonte no topo em modo 3D
              if (is3DActive)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: 76,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: c.isDarkMap
                              ? const [
                                  Color(0xD8090C11),
                                  Color(0x44090C11),
                                  Color(0x00090C11),
                                ]
                              : const [
                                  Color(0xCCDAE2EC),
                                  Color(0x33DAE2EC),
                                  Color(0x00DAE2EC),
                                ],
                        ),
                      ),
                    ),
                  ),
                ),

              // 2. TOPO: Barra de Comando Única (Idle/Preview) OU HUD de Manobra (Navigating)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (c.phase == NavigationPhase.navigating)
                        ValueListenableBuilder<int>(
                          valueListenable: c.navProgressNotifier,
                          builder: (_, _, _) {
                            final step = c.currentStep;
                            if (step == null) return const SizedBox.shrink();
                            return Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                TurnBanner(
                                  step: step,
                                  distanceMeters: c.distanceToNextStepMeters,
                                  nextStep: c.nextStepAfterCurrent,
                                  isSimulating: c.isSimulating,
                                ),
                                const SizedBox(height: 6),
                                // Micro-barra tática de controles rápidos durante navegação
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: _NavMicroToolbar(
                                    is3DMode: c.is3DMode,
                                    voiceMode: c.voiceMode,
                                    isDarkMap: c.isDarkMap,
                                    onToggle3D: c.toggle3DMode,
                                    onToggleVoice: c.toggleVoiceMode,
                                    onLongPressVoice: _openSettingsSheet,
                                    onToggleTheme: c.toggleDarkMap,
                                    onOpenSettings: _openSettingsSheet,
                                  ),
                                ),
                              ],
                            );
                          },
                        )
                      else
                        _TopCommandHeader(
                          controller: c,
                          onOpenSettings: _openSettingsSheet,
                        ),

                      if (c.statusMessage != null) ...[
                        const SizedBox(height: 8),
                        GestureDetector(
                          onTap: c.dismissStatus,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: RotaZTheme.surfaceDark
                                  .withValues(alpha: 0.96),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: RotaZTheme.brandVolt
                                    .withValues(alpha: 0.45),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.bolt_rounded,
                                  color: RotaZTheme.brandVolt,
                                  size: 16,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    c.statusMessage!,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const Icon(
                                  Icons.close_rounded,
                                  size: 15,
                                  color: Colors.white54,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],

                      if (c.activeProximityAlert != null &&
                          c.activeProximityDistanceMeters != null) ...[
                        const SizedBox(height: 8),
                        ProximityAlertCard(
                          alert: c.activeProximityAlert!,
                          distanceMeters: c.activeProximityDistanceMeters!,
                          onVoteStillThere: () => c.voteAlert(
                            c.activeProximityAlert!.id,
                            stillThere: true,
                          ),
                          onVoteGone: () => c.voteAlert(
                            c.activeProximityAlert!.id,
                            stillThere: false,
                          ),
                        ),
                      ],

                      if (c.isCalculatingRoute) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color:
                                RotaZTheme.surfaceDark.withValues(alpha: 0.96),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: RotaZTheme.borderHairline,
                            ),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: RotaZTheme.brandVolt,
                                ),
                              ),
                              SizedBox(width: 10),
                              Text(
                                'TRAÇANDO ROTA...',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.8,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),

              // 3. CONSOLE INFERIOR UNIFICADO (Velocímetro + Centralizar sempre acima do deck,
              // respeitando SafeArea do iPhone/Android sem nunca sobrepor)
              Positioned(
                left: 12,
                right: 12,
                bottom: 10,
                child: SafeArea(
                  top: false,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          SpeedometerWidget(
                            speedNotifier: c.speedKmhNotifier,
                            speedLimitKmh: c.speedLimitKmh,
                          ),
                          if (!c.followUser)
                            Material(
                              color:
                                  RotaZTheme.surfaceDark.withValues(alpha: 0.96),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: const BorderSide(
                                  color: RotaZTheme.brandVolt,
                                  width: 1.4,
                                ),
                              ),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () {
                                  c.setFollowUser(true);
                                  _onLivePositionUpdated(force: true);
                                },
                                child: const Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.my_location_rounded,
                                        size: 16,
                                        color: RotaZTheme.brandVolt,
                                      ),
                                      SizedBox(width: 6),
                                      Text(
                                        'CENTRALIZAR',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: 0.7,
                                          color: RotaZTheme.brandVolt,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      _buildBottomCockpit(c),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  List<Polyline> _buildRoutePolylines(NavigationController c) {
    final result = <Polyline>[];
    for (var i = 0; i < c.routes.length; i++) {
      if (i == c.selectedRouteIndex) continue;
      result.add(
        Polyline(
          points: c.routes[i].points,
          strokeWidth: 5.5,
          color: RotaZTheme.routeAlt.withValues(alpha: 0.65),
          borderStrokeWidth: 1.5,
          borderColor: Colors.black.withValues(alpha: 0.45),
        ),
      );
    }
    final active = c.activeRoute;
    if (active != null) {
      // Casing escuro de contraste + núcleo Volt Elétrico neon
      result.add(
        Polyline(
          points: active.points,
          strokeWidth: 11.5,
          color: RotaZTheme.bgDark.withValues(alpha: 0.9),
        ),
      );
      result.add(
        Polyline(
          points: active.points,
          strokeWidth: 6.5,
          color: RotaZTheme.routePrimary,
        ),
      );
    }
    return result;
  }

  Widget _buildBottomCockpit(NavigationController c) {
    switch (c.phase) {
      case NavigationPhase.idle:
        return _CockpitLaunchDeck(
          controller: c,
          onTapSearch: () => _openSearch(),
          onTapReport: _openReportSheet,
          onQuickPoi: (q) => _openSearch(initialQuery: q),
          onTapHome: () {
            if (c.homePlace != null) {
              c.planRouteTo(c.homePlace!);
            } else {
              _openSearch(intent: SearchIntent.setHome);
            }
          },
          onTapWork: () {
            if (c.workPlace != null) {
              c.planRouteTo(c.workPlace!);
            } else {
              _openSearch(intent: SearchIntent.setWork);
            }
          },
        );
      case NavigationPhase.routePreview:
        return _CockpitRouteDeck(
          controller: c,
          onSelectRoute: (idx) {
            c.selectRoute(idx);
            if (c.activeRoute != null) {
              _fitRouteBounds(c.activeRoute!);
            }
          },
          onStartGps: () {
            c.startNavigation(simulated: false);
            _onLivePositionUpdated(force: true);
          },
          onStartDemo: () {
            c.startNavigation(simulated: true);
            _onLivePositionUpdated(force: true);
          },
          onCancel: c.cancelNavigation,
        );
      case NavigationPhase.navigating:
        return ValueListenableBuilder<int>(
          valueListenable: c.navProgressNotifier,
          builder: (_, _, _) => _CockpitFlightStrip(
            controller: c,
            onTapReport: _openReportSheet,
            onTapSteps: () {
              if (c.activeRoute != null) _openStepsSheet(c.activeRoute!);
            },
            onStop: c.cancelNavigation,
          ),
        );
      case NavigationPhase.arrived:
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: RotaZTheme.surfaceDark.withValues(alpha: 0.97),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: RotaZTheme.brandVolt.withValues(alpha: 0.7),
              width: 1.5,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: RotaZTheme.brandVolt,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.flag_rounded,
                      color: RotaZTheme.bgDark,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'DESTINO ALCANÇADO',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.0,
                            color: RotaZTheme.brandVolt,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          c.destination?.name ?? 'Trajeto concluído',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: RotaZTheme.brandVolt,
                    foregroundColor: RotaZTheme.bgDark,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: c.cancelNavigation,
                  child: const Text(
                    'CONCLUIR TRAJETO',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
    }
  }
}

/// Barra de Comando Unificada no topo (substitui completamente pilhas de botões flutuantes).
class _TopCommandHeader extends StatelessWidget {
  const _TopCommandHeader({
    required this.controller,
    required this.onOpenSettings,
  });

  final NavigationController controller;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: RotaZTheme.surfaceDark.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: RotaZTheme.borderHairline),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          // Emblem angular RotaZ
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: RotaZTheme.brandVolt,
              borderRadius: BorderRadius.circular(7),
            ),
            child: const Icon(
              Icons.navigation_rounded,
              color: RotaZTheme.bgDark,
              size: 16,
            ),
          ),
          const SizedBox(width: 8),
          const Text(
            'ROTAZ',
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 13.5,
              letterSpacing: 1.4,
              color: RotaZTheme.iceWhite,
            ),
          ),
          const SizedBox(width: 6),
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: controller.isBackendConfigured
                  ? RotaZTheme.brandVolt
                  : Colors.white38,
            ),
          ),
          const Spacer(),
          _TopSegmentBtn(
            label: controller.is3DMode ? '3D' : '2D',
            active: controller.is3DMode,
            onTap: controller.toggle3DMode,
          ),
          const SizedBox(width: 5),
          _TopIconSegment(
            icon: controller.voiceMode.icon,
            active: controller.voiceMode != VoiceMode.muted,
            onTap: controller.toggleVoiceMode,
            onLongPress: onOpenSettings,
          ),
          const SizedBox(width: 5),
          _TopIconSegment(
            icon: controller.isDarkMap
                ? Icons.light_mode_rounded
                : Icons.dark_mode_rounded,
            active: false,
            onTap: controller.toggleDarkMap,
          ),
          const SizedBox(width: 5),
          _TopIconSegment(
            icon: controller.driverAccount != null
                ? Icons.person_rounded
                : Icons.tune_rounded,
            active: controller.driverAccount != null,
            onTap: onOpenSettings,
          ),
        ],
      ),
    );
  }
}

class _NavMicroToolbar extends StatelessWidget {
  const _NavMicroToolbar({
    required this.is3DMode,
    required this.voiceMode,
    required this.isDarkMap,
    required this.onToggle3D,
    required this.onToggleVoice,
    required this.onLongPressVoice,
    required this.onToggleTheme,
    required this.onOpenSettings,
  });

  final bool is3DMode;
  final VoiceMode voiceMode;
  final bool isDarkMap;
  final VoidCallback onToggle3D;
  final VoidCallback onToggleVoice;
  final VoidCallback onLongPressVoice;
  final VoidCallback onToggleTheme;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: RotaZTheme.surfaceDark.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: RotaZTheme.borderHairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _TopSegmentBtn(
            label: is3DMode ? '3D' : '2D',
            active: is3DMode,
            onTap: onToggle3D,
          ),
          const SizedBox(width: 4),
          _TopIconSegment(
            icon: voiceMode.icon,
            active: voiceMode != VoiceMode.muted,
            onTap: onToggleVoice,
            onLongPress: onLongPressVoice,
          ),
          const SizedBox(width: 4),
          _TopIconSegment(
            icon: isDarkMap
                ? Icons.light_mode_rounded
                : Icons.dark_mode_rounded,
            active: false,
            onTap: onToggleTheme,
          ),
          const SizedBox(width: 4),
          _TopIconSegment(
            icon: Icons.tune_rounded,
            active: false,
            onTap: onOpenSettings,
          ),
        ],
      ),
    );
  }
}

class _TopSegmentBtn extends StatelessWidget {
  const _TopSegmentBtn({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 9),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active
              ? RotaZTheme.brandVolt
              : Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w900,
            color: active ? RotaZTheme.bgDark : RotaZTheme.iceWhite,
          ),
        ),
      ),
    );
  }
}

class _TopIconSegment extends StatelessWidget {
  const _TopIconSegment({
    required this.icon,
    required this.active,
    required this.onTap,
    this.onLongPress,
  });

  final IconData icon;
  final bool active;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        width: 32,
        height: 32,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active
              ? RotaZTheme.brandVolt.withValues(alpha: 0.16)
              : Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(8),
          border: active
              ? Border.all(color: RotaZTheme.brandVolt.withValues(alpha: 0.55))
              : null,
        ),
        child: Icon(
          icon,
          size: 16,
          color: active ? RotaZTheme.brandVolt : RotaZTheme.iceWhite,
        ),
      ),
    );
  }
}

/// Deck de Partida do Cockpit (Idle) — geometria automotiva angular,
/// sem cartões brancos do Google Maps nem bolhas do Waze.
class _CockpitLaunchDeck extends StatelessWidget {
  const _CockpitLaunchDeck({
    required this.controller,
    required this.onTapSearch,
    required this.onTapReport,
    required this.onQuickPoi,
    required this.onTapHome,
    required this.onTapWork,
  });

  final NavigationController controller;
  final VoidCallback onTapSearch;
  final VoidCallback onTapReport;
  final ValueChanged<String> onQuickPoi;
  final VoidCallback onTapHome;
  final VoidCallback onTapWork;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: RotaZTheme.surfaceDark.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: RotaZTheme.borderHairline),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.5),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              // Gatilho principal de destino com seta Volt
              Expanded(
                child: Material(
                  color: const Color(0xFF0A0E15),
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: onTapSearch,
                    child: Container(
                      height: 46,
                      padding: const EdgeInsets.only(left: 12, right: 6),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: RotaZTheme.brandVolt.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.search_rounded,
                            color: RotaZTheme.brandVolt,
                            size: 19,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Definir destino...',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.white.withValues(alpha: 0.78),
                              ),
                            ),
                          ),
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: RotaZTheme.brandVolt,
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: const Icon(
                              Icons.arrow_forward_rounded,
                              color: RotaZTheme.bgDark,
                              size: 18,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Gatilho tático de alerta integrado ao console (sem FAB flutuante)
              Material(
                color: RotaZTheme.signalCoral,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: onTapReport,
                  child: const SizedBox(
                    width: 46,
                    height: 46,
                    child: Icon(
                      Icons.warning_amber_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Grade tática de 4 atalhos rápidos
          Row(
            children: [
              Expanded(
                child: _TacticalSlot(
                  icon: Icons.home_rounded,
                  label: 'Casa',
                  configured: controller.homePlace != null,
                  onTap: onTapHome,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _TacticalSlot(
                  icon: Icons.work_rounded,
                  label: 'Trabalho',
                  configured: controller.workPlace != null,
                  onTap: onTapWork,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _TacticalSlot(
                  icon: Icons.local_gas_station_rounded,
                  label: 'Posto',
                  onTap: () => onQuickPoi('Posto de combustível'),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _TacticalSlot(
                  icon: Icons.local_parking_rounded,
                  label: 'Estac.',
                  onTap: () => onQuickPoi('Estacionamento'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TacticalSlot extends StatelessWidget {
  const _TacticalSlot({
    required this.icon,
    required this.label,
    required this.onTap,
    this.configured = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool configured;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.05),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: configured
                  ? RotaZTheme.brandVolt.withValues(alpha: 0.45)
                  : RotaZTheme.borderHairline,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 14,
                color: configured ? RotaZTheme.brandVolt : Colors.white70,
              ),
              const SizedBox(width: 4),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: RotaZTheme.iceWhite,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Matriz de Comparação de Rotas (Route Preview)
class _CockpitRouteDeck extends StatelessWidget {
  const _CockpitRouteDeck({
    required this.controller,
    required this.onSelectRoute,
    required this.onStartGps,
    required this.onStartDemo,
    required this.onCancel,
  });

  final NavigationController controller;
  final ValueChanged<int> onSelectRoute;
  final VoidCallback onStartGps;
  final VoidCallback onStartDemo;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final dest = controller.destination;
    final routes = controller.routes;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: RotaZTheme.surfaceDark.withValues(alpha: 0.97),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: RotaZTheme.borderHairline),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.55),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.flag_rounded,
                color: RotaZTheme.signalCoral,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  dest?.name ?? 'Destino selecionado',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: onCancel,
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(Icons.close_rounded, size: 20),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 82,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: routes.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, idx) {
                final r = routes[idx];
                final selected = idx == controller.selectedRouteIndex;
                final eta = DateFormat('HH:mm').format(
                  DateTime.now()
                      .add(Duration(seconds: r.totalDurationSeconds.round())),
                );
                return GestureDetector(
                  onTap: () => onSelectRoute(idx),
                  child: Container(
                    width: 162,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? RotaZTheme.brandVolt.withValues(alpha: 0.14)
                          : const Color(0xFF0A0E15),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: selected
                            ? RotaZTheme.brandVolt
                            : RotaZTheme.borderHairline,
                        width: selected ? 1.6 : 1,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  RoutingService.formatDurationPt(
                                    r.totalDurationSeconds,
                                  ),
                                  style: RotaZTheme.numericStyle(
                                    fontSize: 18,
                                    color: selected
                                        ? RotaZTheme.brandVolt
                                        : RotaZTheme.iceWhite,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              eta,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Colors.white.withValues(alpha: 0.65),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${RoutingService.formatDistancePt(r.totalDistanceMeters)} • ${r.label}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            color: Colors.white.withValues(alpha: 0.72),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: FilledButton.icon(
                  onPressed: onStartGps,
                  style: FilledButton.styleFrom(
                    backgroundColor: RotaZTheme.brandVolt,
                    foregroundColor: RotaZTheme.bgDark,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.navigation_rounded, size: 18),
                  label: const Text(
                    'INICIAR',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: OutlinedButton.icon(
                  onPressed: onStartDemo,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: RotaZTheme.iceWhite,
                    side: const BorderSide(color: RotaZTheme.borderHairline),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.play_arrow_rounded, size: 18),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'DEMO',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Faixa de Voo Inferior (Active Navigation) — 3 leituras tabulares + ações integradas.
class _CockpitFlightStrip extends StatelessWidget {
  const _CockpitFlightStrip({
    required this.controller,
    required this.onTapReport,
    required this.onTapSteps,
    required this.onStop,
  });

  final NavigationController controller;
  final VoidCallback onTapReport;
  final VoidCallback onTapSteps;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final eta = DateFormat('HH:mm').format(controller.estimatedArrival);
    final remDur = RoutingService.formatDurationPt(
      controller.remainingDurationSeconds,
    );
    final remDist = RoutingService.formatDistancePt(
      controller.remainingDistanceMeters,
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: RotaZTheme.surfaceDark.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: RotaZTheme.borderHairline),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.5),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: onTapSteps,
              child: Row(
                children: [
                  Expanded(
                    child: _TelemetryMetric(
                      label: 'TEMPO',
                      value: remDur,
                      highlight: true,
                    ),
                  ),
                  Container(
                    width: 1,
                    height: 28,
                    color: RotaZTheme.borderHairline,
                  ),
                  Expanded(
                    child: _TelemetryMetric(
                      label: 'DIST',
                      value: remDist,
                    ),
                  ),
                  Container(
                    width: 1,
                    height: 28,
                    color: RotaZTheme.borderHairline,
                  ),
                  Expanded(
                    child: _TelemetryMetric(
                      label: 'CHEGADA',
                      value: eta,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          // Botão Alerta integrado
          Material(
            color: RotaZTheme.signalCoral,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: onTapReport,
              child: const SizedBox(
                width: 40,
                height: 40,
                child: Icon(
                  Icons.warning_amber_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          // Botão Encerrar compacto
          Material(
            color: Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: onStop,
              child: const SizedBox(
                width: 40,
                height: 40,
                child: Icon(
                  Icons.close_rounded,
                  color: RotaZTheme.iceWhite,
                  size: 20,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TelemetryMetric extends StatelessWidget {
  const _TelemetryMetric({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              maxLines: 1,
              style: RotaZTheme.numericStyle(
                fontSize: 16,
                color: highlight ? RotaZTheme.brandVolt : RotaZTheme.iceWhite,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 8.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
              color: Colors.white.withValues(alpha: 0.52),
            ),
          ),
        ],
      ),
    );
  }
}
