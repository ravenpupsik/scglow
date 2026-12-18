import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../app/lyrics_controller.dart';
import '../app/studio.dart';
import '../player/player_controller.dart';

const glowChannel = MethodChannel('scglow/experience');

class DesktopLyrics extends ValueNotifier<bool> {
  DesktopLyrics(this.player, this.lyrics, this.studio) : super(false);
  final PlayerController player;
  final LyricsController lyrics;
  final Studio studio;
  (String, int, int)? _last;
  void connect() {
    glowChannel.setMethodCallHandler((call) async {
      if (call.method == 'closed') set(false);
    });
  }

  void set(bool on) {
    if (on == value) return;
    value = on;
    for (final listenable in <Listenable>[
      player,
      player.position,
      lyrics,
      studio,
    ]) {
      if (on) {
        listenable.addListener(_sync);
      } else {
        listenable.removeListener(_sync);
      }
    }
    _sync();
  }

  void _sync() {
    final track = player.current;
    if (!value || track == null) {
      if (_last != null) unawaited(_send('hide'));
      _last = null;
      return;
    }
    final text =
        lyrics.lyrics?.timedLine(player.position.value.inMilliseconds) ??
        '${track.artistName}  ·  ${track.title}';
    final size = studio['lyricSize'];
    final color = studio['accent'] < 0 ? 0xff5876 : studio['accent'];
    final next = (text, size, color);
    if (next == _last) return;
    _last = next;
    unawaited(_send('lyrics', [text, size, color]));
  }

  Future<void> _send(String method, [List<Object>? args]) async {
    try {
      await glowChannel.invokeMethod<void>(method, args);
    } on PlatformException {
      if (method == 'lyrics') set(false);
    } on MissingPluginException {
      if (method == 'lyrics') set(false);
    }
  }
}
