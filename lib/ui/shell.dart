import 'settings.dart';
import 'strings.dart';
import 'dart:async';
import 'package:flutter/material.dart';

import '../app/app_services.dart';
import '../app/update_controller.dart';
import '../core/lyrics.dart';
import '../core/update_check.dart';
import '../app/ui_state.dart';
import 'cover_scene.dart';
import 'focus_lyrics.dart';
import 'focus_view.dart';
import 'experience.dart';
import 'visualizer.dart';
import 'player_dock.dart';
import 'theme/tokens.dart';
import 'top_bar.dart';
import 'track_panel.dart';
import 'widgets/buttons.dart';
import 'widgets/glass.dart';

export 'top_bar.dart' show SearchFocus;

class WindowFrame extends StatelessWidget {
  const WindowFrame({
    super.key,
    required this.child,
    this.scene,
    this.glow,
  });

  final Widget child;
  final CoverScene? scene;
  final Animation<double>? glow;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AgColors.of(context);
    return ValueListenableBuilder<bool>(
      valueListenable: app.window.maximized,
      builder: (context, max, child) => Container(
        color: scene == null ? c.bg : null,
        foregroundDecoration: max
            ? null
            : BoxDecoration(
                border: Border.all(color: c.winLine),
                borderRadius: BorderRadius.circular(Dp.rWindow),
              ),
        child: child,
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          ValueListenableBuilder<bool>(
            valueListenable: app.translucentWindow,
            builder: (context, translucent, background) => Opacity(
              opacity: scene != null && translucent ? (c.isNight ? 0.95 : 0.94) : 1,
              child: background,
            ),
            child: RepaintBoundary(
              child: CoverBackground(scene: scene, glow: glow),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class LoginBar extends StatelessWidget {
  const LoginBar({super.key});

  @override
  Widget build(BuildContext context) {
    final c = AgColors.of(context);
    return Container(
      height: Dp.loginBar,
      decoration: BoxDecoration(
        color: c.headerFill,
        border: Border(bottom: BorderSide(color: c.winLine)),
      ),
      child: const Row(
        children: [
          Expanded(child: DragZone()),
          SettingsButton(),
          WindowButtons(height: Dp.loginBar - 1),
        ],
      ),
    );
  }
}

Future<void> confirmLogout(BuildContext context) async {
  final app = AppScope.of(context);
  final c = AgColors.of(context);
  final ok = await showDialog<bool>(
    context: context,
    barrierColor: c.scrim,
    builder: (context) => const LogoutDialog(),
  );
  if (ok == true) await app.logout();
}

class LogoutDialog extends StatelessWidget {
  const LogoutDialog({super.key});

  @override
  Widget build(BuildContext context) {
    final c = AgColors.of(context);
    return Center(
      child: FrostedGlass(
        width: 248,
        radius: Dp.rDialog,
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.tr('Log out?'), style: AgType.ui(16, c.ink, weight: 600)),
              const SizedBox(height: 8),
              Text(
                context.tr("You'll need to sign in with SoundCloud again. "
                'Local likes stay on this computer.'),
                style: AgType.ui(11, c.artist).copyWith(height: 1.4),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  SecondaryButton(
                    label: 'Cancel',
                    width: 80,
                    height: Dp.chipH,
                    fontSize: 12,
                    weight: 500,
                    onTap: () => Navigator.of(context).pop(false),
                  ),
                  const SizedBox(width: 8),
                  PrimaryButton(
                    label: 'Log out',
                    width: 80,
                    height: Dp.chipH,
                    fontSize: 12,
                    onTap: () => Navigator.of(context).pop(true),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}


Future<void> showUpdateDialog(BuildContext context) async {
  final app = AppScope.of(context);
  if (app.updates.offer == null && app.updates.phase == UpdatePhase.idle) {
    unawaited(app.updates.check());
  }
  await showDialog<void>(
    context: context,
    barrierColor: AgColors.of(context).scrim,
    builder: (context) => const UpdateDialog(),
  );
}

class UpdateDialog extends StatelessWidget {
  const UpdateDialog({super.key});

  Future<void> _update(BuildContext context) async {
    final app = AppScope.of(context);
    if (app.player.playing) {
      final ok = await showDialog<bool>(
        context: context,
        barrierColor: AgColors.of(context).scrim,
        builder: (context) => const UpdateConfirmDialog(),
      );
      if (ok != true) return;
    }
    await app.updates.apply();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AgColors.of(context);
    return Center(
      child: ListenableBuilder(
        listenable: app.updates,
        builder: (context, _) {
          final u = app.updates;
          final offer = u.offer;
          final checking = u.phase == UpdatePhase.checking;
          final busy = u.phase == UpdatePhase.downloading ||
              u.phase == UpdatePhase.applying;
          final title = offer == null
              ? 'Updates'
              : 'Version ${offer.version.label} available';
          final body = u.message ??
              (checking ? 'Checking…' : '');
          final notes = offer?.notes ?? '';
          return FrostedGlass(
            width: 360,
            radius: Dp.rDialog,
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(context.tr(title), style: AgType.ui(16, c.ink, weight: 600)),
                  const SizedBox(height: 8),
                  Text(
                    context.tr('Current version ${u.current.label}'),
                    style: AgType.ui(11, c.artist),
                  ),
                  if (body.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(context.tr(body), style: AgType.ui(12, c.ink).copyWith(height: 1.4)),
                  ],
                  if (notes.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 180),
                      child: SingleChildScrollView(
                        child: Text(
                          notes,
                          style: AgType.ui(11, c.artist).copyWith(height: 1.4),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      SecondaryButton(
                        label: busy ? 'Working…' : 'Close',
                        width: 88,
                        height: Dp.chipH,
                        fontSize: 12,
                        weight: 500,
                        onTap: busy ? null : () => Navigator.of(context).pop(),
                      ),
                      if (offer != null && !checking) ...[
                        const SizedBox(width: 8),
                        PrimaryButton(
                          label: busy
                              ? (u.percent == null
                                  ? 'Update'
                                  : '${u.percent}%')
                              : 'Update',
                          width: 88,
                          height: Dp.chipH,
                          fontSize: 12,
                          onTap: busy ? null : () => _update(context),
                        ),
                      ] else if (u.phase == UpdatePhase.failed ||
                          (u.phase == UpdatePhase.idle && offer == null)) ...[
                        const SizedBox(width: 8),
                        PrimaryButton(
                          label: checking ? 'Checking…' : 'Check',
                          width: 88,
                          height: Dp.chipH,
                          fontSize: 12,
                          onTap: checking ? null : () => u.check(),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class UpdateConfirmDialog extends StatelessWidget {
  const UpdateConfirmDialog({super.key});

  @override
  Widget build(BuildContext context) {
    final c = AgColors.of(context);
    return Center(
      child: FrostedGlass(
        width: 280,
        radius: Dp.rDialog,
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.tr('Update now?'), style: AgType.ui(16, c.ink, weight: 600)),
              const SizedBox(height: 8),
              Text(
                context.tr('A track is playing. Playback will stop while the update is installed.'),
                style: AgType.ui(11, c.artist).copyWith(height: 1.4),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  SecondaryButton(
                    label: 'Cancel',
                    width: 80,
                    height: Dp.chipH,
                    fontSize: 12,
                    weight: 500,
                    onTap: () => Navigator.of(context).pop(false),
                  ),
                  const SizedBox(width: 8),
                  PrimaryButton(
                    label: 'Update',
                    width: 80,
                    height: Dp.chipH,
                    fontSize: 12,
                    onTap: () => Navigator.of(context).pop(true),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SnackbarHost extends StatelessWidget {
  const SnackbarHost({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AgColors.of(context);
    return ListenableBuilder(
      listenable: app.messages,
      builder: (context, _) {
        final m = app.messages.current;
        if (m == null) return const SizedBox.shrink();
        return Positioned(
          left: 0,
          right: 0,
          bottom: Dp.contentBottom + 12,
          child: Center(
            child: Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              decoration: BoxDecoration(
                color: Color.alphaBlend(c.pillFill, c.bg),
                border: Border.all(color: Color.alphaBlend(c.rim, c.bg)),
                borderRadius: BorderRadius.circular(Dp.rMenu),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(context.tr(m.text), style: AgType.ui(13, c.ink, weight: 450)),
                  if (m.action != null) ...[
                    Text('   ·   ', style: AgType.ui(13, c.muted, weight: 450)),
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        onTap: () {
                          app.messages.dismiss();
                          m.onAction?.call();
                        },
                        child: Text(
                          context.tr(m.action!),
                          style: AgType.ui(13, c.ink, weight: 650),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.child});

  final Widget child;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with TickerProviderStateMixin {
  CoverScene? _scene;
  AppServices? _app;
  String? _offered;
  int? _preloaded;
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: FocusGeo.panelOpen,
    reverseDuration: FocusGeo.panelClose,
  );
  late final AnimationController _focusAnim = AnimationController(
    vsync: this,
    duration: FocusGeo.enter,
    reverseDuration: FocusGeo.exit,
  );
  late final AnimationController _focusHide = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
    reverseDuration: const Duration(milliseconds: 190),
  );
  late final AnimationController _lyricsAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 350),
  );
  TrackLyrics? _shownLyrics;
  Timer? _focusIdle;
  bool _pointerOverBar = false;
  bool _barHasFocus = false;
  bool _overTools = false;
  bool _toolsFocused = false;
  late final Animation<double> _glowFade = CurvedAnimation(
    parent: _focusAnim,
    curve: FocusGeo.glowInterval,
  );
  late final Animation<double> _heroFade = CurvedAnimation(
    parent: _focusAnim,
    curve: FocusGeo.heroInterval,
  );
  bool _chromeOffstage = false;

  bool get _wantOpen =>
      (_app?.panel.isOpen ?? false) && _app?.player.current != null;

  bool get _reduce => _app?.reduceMotion.value ?? false;

  @override
  void initState() {
    super.initState();
    _focusAnim.addStatusListener(_onFocusStatus);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final app = AppScope.of(context);
    if (_scene?.player != app.player || _scene?.waveforms != app.waveforms) {
      _scene?.dispose();
      _scene = CoverScene(
        player: app.player,
        waveforms: app.waveforms,
        waveformUrlOf: app.waveformUrlOf,
      );
    }
    if (app != _app) {
      _barCache = null;
      _focusIdle?.cancel();
      _pointerOverBar = false;
      _barHasFocus = false;
      _overTools = _toolsFocused = false;
      _focusHide.value = 0;
      _app?.panel.removeListener(_onPanelChanged);
      _app?.player.removeListener(_sync);
      _app?.focus.removeListener(_syncFocus);
      _app?.lyrics.removeListener(_onLyricsChanged);
      _app?.reduceMotion.removeListener(_onReduce);
      _app?.studio.removeListener(_updateFocusControls);
      _app?.updates.onSilentOffer = null;
      _app = app;
      app.panel.addListener(_onPanelChanged);
      app.player.addListener(_sync);
      app.focus.addListener(_syncFocus);
      app.lyrics.addListener(_onLyricsChanged);
      app.reduceMotion.addListener(_onReduce);
      app.studio.addListener(_updateFocusControls);
      app.updates.onSilentOffer = _onSilentOffer;
      _anim.value = _wantOpen ? 1 : 0;
      _focusAnim.value = app.focus.isOn ? 1 : 0;
      _chromeOffstage = app.focus.isOn;
      _shownLyrics = app.lyrics.lyrics;
      _lyricsAnim.value = app.lyrics.isOpen ? 1 : 0;
      _updateFocusControls();
    }
    _preload();
  }

  void _onReduce() {
    if (mounted) {
      if (_reduce && _focusHide.isAnimating) {
        _focusHide.value = _focusHide.status == AnimationStatus.reverse ? 0 : 1;
      }
      if (_reduce && _lyricsAnim.isAnimating) {
        _lyricsAnim.value = _app?.lyrics.isOpen == true ? 1 : 0;
      }
      setState(() {});
    }
  }

  void _onPanelChanged() {
    _sync();
    _updateFocusControls();
  }

  void _onLyricsChanged() {
    final lyrics = _app!.lyrics;
    // Keep the outgoing text until its pane has faded out, including on skip.
    _shownLyrics = lyrics.lyrics ?? _shownLyrics;
    final target = lyrics.isOpen ? 1.0 : 0.0;
    if (_lyricsAnim.value != target || _lyricsAnim.isAnimating) {
      _lyricsAnim.animateTo(
        target,
        duration: _reduce ? Duration.zero : const Duration(milliseconds: 350) * _app!.studio.timeFactor,
        curve: Curves.easeInOutCubic,
      );
    }
  }

  void _onFocusPointer(PointerEvent event) {
    if (_app?.focus.isOn == true) _updateFocusControls();
  }

  void _updateFocusControls() {
    final app = _app;
    _focusIdle?.cancel();
    if (app == null) return;
    if (_focusHide.value > 0 || _focusHide.isAnimating) {
      if (_reduce) {
        _focusHide.value = 0;
      } else if (_focusHide.status != AnimationStatus.reverse) {
        _focusHide.reverseDuration = const Duration(milliseconds: 190) * app.studio.timeFactor;
        _focusHide.reverse();
      }
    }
    if (!app.focus.isOn || app.panel.isOpen) {
      _overTools = _toolsFocused = false;
      return;
    }
    if (_overTools || _toolsFocused ||
        _focusAnim.status != AnimationStatus.completed ||
        _pointerOverBar ||
        _barHasFocus) {
      return;
    }
    final idle=app.studio['idle'];
    if(idle==0)return;
    _focusIdle = Timer(Duration(seconds: idle), () {
      if (_reduce) {
        _focusHide.value = 1;
      } else {
        _focusHide.duration = const Duration(milliseconds: 300) * app.studio.timeFactor;
        _focusHide.forward();
      }
    });
  }

  void _preload() {
    final t = _app?.player.current;
    if (t == null || t.id == _preloaded) return;
    _preloaded = t.id;
    final q = _app!.player.queue;
    final pi = q.previousIndex();
    final ni = q.nextIndex();
    for (final track in [t, if (ni != null && ni != q.index) q.trackAt(ni),
      if (pi != null && pi != q.index && pi != ni) q.trackAt(pi)]) {
      final url = FocusGeo.artUrlOf(track);
      if (url != null) {
        precacheImage(FocusGeo.provider(url), context, onError: (_, _) {});
      }
    }
  }

  void _sync() {
    final app = _app;
    if (app == null) return;
    if (app.player.current == null) {
      if (app.panel.isOpen) app.panel.close();
      app.focus.exit();
    }
    if (mounted) _preload();
    _drivePanel();
  }

  void _drivePanel() {
    final app = _app;
    if (app == null) return;
    final target = _wantOpen ? 1.0 : 0.0;
    final v = _focusAnim.value;
    if (target == 1 && ((app.focus.isOn && v < 1) || (v > 0 && v < 1))) return;
    if (_anim.isAnimating) {
      if ((_anim.status == AnimationStatus.forward) == _wantOpen) return;
    } else if ((_anim.value - target).abs() < 1e-6) {
      return;
    }
    final reduce = _reduce;
    if (_wantOpen) {
      _anim.animateTo(
        1,
        duration: (reduce ? FocusGeo.reduced : FocusGeo.panelOpen * app.studio.timeFactor) * (1 - _anim.value),
        curve: reduce ? Curves.linear : Curves.easeOutCubic,
      );
    } else {
      _anim.animateBack(
        0,
        duration: (reduce ? FocusGeo.reduced : FocusGeo.panelClose * app.studio.timeFactor) * _anim.value,
        curve: reduce ? Curves.linear : Curves.easeInCubic,
      );
    }
  }

  void _syncFocus() {
    final app = _app;
    if (app == null) return;
    final on = app.focus.isOn;
    if (on && app.player.current == null) {
      app.focus.exit();
      return;
    }
    _driveFocus(on);
    _updateFocusControls();
  }

  void _driveFocus(bool on) {
    final reduce = _reduce;
    final enter = reduce ? FocusGeo.reduced : FocusGeo.enter * (_app?.studio.timeFactor ?? 1);
    final exit = reduce ? FocusGeo.reduced : FocusGeo.exit * (_app?.studio.timeFactor ?? 1);
    _focusAnim
      ..duration = enter
      ..reverseDuration = exit;
    if (on) {
      if (_chromeOffstage) setState(() => _chromeOffstage = false);
      _focusAnim.animateTo(1, duration: enter * (1 - _focusAnim.value));
    } else {
      _exitFocus(exit);
    }
  }

  // Offstage and TickerMode come off first; the reverse starts a frame later.
  void _exitFocus(Duration exit) {
    void run() {
      _focusAnim.animateBack(0, duration: exit * _focusAnim.value);
    }

    if (_chromeOffstage) {
      setState(() => _chromeOffstage = false);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !(_app?.focus.isOn ?? false)) run();
      });
    } else {
      run();
    }
  }

  void _onFocusStatus(AnimationStatus status) {
    if (!mounted) return;
    if (status == AnimationStatus.completed &&
        _focusAnim.value == 1 &&
        (_app?.focus.isOn ?? false)) {
      if (!_chromeOffstage) setState(() => _chromeOffstage = true);
      _drivePanel();
      _updateFocusControls();
    }
    if (status == AnimationStatus.dismissed) {
      if (_chromeOffstage) setState(() => _chromeOffstage = false);
      _drivePanel();
    }
  }

  (double, Widget)? _barCache;

  Widget _bar(AppServices app, double width) {
    final hit = _barCache;
    if (hit != null && hit.$1 == width) return hit.$2;
    final w = RepaintBoundary(child: FloatingPlayer(width: width));
    _barCache = (width, w);
    return w;
  }

  void _onSilentOffer(UpdateOffer offer) {
    if (_offered == offer.version.label) return;
    _offered = offer.version.label;
    final app = _app;
    if (app == null) return;
    app.messages.show(
      'Version ${offer.version.label} is available',
      action: 'Update',
      onAction: () {
        app.messages.dismiss();
        if (!mounted) return;
        showUpdateDialog(context);
      },
    );
  }

  @override
  void dispose() {
    _focusAnim.removeStatusListener(_onFocusStatus);
    _focusIdle?.cancel();
    _app?.panel.removeListener(_onPanelChanged);
    _app?.player.removeListener(_sync);
    _app?.focus.removeListener(_syncFocus);
    _app?.lyrics.removeListener(_onLyricsChanged);
    _app?.reduceMotion.removeListener(_onReduce);
    _app?.studio.removeListener(_updateFocusControls);
    _app?.updates.onSilentOffer = null;
    _anim.dispose();
    _focusAnim.dispose();
    _focusHide.dispose();
    _lyricsAnim.dispose();
    _scene?.dispose();
    super.dispose();
  }

  void _settleChrome() {
    final on = _app?.focus.isOn ?? false;
    if (on && _focusAnim.value == 1 && !_focusAnim.isAnimating && !_chromeOffstage) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_chromeOffstage && (_app?.focus.isOn ?? false) && _focusAnim.value == 1) {
          setState(() => _chromeOffstage = true);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final reduce = _reduce;
    _settleChrome();
    final glowAnim = reduce ? _focusAnim : _glowFade;
    final content = RepaintBoundary(child: ClipRect(child: widget.child));
    return WindowFrame(
      scene: _scene,
      glow: glowAnim,
      child: _focusActivity(CoverSceneHost(
        scene: _scene!,
        child: FocusMotion(
          focus: _focusAnim,
          panel: _anim,
          reduced: reduce,
          chromeOffstage: _chromeOffstage,
          child: PanelScope(
            animation: _anim,
            child: LayoutBuilder(
              builder: (context, box) {
                final size = box.biggest;
                final normalW = PlayerGeo.width(size.width);
                final panelW = FocusLayout.of(size, panelT: 1).capWidth;
                final restCap = FocusLayout.restCapsule(size, normalW);
                final restRect = CoverBackground.coverRect(size);
                return ListenableBuilder(
                  listenable: app.nav,
                  builder: (context, _) {
                    final maxCol = app.nav.route is TrackRoute ? Dp.trackColumn : Dp.column;
                    return AnimatedBuilder(
                      animation: Listenable.merge([
                        _anim, _focusAnim, _focusHide, _lyricsAnim,
                        app.focus, app.lyrics, app.studio,
                      ]),
                      builder: (context, _) {
                        final g = PanelGeo(size, _anim.value, maxColumn: maxCol);
                        final shown = _anim.value > 0;
                        final listOpen = shown || _anim.status == AnimationStatus.forward;
                        final listInner = g.listInner(open: listOpen);
                        final listRest = g.listRestLeft(listInner);
                        final lay = FocusLayout.of(size, panelT: _anim.value);
                        final v = _focusAnim.value;
                        final heroT = reduce ? v : _heroFade.value;
                        final glowT = glowAnim.value;
                        final inFocus = v > 0;
                        // From the first frame of enter the cover layer sits above
                        // the chrome, and stays there until the exit has finished.
                        final raised = inFocus || app.focus.isOn;
                        final barT = reduce ? (inFocus ? 1.0 : 0.0) : heroT;
                        // Lay out controls once at the destination width. Only the
                        // player's centre travels with the opening panel.
                        final barW = app.focus.isOn && _wantOpen ? panelW : normalW;
                        final hidden = Curves.easeInOutCubic.transform(_focusHide.value) * v;
                        final normalCoverRect = reduce
                            ? lay.cover
                            : Rect.lerp(restRect, lay.cover, heroT)!.shift(
                                Offset(0, (size.height / 2 - lay.cover.center.dy) * hidden),
                              );
                        final restRadius =
                            restRect.width * (1 - 2 * CoverArt.inset) * CoverArt.corner;
                        final coverRadius = reduce
                            ? FocusGeo.radius
                            : restRadius + (FocusGeo.radius - restRadius) * heroT;
                        final normalCapPos = Offset.lerp(restCap.topLeft, lay.capsule.topLeft, barT)!;
                        final lyricsT = _lyricsAnim.value * v;
                        final lyricsBarTop = size.height - Dp.playerH - Dp.playerBottom;
                        final lyricsLayout = lyricsT > 0
                            ? FocusLyricsLayout(
                                size,
                                bottom: lyricsBarTop - 16 +
                                    hidden * (Dp.playerH + Dp.playerBottom - 12),
                                maxCover: lay.side,
                              )
                            : null;
                        final coverRect = lyricsLayout == null
                            ? normalCoverRect
                            : Rect.lerp(normalCoverRect, lyricsLayout.cover, lyricsT)!;
                        final capPos = Offset(
                          (size.width + (lay.leftWidth - size.width) * barT - barW) / 2,
                          normalCapPos.dy + (lyricsBarTop - normalCapPos.dy) * lyricsT,
                        );
                        final sidesOpacity = app.studio['sides']==0 || app.lyrics.isOpen && _focusAnim.isAnimating
                            ? 0.0
                            : (1 - hidden) * (1 - _lyricsAnim.value) * (1 - _anim.value);

                        Widget chrome = Column(
                          children: [
                            const RepaintBoundary(child: TopBar()),
                            Expanded(
                              child: Stack(
                                children: [
                                  Positioned(
                                    key: const ValueKey('list-column'),
                                    left: listRest - Dp.hPad,
                                    width: listInner + 2 * Dp.hPad,
                                    top: 0,
                                    bottom: Dp.contentBottom,
                                    child: Transform.translate(
                                      offset: Offset(g.listLeft(listInner) - listRest, 0),
                                      child: content,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );
                        final hideChrome = _chromeOffstage ||
                            (app.focus.isOn && _focusAnim.value >= 1 - 1e-6);
                        chrome = Offstage(
                          offstage: hideChrome,
                          child: TickerMode(enabled: !hideChrome, child: chrome),
                        );
                        chrome = IgnorePointer(
                          key: const ValueKey('chrome'),
                          ignoring: raised,
                          child: ExcludeFocus(excluding: raised, child: chrome),
                        );

                        final buttons = Positioned(
                          key: const ValueKey('window-buttons'),
                          right: 0,
                          top: 0,
                          height: Dp.topBar,
                          child: IgnorePointer(
                            ignoring: raised,
                            child: Opacity(
                              opacity: reduce
                                  ? (raised ? 0.0 : 1.0)
                                  : 1 -
                                      FocusGeo.brandInterval.transform(
                                        _focusAnim.value.clamp(0.0, 1.0),
                                      ),
                              child: const WindowButtons(height: Dp.topBar),
                            ),
                          ),
                        );

                        final scene = _scene!;
                        final hero = Positioned.fromRect(
                          key: const ValueKey('focus-art'),
                          rect: coverRect,
                          child: IgnorePointer(
                            ignoring: !inFocus,
                            child: FocusCover(
                              player: app.player,
                              side: coverRect.width,
                              radius: coverRadius,
                              glowOpacity: glowT,
                              sharp: heroT,
                              sides: inFocus && lay.sidesFit ? sidesOpacity : 0,
                              blur: reduce ? null : CoverBlur(scene: scene),
                              onTap: app.focus.toggle,
                            ),
                          ),
                        );
                        // With less motion the blur does not travel: it fades out
                        // where it rests while the sharp cover fades in.
                        final restBlur = Positioned.fromRect(
                          key: const ValueKey('rest-blur'),
                          rect: restRect,
                          child: IgnorePointer(
                            child: Opacity(
                              opacity: 1 - v,
                              child: CoverBlur(scene: scene),
                            ),
                          ),
                        );
                        final sides = inFocus && !shown && lay.sidesFit && sidesOpacity > 0
                            ? [
                                for (final left in [true, false])
                                  Positioned.fromRect(
                                    key: ValueKey(left ? 'focus-prev' : 'focus-next'),
                                    rect: FocusLayout.sideRect(coverRect, left: left),
                                    child: IgnorePointer(
                                      ignoring: hidden > 0 || lyricsT > 0 || v < 1,
                                      child: Opacity(
                                        opacity: sidesOpacity,
                                        child: FocusSide(
                                          player: app.player,
                                          previous: left,
                                        ),
                                      ),
                                    ),
                                  ),
                              ]
                            : const <Widget>[];
                        final showRestBlur = reduce && v < 1;
                        final showHero = !reduce || inFocus;

                        final capsule = Positioned(
                          key: const ValueKey('capsule'),
                          left: capPos.dx,
                          top: capPos.dy + (reduce ? 0 : 34 * hidden),
                          width: barW,
                          height: Dp.playerH,
                          child: IgnorePointer(
                            ignoring: hidden == 1,
                            child: ExcludeFocus(
                              excluding: hidden == 1,
                              child: Opacity(
                                opacity: (1 - hidden) * (reduce && inFocus ? v : 1),
                                child: Focus(
                                  canRequestFocus: false,
                                  onFocusChange: (focused) {
                                    _barHasFocus = focused;
                                    if (app.focus.isOn) _updateFocusControls();
                                  },
                                  child: MouseRegion(
                                    onEnter: (_) {
                                      _pointerOverBar = true;
                                      if (app.focus.isOn) _updateFocusControls();
                                    },
                                    onExit: (_) {
                                      _pointerOverBar = false;
                                      if (app.focus.isOn) _updateFocusControls();
                                    },
                                    child: _bar(app, barW),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                        final capsuleGhost = reduce && inFocus && v < 1
                            ? Positioned(
                                key: const ValueKey('capsule-ghost'),
                                left: restCap.left,
                                top: restCap.top,
                                width: normalW,
                                height: Dp.playerH,
                                child: IgnorePointer(
                                  child: Opacity(
                                    opacity: 1 - v,
                                    child: FloatingPlayer(width: normalW),
                                  ),
                                ),
                              )
                            : null;

                        final panelFocus = reduce ? v : Curves.easeInOutCubic.transform(v);
                        final scrimOpacity = _anim.value *
                            ((g.overlay ? 1 - panelFocus : 0) + (lay.overlay ? panelFocus : 0));
                        Widget? panelLayer;
                        if (shown) {
                          panelLayer = Positioned(
                            key: const ValueKey('panel'),
                            left: g.panelOpenLeft,
                            top: g.panelTop,
                            width: g.panelWidth,
                            height: g.panelBottom - g.panelTop,
                            child: Transform.translate(
                              offset: Offset(g.panelLeft - g.panelOpenLeft, 0),
                              child: RepaintBoundary(
                                child: TrackPanelView(
                                  narrow: size.width <= Dp.panelBreakpoint,
                                  focusProgress: panelFocus,
                                ),
                              ),
                            ),
                          );
                        }

                        final lyrics = _shownLyrics;
                        return Stack(
                          children: [
                            if (!raised && showRestBlur) restBlur,
                            if (!raised && showHero) hero,
                            if (inFocus)
                              const Positioned.fill(
                                key: ValueKey('focus-drag'),
                                child: DragZone(doubleTap: false),
                              ),
                            chrome,
                            if (scrimOpacity > 0)
                              Positioned(
                                key: const ValueKey('panel-scrim'),
                                left: 0,
                                right: 0,
                                top: Dp.topBar * (1 - panelFocus),
                                bottom: 0,
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: app.panel.close,
                                  child: Opacity(
                                    opacity: scrimOpacity,
                                    child: ColoredBox(
                                      color: Color.lerp(
                                        AgColors.of(context).panelScrim,
                                        FocusGeo.overlayScrim,
                                        panelFocus,
                                      )!,
                                    ),
                                  ),
                                ),
                              ),
                            if (raised && showRestBlur) restBlur,
                            if(inFocus && app.studio['shade']>0)
                              Positioned.fill(child:IgnorePointer(child:ColoredBox(color:Colors.black.withValues(alpha:v*app.studio['shade']/100)))),
                            ...sides,
                            if(inFocus && app.studio['visual']!=0)
                              Positioned.fill(key:const ValueKey('glow-visualizer'),child:Opacity(opacity:v,child:GlowVisualizer(cover:coverRect))),
                            if (raised && showHero) hero,
                            if (lyricsLayout != null && lyrics != null)
                              Positioned.fromRect(
                                key: const ValueKey('focus-lyrics'),
                                rect: lyricsLayout.text,
                                child: IgnorePointer(
                                  ignoring: !app.lyrics.isOpen,
                                  child: ExcludeFocus(
                                    excluding: !app.lyrics.isOpen,
                                    child: Opacity(
                                      opacity: lyricsT,
                                      child: RepaintBoundary(
                                        child: AnimatedSwitcher(
                                          duration: reduce ? Duration.zero : FocusGeo.textSwap * app.studio.timeFactor,
                                          child: FocusLyrics(
                                            key: ObjectKey(lyrics),
                                            lyrics: lyrics,
                                            player: app.player,
                                            reduceMotion: reduce,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ?capsuleGhost,
                            capsule,
                            ?panelLayer,
                            if(inFocus && !shown && hidden<1)
                              Positioned(key:const ValueKey('focus-tools'),top:6,left:0,right:0,
                                child:Center(child:IgnorePointer(ignoring:!app.focus.isOn,
                                  child:Opacity(opacity:v*(1-hidden),child:Focus(
                                    canRequestFocus:false,
                                    onFocusChange:(focused){
                                      _toolsFocused=focused;
                                      _updateFocusControls();
                                    },
                                    child:MouseRegion(
                                      onEnter:(_){_overTools=true; _updateFocusControls();},
                                      onExit:(_){_overTools=false; _updateFocusControls();},
                                      child:const FocusTools(),
                                    ),
                                  ))))),
                            buttons,
                            const SnackbarHost(key: ValueKey('snackbar')),
                            if (app.focus.isOn && hidden == 1)
                              const Positioned.fill(
                                child: MouseRegion(
                                  cursor: SystemMouseCursors.none,
                                  hitTestBehavior: HitTestBehavior.translucent,
                                ),
                              ),
                          ],
                        );
                      },
                    );
                  },
                );
              },
            ),
          ),
        ),
      )),
    );
  }

  Widget _focusActivity(Widget child) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerHover: _onFocusPointer,
    onPointerDown: _onFocusPointer,
    onPointerMove: _onFocusPointer,
    onPointerSignal: _onFocusPointer,
    child: child,
  );
}
