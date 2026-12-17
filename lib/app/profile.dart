import 'dart:convert';

import 'package:flutter/material.dart';

import 'app_services.dart';
import 'studio.dart';
import 'ui_state.dart';

/// Portable, versioned allowlist. Validate everything before notifying listeners.
class Profile {
  static const presets = <String, (int, int)>{
    'Glow': (-1, -1),
    'Obsidian': (0xc3aeff, 0x111116),
    'Frost': (0x2769c2, 0xe2edf8),
    'Aurora': (0x57e6c3, 0x102329),
    'Midnight': (0x8ea8ff, 0x10172e),
    'Mono': (0xb3b3b3, 0x202020),
    'Sunset': (0xff9562, 0x301a21),
    'OLED': (0xff4669, 0),
  };
  static Map<String, dynamic> capture(AppServices a) => {
    'version': 1,
    'studio': a.studio.values,
    'theme': a.theme.value.name,
    'scale': a.uiScale.value.name,
    'transparent': a.translucentWindow.value,
    'tint': a.tint.value,
    'pulse': a.pulse.value,
    'startHome': a.startHome.value,
    'reduce': a.reduceMotion.overrideValue,
  };
  static String encode(AppServices a) =>
      const JsonEncoder.withIndent('  ').convert(capture(a));

  static void apply(AppServices a, Object? raw) {
    if (raw is! Map ||
        raw['version'] != 1 ||
        raw['theme'] is! String ||
        raw['scale'] is! String ||
        raw['transparent'] is! bool ||
        raw['tint'] is! bool ||
        raw['pulse'] is! bool ||
        (raw.containsKey('startHome') && raw['startHome'] is! bool) ||
        !raw.containsKey('reduce') ||
        raw['reduce'] is! bool?) {
      throw const FormatException();
    }
    final mode = ThemeMode.values.asNameMap()[raw['theme']];
    final scale = UiScale.values.asNameMap()[raw['scale']];
    if (mode == null || scale == null) throw const FormatException();
    final values = Studio.decode(raw['studio']);
    a.studio.replace(values);
    a.theme.set(mode);
    a.uiScale.set(scale);
    a.translucentWindow.set(raw['transparent']);
    a.tint.set(raw['tint']);
    a.pulse.set(raw['pulse']);
    a.startHome.set(raw['startHome'] ?? false);
    if (raw['reduce'] == null) {
      a.reduceMotion.followSystem();
    } else {
      a.reduceMotion.set(raw['reduce']);
    }
  }

  static void reset(AppServices a) => apply(a, {
    'version': 1,
    'studio': Studio.defaults,
    'theme': 'system',
    'scale': 'medium',
    'transparent': true,
    'tint': true,
    'pulse': true,
    'reduce': null,
  });

  static void background(AppServices a, int rgb) {
    final p = a.studio;
    if (rgb < 0) {
      if (p['previousTheme'] >= 0) {
        a.theme.set(ThemeMode.values[p['previousTheme']]);
      }
      if (p['previousTint'] >= 0) a.tint.set(p['previousTint'] == 1);
      p.replace({
        ...p.values,
        'background': -1,
        'previousTheme': -1,
        'previousTint': -1,
      });
      return;
    }
    p.replace({
      ...p.values,
      'background': rgb,
      if (p['previousTheme'] < 0) 'previousTheme': a.theme.value.index,
      if (p['previousTint'] < 0) 'previousTint': a.tint.value ? 1 : 0,
    });
    a.theme.set(
      Color(0xff000000 | rgb).computeLuminance() > .35
          ? ThemeMode.light
          : ThemeMode.dark,
    );
    a.tint.set(false);
  }

  static void theme(AppServices a, ThemeMode mode) {
    if (a.theme.value == mode) return;
    if (a.studio['background'] >= 0) background(a, -1);
    a.theme.set(mode);
  }

  static void preset(AppServices a, String name) {
    final (accent, background) = presets[name]!;
    a.studio.replace({
      ...a.studio.values,
      'accent': accent,
      'background': background,
      'previousTheme': -1,
      'previousTint': -1,
      'glass': 0,
      'blur': 24,
      'border': 100,
    });
    a.tint.set(name == 'Glow' || name == 'Aurora');
    a.theme.set(
      name == 'Glow'
          ? ThemeMode.system
          : name == 'Frost'
          ? ThemeMode.light
          : ThemeMode.dark,
    );
  }
}
