import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/nav_models.dart';

class VoiceOption {
  const VoiceOption({
    required this.name,
    required this.locale,
    required this.isLikelyMale,
  });

  final String name;
  final String locale;
  final bool isLikelyMale;
}

/// Spoken Brazilian Portuguese turn-by-turn & alert voice guidance via FlutterTts
/// with Male / Female voice selection (Android Google TTS + pitch fallback).
class VoiceGuidanceService {
  static const _genderKey = 'rotaz_voice_gender_v1';
  static const _voiceNameKey = 'rotaz_voice_name_v1';

  final FlutterTts _tts = FlutterTts();
  bool _initialized = false;
  VoiceGender _gender = VoiceGender.male;
  String? _selectedVoiceName;
  List<VoiceOption> _ptVoices = const [];
  String? _lastSpokenKey;
  DateTime? _lastSpokenAt;

  VoiceGender get gender => _gender;
  String? get selectedVoiceName => _selectedVoiceName;
  List<VoiceOption> get availablePtVoices => _ptVoices;

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    try {
      final prefs = await SharedPreferences.getInstance();
      final savedGender = prefs.getString(_genderKey);
      if (savedGender == VoiceGender.female.name) {
        _gender = VoiceGender.female;
      } else if (savedGender == VoiceGender.male.name) {
        _gender = VoiceGender.male;
      }
      _selectedVoiceName = prefs.getString(_voiceNameKey);
    } catch (_) {}

    try {
      await _tts.setLanguage('pt-BR');
      await _tts.setSpeechRate(0.52);
      await _tts.setVolume(1.0);
      await _discoverPortugueseVoices();
      await _applyCurrentVoiceConfig();
    } catch (_) {
      // Ignore on headless/test platforms without TTS engine
    }
  }

  Future<void> _discoverPortugueseVoices() async {
    try {
      final raw = await _tts.getVoices;
      if (raw is! List) return;
      final found = <VoiceOption>[];
      for (final item in raw) {
        if (item is! Map) continue;
        final locale = '${item['locale'] ?? ''}'.trim();
        final name = '${item['name'] ?? ''}'.trim();
        if (name.isEmpty) continue;
        final normLocale = locale.toLowerCase().replaceAll('_', '-');
        if (!normLocale.startsWith('pt-br') && normLocale != 'pt') continue;
        found.add(
          VoiceOption(
            name: name,
            locale: locale,
            isLikelyMale: isMaleVoiceName(name),
          ),
        );
      }
      _ptVoices = found;
    } catch (_) {}
  }

  /// Heuristic matching known Android Google TTS, Apple, and Windows pt-BR male voices.
  static bool isMaleVoiceName(String name) {
    final n = name.toLowerCase();
    // Google Android TTS pt-BR male voice identifiers: ptd, pte, ptf-male, etc.
    if (n.contains('-ptd-') ||
        n.contains('-pte-') ||
        n.contains('male') && !n.contains('female') ||
        n.contains('daniel') ||
        n.contains('felipe') ||
        n.contains('ricardo') ||
        n.contains('thiago') ||
        n.contains('antonio') ||
        n.contains('humberto') ||
        n.contains('nicolau') ||
        n.contains('fabio')) {
      return true;
    }
    return false;
  }

  Future<void> setGender(VoiceGender gender) async {
    _gender = gender;
    _selectedVoiceName = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_genderKey, gender.name);
      await prefs.remove(_voiceNameKey);
    } catch (_) {}
    await _applyCurrentVoiceConfig();
  }

  Future<void> setSpecificVoice(VoiceOption option) async {
    _selectedVoiceName = option.name;
    _gender = option.isLikelyMale ? VoiceGender.male : VoiceGender.female;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_voiceNameKey, option.name);
      await prefs.setString(_genderKey, _gender.name);
    } catch (_) {}
    await _applyCurrentVoiceConfig();
  }

  Future<void> _applyCurrentVoiceConfig() async {
    try {
      VoiceOption? match;
      if (_selectedVoiceName != null) {
        match = _ptVoices.cast<VoiceOption?>().firstWhere(
              (v) => v?.name == _selectedVoiceName,
              orElse: () => null,
            );
      }
      match ??= _ptVoices.cast<VoiceOption?>().firstWhere(
            (v) =>
                v != null &&
                (_gender == VoiceGender.male
                    ? v.isLikelyMale
                    : !v.isLikelyMale),
            orElse: () => null,
          );

      if (match != null) {
        await _tts.setVoice({'name': match.name, 'locale': match.locale});
        // Subtle pitch polish even with native voice
        await _tts.setPitch(_gender == VoiceGender.male ? 0.94 : 1.03);
      } else {
        await _tts.setLanguage('pt-BR');
        // Distinct lower/higher pitch fallback when device has only 1 default pt-BR voice
        await _tts.setPitch(_gender == VoiceGender.male ? 0.80 : 1.06);
      }
    } catch (_) {}
  }

  Future<void> speakTestSample() async {
    await initialize();
    await _applyCurrentVoiceConfig();
    try {
      await _tts.stop();
      await _tts.speak(
        _gender == VoiceGender.male
            ? 'Olá! Voz masculina do RotaZ ativada. Em 200 metros, vire à direita.'
            : 'Olá! Voz feminina do RotaZ ativada. Em 200 metros, vire à direita.',
      );
    } catch (_) {}
  }

  Future<void> speak(
    String message, {
    required VoiceMode mode,
    bool isAlert = false,
    String? dedupeKey,
  }) async {
    if (mode == VoiceMode.muted) return;
    if (mode == VoiceMode.alertsOnly && !isAlert) return;

    final now = DateTime.now();
    if (dedupeKey != null &&
        _lastSpokenKey == dedupeKey &&
        _lastSpokenAt != null &&
        now.difference(_lastSpokenAt!).inSeconds < 25) {
      return;
    }

    _lastSpokenKey = dedupeKey;
    _lastSpokenAt = now;

    try {
      await initialize();
      await _tts.stop();
      await _tts.speak(message);
    } catch (_) {}
  }

  Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }
}
