import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/app_services.dart';
import '../app/search_index.dart';
import '../app/ui_state.dart';
import '../core/models.dart';
import '../player/play_queue.dart';
import 'format.dart';
import 'motion.dart';
import 'music_services.dart';
import 'organize.dart';
import 'settings.dart';
import 'sleep_dialog.dart';
import 'listening_stats.dart';
import 'strings.dart';
import 'theme/tokens.dart';
import 'widgets/art_image.dart';

void saveMoment(BuildContext context) {
  final a = AppScope.of(context);
  final track = a.player.current;
  if (track == null || a.player.loading || !a.library.collection.ready) {
    a.messages.show('Play a track first');
    return;
  }
  final at = a.player.position.value;
  if (a.library.collection.bookmark(track, at)) {
    a.messages.show(
      '${context.tr("Moment saved")}  ·  ${formatDuration(at)}',
      action: 'Favorite moments',
      onAction: () {
        if (context.mounted) showMoments(context);
      },
    );
  } else {
    a.messages.show('Moment already saved');
  }
}

Future<void> showMoments(BuildContext context) async {
  final a = AppScope.of(context);
  final col = a.library.collection;
  final p = a.player;
  await glassDialog<void>(
    context,
    'Favorite moments',
    (ctx) => ListenableBuilder(
      listenable: Listenable.merge([col, p]),
      builder: (ctx, _) {
        final c = AgColors.of(ctx);
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (p.current != null && col.ready)
              TextButton.icon(
                onPressed: p.loading ? null : () => saveMoment(context),
                icon: const Icon(Icons.bookmark_add_outlined),
                label: ValueListenableBuilder(
                  valueListenable: p.position,
                  builder: (ctx, v, _) =>
                      Text('${ctx.tr("Save moment")}  ·  ${formatDuration(v)}'),
                ),
              ),
            if (col.moments.isEmpty)
              Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                  ctx.tr(
                    'Press Ctrl+M while listening to bookmark the current position.',
                  ),
                  textAlign: TextAlign.center,
                  style: AgType.ui(14, c.ink2),
                ),
              )
            else
              SizedBox(
                height: (col.moments.length * 70.0).clamp(
                  72,
                  MediaQuery.sizeOf(ctx).height * .48,
                ),
                child: ListView.builder(
                  primary: false,
                  itemCount: col.moments.length,
                  itemBuilder: (ctx, i) {
                    final m = col.moments[i];
                    final t = a.library.trackById(m.id) ?? col.lookup(m.id)!;
                    final missing = a.library.unavailableOf(t) != null;
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Text(
                        formatMs(m.ms),
                        style: AgType.tnum(13, c.accent),
                      ),
                      title: Text(
                        t.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AgType.ui(14, c.ink, weight: 600),
                      ),
                      subtitle: Text(
                        missing ? ctx.tr('Track unavailable') : t.artistName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: actionIcon(
                        ctx,
                        Icons.bookmark_remove_outlined,
                        'Remove moment',
                        () => col.removeMoment(m),
                      ),
                      onTap: missing || p.loading
                          ? null
                          : () async {
                              Navigator.pop(ctx);
                              await p.playMoment(
                                t,
                                Duration(milliseconds: m.ms),
                              );
                            },
                    );
                  },
                ),
              ),
          ],
        );
      },
    ),
  );
}

class _Command {
  const _Command(
    this.title,
    this.icon,
    this.run, {
    this.shortcut = '',
    this.subtitle,
    this.track,
  });
  final String title, shortcut;
  final String? subtitle;
  final IconData icon;
  final VoidCallback run;
  final Track? track;
}

Future<void> showCommands(BuildContext context) async {
  final a = AppScope.of(context);
  final p = a.player;
  final list = <_Command>[];
  void add(
    String title,
    IconData icon,
    VoidCallback run, [
    String shortcut = '',
  ]) => list.add(_Command(title, icon, run, shortcut: shortcut));
  void go(AppRoute route) {
    a.focus.exit();
    a.panel.close();
    a.nav.go(route);
  }

  add(
    'Glow Studio',
    Icons.auto_awesome_rounded,
    () => showSettings(context, page: 5),
  );
  add(
    'Favorite moments',
    Icons.bookmarks_outlined,
    () => showMoments(context),
    'Ctrl+Shift+M',
  );
  add(
    'Sleep timer',
    Icons.bedtime_outlined,
    () => showSleepTimer(context),
    'Ctrl+Shift+T',
  );
  add(
    'Listening stats',
    Icons.bar_chart_rounded,
    () => showListeningStats(context),
  );
  if (p.hasTrack) {
    add(
      'Save moment',
      Icons.bookmark_add_outlined,
      () => saveMoment(context),
      'Ctrl+M',
    );
    add(
      a.focus.isOn ? 'Exit Focus' : 'Focus mode',
      Icons.center_focus_strong_rounded,
      a.focus.toggle,
    );
    if (a.lyrics.lyrics != null) {
      add(
        a.lyrics.isOpen ? 'Hide lyrics' : 'Show lyrics',
        Icons.format_quote_rounded,
        a.toggleLyrics,
      );
    }
    add(
      p.playing ? 'Pause' : 'Play',
      p.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
      p.togglePlay,
      'Space',
    );
    add('Next track', Icons.skip_next_rounded, p.next);
    add('Previous track', Icons.skip_previous_rounded, p.previous);
    add(p.muted ? 'Unmute' : 'Mute', Icons.volume_up_outlined, p.toggleMute);
    add(
      p.shuffle ? 'Shuffle off' : 'Shuffle on',
      Icons.shuffle,
      p.toggleShuffle,
    );
    add(
      switch (p.repeat) {
        LoopMode.off => 'Repeat all',
        LoopMode.all => 'Repeat one',
        LoopMode.one => 'Repeat off',
      },
      Icons.repeat_rounded,
      p.cycleRepeat,
    );
    add(
      'Save queue',
      Icons.playlist_add_rounded,
      () => editShelf(
        context,
        tracks: [if (p.current != null) p.current!, ...p.upNext],
      ),
    );
  }
  add(
    a.desktopLyrics.value ? 'Hide desktop lyrics' : 'Desktop Lyrics',
    Icons.subtitles_outlined,
    () => a.desktopLyrics.set(!a.desktopLyrics.value),
    'Ctrl+Shift+L',
  );
  add('Visualizer', Icons.graphic_eq_rounded, () {
    a.studio.set('visual', (a.studio['visual'] + 1) % 3);
    if (p.hasTrack) {
      a.panel.close();
      a.focus.enter();
    } else {
      showSettings(context, page: 5);
    }
  });
  add('Profiles', Icons.palette_outlined, () => showSettings(context, page: 4));
  add(
    'Home',
    Icons.home_outlined,
    () => go(const BrowseRoute(Destination.home)),
  );
  add('Likes', Icons.favorite_outline, () => go(const LikesRoute()));
  add(
    'Playlists',
    Icons.library_music_outlined,
    () => go(const PlaylistsRoute()),
  );
  add('Queue', Icons.queue_music, () => go(const QueueRoute()));
  if (a.library.local) {
    add(
      'Local music',
      Icons.folder_outlined,
      () => go(const BrowseRoute(Destination.files)),
    );
  }
  add(
    'History',
    Icons.history_rounded,
    () => go(const BrowseRoute(Destination.history)),
  );
  add('Music services', Icons.cloud_outlined, () => manageMusic(context));
  add('Refresh', Icons.refresh_rounded, a.library.refresh, 'Ctrl+R');
  add(
    'Settings',
    Icons.settings_outlined,
    () => showSettings(context),
    'Ctrl+,',
  );
  final selected = await glassDialog<_Command>(
    context,
    'Command Palette',
    (ctx) => _Palette(list, go),
  );
  if (context.mounted) selected?.run();
}

class _Palette extends StatefulWidget {
  const _Palette(this.commands, this.go);
  final List<_Command> commands;
  final ValueChanged<AppRoute> go;
  @override
  State<_Palette> createState() => _PaletteState();
}

class _PaletteState extends State<_Palette> {
  final scroll = ScrollController();
  String query = '';
  int index = 0;
  List<_Command>? _matches;
  late final node = FocusNode(
    onKeyEvent: (node, event) {
      if (event is KeyUpEvent || items.isEmpty) return KeyEventResult.ignored;
      final key = event.logicalKey;
      if (key != LogicalKeyboardKey.arrowUp &&
          key != LogicalKeyboardKey.arrowDown) {
        return KeyEventResult.ignored;
      }
      setState(
        () => index =
            (index + (key == LogicalKeyboardKey.arrowUp ? -1 : 1)) %
            items.length,
      );
      if (scroll.hasClients) {
        final start = index * 46.0;
        final low = scroll.offset,
            high = low + scroll.position.viewportDimension - 46;
        if (start < low || start > high) {
          scroll.jumpTo(
            (start < low ? start : start - high + low).clamp(
              0,
              scroll.position.maxScrollExtent,
            ),
          );
        }
      }
      return KeyEventResult.handled;
    },
  );
  List<_Command> get items => _matches ??= _find();

  List<_Command> _find() {
    if (query.isEmpty) return widget.commands;
    final rows = _findLiteral(query);
    if (rows.isNotEmpty) return rows;
    final other = SearchIndex.otherLayout(query);
    return other == query ? rows : _findLiteral(other);
  }

  List<_Command> _findLiteral(String query) {
    final app = AppScope.of(context);
    final lib = app.library;
    final words = query.split(RegExp(r'\s+'));
    bool matches(String value) =>
        words.every(SearchIndex.normalize(value).contains);
    final commands = widget.commands.where(
      (e) => matches(
        '${e.title} ${translateLabel(e.title, russian: true)} ${e.shortcut}',
      ),
    );
    final music = <_Command>[
      for (final t in lib.quickMatches(query))
        _Command(
          t.title,
          Icons.play_arrow_rounded,
          () => app.player.playNow(t),
          subtitle: t.artistName,
          track: t,
        ),
      for (final s
          in lib.collection.shelves.where((s) => matches(s.name)).take(5))
        _Command(
          s.name,
          Icons.playlist_play_rounded,
          () => widget.go(BrowseRoute(Destination.shelf, id: s.id)),
          subtitle: context.tr('My playlists'),
        ),
      for (final p in lib.playlists.where((p) => matches(p.title)).take(5))
        _Command(
          p.title,
          Icons.library_music_rounded,
          () => widget.go(PlaylistRoute(p.id)),
          subtitle: context.tr('Playlists'),
        ),
    ];
    return [...commands, ...music];
  }

  void enqueue(Track track, {required bool next}) {
    final app = AppScope.of(context);
    final ok = next ? app.player.playNext(track) : app.player.addToQueue(track);
    if (ok) app.messages.show(next ? 'Playing next' : 'Added to queue');
    Navigator.pop(context);
  }

  @override
  void dispose() {
    node.dispose();
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AgColors.of(context);
    final rows = items;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          autofocus: true,
          focusNode: node,
          decoration: InputDecoration(
            filled: true,
            fillColor: c.glassHover,
            prefixIcon: const Icon(Icons.search_rounded),
            hintText: context.tr('Commands, music and playlists'),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide.none,
            ),
          ),
          onChanged: (v) {
            if (scroll.hasClients) scroll.jumpTo(0);
            setState(() {
              query = SearchIndex.normalize(v);
              _matches = null;
              index = 0;
            });
          },
          onSubmitted: (_) {
            if (rows.isNotEmpty) Navigator.pop(context, rows[index]);
          },
        ),
        const SizedBox(height: 10),
        if (rows.isEmpty)
          Text(context.tr('No results'))
        else
          SizedBox(
            height: (rows.length * 46.0).clamp(
              46,
              MediaQuery.sizeOf(context).height * .46,
            ),
            child: ListView.builder(
              controller: scroll,
              itemExtent: 46,
              itemCount: rows.length,
              itemBuilder: (ctx, i) {
                final row = rows[i];
                return Semantics(
                  selected: index == i,
                  child: InkWell(
                    onTap: () => Navigator.pop(ctx, row),
                    borderRadius: BorderRadius.circular(12),
                    child: AnimatedContainer(
                      duration: MotionScope.duration(ctx, 110),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: index == i
                            ? c.accent.withValues(alpha: .16)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          if (row.track != null)
                            ArtImage(url: row.track!.artworkUrl, size: 32)
                          else
                            Icon(
                              row.icon,
                              size: 19,
                              color: index == i ? c.accent : c.ink2,
                            ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  row.subtitle == null
                                      ? ctx.tr(row.title)
                                      : row.title,
                                  style: AgType.ui(14, c.ink, weight: 550),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                if (row.subtitle != null)
                                  Text(
                                    row.subtitle!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AgType.ui(11, c.ink2),
                                  ),
                              ],
                            ),
                          ),
                          if (row.track case final track?) ...[
                            Tooltip(
                              message: ctx.tr('Play next'),
                              child: actionIcon(
                                ctx,
                                Icons.playlist_play_rounded,
                                'Play next',
                                () => enqueue(track, next: true),
                              ),
                            ),
                            Tooltip(
                              message: ctx.tr('Add to queue'),
                              child: actionIcon(
                                ctx,
                                Icons.add_rounded,
                                'Add to queue',
                                () => enqueue(track, next: false),
                              ),
                            ),
                          ] else
                            Text(row.shortcut, style: AgType.ui(11, c.muted)),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

class FocusTools extends StatelessWidget {
  const FocusTools({super.key});
  @override
  Widget build(BuildContext context) {
    final a = AppScope.of(context);
    final c = AgColors.of(context);
    return Material(
      type: MaterialType.transparency,
      child: DecoratedBox(
        decoration: c.card(fill: c.menuFill.withValues(alpha: .87), radius: 22),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              actionIcon(
                context,
                Icons.auto_awesome_rounded,
                'Glow Studio',
                () => showSettings(context, page: 5),
              ),
              actionIcon(
                context,
                Icons.graphic_eq_rounded,
                'Visualizer',
                () => a.studio.set('visual', (a.studio['visual'] + 1) % 3),
                active: a.studio['visual'] != 0,
              ),
              actionIcon(
                context,
                Icons.bookmark_add_outlined,
                'Save moment',
                () => saveMoment(context),
              ),
              actionIcon(
                context,
                Icons.bookmarks_outlined,
                'Favorite moments',
                () => showMoments(context),
              ),
              ListenableBuilder(
                listenable: a.player.sleep,
                builder: (ctx, _) => actionIcon(
                  ctx,
                  Icons.bedtime_outlined,
                  'Sleep timer',
                  () => showSleepTimer(ctx),
                  active: a.player.sleep.active,
                ),
              ),
              ValueListenableBuilder(
                valueListenable: a.desktopLyrics,
                builder: (ctx, on, _) => actionIcon(
                  ctx,
                  Icons.subtitles_outlined,
                  'Desktop Lyrics',
                  () => a.desktopLyrics.set(!on),
                  active: on,
                ),
              ),
              actionIcon(
                context,
                Icons.close_fullscreen_rounded,
                'Exit Focus',
                a.focus.exit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
