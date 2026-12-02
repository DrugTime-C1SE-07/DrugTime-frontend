import 'package:shared_preferences/shared_preferences.dart';

/// Persists device-local Simple Mode preference (no backend API / patient scope).
abstract interface class SimpleModePreferenceStore {
  Future<bool> readEnabled();
  Future<void> writeEnabled(bool enabled);
}

/// Stores Simple Mode preference in `SharedPreferences` (Android) / `UserDefaults` (iOS).
class SharedPreferencesSimpleModeStore implements SimpleModePreferenceStore {
  SharedPreferencesSimpleModeStore({
    Future<SharedPreferences> Function()? prefsProvider,
  }) : _prefsProvider = prefsProvider ?? SharedPreferences.getInstance;

  static const storageKey = 'drugtime.simple_mode.enabled';

  final Future<SharedPreferences> Function() _prefsProvider;

  @override
  Future<bool> readEnabled() async {
    final prefs = await _prefsProvider();
    final raw = prefs.get(storageKey);
    return raw is bool ? raw : false;
  }

  @override
  Future<void> writeEnabled(bool enabled) async {
    final prefs = await _prefsProvider();
    await prefs.setBool(storageKey, enabled);
  }
}

/// In-memory store for tests.
class MemorySimpleModeStore implements SimpleModePreferenceStore {
  MemorySimpleModeStore([this.enabled = false]);

  bool enabled;

  @override
  Future<bool> readEnabled() async => enabled;

  @override
  Future<void> writeEnabled(bool enabled) async {
    this.enabled = enabled;
  }
}
