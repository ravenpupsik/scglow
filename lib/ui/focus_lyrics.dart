import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../app/marks.dart';
import '../core/lyrics.dart';
import '../player/player_controller.dart';
import 'theme/tokens.dart';
import 'motion.dart';
import 'strings.dart';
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
  late final List<int> _latestEnd;
  late final List<String> _verses;
  final _offsets = <double>[];
  double _width = -1;
  TextScaler? _scaler;
  Duration _travel = Duration.zero;
  late final List<int> _starts;
  late final List<int?> _ends;
  static const _readingPosition = 0.37;
  final _words = <int, ValueNotifier<int?>>{};
  ValueNotifier<int?> _word(int index) =>
      _words.putIfAbsent(index, () => ValueNotifier<int?>(null));
  final _active = <int>{};
  final _previous = <int>{};
  int _anchor = -1;
  Timer? _resume;
  bool _following = true;

  @override
  void initState() {
    super.initState();
    final lines = widget.lyrics.lines;
    _verses = widget.lyrics.plain.trim().split(RegExp(r'\r?\n\s*\n'));
    _starts = [for (final line in lines) line.startMs];
    int? nextStart;
    _ends = List.filled(lines.length, null);
    for (var i = lines.length - 1; i >= 0; i--) {
      if (i + 1 < lines.length && _starts[i + 1] > _starts[i]) {
        nextStart = _starts[i + 1];
      }
      _ends[i] = lines[i].endMs ?? nextStart;
    }
    // Earlier lines may overlap a later vocal. Stop once all earlier intervals ended.
    var latest = 0;
    _latestEnd = [
      for (final end in _ends)
        latest = math.max(latest, end ?? 0x7fffffffffffffff),
    ];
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
    for (final word in _words.values) {
      word.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  void _onPosition() {
    final ms = widget.player.position.value.inMilliseconds;
    final anchor = currentCommentIndex(_starts, ms);
    final lines = widget.lyrics.lines;
    _previous
      ..clear()
      ..addAll(_active);
    _active.clear();
    for (var i = anchor; i >= 0 && ms < _latestEnd[i]; i--) {
      final end = _ends[i];
      if (end == null || ms < end) {
        _active.add(i);
        _previous.remove(i);
        _word(i).value = lines[i].wordAt(ms);
      }
    }
    for (final i in _previous) {
      _word(i).value = null;
    }
    if (anchor != _anchor) {
      _anchor = anchor;
      if (_scroll.hasClients) _follow();
    }
  }

  void _follow({bool immediate = false}) {
    if (!mounted || !_following || !_scroll.hasClients || _offsets.isEmpty) {
      return;
    }
    final target = _offsets[math.max(0, _anchor)].clamp(
      0.0,
      _scroll.position.maxScrollExtent,
    );
    if (widget.reduceMotion || immediate || _travel == Duration.zero) {
      _scroll.jumpTo(target);
    } else {
      unawaited(
        _scroll.animateTo(
          target,
          duration: _travel,
          curve: Curves.easeOutCubic,
        ),
      );
    }
  }

  TextStyle _type(Color color) => AgType.ui(
    _width > 620 ? 30 : 24,
    color,
    weight: 700,
  ).copyWith(height: 1.25, letterSpacing: -.5);

  // Cache row offsets so even a seek to an unmounted verse has an exact target.
  void _measure(double width, TextScaler scaler) {
    if (width == _width && scaler == _scaler) return;
    _width = width;
    _scaler = scaler;
    _offsets
      ..clear()
      ..add(0);
    final heights = <String, double>{};
    final painter = TextPainter(
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    );
    final style = _type(Colors.black);
    for (final line in widget.lyrics.lines) {
      final h = heights.putIfAbsent(line.text, () {
        if (line.text.trim().isEmpty) return 12;
        painter.text = TextSpan(text: line.text, style: style);
        painter.layout(maxWidth: math.max(1, width - 28));
        return painter.height + 20;
      });
      _offsets.add(_offsets.last + h);
    }
    painter.dispose();
    if (_scroll.hasClients) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _follow(immediate: true),
      );
    }
  }

  void _manualScroll() {
    if (_starts.isEmpty) return;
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

  Widget _verse(BuildContext context, int index, double width) {
    final text = Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Text(
        _verses[index],
        style: AgType.ui(
          width > 620 ? 26 : 22,
          AgColors.of(context).ink,
          weight: 600,
        ).copyWith(height: 1.48, letterSpacing: -.35),
      ),
    );
    if (widget.reduceMotion) return text;
    // Stanzas without timestamps enter softly, without implying a playback cue.
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: MotionScope.duration(context, 290 + math.min(index, 4) * 45),
      curve: Curves.easeOutCubic,
      child: text,
      builder: (_, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, (1 - t) * 14),
          child: child,
        ),
      ),
    );
  }

  Widget _line(BuildContext context, LyricLine line, int? activeWord) {
    final c = AgColors.of(context);
    if (line.text.trim().isEmpty) return const SizedBox(height: 12);
    final active = activeWord != null;
    final quiet = c.ink.withValues(
      alpha: c.muted == c.ink
          ? .8
          : c.isNight
          ? .46
          : .55,
    );
    // Keep the line breaks stable while the emphasis moves between rows.
    final style = _type(c.ink);
    return Interactive(
      onTap: () => _seek(line),
      builder: (context, state) => FocusRing(
        show: state.focused,
        inset: true,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 8, 10),
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: active ? 1.0 : 0.0),
            duration: widget.reduceMotion
                ? Duration.zero
                : MotionScope.duration(context, 285),
            curve: Curves.easeOutCubic,
            builder: (context, t, _) {
              final base = state.hovered ? c.ink : quiet;
              final bright = Color.lerp(base, c.ink, t)!;
              final secondary = Color.lerp(
                base,
                c.ink.withValues(alpha: c.muted == c.ink ? .85 : .65),
                t,
              )!;
              return Transform.scale(
                alignment: Alignment.centerLeft,
                scale: widget.reduceMotion ? 1 : 0.94 + 0.06 * t,
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.centerLeft,
                  children: [
                    if (t > 0)
                      Positioned(
                        left: -16,
                        child: Container(
                          width: 3,
                          height: 22 * t,
                          decoration: BoxDecoration(
                            color: c.ink.withValues(alpha: t),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                    line.words.isEmpty
                        ? Text(line.text, style: style.copyWith(color: bright))
                        : Text.rich(
                            TextSpan(
                              style: style,
                              children: [
                                for (final (i, word) in line.words.indexed)
                                  TextSpan(
                                    text: word.text,
                                    style: TextStyle(
                                      color: activeWord == -1 || i == activeWord
                                          ? bright
                                          : secondary,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                  ],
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
    _travel = MotionScope.duration(context, 370);
    final timed = lyrics.lines.isNotEmpty;
    final label = timed ? 'Synced' : 'Plain text';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
          child: Row(
            children: [
              Icon(Icons.lyrics_outlined, size: 20, color: c.ink),
              const SizedBox(width: 9),
              Text(
                context.tr('Lyrics'),
                style: AgType.ui(16, c.ink, weight: 650),
              ),
              const SizedBox(width: 14),
              Expanded(child: Divider(height: 1, color: c.rim)),
              const SizedBox(width: 14),
              Icon(
                timed ? Icons.graphic_eq_rounded : Icons.notes_rounded,
                size: 16,
                color: c.ink2,
              ),
              const SizedBox(width: 6),
              Text(
                context.tr(label),
                style: AgType.ui(12, c.ink2, weight: 550),
              ),
            ],
          ),
        ),
        Expanded(
          child: ShaderMask(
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
              builder: (context, box) {
                if (timed) {
                  _measure(box.maxWidth, MediaQuery.textScalerOf(context));
                }
                return Listener(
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
                    child: timed
                        ? ListView.builder(
                            controller: _scroll,
                            padding: EdgeInsets.only(
                              top: box.maxHeight * _readingPosition,
                              bottom: box.maxHeight * (1 - _readingPosition),
                            ),
                            itemCount: lyrics.lines.length,
                            itemExtentBuilder: (i, _) =>
                                _offsets[i + 1] - _offsets[i],
                            itemBuilder: (ctx, i) =>
                                ValueListenableBuilder<int?>(
                                  valueListenable: _word(i),
                                  builder: (ctx, word, _) =>
                                      _line(ctx, lyrics.lines[i], word),
                                ),
                          )
                        : ListView.builder(
                            controller: _scroll,
                            padding: EdgeInsets.symmetric(
                              vertical: box.maxHeight * .105,
                              horizontal: 16,
                            ),
                            itemCount: _verses.length,
                            itemBuilder: (ctx, i) =>
                                _verse(ctx, i, box.maxWidth),
                          ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}
