import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists the opt-in network-data preference and exposes a synchronous global
/// value for non-widget image caches that must decide before creating a request.
class DataSaverProvider extends ChangeNotifier {
  DataSaverProvider({Future<SharedPreferences> Function()? preferencesProvider})
    : _preferencesProvider =
          preferencesProvider ?? SharedPreferences.getInstance;

  static const String preferenceKey = 'data_saver_enabled_v1';
  static bool _globalEnabled = false;

  final Future<SharedPreferences> Function() _preferencesProvider;
  SharedPreferences? _preferences;
  bool _enabled = false;

  bool get isEnabled => _enabled;
  static bool get isEnabledGlobally => _globalEnabled;

  /// Reads before the first frame so automatic image providers cannot race the
  /// restored preference on a cold start. A failed read safely stays opt-in off.
  Future<void> init() async {
    try {
      _preferences = await _preferencesProvider();
      _enabled = _preferences!.getBool(preferenceKey) ?? false;
      _globalEnabled = _enabled;
    } catch (_) {
      _enabled = false;
      _globalEnabled = false;
    }
  }

  Future<void> setEnabled(bool enabled) async {
    if (_enabled == enabled) return;
    _enabled = enabled;
    _globalEnabled = enabled;
    notifyListeners();
    try {
      final preferences = _preferences ??= await _preferencesProvider();
      await preferences.setBool(preferenceKey, enabled);
    } catch (_) {
      // Keep the live choice visible even if persistence is temporarily unavailable.
    }
  }

  /// Optional remote art is suppressed before [Image.network] or [NetworkImage]
  /// construction. Local files/assets and user-started audio are not covered.
  static bool shouldSuppressAutomaticRemoteMedia(String path) =>
      _globalEnabled &&
      (path.startsWith('/manus-storage/') ||
          path.startsWith('https://') ||
          path.startsWith('http://'));

  /// Listen to the provider when it is wired, while retaining safe defaults for
  /// isolated widgets/tests that do not install the app provider.
  static bool isEnabledFor(BuildContext context) =>
      Provider.of<DataSaverProvider?>(context)?.isEnabled ?? _globalEnabled;
}
