import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Only presentation settings are portable. Never serialize session preferences.
class Studio extends ChangeNotifier {
  Studio(this.prefs) {
    final raw = prefs?.getString(key);
    if (raw != null) {
      try {
        _values = decode(jsonDecode(raw));
      } on FormatException {
        // A damaged profile must not prevent startup.
      }
    }
  }
  final SharedPreferences? prefs;
  static const key = 'studio_v1';
  static const defaults = <String, int>{
    'language': 0,
    'accent': -1,
    'background': -1,
    'glass': 0,
    'blur': 24,
    'contrast': 0,
    'speed': 100,
    'intensity': 100,
    'border': 100,
  };
  static const ranges = {
    'language': (0, 2),
    'accent': (-1, 0xffffff),
    'background': (-1, 0xffffff),
    'glass': (-25, 70),
    'blur': (0, 48),
    'contrast': (0, 1),
    'speed': (50, 200),
    'intensity': (0, 150),
    'border': (0, 250),
  };
  static Map<String, int> decode(Object? data) {
    if (data is! Map ||
        !defaults.keys.every(
          (k) =>
              data[k] is int &&
              data[k] >= ranges[k]!.$1 &&
              data[k] <= ranges[k]!.$2,
        )) {
      throw const FormatException();
    }
    return {for (final k in defaults.keys) k: data[k] as int};
  }

  Map<String, int> _values = defaults;
  Map<String, int> get values => Map.unmodifiable(_values);
  int operator [](String key) => _values[key]!;
  Locale? get locale =>
      const [null, Locale('en'), Locale('ru')][this['language']];
  double get timeFactor => 100 / this['speed'];
  void set(String name, int value) => replace({..._values, name: value});
  void replace(Map<String, int> data) {
    _values = decode(data);
    prefs?.setString(key, jsonEncode(_values));
    notifyListeners();
  }
}
