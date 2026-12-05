import 'package:flutter/material.dart';

import '../../models/nav_models.dart';
import '../../services/routing_service.dart';
import '../theme/rotaz_theme.dart';

/// Split-Horizon Automotive HUD Maneuver Instrument.
/// Bloco esquerdo em Volt Elétrico (#D4FF00) com seta direcional + painel direito
/// em Carbono Obsidiana com telemetria tabular e barra de aproximação da manobra.
class TurnBanner extends StatelessWidget {
  const TurnBanner({
    super.key,
    required this.step,
    required this.distanceMeters,
    this.nextStep,
    this.isSimulating = false,
  });

  final RouteStep step;
  final double distanceMeters;
  final RouteStep? nextStep;
  final bool isSimulating;

  @override
  Widget build(BuildContext context) {
    final totalStep = step.distanceMeters > 0 ? step.distanceMeters : 300.0;
    final progress = (1.0 - (distanceMeters / totalStep)).clamp(0.06, 1.0);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: const Color(0xFF0C1018).withValues(alpha: 0.96),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: RotaZTheme.brandVolt.withValues(alpha: 0.55),
              width: 1.4,
            ),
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
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Bloco vetorial de manobra em Volt Elétrico
                    Container(
                      width: 68,
                      color: RotaZTheme.brandVolt,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Icon(
                        step.icon,
                        color: const Color(0xFF090C11),
                        size: 36,
                      ),
                    ),
                    // Leitura de distância e via em Carbono
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    RoutingService.formatDistancePt(
                                      distanceMeters,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: RotaZTheme.numericStyle(
                                      fontSize: 24,
                                      color: RotaZTheme.brandVolt,
                                    ),
                                  ),
                                ),
                                if (isSimulating) ...[
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: RotaZTheme.signalCoral
                                          .withValues(alpha: 0.22),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: RotaZTheme.signalCoral
                                            .withValues(alpha: 0.7),
                                      ),
                                    ),
                                    child: const Text(
                                      'DEMO',
                                      style: TextStyle(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w900,
                                        color: RotaZTheme.signalCoral,
                                        letterSpacing: 0.8,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              step.instructionPt,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: RotaZTheme.iceWhite,
                                height: 1.18,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // Trilho fino de aproximação da manobra
              SizedBox(
                height: 3,
                child: LinearProgressIndicator(
                  value: progress,
                  backgroundColor: Colors.white.withValues(alpha: 0.08),
                  valueColor: const AlwaysStoppedAnimation<Color>(
                    RotaZTheme.brandVolt,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (nextStep != null)
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              margin: const EdgeInsets.only(top: 5),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xFF121721).withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: RotaZTheme.borderHairline),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'SEQ  ',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.8,
                      color: RotaZTheme.brandVolt.withValues(alpha: 0.9),
                    ),
                  ),
                  Icon(
                    nextStep!.icon,
                    size: 14,
                    color: RotaZTheme.iceWhite,
                  ),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      nextStep!.streetName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: RotaZTheme.iceWhite,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
