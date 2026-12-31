import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../app/collection.dart';
import '../../app/ui_state.dart';
import '../../core/models.dart';
import '../../platform/open_url.dart';
import '../focus_view.dart';
import '../motion.dart';
import '../listening_stats.dart';
import '../organize.dart';
import '../music_services.dart';
import '../strings.dart';
import '../theme/tokens.dart';
import '../widgets/art_image.dart';
import '../widgets/page_parts.dart';
import '../widgets/track_menu.dart';

class Discovery extends StatefulWidget {
  const Discovery({super.key, required this.route});
  final BrowseRoute route;
  @override
  State<Discovery> createState() => _DiscoveryState();
}

class _DiscoveryState extends State<Discovery> {
  late final AppServices app;
  BrowseRoute get r => widget.route;
  Collection get col => app.library.collection;
  AgColors get c => AgColors.of(context);
  String t(String label) => context.tr(label);
  String get sourceName => app.library.local ? t('Local music') : 'SoundCloud';
  final selecting = ValueNotifier(false);
  bool initialized = false, busy = false, error = false, more = false;
  int generation = 0, offset = 0;
  String get kind => r.category;
  String folder = '', filter = '';
  bool get recommends =>
      r.page == Destination.home || r.page == Destination.picks;
  Iterable<Track> get seeds => col.recent
      .followedBy(app.library.byDate)
      .where((e) => !e.isBlocked && !e.isStub);
  int? seedId;
  void refreshSeeds() {
    if (seeds.firstOrNull?.id == seedId) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && seeds.firstOrNull?.id != seedId) load();
    });
  }

  final rows = <Object>[];
  @override
  void dispose() {
    if (recommends) {
      app.library.removeListener(refreshSeeds);
      col.removeListener(refreshSeeds);
    }
    selecting.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (initialized) return;
    initialized = true;
    app = AppScope.of(context);
    folder = r.name;
    if (recommends) {
      app.library.addListener(refreshSeeds);
      col.addListener(refreshSeeds);
    }
    if ([
      Destination.discover,
      Destination.artist,
      Destination.remote,
      Destination.picks,
      Destination.home,
    ].contains(r.page)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        load();
      });
    }
  }

  Future<void> load({bool append = false}) async {
    final token = ++generation;
    final api = app.library.catalog;
    setState(() {
      busy = true;
      error = false;
      if (!append) {
        rows.clear();
        offset = 0;
        more = false;
        selecting.value = false;
      }
    });
    try {
      List<Object> result = [];
      switch (r.page) {
        case Destination.discover:
          result = await api.discover(r.name, kind, offset: offset);
        case Destination.artist:
          result = await api.artistTracks(r.id, r.url, offset: offset);
        case Destination.remote:
          result = (await api.playlist(r.id)).tracks
              .where((e) => !e.isStub)
              .toList();
        case Destination.picks || Destination.home:
          final candidates = seeds.toList();
          seedId = candidates.firstOrNull?.id;
          final known = app.library.allTracks.map((e) => e.id).toSet();
          final ids = <int>{};
          var successes = 0;
          for (final seed in candidates) {
            if (!ids.add(seed.id)) continue;
            if (!mounted || token != generation) return;
            try {
              final related = await api.related(seed.id);
              successes++;
              result.addAll(
                related.where((t) => !t.isBlocked && known.add(t.id)),
              );
            } catch (_) {
              // The other tracks may still have recommendations.
            }
            if (ids.length >= (r.page == Destination.home ? 1 : 3)) break;
          }
          if (mounted &&
              token == generation &&
              ids.isNotEmpty &&
              successes == 0) {
            error = true;
          }
        default:
          break;
      }
      if (!mounted || token != generation) return;
      offset += result.length;
      more =
          (r.page == Destination.discover || r.page == Destination.artist) &&
          result.length == 40;
      rows.addAll(result);
    } catch (_) {
      if (mounted && token == generation) error = true;
    } finally {
      if (mounted && token == generation) setState(() => busy = false);
    }
  }

  void go(
    Destination page, {
    String name = '',
    String? art,
    String? url,
    int id = 0,
  }) => app.nav.go(BrowseRoute(page, name: name, art: art, url: url, id: id));
  void back() {
    if (!app.nav.back()) go(Destination.home);
  }

  void artist(Track tr) => go(
    Destination.artist,
    name: tr.artistName,
    url: tr.uploaderUrl,
    art: tr.artworkUrl,
  );
  List<Track> unique(Iterable<Track> tracks) =>
      {for (final tr in tracks) tr.id: tr}.values.toList();
  List<Track> get library =>
      unique([...app.library.byDate, ...app.library.allTracks]);
  List<Track> get picks =>
      unique([...rows.whereType<Track>(), ...col.localPicks(library)])
          .take(40)
          .toList();
  List<Track> get artistList => unique([
    ...rows.whereType<Track>(),
    ...library.where(
      (e) => r.url != null
          ? e.uploaderUrl == r.url
          : e.artistName.toLowerCase() == r.name.toLowerCase(),
    ),
  ]);

  Widget icon(
    IconData glyph,
    String label,
    VoidCallback? tap, {
    bool active = false,
  }) => actionIcon(context, glyph, label, tap, active: active);
  Widget pill(
    String label,
    VoidCallback onTap, {
    bool active = false,
    IconData? glyph,
  }) => TextButton(
    onPressed: onTap,
    style: TextButton.styleFrom(
      foregroundColor: active ? c.bg : c.ink,
      backgroundColor: active ? c.ink : c.glassHover,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      minimumSize: const Size(36, 34),
      textStyle: AgType.ui(12, c.ink, weight: 550),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (glyph != null) ...[Icon(glyph, size: 16), const SizedBox(width: 6)],
        Text(label),
      ],
    ),
  );
  ScrollBehavior get horizontalScroll {
    final behavior = ScrollConfiguration.of(context);
    return behavior.copyWith(
      dragDevices: {...behavior.dragDevices, PointerDeviceKind.mouse},
    );
  }

  Widget strip(List<Widget> children) => ScrollConfiguration(
    behavior: horizontalScroll,
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final w in children)
            Padding(padding: const EdgeInsets.only(right: 7), child: w),
        ],
      ),
    ),
  );
  Widget page(
    String title,
    Widget body, {
    List<Widget> actions = const [],
    Widget? tools,
    String? sub,
    String? art,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FocusChrome(
          layer: FocusChromeLayer.actions,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Dp.hPad, 16, Dp.hPad, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (r.page != Destination.home) ...[
                      icon(Icons.arrow_back_rounded, 'Back', back),
                      const SizedBox(width: 8),
                    ],
                    if (art != null) ...[
                      ArtImage(
                        url: art,
                        size: 48,
                        radius: r.page == Destination.artist ? 24 : 10,
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AgType.ui(23, c.ink, weight: 650),
                          ),
                          if (sub != null)
                            Text(
                              sub,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AgType.ui(12, c.muted),
                            ),
                        ],
                      ),
                    ),
                    ...actions,
                  ],
                ),
                if (tools != null) ...[const SizedBox(height: 12), tools],
                if (error && r.page != Destination.home)
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          t(
                            app.library.local
                                ? 'Could not read folders'
                                : 'Could not load SoundCloud',
                          ),
                          style: AgType.ui(12, c.muted),
                        ),
                      ),
                      TextButton(
                        onPressed: () => load(append: rows.isNotEmpty),
                        child: Text(t('Retry')),
                      ),
                    ],
                  ),
                if (busy && r.page != Destination.home)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: LinearProgressIndicator(
                      minHeight: 2,
                      color: c.accent,
                      backgroundColor: c.rim,
                    ),
                  ),
              ],
            ),
          ),
        ),
        Expanded(
          child: FocusChrome(
            layer: FocusChromeLayer.list,
            child: TweenAnimationBuilder<double>(
              duration: MotionScope.duration(context, 230),
              curve: Curves.easeOutCubic,
              tween: Tween(begin: 0, end: 1),
              builder: (ctx, v, child) => Opacity(
                opacity: v,
                child: Transform.translate(
                  offset: Offset(0, 7 * (1 - v)),
                  child: child,
                ),
              ),
              child: body,
            ),
          ),
        ),
      ],
    );
  }

  Widget empty(String label, {Widget? action}) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.graphic_eq_rounded, size: 36, color: c.muted),
        const SizedBox(height: 10),
        Text(
          t(label),
          style: AgType.ui(15, c.ink2),
          textAlign: TextAlign.center,
        ),
        if (action != null) ...[const SizedBox(height: 12), action],
      ],
    ),
  );
  Widget row(
    String title,
    String subtitle,
    VoidCallback tap, {
    IconData? glyph,
    String? art,
    bool round = false,
    Widget? trailing,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Material(
      color: c.listGlass,
      borderRadius: BorderRadius.circular(15),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        onTap: tap,
        hoverColor: c.glassHover,
        leading: glyph != null
            ? Icon(glyph, color: c.ink2)
            : ArtImage(url: art, size: 42, radius: round ? 21 : 8),
        title: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AgType.ui(14, c.ink, weight: 600),
        ),
        subtitle: Text(
          subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AgType.ui(12, c.muted),
        ),
        trailing: trailing ?? Icon(Icons.chevron_right_rounded, color: c.muted),
      ),
    ),
  );
  Widget heading(String label, VoidCallback? tap) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 10),
    child: Row(
      children: [
        Expanded(
          child: Text(t(label), style: AgType.ui(17, c.ink, weight: 650)),
        ),
        if (tap != null) icon(Icons.arrow_forward_rounded, label, tap),
      ],
    ),
  );
  Widget rail(List<Track> tracks, {bool artists = false}) => SizedBox(
    height: 176,
    child: ScrollConfiguration(
      behavior: horizontalScroll,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: tracks.length.clamp(0, 14),
        separatorBuilder: (_, _) => const SizedBox(width: 14),
        itemBuilder: (ctx, i) {
          final tr = tracks[i];
          final card = SizedBox(
            width: 130,
            child: TextButton(
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                alignment: Alignment.topLeft,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: () => artists ? artist(tr) : playRow(app, tracks, i),
              child: Column(
                crossAxisAlignment: artists
                    ? CrossAxisAlignment.center
                    : CrossAxisAlignment.start,
                children: [
                  ArtImage(
                    url: tr.largeArtworkUrl,
                    size: 130,
                    radius: artists ? 65 : 14,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    artists ? tr.artistName : tr.title,
                    style: AgType.ui(13, c.ink, weight: 600),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (!artists)
                    Text(
                      tr.artistName,
                      style: AgType.ui(12, c.muted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
          );
          if (artists) return card;
          return TrackMenuRow(
            key: ValueKey(tr.id),
            track: tr,
            builder: (openMenu) => GestureDetector(
              onSecondaryTapUp: (event) => openMenu(event.globalPosition),
              child: card,
            ),
          );
        },
      ),
    ),
  );
  Widget home() {
    final recent = col.recent;
    final mix = picks;
    final people = {
      for (final tr in [...recent, ...app.library.byDate]) tr.artistName: tr,
    }.values.toList();
    final pinned = col.shelves.where((s) => s.pinned);
    final cloud = app.library.playlists.where((s) => col.pins.contains(s.id));
    return page(
      t('Home'),
      ListView(
        padding: const EdgeInsets.fromLTRB(Dp.hPad, 0, Dp.hPad, 24),
        children: [
          ListenableBuilder(
            listenable: app.player,
            builder: (context, _) {
              final seed =
                  app.player.current ??
                  recent.firstOrNull ??
                  app.library.byDate.firstOrNull;
              final playing = app.player.current != null && app.player.playing;
              return Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: c.rim),
                  gradient: LinearGradient(
                    colors: [
                      c.cardGlass,
                      Color.alphaBlend(
                        c.accent.withValues(alpha: .15),
                        c.cardGlass,
                      ),
                    ],
                  ),
                ),
                child: Row(
                  children: [
                    if (seed != null) ...[
                      ArtImage(
                        url: seed.largeArtworkUrl,
                        size: 112,
                        radius: 16,
                      ),
                      const SizedBox(width: 20),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (seed != null)
                            Text(
                              t(
                                playing
                                    ? 'Now playing'
                                    : recent.isEmpty &&
                                          app.player.current == null
                                    ? 'Your music'
                                    : 'Continue listening',
                              ),
                              style: AgType.ui(12, c.ink2, weight: 550),
                            ),
                          const SizedBox(height: 5),
                          Text(
                            seed?.title ?? t('Your music'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AgType.ui(22, c.ink, weight: 650),
                          ),
                          if (seed != null)
                            Text(
                              seed.artistName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AgType.ui(13, c.ink2),
                            ),
                          const SizedBox(height: 12),
                          strip([
                            if (seed != null)
                              pill(
                                t(playing ? 'Pause' : 'Play'),
                                app.player.current != null
                                    ? app.player.togglePlay
                                    : () => playRow(
                                        app,
                                        unique([
                                          seed,
                                          ...recent,
                                          ...app.library.byDate,
                                        ]),
                                        0,
                                      ),
                                active: true,
                                glyph: playing
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded,
                              ),
                            if (app.library.local)
                              pill(
                                t('Local music'),
                                () => go(Destination.files),
                                glyph: Icons.folder_open_rounded,
                              ),
                            pill(
                              t('My playlists'),
                              () => go(Destination.local),
                              glyph: Icons.library_music_outlined,
                            ),
                            pill(
                              t('Smart mixes'),
                              () => go(Destination.mixes),
                              glyph: Icons.auto_awesome_outlined,
                            ),
                          ]),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          if (pinned.isNotEmpty || cloud.isNotEmpty) ...[
            heading('Pinned', null),
            strip([
              for (final s in pinned)
                pill(
                  s.name,
                  () => go(Destination.shelf, id: s.id),
                  glyph: Icons.push_pin_outlined,
                ),
              for (final s in cloud)
                pill(
                  s.title,
                  () => app.nav.go(PlaylistRoute(s.id)),
                  glyph: app.library.local
                      ? Icons.folder_outlined
                      : Icons.cloud_outlined,
                ),
            ]),
          ],
          heading('Made for you', () => go(Destination.picks)),
          if (mix.isNotEmpty)
            rail(mix)
          else if (busy)
            const LinearProgressIndicator()
          else
            Text(
              t('Play or like tracks to get recommendations'),
              style: AgType.ui(13, c.muted),
            ),
          if (recent.isNotEmpty) ...[
            heading('Recently played', () => go(Destination.history)),
            rail(recent),
          ],
          if (people.isNotEmpty) ...[
            heading('Artists', null),
            rail(people, artists: true),
          ],
          if (col.queries.isNotEmpty) ...[
            heading('Recent searches', null),
            strip([
              for (final q in col.queries)
                pill(q, () => go(Destination.discover, name: q)),
            ]),
          ],
        ],
      ),
      actions: [
        Tooltip(message: t('Listening stats'),
          child: icon(Icons.bar_chart_rounded, 'Listening stats', () => showListeningStats(context))),
        pill(
          t('History'),
          () => go(Destination.history),
          glyph: Icons.history_rounded,
        ),
      ],
    );
  }

  Widget history() {
    final events = col.history;
    return page(
      t('History'),
      events.isEmpty
          ? empty('Nothing played yet')
          : ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: Dp.hPad),
              itemCount: events.length,
              itemBuilder: (ctx, i) {
                final e = events[i];
                final tr = col.lookup(e.id)!;
                final date = DateTime.fromMillisecondsSinceEpoch(e.at);
                final l = MaterialLocalizations.of(ctx);
                return row(
                  tr.title,
                  '${tr.artistName}   ·   ${l.formatShortDate(date)}   ${l.formatTimeOfDay(TimeOfDay.fromDateTime(date), alwaysUse24HourFormat: true)}',
                  () => playRow(app, [tr], 0),
                  art: tr.artworkUrl,
                  trailing: icon(
                    Icons.library_add_outlined,
                    'Add to playlist',
                    () => addToShelf(context, [tr]),
                  ),
                );
              },
            ),
      actions: [
        Tooltip(message: t('Listening stats'),
          child: icon(Icons.bar_chart_rounded, 'Listening stats', () => showListeningStats(context))),
        pill(t(col.recording ? 'Pause history' : 'Resume history'), () {
          col.recording = !col.recording;
          col.save();
        }, glyph: col.recording ? Icons.pause : Icons.play_arrow),
        icon(Icons.delete_outline, 'Clear history', () async {
          if (await confirmAction(
                context,
                'Clear history',
                'Forget plays and searches on this computer?',
              ) &&
              mounted) {
            col.clearHistory();
          }
        }),
      ],
    );
  }

  Widget tracksPage(
    String title,
    List<Track> tracks, {
    String? art,
    String? sub,
    List<Widget> actions = const [],
    List<Widget> before = const [],
    Shelf? shelf,
  }) {
    final q = filter.toLowerCase().trim();
    final list = q.isEmpty
        ? tracks
        : tracks
              .where(
                (e) => '${e.title} ${e.artistName}'.toLowerCase().contains(q),
              )
              .toList();
    return page(
      title,
      list.isEmpty
          ? empty(
              busy
                  ? 'Loading…'
                  : q.isNotEmpty
                  ? 'No results'
                  : shelf?.manual == true
                  ? 'Add tracks from the track menu'
                  : 'No results',
              action: shelf?.manual == true && tracks.isEmpty
                  ? pill(t('Choose tracks'), () => chooseTracks(shelf!))
                  : null,
            )
          : TrackListView(
              tracks: list,
              selection: selecting,
              libraryStyle: true,
              onRemove: shelf?.manual != true
                  ? null
                  : (ids) {
                      final old = [...shelf!.ids];
                      shelf.ids.removeWhere(ids.contains);
                      col.save();
                      app.messages.show(
                        'Removed from playlist',
                        action: 'Undo',
                        onAction: () {
                          if (!col.shelves.contains(shelf)) return;
                          final available = {
                            for (final tr in tracks) tr.id: tr,
                          };
                          final added = shelf.ids
                              .where((id) => !old.contains(id))
                              .toList();
                          col.add(
                            shelf,
                            ids.map((id) => available[id]).whereType<Track>(),
                          );
                          shelf.ids
                            ..clear()
                            ..addAll([...old, ...added]);
                          col.save();
                        },
                      );
                    },
            ),
      art: art,
      sub: sub ?? '${t("Tracks")} · ${tracks.length}',
      actions: actions,
      tools: strip([
        ...before,
        if (list.isNotEmpty) ...[
          pill(
            t('Play all'),
            () => app.player.playTracks(list, shuffle: false),
            active: true,
            glyph: Icons.play_arrow_rounded,
          ),
          icon(
            Icons.shuffle_rounded,
            'Shuffle',
            () => app.player.playTracks(list, shuffle: true),
          ),
          icon(
            Icons.checklist_rounded,
            'Select tracks',
            () => selecting.value = true,
          ),
          icon(
            Icons.library_add_outlined,
            'Add to playlist',
            () => addToShelf(context, list, initial: title),
          ),
        ],
        if (more)
          pill(t('Load more'), () {
            if (!busy) load(append: true);
          }),
        if (shelf != null) ...[
          if (shelf.manual)
            icon(Icons.add, 'Choose tracks', () => chooseTracks(shelf)),
          if (shelf.manual && tracks.length > 1)
            icon(
              Icons.reorder,
              'Reorder tracks',
              () => reorderShelf(context, shelf),
            ),
          SizedBox(
            width: 158,
            height: 34,
            child: TextField(
              style: AgType.ui(13, c.ink),
              onChanged: (v) => setState(() => filter = v),
              decoration: InputDecoration(
                hintText: t('Filter tracks'),
                filled: true,
                fillColor: c.glassHover,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
        ],
      ]),
    );
  }

  Future<void> chooseTracks(Shelf shelf) async {
    final options = library.where((e) => !shelf.ids.contains(e.id)).toList();
    final chosen = <Track>{};
    var query = '';
    final ok = await glassDialog<bool>(
      context,
      'Choose tracks',
      (ctx) => StatefulBuilder(
        builder: (ctx, refresh) {
          final visible = options
              .where(
                (e) =>
                    '${e.title} ${e.artistName}'.toLowerCase().contains(query),
              )
              .toList();
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                decoration: InputDecoration(hintText: t('Filter tracks')),
                onChanged: (v) => refresh(() => query = v.toLowerCase()),
              ),
              SizedBox(
                height: 260,
                child: visible.isEmpty
                    ? empty('No results')
                    : ListView.builder(
                        itemCount: visible.length,
                        itemBuilder: (ctx, i) {
                          final tr = visible[i];
                          return CheckboxListTile(
                            value: chosen.contains(tr),
                            title: Text(
                              tr.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              tr.artistName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onChanged: (v) => refresh(() {
                              if (v == true) {
                                chosen.add(tr);
                              } else {
                                chosen.remove(tr);
                              }
                            }),
                          );
                        },
                      ),
              ),
              FilledButton(
                onPressed: chosen.isEmpty
                    ? null
                    : () => Navigator.pop(ctx, true),
                child: Text('${t("Add to playlist")} · ${chosen.length}'),
              ),
            ],
          );
        },
      ),
    );
    if (ok == true && mounted) col.add(shelf, chosen);
  }

  Widget local() {
    final folders = col.folders;
    final likes = app.library.byDate;
    final source = unique([...likes, ...app.library.allTracks]);
    final lists = col.shelves
        .where((e) => folder.isEmpty || e.folder == folder)
        .toList();
    final sorted = [
      ...lists.where((s) => s.pinned),
      ...lists.where((s) => !s.pinned),
    ];
    return page(
      t('My playlists'),
      sorted.isEmpty
          ? empty(
              'No playlists yet',
              action: pill(
                t('New playlist'),
                () => createLocal(context, folder: folder),
                active: true,
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: Dp.hPad),
              itemCount: sorted.length,
              itemBuilder: (ctx, i) {
                final s = sorted[i];
                final tr = col.resolve(s, source, likes: likes);
                return row(
                  s.name,
                  [
                    if (s.folder.isNotEmpty) s.folder,
                    if (!s.manual) t(ruleName(s.rule)),
                    '${t("Tracks")} · ${tr.length}',
                  ].join('   ·   '),
                  () => go(Destination.shelf, id: s.id),
                  art: s.artwork(tr),
                  trailing: icon(
                    s.pinned ? Icons.push_pin : Icons.push_pin_outlined,
                    s.pinned ? 'Unpin' : 'Pin',
                    () {
                      s.pinned = !s.pinned;
                      col.save();
                    },
                    active: s.pinned,
                  ),
                );
              },
            ),
      sub: t('Saved on this computer'),
      actions: [
        icon(
          Icons.file_open_outlined,
          'Import playlist',
          () => importPlaylist(context),
        ),
        icon(
          Icons.auto_awesome_outlined,
          'Smart mixes',
          () => go(Destination.mixes),
        ),
        icon(Icons.create_new_folder_outlined, 'New folder', newFolder),
        icon(
          Icons.add_circle_outline,
          'New playlist',
          () => createLocal(context, folder: folder),
        ),
      ],
      tools: folders.isEmpty && folder.isEmpty
          ? null
          : strip([
              for (final f in ['', ...folders])
                pill(
                  f.isEmpty ? t('All') : f,
                  () => setState(() => folder = f),
                  active: f == folder,
                  glyph: f.isEmpty ? null : Icons.folder_outlined,
                ),
              if (folder.isNotEmpty)
                icon(
                  Icons.edit_outlined,
                  'Rename folder',
                  () => newFolder(rename: true),
                ),
              if (folder.isNotEmpty)
                icon(Icons.folder_delete_outlined, 'Remove folder', () async {
                  if (await confirmAction(
                        context,
                        'Remove folder',
                        'Keep playlists outside this folder?',
                      ) &&
                      mounted) {
                    for (final s in lists) {
                      s.folder = '';
                    }
                    col.folders.remove(folder);
                    folder = '';
                    col.save();
                  }
                }),
            ]),
    );
  }

  Future<void> newFolder({bool rename = false}) async {
    var value = rename ? folder : '';
    final result = await glassDialog<String>(
      context,
      rename ? 'Rename folder' : 'New folder',
      (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextFormField(
            initialValue: value,
            autofocus: true,
            maxLength: 72,
            decoration: InputDecoration(labelText: t('Folder')),
            onChanged: (v) => value = v,
          ),
          FilledButton(
            onPressed: () {
              if (value.trim().isNotEmpty) Navigator.pop(ctx, value.trim());
            },
            child: Text(t('Save')),
          ),
        ],
      ),
    );
    if (result == null || !mounted) return;
    if (rename) {
      for (final s in col.shelves.where((e) => e.folder == folder)) {
        s.folder = result;
      }
      col.folders.remove(folder);
    }
    col.folders.add(result);
    folder = result;
    col.save();
  }

  Widget shelfPage() {
    final s = col.byId(r.id);
    if (s == null) return page(t('My playlists'), empty('Playlist not found'));
    final tracks = col.resolve(s, library, likes: app.library.byDate);
    return tracksPage(
      s.name,
      tracks,
      shelf: s,
      art: s.artwork(tracks),
      sub: [
        if (!s.manual) t(ruleName(s.rule)),
        if (s.folder.isNotEmpty) s.folder,
        '${t("Tracks")} · ${tracks.length}',
        if (s.description.isNotEmpty) s.description,
      ].join('   ·   '),
      actions: [
        icon(
          Icons.file_download_outlined,
          'Export playlist',
          tracks.isEmpty ? null : () => exportPlaylist(context, s.name, tracks),
        ),
        icon(
          s.pinned ? Icons.push_pin : Icons.push_pin_outlined,
          s.pinned ? 'Unpin' : 'Pin',
          () {
            s.pinned = !s.pinned;
            col.save();
          },
          active: s.pinned,
        ),
        icon(
          Icons.edit_outlined,
          'Edit playlist',
          () => editShelf(context, shelf: s),
        ),
        icon(Icons.delete_outline, 'Delete playlist', () async {
          if (await confirmAction(
                context,
                'Delete playlist',
                'Remove the local playlist?',
              ) &&
              mounted) {
            col.shelves.remove(s);
            col.save();
            back();
          }
        }),
      ],
    );
  }

  Widget mixes() {
    final rules = Rule.values.skip(1).toList();
    return page(
      t('Smart mixes'),
      ListView(
        padding: const EdgeInsets.symmetric(horizontal: Dp.hPad),
        children: [
          for (final rule in rules)
            row(
              t(ruleName(rule)),
              t('Create smart playlist'),
              () => createLocal(context, rule: rule),
              glyph: Icons.auto_awesome_outlined,
            ),
        ],
      ),
      sub: t('Updated automatically'),
    );
  }

  Widget filesPage() {
    final lib = app.library;
    final files = lib.sources.files;
    final actions = [
      icon(Icons.refresh, 'Refresh', lib.refreshing ? null : lib.refresh),
      icon(
        Icons.file_open_outlined,
        'Import playlist',
        lib.refreshing ? null : () => importPlaylist(context),
      ),
      pill(
        t('Music services'),
        () => manageMusic(context),
        glyph: Icons.tune_rounded,
      ),
    ];
    if (lib.refreshing && files.files.isEmpty) {
      return page(
        t('Local music'),
        const Center(child: CircularProgressIndicator()),
      );
    }
    if (files.files.isEmpty) {
      return page(
        t('Local music'),
        empty(
          files.incomplete.isNotEmpty ? 'Some files could not be read' : 'Add a music folder to get started.',
          action: pill(
            t(files.incomplete.isNotEmpty ? 'Music services' : 'Add folder'),
            () => manageMusic(context),
            active: true,
            glyph: Icons.create_new_folder_outlined,
          ),
        ),
        actions: actions,
      );
    }
    return tracksPage(
      t('Local music'),
      files.tracks,
      actions: actions,
      before: [
        if (lib.refreshing)
          Text(t('Scanning folders…'), style: AgType.ui(13, c.ink2))
        else if (files.incomplete.isNotEmpty)
          pill(t('Some files could not be read'), () => manageMusic(context), glyph: Icons.warning_amber_rounded),
        pill(
          t('My playlists'),
          () => go(Destination.local),
          glyph: Icons.library_music_outlined,
        ),
      ],
    );
  }

  Widget discover() {
    final filters = <Widget>[
      if (!r.name.startsWith('https://'))
        for (final item in [
          ('tracks', 'Tracks'),
          ('users', 'Artists'),
          ('playlists', 'Playlists'),
        ])
          pill(t(item.$2), () {
            if (kind != item.$1) {
              app.nav.searchCategory(item.$1);
            }
          }, active: kind == item.$1),
    ];
    if (rows.isEmpty || rows.first is Track) {
      return tracksPage(
        r.name,
        unique(rows.whereType<Track>()),
        sub: sourceName,
        before: filters,
      );
    }
    return page(
      r.name,
      ListView(
        padding: const EdgeInsets.symmetric(horizontal: Dp.hPad),
        children: [
          for (final obj in rows)
            switch (obj) {
              ScUser u => row(
                u.username,
                sourceName,
                () => go(
                  Destination.artist,
                  id: u.id,
                  name: u.username,
                  url: u.permalinkUrl,
                  art: u.avatarUrl,
                ),
                art: u.avatarUrl,
                round: true,
              ),
              Playlist pl => row(
                pl.title,
                '${pl.owner} · ${pl.trackCount}',
                () => go(
                  Destination.remote,
                  name: pl.title,
                  id: pl.id,
                  art: pl.artworkUrl,
                ),
                art: pl.artworkUrl,
              ),
              _ => const SizedBox.shrink(),
            },
          if (more && !busy) pill(t('Load more'), () => load(append: true)),
        ],
      ),
      sub: sourceName,
      tools: strip(filters),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([col, app.library]),
    builder: (ctx, _) => switch (r.page) {
      Destination.files => filesPage(),
      Destination.home => home(),
      Destination.history => history(),
      Destination.mixes => mixes(),
      Destination.local => local(),
      Destination.shelf => shelfPage(),
      Destination.discover => discover(),
      Destination.picks => tracksPage(
        t('Made for you'),
        picks,
        actions: [icon(Icons.refresh, 'Refresh', busy ? null : () => load())],
      ),
      Destination.remote => tracksPage(
        r.name,
        unique(rows.whereType<Track>()),
        art: r.art,
        sub: sourceName,
      ),
      Destination.artist => tracksPage(
        r.name,
        artistList,
        art: r.art ?? artistList.firstOrNull?.artworkUrl,
        actions: [
          if (r.url != null && Uri.tryParse(r.url!)?.host == 'soundcloud.com')
            icon(
              Icons.open_in_new,
              'Open in SoundCloud',
              () => openExternalUrl(r.url!),
            ),
        ],
      ),
    },
  );
}
