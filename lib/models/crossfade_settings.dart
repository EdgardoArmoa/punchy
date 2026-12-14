import 'package:shared_preferences/shared_preferences.dart';

class CrossfadeSettings {
  static const int minSeconds = 0;
  static const int maxSeconds = 12;
  static const int defaultSeconds = 5;

  final bool enabled;
  final int durationSeconds;

  const CrossfadeSettings({this.enabled = false, this.durationSeconds = defaultSeconds});

  CrossfadeSettings copyWith({bool? enabled, int? durationSeconds}) {
    final nextSeconds = (durationSeconds ?? this.durationSeconds).clamp(minSeconds, maxSeconds);
    return CrossfadeSettings(enabled: enabled ?? this.enabled, durationSeconds: nextSeconds);
  }
}

class CrossfadeSettingsStorage {
  static const String _keyEnabled = 'punchy_crossfade_enabled';
  static const String _keyDurationSeconds = 'punchy_crossfade_duration_seconds';

  Future<CrossfadeSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    final enabled = prefs.getBool(_keyEnabled) ?? false;
    final rawSeconds = prefs.getInt(_keyDurationSeconds) ?? CrossfadeSettings.defaultSeconds;
    return CrossfadeSettings(
      enabled: enabled,
      durationSeconds: rawSeconds.clamp(CrossfadeSettings.minSeconds, CrossfadeSettings.maxSeconds),
    );
  }

  Future<void> save(CrossfadeSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyEnabled, settings.enabled);
    await prefs.setInt(_keyDurationSeconds, settings.durationSeconds.clamp(CrossfadeSettings.minSeconds, CrossfadeSettings.maxSeconds));
  }
}
