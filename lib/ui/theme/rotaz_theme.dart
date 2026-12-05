import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Identidade visual exclusiva do RotaZ: "Automotive Cockpit HUD"
/// Carbono Obsidiana + Volt Elétrico (#D4FF00) + Coral de Alerta (#FF5436).
/// Sem semelhança com bolhas azuis/roxas do Waze ou cartões brancos do Google Maps.
class RotaZTheme {
  static const Color bgDark = Color(0xFF090C11);
  static const Color surfaceDark = Color(0xFF121721);
  static const Color panelElevated = Color(0xFF171E2B);
  static const Color borderHairline = Color(0xFF263042);

  // Cor assinatura do RotaZ: Volt Elétrico (alta legibilidade diurna/noturna)
  static const Color brandVolt = Color(0xFFD4FF00);
  // Alias mantido para compatibilidade com os sheets existentes
  static const Color brandCyan = brandVolt;

  static const Color routePrimary = Color(0xFFD4FF00);
  static const Color routeGlow = Color(0xFF7FA300);
  static const Color routeAlt = Color(0xFF475569);
  static const Color navGreen = Color(0xFF16202C);
  static const Color reportOrange = Color(0xFFFF5436);
  static const Color signalCoral = Color(0xFFFF5436);
  static const Color iceWhite = Color(0xFFF3F6FA);

  static ThemeData buildTheme() {
    final base = ThemeData.dark(useMaterial3: true);
    final baseStyle = GoogleFonts.plusJakartaSans(color: iceWhite);
    final boldStyle = GoogleFonts.plusJakartaSans(
      color: iceWhite,
      fontWeight: FontWeight.w700,
    );
    final extraBold = GoogleFonts.plusJakartaSans(
      color: iceWhite,
      fontWeight: FontWeight.w800,
    );

    final textTheme = base.textTheme
        .copyWith(
          displayLarge: extraBold.copyWith(fontSize: 44),
          headlineMedium: extraBold.copyWith(fontSize: 22),
          titleLarge: extraBold.copyWith(fontSize: 19),
          titleMedium: boldStyle.copyWith(fontSize: 16),
          bodyLarge: baseStyle.copyWith(fontSize: 15),
          bodyMedium: baseStyle.copyWith(fontSize: 14),
          bodySmall: baseStyle.copyWith(fontSize: 12),
          labelLarge: boldStyle.copyWith(fontSize: 13),
        )
        .apply(
          fontFamily: baseStyle.fontFamily,
          bodyColor: iceWhite,
          displayColor: iceWhite,
        );

    return base.copyWith(
      scaffoldBackgroundColor: bgDark,
      colorScheme: const ColorScheme.dark(
        primary: brandVolt,
        secondary: signalCoral,
        surface: surfaceDark,
        error: signalCoral,
      ),
      textTheme: textTheme,
    );
  }

  static TextStyle numericStyle({
    double fontSize = 28,
    FontWeight fontWeight = FontWeight.w800,
    Color color = iceWhite,
  }) {
    return GoogleFonts.spaceGrotesk(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: 1.0,
      letterSpacing: -0.8,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }
}
