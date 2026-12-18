import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/models.dart';
import 'search_index.dart';

enum Section { likes, playlists, queue, home }

enum Destination {
  files,
  home,
  history,
  artist,
  discover,
  mixes,
  local,
  shelf,
  remote,
  picks,
}

class BrowseRoute extends AppRoute {
  const BrowseRoute(
    this.page, {
    this.name = '',
    this.id = 0,
    this.url,
    this.art,
    this.category = 'tracks',
  });
  final Destination page;
  final String category;
  final String name;
  final int id;
  final String? url, art;
}

sealed class AppRoute {
  const AppRoute();
}

class LikesRoute extends AppRoute {
  const LikesRoute();
}

class PlaylistsRoute extends AppRoute {
  const PlaylistsRoute();
}

class PlaylistRoute extends AppRoute {
  const PlaylistRoute(this.playlistId);
  final int playlistId;
}

class QueueRoute extends AppRoute {
  const QueueRoute();
}

class TrackRoute extends AppRoute {
  const TrackRoute(this.track);
  final Track track;
}

class AppNav extends ChangeNotifier {
  AppNav({this.onSearch});
  final ValueChanged<String>? onSearch;

  AppRoute route = const LikesRoute();
  Section section = Section.likes;
  final _back = <(AppRoute, Section, String)>[];
  final _forward = <(AppRoute, Section, String)>[];
  (AppRoute, Section, String) get _current => (route, section, query.value);

  final ValueNotifier<String> query = ValueNotifier('');

  void searchCategory(String category) {
    final current = route;
    if (current is! BrowseRoute ||
        current.page != Destination.discover ||
        category == current.category) {
      return;
    }
    route = BrowseRoute(
      Destination.discover,
      name: current.name,
      category: category,
    );
    notifyListeners();
  }

  void go(AppRoute r) {
    if (r is BrowseRoute && r.page == Destination.discover) {
      onSearch?.call(r.name);
    }
    _forward.clear();
    _back.add(_current);
    if (_back.length > 30) _back.removeAt(0);
    route = r;
    section = switch (r) {
      LikesRoute() => Section.likes,
      PlaylistsRoute() || PlaylistRoute() => Section.playlists,
      QueueRoute() => Section.queue,
      TrackRoute() => section,
      BrowseRoute(:final page) => switch (page) {
        Destination.local ||
        Destination.shelf ||
        Destination.remote => Section.playlists,
        _ => Section.home,
      },
    };
    if (query.value.isNotEmpty) query.value = '';
    notifyListeners();
  }

  bool back() {
    if (_back.isEmpty) return false;
    _forward.add(_current);
    final state = _back.removeLast();
    route = state.$1;
    section = state.$2;
    query.value = state.$3;
    notifyListeners();
    return true;
  }

  bool forward() {
    if (_forward.isEmpty) return false;
    _back.add(_current);
    final state = _forward.removeLast();
    route = state.$1;
    section = state.$2;
    query.value = state.$3;
    notifyListeners();
    return true;
  }

  void reset({bool home = false}) {
    _back.clear();
    _forward.clear();
    route = home ? const BrowseRoute(Destination.home) : const LikesRoute();
    section = home ? Section.home : Section.likes;
    query.value = '';
    notifyListeners();
  }
}

enum PanelTab { queue, related, comments }

class TrackPanel extends ChangeNotifier {
  bool _open = false;
  PanelTab _tab = PanelTab.queue;

  final ValueNotifier<int> focusRequests = ValueNotifier(0);

  bool get isOpen => _open;
  PanelTab get tab => _tab;

  void show() {
    focusRequests.value++;
    if (_open) return;
    _open = true;
    notifyListeners();
  }

  void close() {
    if (!_open) return;
    _open = false;
    notifyListeners();
  }

  void toggle() => _open ? close() : show();

  void select(PanelTab t) {
    if (t == _tab) return;
    _tab = t;
    notifyListeners();
  }
}

class FocusMode extends ChangeNotifier {
  bool _on = false;

  bool get isOn => _on;

  void enter() {
    if (_on) return;
    _on = true;
    notifyListeners();
  }

  void exit() {
    if (!_on) return;
    _on = false;
    notifyListeners();
  }

  void toggle() => _on ? exit() : enter();
}

class SnackMessage {
  SnackMessage(this.text, {this.action, this.onAction});

  final String text;
  final String? action;
  final VoidCallback? onAction;
}

class Messages extends ChangeNotifier {
  SnackMessage? current;
  Timer? _timer;

  void show(
    String text, {
    String? action,
    VoidCallback? onAction,
    Duration? duration,
  }) {
    current = SnackMessage(text, action: action, onAction: onAction);
    _timer?.cancel();
    _timer = Timer(
      duration ?? Duration(seconds: action != null ? 6 : 4),
      dismiss,
    );
    notifyListeners();
  }

  void dismiss() {
    _timer?.cancel();
    current = null;
    notifyListeners();
  }
}

enum UiScale {
  small('Small', .9),
  medium('Medium', 1),
  large('Large', 1.15);

  const UiScale(this.label, this.factor);
  final String label;
  final double factor;
}

class UiScaleController extends ValueNotifier<UiScale> {
  static const key = 'ui_scale';
  final SharedPreferences? _prefs;

  UiScaleController(this._prefs)
    : super(
        UiScale.values.asNameMap()[_prefs?.getString(key)] ?? UiScale.medium,
      );

  void set(UiScale scale) {
    if (scale == value) return;
    value = scale;
    _prefs?.setString(key, scale.name);
  }
}

class ThemeController extends ValueNotifier<ThemeMode> {
  ThemeController(this._prefs, super.value);

  static const key = 'theme_mode';
  final SharedPreferences? _prefs;

  static ThemeMode read(SharedPreferences prefs) =>
      switch (prefs.getString(key)) {
        'light' => ThemeMode.light,
        'night' => ThemeMode.dark,
        _ => ThemeMode.system,
      };

  void set(ThemeMode mode) {
    value = mode;
    _prefs?.setString(key, switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'night',
      ThemeMode.system => 'system',
    });
  }

  void cycle() => set(switch (value) {
    ThemeMode.system => ThemeMode.light,
    ThemeMode.light => ThemeMode.dark,
    ThemeMode.dark => ThemeMode.system,
  });

  String get label => switch (value) {
    ThemeMode.system => 'System',
    ThemeMode.light => 'Light',
    ThemeMode.dark => 'Night',
  };
}

class SortPrefs {
  static const key = 'likes_sort';

  static LikesSort read(SharedPreferences? prefs) =>
      LikesSort.values
          .where((s) => s.name == prefs?.getString(key))
          .firstOrNull ??
      LikesSort.dateLiked;

  static void write(SharedPreferences? prefs, LikesSort s) =>
      prefs?.setString(key, s.name);
}

class BoolPref extends ValueNotifier<bool> {
  BoolPref(this._prefs, this.prefKey, {bool fallback = true})
    : super(_prefs?.getBool(prefKey) ?? fallback);

  final String prefKey;
  final SharedPreferences? _prefs;

  void set(bool on) {
    value = on;
    _prefs?.setBool(prefKey, on);
  }
}

class TintController extends BoolPref {
  TintController(SharedPreferences? prefs) : super(prefs, key);

  static const key = 'tint_from_cover';
}

class PulseController extends BoolPref {
  PulseController(SharedPreferences? prefs) : super(prefs, key);

  static const key = 'pulse_to_beat';
}

// Default follows MediaQuery.disableAnimations; a user toggle wins.
class ReduceMotion extends ChangeNotifier {
  ReduceMotion(this._prefs) : _override = _prefs?.getBool(key);

  static const key = 'reduce_motion';

  final SharedPreferences? _prefs;
  bool? _override;
  bool system = false;

  bool get value => _override ?? system;

  void set(bool on) {
    if (_override == on) return;
    _override = on;
    _prefs?.setBool(key, on);
    notifyListeners();
  }

  void followSystem() {
    _override = null;
    _prefs?.remove(key);
    notifyListeners();
  }

  bool? get overrideValue => _override;

  void applySystem(bool on) {
    if (system == on) return;
    system = on;
    if (_override == null) notifyListeners();
  }
}
