import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/client_id_provider.dart';
import '../core/diag_log.dart';
import '../core/errors.dart';
import '../core/json_store.dart';
import '../core/lyrics.dart';
import '../core/models.dart';
import '../core/sc_api.dart';
import '../core/storage.dart';
import '../core/web_session.dart';
import '../platform/taskbar_buttons.dart';
import '../platform/window_service.dart';
import '../platform/desktop_lyrics.dart';
import '../player/audio_backend.dart';
import '../player/media_controls.dart';
import '../player/player_controller.dart';
import '../ui/cover_scene.dart' show WaveformCache;
import '../ui/tray_popup.dart';
import '../ui/widgets/art_image.dart';
import 'library_controller.dart';
import 'music_services.dart';
import 'lyrics_controller.dart';
import 'update_controller.dart';
import 'session_controller.dart';
import 'track_details.dart';
import 'ui_state.dart';
import 'studio.dart';

class AppServices {
  AppServices({
    required this.session,
    required this.library,
    required this.player,
    required this.details,
    required this.theme,
    required this.window,
    this.web,
    this.tray,
    this.prefs,
    this.onLogout,
    this.waveforms,
    this.waveformUrlOf,
    this.taskbarButtons = false,
    this.taskbarApply,
    LyricsRepository? lyricsRepository,
    UpdateController? updates,
  }) : lyrics = LyricsController(lyricsRepository),
       updates = updates ??
            UpdateController(
              player: player,
              window: window,
              prefs: prefs,
            );

  final SessionController session;
  final LibraryController library;
  final PlayerController player;
  final TrackDetailsController details;
  final ThemeController theme;
  final WindowService window;
  final WebSession? web;
  final TrayService? tray;

  // Previous / play-pause / next in the taskbar thumbnail preview.
  final bool taskbarButtons;
  final SetTaskbarButtons? taskbarApply;
  late final TaskbarButtons? taskbar = taskbarButtons
      ? TaskbarButtons(
          onPrevious: () => unawaited(player.previous()),
          onToggle: () => unawaited(player.togglePlay()),
          onNext: () => unawaited(player.next()),
          apply: taskbarApply,
        )
      : null;
  final SharedPreferences? prefs;
  final Future<void> Function()? onLogout;

  final WaveformCache? waveforms;

  final Future<String?> Function(Track track)? waveformUrlOf;
  late final Studio studio = Studio(prefs);
  late final AppNav nav = AppNav(onSearch: library.collection.search);
  late final startHome = BoolPref(prefs,'start_home',fallback:false);
  final TrackPanel panel = TrackPanel();
  final FocusMode focus = FocusMode();
  final LyricsController lyrics;
  late final desktopLyrics = DesktopLyrics(player, lyrics, studio);
  late final TintController tint = TintController(prefs);
  late final UiScaleController uiScale = UiScaleController(prefs);
  late final BoolPref translucentWindow = BoolPref(prefs, 'translucent_window');
  late final PulseController pulse = PulseController(prefs);
  late final ReduceMotion reduceMotion = ReduceMotion(prefs);
  final Messages messages = Messages();
  bool switching=false;
  Future<void> switchSource(bool files,{bool startup=false})async{
    if(switching||files==library.local)return;
    switching=true;
    try{
      if(!startup){
        await player.save();
        await player.stop(preserve:true);
        await library.collection.saved;
      }
      panel.close();
      focus.exit();
      messages.dismiss();
      library.reset();
      library.sources.value=files?MusicSource.files:MusicSource.soundCloud;
      player.selectSource(local: files);
      nav.reset(home:files||startHome.value);
      if(files){
        nav.go(const BrowseRoute(Destination.files));
        await library.openFiles();
      }else if(session.state==SessionState.ready&&session.user!=null){
        await library.open(session.user!.id);
      }else{
        unawaited(session.start());
      }
      await prefs?.setBool('local_source',files);
      await player.restore();
    }finally{switching=false;}
  }

  final UpdateController updates;

  void toggleLyrics() {
    if (lyrics.isOpen) {
      lyrics.close();
    } else if (lyrics.lyrics != null) {
      panel.close();
      focus.enter();
      lyrics.open();
    }
  }

  Future<void> logout() async {
    await player.stop();
    messages.dismiss();
    library.reset(clearCache: true);
    nav.reset(home:startHome.value);
    panel.close();
    focus.exit();
    await onLogout?.call();
    await session.logout();
  }

  void wire() {
    if (Platform.isWindows) desktopLyrics.connect();
    lyrics.localLyrics=library.sources.files.lyrics;
    if(startHome.value) nav.reset(home:true);
    player.onStarted = (track)=>library.collection.listen(track);
    library.collection.addListener(() {
      if (library.collection.failed) {
        messages.show(library.collection.ready
            ? 'Could not save collection'
            : 'Could not open collection. Local changes are paused.');
      }
    });
    details.onResolved = (track) {
      if(track.isLocal!=library.local)return;
      final stored = library.remember(track);
      player.adopt(stored);
    };
    void warmOpen() {
      if (focus.isOn || panel.isOpen) {
        final t = player.current;
        if (t != null) unawaited(details.ensureFull(t));
      }
      final route = nav.route;
      if (route is TrackRoute) unawaited(details.ensureFull(route.track));
    }

    void syncLyrics() => lyrics.sync(player.current);
    focus.addListener(() {
      if (!focus.isOn) lyrics.close();
    });
    player.addListener(syncLyrics);
    panel.addListener(() {
      if (panel.isOpen) lyrics.close();
    });
    syncLyrics();
    focus.addListener(warmOpen);
    panel.addListener(warmOpen);
    player.addListener(warmOpen);
    nav.addListener(warmOpen);
    var lastState = session.state;
    int? lastUser;
    session.addListener(() {
      if(library.local)return;
      final state = session.state;
      final uid = session.user?.id;
      if (state == SessionState.ready && uid != null &&
          (uid != lastUser || library.userId != uid)) {
        if (library.userId != null && library.userId != uid) {
          messages.dismiss();
          nav.reset(home:startHome.value);
          library.reset();
        }
        lastUser = uid;
        library.open(uid);
      }
      if (state == SessionState.ready &&
          lastState != SessionState.ready &&
          uid == null) {
        library.openCached().then((id) {
          if (id == null && library.userId == null &&
              session.state == SessionState.ready && session.user == null) {
            library.markOffline();
          }
        });
      }
      lastState = state;
    });
    bool russian() => (studio.locale ?? WidgetsBinding.instance.platformDispatcher.locale).languageCode == 'ru';
    final t = tray;
    if (t != null) {
      t.onPopup = TrayPopup(this).handle;
      void sync() {
        final cur = player.current;
        t.update(
          russian: russian(),
          playing: player.playing,
          hasTrack: cur != null,
          title: cur?.title ?? '',
          artist: cur?.artistName ?? '',
        );
      }

      player.addListener(sync);
      studio.addListener(sync);
      sync();
      t.onAction = (a) {
        switch (a) {
          case 'toggle':
            player.togglePlay();
          case 'next':
            player.next();
          case 'show':
            window.showWindow();
          case 'quit':
            window.quit();
        }
      };
    }
    final tb = taskbar;
    if (tb != null) {
      void sync() => unawaited(
          tb.update(playing: player.playing, hasTrack: player.current != null, russian: russian()));
      player.addListener(sync);
      studio.addListener(sync);
      sync();
      window.onVisible = () => unawaited(tb.reapply());
      if (Platform.isWindows) {
        // The taskbar button may not exist yet right after start; Windows
        // ignores thumbnail buttons added before it does.
        for (final s in const [1, 4]) {
          Timer(Duration(seconds: s), () => unawaited(tb.reapply()));
        }
      }
    }
    window.onFocus = () {
      if (session.state == SessionState.ready) {
        unawaited(library.refreshOnFocus());
      }
    };
    window.onShown = () {
      if(!library.local)unawaited(session.renewFromWeb('window shown', throttled: true));
    };
    window.active.addListener(() {
      if (!window.active.value) unawaited(player.save());
    });
    window.beforeQuit = () async {
      desktopLyrics.set(false);
      await library.collection.saved;
      await library.sources.files.saved;
      await player.save();
      await player.pause();
      await player.shutdown();
    };
    if (Platform.isWindows) {
      updates.recoverFailedApply();
      updates.logStartup();
      unawaited(() async {
        if (!await updates.migrateToInstaller()) await updates.checkSilent();
      }());
    }
  }

  static Future<AppServices> create(SharedPreferences prefs) async {
    const secure = SecureKeyValueStore();
    final tokens = TokenStore(secure);
    final client = http.Client();
    final dir = await getApplicationSupportDirectory();
    final store = FileJsonStore(Directory('${dir.path}${Platform.pathSeparator}data'));
    ArtCache.dir = Directory('${dir.path}${Platform.pathSeparator}art');
    final waveformUrls = <int, Future<String?>>{};
    final web = WebSession();
    await web.init();
    final api = ScApi(
      client: client,
      clientId: ClientIdProvider(client: client, store: secure),
      readToken: tokens.read,
      webWriter: Platform.isWindows ? web : null,
      readBotCookie: Platform.isWindows ? web.readBotCookie : null,
    );

    final session = SessionController(
      api: api,
      tokens: tokens,
      store: store,
      web: web,
      warmBotCheck: Platform.isWindows ? web.warmUp : null,
      webToken: Platform.isWindows ? web.loadSiteToken : null,
    );
    late final AppServices services;
    void message(String text) => services.messages.show(text);
    final library = LibraryController(
      api: api,
      store: store,
      onAuthProblem: session.reportAuthProblem,
      onError: (e) => message(friendlyError(e)),
    );
    library.sort = SortPrefs.read(prefs);
    ArtCache.localImage=library.sources.files.image;
    final player = PlayerController(
      backend: MediaKitBackend(),
      resolveStream: library.sources.resolve,
      mediaControls: MediaControls(),
      onAuthProblem: session.reportAuthProblem,
      unavailableOf: library.unavailableOf,
      onUnavailable: library.markUnavailable,
      onMessage: message,
      store: store,
    );
    final details = TrackDetailsController(
        api: api, onAuthProblem: session.reportAuthProblem);
    final window = WindowService();
    services = AppServices(
      session: session,
      library: library,
      player: player,
      details: details,
      theme: ThemeController(prefs, ThemeController.read(prefs)),
      window: window,
      web: web,
      tray: TrayService(),
      taskbarButtons: Platform.isWindows,
      prefs: prefs,
      lyricsRepository: LyricsRepository(
        client,
        store: FileJsonStore(Directory('${dir.path}${Platform.pathSeparator}lyrics')),
      ),
      updates: UpdateController(
        player: player,
        window: window,
        prefs: prefs,
        client: client,
      ),
      waveforms: WaveformCache((uri) async {
        try {
          final r = await client.get(uri).timeout(const Duration(seconds: 10));
          if (r.statusCode == 200) return r.body;
          DiagLog.write('waveform GET ${uri.host} -> ${r.statusCode}');
        } catch (e) {
          DiagLog.write('waveform GET ${uri.host} -> ${e.runtimeType}');
        }
        return null;
      }),
      waveformUrlOf: (t) {
        if(t.isLocal)return Future.value();
        final known = library.trackById(t.id)?.waveformUrl;
        if (known != null) return Future.value(known);
        return waveformUrls[t.id] ??= api
            .track(t.id)
            .then((x) => x.waveformUrl, onError: (Object _) => null);
      },
      onLogout: () async {
        await store.delete(PlayerController.stateName);
        try {
          await ArtCache.dir?.delete(recursive: true);
        } catch (_) {}
      },
    );
    services.wire();
    return services;
  }
}

class AppScope extends InheritedWidget {
  const AppScope({super.key, required this.services, required super.child});

  final AppServices services;

  static AppServices of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.services;

  static AppServices? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()?.services;

  @override
  bool updateShouldNotify(AppScope oldWidget) => services != oldWidget.services;
}

// A tap on a list row plays it at once; the row that is already the current
// track is resumed, never restarted.
void playRow(AppServices app, List<Track> tracks, int index) {
  if (app.player.current?.id == tracks[index].id) {
    app.player.play();
    return;
  }
  app.player.playTracks(tracks, start: index);
}

// Double-clicking a track row: the first click already made it current, so
// open Focus for it without restarting it or waiting for the blur.
void openFocusFor(BuildContext context, Track track) {
  final app = AppScope.maybeOf(context);
  if (app == null || app.player.current?.id != track.id) return;
  app.focus.enter();
}

extension TrackListX on List<Track> {
  int indexOfId(int id) => indexWhere((t) => t.id == id);
}
