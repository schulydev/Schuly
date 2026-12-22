import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ui/core/theme/schuly_theme.dart';

export 'package:material_ui/material_ui.dart' show ThemeMode;

/// Light, dark or system, and the accent colour. Both are kept per device.
class ThemeService extends ChangeNotifier {
  ThemeService._();
  static final ThemeService instance = ThemeService._();

  static const _modeKey = 'settings.theme_mode';
  static const _accentKey = 'settings.theme_accent';
  static const _customKey = 'settings.theme_accent_custom';

  ThemeMode _mode = ThemeMode.system;
  ThemeMode get mode => _mode;

  AppAccent _accent = AppAccent.schuly;
  AppAccent get accent => _accent;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _mode = switch (prefs.getString(_modeKey)) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    final custom = prefs.getInt(_customKey);
    if (custom != null) AppAccent.customColor = Color(custom);
    _accent = AppAccent.fromName(prefs.getString(_accentKey));
    notifyListeners();
  }

  Future<void> setMode(ThemeMode mode) async {
    if (_mode == mode) return;
    _mode = mode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_modeKey, mode.name);
  }

  Future<void> setAccent(AppAccent accent) async {
    if (_accent == accent) return;
    _accent = accent;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_accentKey, accent.name);
  }

  /// The colour picked on the wheel, which becomes the accent.
  Color get customColor => AppAccent.customColor;

  Future<void> setCustomColor(Color color) async {
    AppAccent.customColor = color.withValues(alpha: 1);
    _accent = AppAccent.custom;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_customKey, AppAccent.customColor.toARGB32());
    await prefs.setString(_accentKey, AppAccent.custom.name);
  }
}
