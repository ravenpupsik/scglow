import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../app/marks.dart';
import '../core/lyrics.dart';
import '../player/player_controller.dart';
import 'theme/tokens.dart';
import 'widgets/interactive.dart';

class FocusLyricsLayout {
  FocusLyricsLayout(
    Size size, {
    required double bottom,
    required double maxCover,
  }) {
    const top = 46.0;
    const edge = 28.0;
    final end = math.max(top + 1, bottom);
    final height = end - top;
    if (size.width >= 900) {
      final split = size.width * 0.42;
      final side = math.min(maxCover, math.min(split - 2 * edge, height));
      cover = Rect.fromCenter(
        center: Offset(split / 2, top + height / 2),
        width: side,
        height: side,
      );
      text = Rect.fromLTRB(split + 12, top, size.width - edge, end);
    } else {
      final side = math.min(
        maxCover,
        math.min(size.width - 2 * edge, height * 0.38),
      );
      cover = Rect.fromLTWH((size.width - side) / 2, top, side, side);
      text = Rect.fromLTRB(edge, cover.bottom + 12, size.width - edge, end);
    }
  }

  late final Rect cover;
  late final Rect text;
}

class FocusLyrics extends StatefulWidget {
  const FocusLyrics({
    super.key,
    required this.lyrics,
    required this.player,
    required this.reduceMotion,
  });

  final TrackLyrics lyrics;
  final PlayerController player;
  final bool reduceMotion;

  @override
  State<FocusLyrics> createState() => _FocusLyricsState();
}

class _FocusLyricsState extends State<FocusLyrics> {
  final _scroll = ScrollController();
  late final List<GlobalKey> _rows;
  late final List<int> _starts;
  late final List<int?> _ends;
  static const _readingPosition = 0.37;
  late final List<ValueNotifier<int?>> _words;
  final _active = <int>{};
  int _anchor = -1;
  Timer? _resume;
  bool _following = true;

  @override
  void initState() {
    super.initState();
    final lines = widget.lyrics.lines;
    _words = List.generate(lines.length, (_) => ValueNotifier<int?>(null));
    _rows = List.generate(lines.length, (_) => GlobalKey());
    _starts = [for (final line in lines) line.startMs];
    int? nextStart;
    _ends = List.filled(lines.length, null);
    for (var i = lines.length - 1; i >= 0; i--) {
      if (i + 1 < lines.length && _starts[i + 1] > _starts[i]) {
        nextStart = _starts[i + 1];
      }
      _ends[i] = lines[i].endMs ?? nextStart;
    }
    if (lines.isNotEmpty) {
      widget.player.position.addListener(_onPosition);
      _onPosition();
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _follow(immediate: true),
      );
    }
  }

  @override
  void dispose() {
    widget.player.position.removeListener(_onPosition);
    _resume?.cancel();
    for (final word in _words) {
      word.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  void _onPosition() {
    final ms = widget.player.position.value.inMilliseconds;
    final anchor = currentCommentIndex(_starts, ms);
    final lines = widget.lyrics.lines;
    final active = <int>{};
    for (var i = anchor; i >= 0; i--) {
      final end = _ends[i];
      if (end == null || ms < end) {
        active.add(i);
        _words[i].value = lines[i].wordAt(ms);
      }
    }
    for (final i in _active.difference(active)) {
      _words[i].value = null;
    }
    _active
      ..clear()
      ..addAll(active);
    if (anchor != _anchor) {
      _anchor = anchor;
      if (_scroll.hasClients) _follow();
    }
  }

  void _follow({bool immediate = false}) {
    if (!mounted || !_following || _rows.isEmpty) return;
    final row = _rows[math.max(0, _anchor)].currentContext;
    if (row == null) return;
    unawaited(
      Scrollable.ensureVisible(
        row,
        alignment: _readingPosition,
        duration: widget.reduceMotion || immediate
            ? Duration.zero
            : const Duration(milliseconds: 340),
        curve: Curves.easeOutCubic,
      ),
    );
  }

  void _manualScroll() {
    _following = false;
    _resume?.cancel();
    _resume = Timer(const Duration(seconds: 4), () {
      _following = true;
      _follow();
    });
  }

  void _seek(LyricLine line) {
    _resume?.cancel();
    _following = true;
    if (_anchor >= 0 && _starts[_anchor] == line.startMs) _follow();
    unawaited(widget.player.seek(Duration(milliseconds: line.startMs)));
  }

  Widget _line(BuildContext context, LyricLine line, int? activeWord) {
    final c = AgColors.of(context);
    if (line.text.trim().isEmpty) return const SizedBox(height: 12);
    final active = activeWord != null;
    final quiet = c.ink.withValues(alpha: c.isNight ? 0.38 : 0.52);
    // Keep the line breaks stable while the emphasis moves between rows.
    final style = AgType.ui(25, c.ink, weight: 650).copyWith(height: 1.26);
    return Interactive(
      onTap: () => _seek(line),
      builder: (context, state) => FocusRing(
        show: state.focused,
        inset: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: active ? 1.0 : 0.0),
            duration: widget.reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            builder: (context, t, _) {
              final base = state.hovered ? c.ink : quiet;
              final bright = Color.lerp(base, c.ink, t)!;
              final secondary = Color.lerp(base, c.ink2, t)!;
              return Transform.scale(
                alignment: Alignment.centerLeft,
                scale: widget.reduceMotion ? 1 : 0.965 + 0.035 * t,
                child: line.words.isEmpty
                    ? Text(line.text, style: style.copyWith(color: bright))
                    : Text.rich(
                        TextSpan(
                          style: style,
                          children: [
                            for (final (i, word) in line.words.indexed)
                              TextSpan(
                                text: word.text,
                                style: TextStyle(
                                  color: i == activeWord ? bright : secondary,
                                ),
                              ),
                          ],
                        ),
                      ),
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = AgColors.of(context);
    final lyrics = widget.lyrics;
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) => const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.transparent,
          Colors.white,
          Colors.white,
          Colors.transparent,
        ],
        stops: [0, 0.10, 0.88, 1],
      ).createShader(bounds),
      child: LayoutBuilder(
        builder: (context, box) => Listener(
          onPointerSignal: (event) {
            if (event is PointerScrollEvent) _manualScroll();
          },
          child: NotificationListener<ScrollNotification>(
            onNotification: (notification) {
              if (notification is ScrollStartNotification &&
                      notification.dragDetails != null ||
                  notification is ScrollUpdateNotification &&
                      notification.dragDetails != null) {
                _manualScroll();
              }
              return false;
            },
            child: SingleChildScrollView(
              controller: _scroll,
              padding: lyrics.lines.isEmpty
                  ? EdgeInsets.symmetric(vertical: box.maxHeight * 0.10)
                  : EdgeInsets.only(
                      top: box.maxHeight * _readingPosition,
                      bottom: box.maxHeight * (1 - _readingPosition),
                    ),
              child: lyrics.lines.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Text(
                        lyrics.plain,
                        style: AgType.ui(
                          22,
                          c.ink,
                          weight: 550,
                        ).copyWith(height: 1.42),
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (i, line) in lyrics.lines.indexed)
                          ValueListenableBuilder<int?>(
                            key: _rows[i],
                            valueListenable: _words[i],
                            builder: (context, word, _) =>
                                _line(context, line, word),
                          ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
