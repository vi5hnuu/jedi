import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ThemeCubit extends Cubit<ThemeMode> {
  static const _key = 'theme_mode';

  ThemeCubit() : super(ThemeMode.system) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final val = prefs.getString(_key);
    if (val == 'light') emit(ThemeMode.light);
    else if (val == 'dark') emit(ThemeMode.dark);
    // else stay system
  }

  Future<void> set(ThemeMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, mode.name);
    emit(mode);
  }

  /// Toggles between light and dark, based on what is currently rendered.
  void toggle(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    set(brightness == Brightness.dark ? ThemeMode.light : ThemeMode.dark);
  }
}
