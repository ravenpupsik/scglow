import '../strings.dart';
import '../organize.dart';
import '../music_services.dart';
import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../app/ui_state.dart';
import '../../core/models.dart';
import '../focus_view.dart';
import '../theme/tokens.dart';
import '../widgets/art_image.dart';
import '../widgets/buttons.dart';
import '../widgets/glass.dart';
import '../widgets/icons.dart';
import '../widgets/interactive.dart';
import '../widgets/page_parts.dart';
import '../widgets/track_row.dart';

class PlaylistsScreen extends StatelessWidget {
  const PlaylistsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final lib = app.library;
    return ListenableBuilder(
      listenable: lib,
      builder: (context, _) {
        final lists = lib.playlists;
        final n = lists.length;
        Widget body;
        if (n == 0 && !lib.playlistsLoaded) {
          body = const SkeletonCard();
        } else if (n == 0) {
          body = EmptyMessage(
            title: 'No playlists yet',
            body: lib.local?'Add a music folder to get started.':'Playlists you make or like on SoundCloud will appear here.',
          );
        } else {
          body = Padding(
            padding: const EdgeInsets.fromLTRB(Dp.hPad, 0, Dp.hPad, 20),
            child: LayoutBuilder(builder: (context, box) {
              if (box.maxWidth >= 740) {
                const gap = 14.0;
                final columns = (box.maxWidth / 200).floor().clamp(3, 5);
                final tileWidth = (box.maxWidth - gap * (columns - 1)) / columns;
                return GridView.builder(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    mainAxisExtent: tileWidth + 38,
                    mainAxisSpacing: gap,
                    crossAxisSpacing: gap,
                  ),
                  itemCount: n,
                  itemBuilder: (context, i) {
                    final playlist = lists[i];
                    return _PlaylistTile(
                      key: ValueKey(playlist.id),
                      playlist: playlist,
                      onOpen: () => app.nav.go(PlaylistRoute(playlist.id)),
                    );
                  },
                );
              }
              return GroupCard(
                contentHeight: n * Dp.row + Dp.cardPadY * 2 + 2,
                child: Builder(
                  builder: (context) => ListView.builder(
                    itemExtent: Dp.row,
                    itemCount: n,
                    padding: EdgeInsets.only(
                        top: Dp.cardPadY, bottom: GroupCard.bottomPad(context)),
                    itemBuilder: (context, i) => PlaylistRow(
                      key: ValueKey(lists[i].id),
                      playlist: lists[i],
                      showLine: i < n - 1,
                      edge: i == 0 || i == n - 1,
                      onTap: () => app.nav.go(PlaylistRoute(lists[i].id)),
                    ),
                  ),
                ),
              );
            }),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader(
              title: 'Playlists',
              count: n > 0 ? '$n' : null,
              trailing: Row(mainAxisSize:MainAxisSize.min,children:[
                GlassChip(label:'My playlists',onTap:()=>app.nav.go(const BrowseRoute(Destination.local))),
                actionIcon(context,Icons.add_rounded,'New playlist',()=>createLocal(context)),
                RefreshButton(
                refreshing: lib.refreshing,
                onTap: () => refreshWithFeedback(app),
              )]),
            ),
            Expanded(child: FocusChrome(layer: FocusChromeLayer.list, child: body)),
          ],
        );
      },
    );
  }
}

class _PlaylistTile extends StatelessWidget {
  const _PlaylistTile({
    super.key,
    required this.playlist,
    required this.onOpen,
  });

  final Playlist playlist;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AgColors.of(context);
    return Interactive(
      onTap: onOpen,
      builder: (context, state) => FocusRing(
        radius: 16,
        show: state.focused,
        child: DecoratedBox(
          decoration: c.card(radius: 16, fill: c.cardGlass),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: LayoutBuilder(builder: (context, box) {
              const inset = 10.0;
              final cover = box.maxWidth - 2 * inset;
              return Stack(
                children: [
                  Positioned(
                    top: inset,
                    left: inset,
                    child: ArtImage(
                      url: playlist.artworkUrl,
                      artSize: ArtSize.t500,
                      size: cover,
                      radius: 10,
                    ),
                  ),
                  Positioned(
                    left: inset + 2,
                    right: inset + 2,
                    bottom: 10,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(playlist.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AgType.ui(14, c.ink, weight: 600)),
                        const SizedBox(height: 3),
                        Text(context.tr('${playlist.trackCount} tracks'),
                            style: AgType.ui(12, c.artist)),
                      ],
                    ),
                  ),
                  if (playlist.trackCount > 0)
                    Positioned(
                      top: inset + cover - 41,
                      right: inset + 7,
                      child: IconBtn(
                        glyph: AgGlyph.play,
                        color: c.ink,
                        size: 34,
                        iconSize: 19,
                        tile: true,
                        semanticLabel: 'Play ${playlist.title}',
                        onTap: () async {
                          await app.library.loadPlaylist(playlist.id);
                          final tracks = app.library.playlistTracks(playlist.id);
                          if (context.mounted &&
                              tracks != null &&
                              tracks.isNotEmpty) {
                            await app.player.playTracks(tracks, shuffle: false);
                          }
                        },
                      ),
                    ),
                ],
              );
            }),
          ),
        ),
      ),
    );
  }
}

class PlaylistRow extends StatelessWidget {
  const PlaylistRow({
    super.key,
    required this.playlist,
    required this.onTap,
    this.showLine = true,
    this.edge = false,
  });

  final Playlist playlist;
  final VoidCallback onTap;
  final bool showLine;
  final bool edge;

  @override
  Widget build(BuildContext context) {
    final c = AgColors.of(context);
    return Interactive(
      onTap: onTap,
      builder: (context, s) => CustomPaint(
        painter: RowBackground(
          fill: s.pressed
              ? c.pressed
              : s.hovered
                  ? c.hover
                  : null,
          radius: edge ? RowGeo.edgeRadius : RowGeo.fillRadius,
          line: showLine ? c.hairline : null,
          focus: s.focused ? c.focus : null,
        ),
        child: Row(
          children: [
            const SizedBox(width: RowGeo.lead + Dp.dotCol),
            ArtImage(
                url: playlist.artworkUrl,
                size: Dp.rowCover,
                radius: Dp.rRowCover),
            const SizedBox(width: RowGeo.coverGap),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(playlist.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AgType.ui(13, c.ink, weight: 550)),
                  const SizedBox(height: 2),
                  Text(context.tr('${playlist.trackCount} tracks'),
                      style: AgType.ui(12, c.artist)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            AgIcon(AgGlyph.chevron,
                color: s.hovered ? c.ink2 : c.muted, size: 16),
            const SizedBox(width: RowGeo.right - 2),
          ],
        ),
      ),
    );
  }
}

class PlaylistScreen extends StatefulWidget {
  const PlaylistScreen({super.key, required this.playlistId});

  final int playlistId;

  @override
  State<PlaylistScreen> createState() => _PlaylistScreenState();
}

class _PlaylistScreenState extends State<PlaylistScreen> {
  final selection=ValueNotifier(false);
  @override
  void dispose(){selection.dispose();super.dispose();}
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    AppScope.of(context).library.loadPlaylist(widget.playlistId);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([app.library,app.library.collection]),
      builder: (context, _) {
        final pl = app.library.playlistById(widget.playlistId);
        if (pl == null) {
          return const EmptyMessage(
              title: 'Playlist not found', body: 'It may have been removed.');
        }
        final tracks = app.library.playlistTracks(pl.id);
        final list = tracks ?? const <Track>[];
        final has = list.isNotEmpty;
        final col=app.library.collection;
        final pinned=col.pins.contains(pl.id);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader(
              title: pl.title,
              literalTitle: true,
              count: '${pl.trackCount}',
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  actionIcon(context,pinned?Icons.push_pin:Icons.push_pin_outlined,pinned?'Unpin':'Pin',(){
                    if(!col.pins.add(pl.id))col.pins.remove(pl.id);
                    col.save();
                  },active:pinned),
                  if(has)actionIcon(context,Icons.library_add_outlined,'Add to playlist',()=>addToShelf(context,list,initial:pl.title)),
                  if(has)actionIcon(context,Icons.file_download_outlined,'Export playlist',()=>exportPlaylist(context,pl.title,list)),
                  if(has)actionIcon(context,Icons.checklist_rounded,'Select tracks',()=>selection.value=true),
                  RefreshButton(
                    refreshing: app.library.refreshing,
                    onTap: () => refreshWithFeedback(app),
                  ),
                  const SizedBox(width: 8),
                  PlayAllChip(
                    onTap: has
                        ? () => app.player.playTracks(list, shuffle: false)
                        : null,
                  ),
                  const SizedBox(width: 8),
                  GlassChip(
                    label: 'Shuffle',
                    onTap: has
                        ? () => app.player.playTracks(list, shuffle: true)
                        : null,
                  ),
                ],
              ),
            ),
            Expanded(
              child: FocusChrome(
                layer: FocusChromeLayer.list,
                child: tracks == null
                  ? const SkeletonCard()
                  : tracks.isEmpty
                      ? const EmptyMessage(
                          title: 'Empty playlist',
                          body: 'There are no tracks in this playlist.')
                      : TrackListView(tracks: tracks,selection:selection),
              ),
            ),
          ],
        );
      },
    );
  }
}
