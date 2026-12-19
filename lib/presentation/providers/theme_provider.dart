import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'di_providers.dart';

const String _themeModePrefsKey = 'app_theme_mode';

/// Persists user's light/dark theme choice using SharedPreferences.
/// (Main contacts storage lives strictly in SQLite.)
final themeModeProvider = NotifierProvider<ThemeModeController, ThemeMode>(
  ThemeModeController.new,
);

class ThemeModeController extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final raw = prefs?.getString(_themeModePrefsKey);
    return switch (raw) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  Future<void> toggleTheme() async {
    final next = state == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    state = next;
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs?.setString(_themeModePrefsKey, next.name);
  }
}
