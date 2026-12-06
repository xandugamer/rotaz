import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:latlong2/latlong.dart';
import 'package:rotaz/models/nav_models.dart';
import 'package:rotaz/services/routing_service.dart';
import 'package:rotaz/services/voice_guidance_service.dart';
import 'package:rotaz/state/navigation_controller.dart';
import 'package:rotaz/ui/screens/navigation_screen.dart';
import 'package:rotaz/ui/theme/rotaz_theme.dart';
import 'package:rotaz/ui/widgets/destination_search_sheet.dart';
import 'package:rotaz/ui/widgets/proximity_alert_card.dart';
import 'package:rotaz/ui/widgets/report_alert_sheet.dart';
import 'package:rotaz/ui/widgets/settings_account_sheet.dart';
import 'package:rotaz/ui/widgets/speedometer_widget.dart';
import 'package:rotaz/ui/widgets/turn_banner.dart';

Widget _wrapMobile(Widget child) {
  return MaterialApp(
    theme: RotaZTheme.buildTheme(),
    home: MediaQuery(
      data: const MediaQueryData(
        size: Size(360, 800),
        textScaler: TextScaler.linear(1.25),
      ),
      child: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(14),
          child: child,
        ),
      ),
    ),
  );
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('pt_BR', null);
  });

  group('RoutingService', () {
    test('translates OSRM maneuvers to natural Brazilian Portuguese', () {
      final right = RoutingService.translateManeuver(
        type: 'turn',
        modifier: 'right',
        streetName: 'Av. Paulista',
      );
      expect(right.text, equals('Vire à direita na Av. Paulista'));

      final roundabout = RoutingService.translateManeuver(
        type: 'roundabout',
        modifier: 'right',
        streetName: 'Av. Rebouças',
        exitNumber: 2,
      );
      expect(
        roundabout.text,
        equals('Na rotatória, pegue a 2ª saída para Av. Rebouças'),
      );

      final arrive = RoutingService.translateManeuver(
        type: 'arrive',
        modifier: 'straight',
        streetName: '',
      );
      expect(arrive.text, equals('Você chegou ao seu destino'));
    });

    test('formats Portuguese distances and durations accurately', () {
      expect(RoutingService.formatDistancePt(243), equals('240 m'));
      expect(RoutingService.formatDistancePt(1500), equals('1,5 km'));
      expect(RoutingService.formatDurationPt(540), equals('9 min'));
      expect(RoutingService.formatDurationPt(4500), equals('1h 15min'));
    });

    test('computes geographic bearing and distance accurately', () {
      const a = LatLng(-23.5505, -46.6333);
      const b = LatLng(-23.5405, -46.6333); // due north
      expect(RoutingService.distanceMeters(a, b), greaterThan(1000));
      expect(RoutingService.bearingDegrees(a, b), closeTo(0.0, 1.0));
    });
  });

  group('NavigationController community alerts', () {
    test('reports alerts and removes alert when community votes it is gone', () async {
      final controller = NavigationController();
      addTearDown(controller.dispose);

      await controller.reportAlert(AlertType.police);
      expect(controller.alerts.length, equals(1));
      final id = controller.alerts.first.id;

      await controller.voteAlert(id, stillThere: false);
      expect(controller.alerts.length, equals(1)); // 1 downvote vs 1 upvote

      await controller.voteAlert(id, stillThere: false);
      expect(controller.alerts, isEmpty); // 2 downvotes -> expired/removed
    });
  });

  group('Mobile 360x800 (1.25x scale) UI Overflow Tests', () {
    testWidgets('TurnBanner renders maneuver and next step with zero overflow', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      const step = RouteStep(
        instructionPt: 'Vire à direita na Avenida Paulista',
        streetName: 'Avenida Paulista',
        distanceMeters: 250,
        durationSeconds: 30,
        maneuverLocation: LatLng(-23.56, -46.65),
        maneuverType: 'turn',
        modifier: 'right',
        icon: Icons.turn_right_rounded,
      );
      const next = RouteStep(
        instructionPt: 'Vire à esquerda na Rua Augusta',
        streetName: 'Rua Augusta',
        distanceMeters: 400,
        durationSeconds: 45,
        maneuverLocation: LatLng(-23.55, -46.65),
        maneuverType: 'turn',
        modifier: 'left',
        icon: Icons.turn_left_rounded,
      );

      await tester.pumpWidget(
        _wrapMobile(
          const TurnBanner(
            step: step,
            distanceMeters: 250,
            nextStep: next,
            isSimulating: true,
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('250 m'), findsOneWidget);
      expect(find.text('DEMO'), findsOneWidget);
    });

    testWidgets('SpeedometerWidget, ProximityAlertCard, ReportAlertSheet, and Search render cleanly', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final speed = ValueNotifier<double>(72.0);
      addTearDown(speed.dispose);

      final alert = RoadAlert(
        id: 'test_1',
        type: AlertType.speedCamera,
        location: const LatLng(-23.55, -46.63),
        createdAt: DateTime.now(),
        expiresAt: DateTime.now().add(const Duration(minutes: 30)),
        description: 'Radar móvel reportado agora',
      );

      await tester.pumpWidget(
        _wrapMobile(
          SingleChildScrollView(
            child: Column(
              children: [
                SpeedometerWidget(speedNotifier: speed, speedLimitKmh: 60),
                const SizedBox(height: 12),
                ProximityAlertCard(
                  alert: alert,
                  distanceMeters: 310,
                  onVoteStillThere: () {},
                  onVoteGone: () {},
                ),
                const SizedBox(height: 12),
                ReportAlertSheet(onReport: (_) {}),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('72'), findsOneWidget);
      expect(find.text('60'), findsOneWidget);
      expect(find.text('Ainda está lá'), findsOneWidget);
      expect(find.text('O que você está vendo?'), findsOneWidget);

      final controller = NavigationController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrapMobile(DestinationSearchSheet(controller: controller)),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('Para onde vamos?'), findsOneWidget);
    });

    testWidgets('SettingsAccountSheet renders 3D, male voice, and Supabase panel with zero overflow', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final controller = NavigationController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: RotaZTheme.buildTheme(),
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 800),
              textScaler: TextScaler.linear(1.25),
            ),
            child: Scaffold(
              body: SizedBox.expand(
                child: SettingsAccountSheet(controller: controller),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('Configurações & Conta'), findsOneWidget);
      expect(find.text('Modo de navegação 3D'), findsOneWidget);
      expect(find.text('Voz Masculina'), findsOneWidget);
      expect(find.text('Voz Feminina'), findsOneWidget);
      expect(find.text('Alertas por voz na via'), findsOneWidget);
      expect(find.text('Testar alerta'), findsOneWidget);
      expect(find.textContaining('Supabase'), findsNothing);
      expect(find.textContaining('Anon'), findsNothing);
    });

    testWidgets('NavigationScreen expands map full-screen and anchors cockpit deck at bottom', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final controller = NavigationController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: RotaZTheme.buildTheme(),
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 800),
              textScaler: TextScaler.linear(1.25),
            ),
            child: NavigationScreen(controller: controller),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);

      final mapSize = tester.getSize(find.byType(FlutterMap));
      expect(mapSize.height, equals(800.0));
      expect(mapSize.width, equals(360.0));

      final topHeaderY = tester.getTopLeft(find.text('ROTAZ')).dy;
      final bottomDeckY = tester.getBottomLeft(find.text('Casa')).dy;
      expect(topHeaderY, lessThan(80.0));
      expect(bottomDeckY, greaterThan(700.0));
    });

    testWidgets('iPhone SafeArea: speedometer and recenter stay cleanly above bottom deck', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final controller = NavigationController();
      controller.setFollowUser(false);
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: RotaZTheme.buildTheme(),
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(390, 844),
              padding: EdgeInsets.only(top: 47, bottom: 34),
              textScaler: TextScaler.linear(1.15),
            ),
            child: NavigationScreen(controller: controller),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);

      final speedBottom = tester.getBottomLeft(find.byType(SpeedometerWidget)).dy;
      final recenterBottom = tester.getBottomLeft(find.text('CENTRALIZAR')).dy;
      final deckTop = tester.getTopLeft(find.text('Definir destino...')).dy;

      expect(speedBottom, lessThan(deckTop));
      expect(recenterBottom, lessThan(deckTop));
    });
  });

  group('3D Mode & Male Voice Detection', () {
    test('identifies pt-BR male TTS voice names accurately', () {
      expect(VoiceGuidanceService.isMaleVoiceName('pt-br-x-ptd-local'), isTrue);
      expect(VoiceGuidanceService.isMaleVoiceName('pt-br-x-pte-network'), isTrue);
      expect(VoiceGuidanceService.isMaleVoiceName('Microsoft Daniel - pt-BR'), isTrue);
      expect(VoiceGuidanceService.isMaleVoiceName('pt-br-x-afs-local'), isFalse);
      expect(VoiceGuidanceService.isMaleVoiceName('pt-br-female-1'), isFalse);
    });

    test('toggles 3D driving perspective mode on NavigationController', () {
      final controller = NavigationController();
      addTearDown(controller.dispose);

      expect(controller.is3DMode, isTrue);
      controller.toggle3DMode();
      expect(controller.is3DMode, isFalse);
      controller.toggle3DMode();
      expect(controller.is3DMode, isTrue);
    });

    test('builds natural PT-BR spoken road alert callouts', () {
      expect(
        AlertType.speedCamera.buildVoiceAlert(
          distanceMeters: 310,
          speedLimitKmh: 60,
        ),
        equals('Atenção! Radar à frente em 300 metros. Limite de 60 quilômetros por hora.'),
      );
      expect(
        AlertType.police.buildVoiceAlert(distanceMeters: 420),
        equals('Atenção! Polícia à frente em 400 metros.'),
      );
      expect(
        AlertType.hazard.buildVoiceAlert(immediate: true),
        equals('Cuidado! Buraco na pista logo à frente.'),
      );
    });
  });
}
