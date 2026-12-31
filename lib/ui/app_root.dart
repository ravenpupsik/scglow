import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../app/app_services.dart';
import '../app/session_controller.dart';
import '../app/ui_state.dart';
import 'motion.dart';
import 'experience.dart';
import 'screens/likes_screen.dart';
import 'screens/discovery.dart';
import 'screens/login_screen.dart';
import 'screens/playlists_screen.dart';
import 'screens/queue_screen.dart';
import 'screens/track_screen.dart';
import 'settings.dart';
import 'sleep_dialog.dart';
import 'shell.dart';
import 'theme/tokens.dart';

class ScglowApp extends StatelessWidget {
  const ScglowApp({super.key, required this.services, this.home});

  final AppServices services;

  final Widget? home;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      services: services,
      child: ListenableBuilder(
        listenable: Listenable.merge([services.theme, services.studio]),
        builder: (context, _) => MaterialApp(
          locale: services.studio.locale,
          supportedLocales: const [Locale('en'), Locale('ru')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          title: 'scglow',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(AgColors.light.styled(services.studio)),
          darkTheme: buildTheme(AgColors.night.styled(services.studio)),
          themeMode: services.theme.value,
          builder: (context, child) {
            services.reduceMotion.applySystem(MediaQuery.disableAnimationsOf(context));
            return ValueListenableBuilder<UiScale>(
              valueListenable: services.uiScale,
              child: MotionScope(notifier: services.reduceMotion, child: child!),
              builder: (context, scale, navigator) {
                // Scale the navigator and its overlays together, including hit tests.
                final media = MediaQuery.of(context);
                final size = media.size / scale.factor;
                return FittedBox(
                  fit: BoxFit.fill,
                  child: SizedBox.fromSize(
                    size: size,
                    child: MediaQuery(
                      data: media.copyWith(
                        size: size,
                        devicePixelRatio: media.devicePixelRatio * scale.factor,
                      ),
                      child: navigator!,
                    ),
                  ),
                );
              },
            );
          },
          themeAnimationDuration: Duration.zero,
          home: Material(
            type: MaterialType.transparency,
            child: home ?? const _Root(),
          ),
        ),
      ),
    );
  }
}

class _Root extends StatelessWidget {
  const _Root();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([app.session,app.library.sources]),
      builder: (context, _) => app.library.local?const _Main(key:ValueKey('files')):switch (app.session.state) {
        SessionState.loading => const WindowFrame(
            child: Column(children: [LoginBar()])),
        SessionState.signedOut => const LoginScreen(kind: LoginKind.signIn),
        SessionState.expired => const LoginScreen(kind: LoginKind.expired),
        SessionState.changed => const LoginScreen(kind: LoginKind.changed),
        SessionState.ready => const _Main(),
      },
    );
  }
}

class _Main extends StatelessWidget {
  const _Main({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return _Shortcuts(
      child: AppShell(
        child: ListenableBuilder(
          listenable: Listenable.merge([app.nav, app.nav.query]),
          builder: (context, _) => contentFor(app.nav),
        ),
      ),
    );
  }
}

Widget contentFor(AppNav nav) {
  final q = nav.query.value;
  if (q.trim().isNotEmpty) return LikesScreen(query: q);
  return switch (nav.route) {
    BrowseRoute r => Discovery(key:ObjectKey(r),route:r),
    LikesRoute() => const LikesScreen(),
    PlaylistsRoute() => const PlaylistsScreen(),
    PlaylistRoute(:final playlistId) =>
      PlaylistScreen(key: ValueKey(playlistId), playlistId: playlistId),
    QueueRoute() => const QueueScreen(),
    TrackRoute(:final track) => TrackScreen(track: track),
  };
}

class _Shortcuts extends StatefulWidget {
  const _Shortcuts({required this.child});

  final Widget child;

  @override
  State<_Shortcuts> createState() => _ShortcutsState();
}

class _ShortcutsState extends State<_Shortcuts> {
  static const seekStep = Duration(seconds: 5);

  final _node = FocusNode(debugLabel: 'app keys');
  AppServices? _app;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final app = AppScope.of(context);
    if (app == _app) return;
    _app?.focus.removeListener(_onFocusMode);
    _app = app;
    app.focus.addListener(_onFocusMode);
  }

  // Focus mode hides the search field, so its keys come back to the app.
  void _onFocusMode() {
    if (_app?.focus.isOn ?? false) _node.requestFocus();
  }

  @override
  void dispose() {
    _app?.focus.removeListener(_onFocusMode);
    _node.dispose();
    super.dispose();
  }

  void _seek(AppServices app, Duration by) {
    final p = app.player;
    final t = p.current;
    if (t == null) return;
    var to = p.position.value + by;
    if (to < Duration.zero) to = Duration.zero;
    p.seek(to);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Listener(
      onPointerDown: (e) {
        if (e.buttons == kForwardMouseButton) app.nav.forward();
        if (e.buttons == kBackMouseButton) app.nav.back();
      },
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.keyT, control: true, shift: true, includeRepeats: false): () => showSleepTimer(context),
          const SingleActivator(LogicalKeyboardKey.keyK, control:true,includeRepeats:false):()=>showCommands(context),
          const SingleActivator(LogicalKeyboardKey.keyM, control:true,includeRepeats:false):()=>saveMoment(context),
          const SingleActivator(LogicalKeyboardKey.keyM, control:true,shift:true,includeRepeats:false):()=>showMoments(context),
          const SingleActivator(LogicalKeyboardKey.keyL,control:true,shift:true,includeRepeats:false):()=>app.desktopLyrics.set(!app.desktopLyrics.value),
          const SingleActivator(LogicalKeyboardKey.comma, control: true): () => showSettings(context),
          const SingleActivator(LogicalKeyboardKey.arrowLeft,alt:true): app.nav.back,
          const SingleActivator(LogicalKeyboardKey.arrowRight,alt:true): app.nav.forward,
          const SingleActivator(LogicalKeyboardKey.keyF, control: true): () =>
              SearchFocus.node?.requestFocus(),
          const SingleActivator(LogicalKeyboardKey.f5): app.library.refresh,
          const SingleActivator(LogicalKeyboardKey.keyR, control: true):
              app.library.refresh,
          // Escape dismisses a panel before leaving Focus.
          const SingleActivator(LogicalKeyboardKey.escape): () {
            if (app.panel.isOpen) {
              app.panel.close();
            } else if (app.lyrics.isOpen) {
              app.lyrics.close();
            } else {
              app.focus.exit();
            }
          },
        },
        child: Focus(
          focusNode: _node,
          autofocus: true,
          onKeyEvent: (node, e) {
            // Only when nothing else (a text field, a focused button) has focus.
            if (FocusManager.instance.primaryFocus != node) {
              return KeyEventResult.ignored;
            }
            final down = e is KeyDownEvent;
            final key = e.logicalKey;
            final keys = HardwareKeyboard.instance;
            if (keys.isAltPressed || keys.isControlPressed || keys.isMetaPressed) {
              return KeyEventResult.ignored;
            }
            if ((down || e is KeyRepeatEvent) &&
                (key == LogicalKeyboardKey.arrowUp || key == LogicalKeyboardKey.arrowDown)) {
              final player = app.player;
              player.setVolume((player.muted ? 0.0 : player.volume) +
                  (key == LogicalKeyboardKey.arrowUp ? 5 : -5));
              return KeyEventResult.handled;
            }
            if (down && key == LogicalKeyboardKey.space) {
              app.player.togglePlay();
              return KeyEventResult.handled;
            }
            if ((down || e is KeyRepeatEvent) &&
                (key == LogicalKeyboardKey.arrowLeft ||
                    key == LogicalKeyboardKey.arrowRight)) {
              _seek(app, key == LogicalKeyboardKey.arrowLeft ? -seekStep : seekStep);
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: widget.child,
        ),
      ),
    );
  }
}
