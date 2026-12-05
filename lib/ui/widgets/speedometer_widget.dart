import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../theme/rotaz_theme.dart';

/// Cluster digital vertical estilo cockpit automotivo (lâmina retangular de telemetria
/// com barra lateral dinâmica de velocidade + placa de limite acoplada).
class SpeedometerWidget extends StatelessWidget {
  const SpeedometerWidget({
    super.key,
    required this.speedNotifier,
    this.speedLimitKmh,
  });

  final ValueListenable<double> speedNotifier;
  final int? speedLimitKmh;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<double>(
      valueListenable: speedNotifier,
      builder: (_, speedKmh, _) {
        final overLimit =
            speedLimitKmh != null && speedKmh > (speedLimitKmh! + 5);
        final accent =
            overLimit ? RotaZTheme.signalCoral : RotaZTheme.brandVolt;
        final ratio = (speedKmh / (speedLimitKmh ?? 120)).clamp(0.06, 1.0);

        return Container(
          width: 72,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: overLimit
                ? const Color(0xFF2B1112).withValues(alpha: 0.96)
                : const Color(0xFF0C1018).withValues(alpha: 0.94),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: overLimit
                  ? RotaZTheme.signalCoral
                  : RotaZTheme.borderHairline,
              width: overLimit ? 1.8 : 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.45),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (speedLimitKmh != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: overLimit
                        ? RotaZTheme.signalCoral
                        : Colors.white.withValues(alpha: 0.08),
                    border: const Border(
                      bottom: BorderSide(color: RotaZTheme.borderHairline),
                    ),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'MAX ',
                          style: TextStyle(
                            fontSize: 8.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                            color: overLimit
                                ? Colors.white
                                : Colors.white.withValues(alpha: 0.55),
                          ),
                        ),
                        Text(
                          '$speedLimitKmh',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            color:
                                overLimit ? Colors.white : RotaZTheme.iceWhite,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(7, 8, 8, 8),
                child: Row(
                  children: [
                    // Barra vertical de aceleração estilo tacômetro digital
                    Container(
                      width: 4,
                      height: 36,
                      alignment: Alignment.bottomCenter,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: FractionallySizedBox(
                        heightFactor: ratio,
                        child: Container(
                          decoration: BoxDecoration(
                            color: accent,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '${speedKmh.round()}',
                              style: RotaZTheme.numericStyle(
                                fontSize: 22,
                                color: overLimit
                                    ? RotaZTheme.signalCoral
                                    : RotaZTheme.iceWhite,
                              ),
                            ),
                          ),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'KM/H',
                              style: TextStyle(
                                fontSize: 8,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.6,
                                color: accent.withValues(alpha: 0.85),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
