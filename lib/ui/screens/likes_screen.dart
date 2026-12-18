import '../strings.dart';
import '../organize.dart';
import '../music_services.dart';
import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../app/library_controller.dart';
import '../../app/search_index.dart';
import '../../app/ui_state.dart';
import '../../core/errors.dart';
import '../focus_view.dart';
import '../theme/tokens.dart';
import '../widgets/buttons.dart';
import '../widgets/icons.dart';
import '../widgets/interactive.dart';
import '../widgets/page_parts.dart';

class LikesScreen extends StatefulWidget {
  const LikesScreen({super.key, this.query = ''});

  final String query;

  @override
  State<LikesScreen> createState() => _LikesScreenState();
}

class _LikesScreenState extends State<LikesScreen> {
  final _scroll = ScrollController();
  final selection=ValueNotifier(false);
  int _likesLen = 0;

  @override
  void dispose() {
    selection.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _preserveScroll(int newLen) {
    final added = newLen - _likesLen;
    _likesLen = newLen;
    if (added <= 0 || !_scroll.hasClients || _scroll.offset <= 1) return;
    final jump = _scroll.offset + added * Dp.libraryRow;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(jump.clamp(0.0, _scroll.position.maxScrollExtent));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final lib = app.library;
    return ListenableBuilder(
      listenable: lib,
      builder: (context, _) {
        final searching = widget.query.trim().isNotEmpty;
        final tracks = searching ? lib.search(widget.query) : lib.likes;
        if (!searching) {
          if (lib.sort == LikesSort.dateLiked) {
            _preserveScroll(tracks.length);
          } else {
            _likesLen = tracks.length;
          }
        }
        final loadingFirst = lib.status == LibraryStatus.loading;
        final count = lib.totalLikes != null && loadingFirst
            ? lib.totalLikes!
            : lib.likesCount;
        String? counter;
        if (searching) {
          counter = '${tracks.length}';
        } else if (count > 0) {
          counter = '$count';
        }

        Widget body;
        if (searching && tracks.isEmpty) {
          body = EmptyMessage(
            title: 'No results',
            body: 'Nothing in your library matches “${widget.query.trim()}”.',
          );
        } else if (!searching &&
            tracks.isEmpty &&
            lib.status == LibraryStatus.empty &&
            lib.error != null) {
          final e = lib.error!;
          body = e is ScNetworkError
              ? EmptyMessage(
                  title: 'No connection',
                  body: 'Check the network, then try again.',
                  onRetry: () => app.session.user == null
                      ? app.session.start()
                      : lib.refresh(),
                )
              : EmptyMessage(
                  title: 'SoundCloud changed something',
                  body: 'Nothing on this computer was lost.',
                  onRetry: lib.refresh,
                );
        } else if (!searching && tracks.isEmpty && !loadingFirst &&
            !lib.refreshing) {
          body = const EmptyMessage(
            title: 'No likes yet',
            body: 'Like tracks to see them here.',
          );
        } else {
          body = TrackListView(
            selection:selection,
            key: searching ? ValueKey(widget.query) : const PageStorageKey('likes-tracks'),
            tracks: tracks,
            controller: searching ? null : _scroll,
            skeletons: loadingFirst || (lib.refreshing && tracks.isEmpty) ? 3 : 0,
            libraryStyle: true,
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader(
              title: searching ? 'Search results' : 'Likes',
              count: counter,
              libraryStyle: true,
              trailing: Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if(searching)GlassChip(label:lib.local?'Local music':'SoundCloud',onTap:()=>app.nav.go(BrowseRoute(Destination.discover,name:widget.query.trim())))
                  else RefreshButton(
                    size: Dp.libraryControlH,
                    refreshing: lib.refreshing,
                    onTap: () => refreshWithFeedback(app),
                  ),
                  PlayAllChip(
                    height: Dp.libraryControlH,
                    onTap: tracks.isEmpty
                        ? null
                        : () => app.player.playTracks(tracks, shuffle: false),
                  ),
                  if(tracks.isNotEmpty)actionIcon(context,Icons.checklist_rounded,'Select tracks',()=>selection.value=true),
                  if(!searching&&tracks.isNotEmpty)actionIcon(context,Icons.file_download_outlined,'Export playlist',()=>exportPlaylist(context,context.tr('Likes'),tracks)),
                  if(!searching)GlassChip(
                    label: 'Shuffle',
                    height: Dp.libraryControlH,
                    glyph: AgGlyph.shuffle,
                    onTap: tracks.isEmpty
                        ? null
                        : () => app.player.playTracks(tracks, shuffle: true),
                  ),
                  _SortControl(
                    value: lib.sort,
                    onChanged: (s) {
                      lib.sort = s;
                      SortPrefs.write(app.prefs, s);
                    },
                  ),
                ],
              ),
            ),
            Expanded(child: FocusChrome(layer: FocusChromeLayer.list, child: body)),
          ],
        );
      },
    );
  }
}

class _SortControl extends StatelessWidget {
  const _SortControl({required this.value, required this.onChanged});

  final LikesSort value;
  final ValueChanged<LikesSort> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = AgColors.of(context);
    return Interactive(
      onTap: () => _open(context),
      semanticLabel: 'Sort',
      builder: (context, s) => FocusRing(
        show: s.focused,
        radius: Dp.libraryControlH / 2,
        child: Container(
          height: Dp.libraryControlH,
          padding: const EdgeInsets.only(left: 10, right: 4),
          decoration: glassButton(c, s, radius: Dp.libraryControlH / 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(context.tr(value.label), style: AgType.ui(12, c.ink, weight: 500)),
              const SizedBox(width: 4),
              RotatedBox(
                quarterTurns: 1,
                child: AgIcon(AgGlyph.chevron, color: c.muted, size: 14),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _open(BuildContext context) async {
    final box = context.findRenderObject() as RenderBox;
    final at = box.localToGlobal(
      Offset(box.size.width, box.size.height + 6),
      ancestor: Navigator.of(context).overlay!.context.findRenderObject(),
    );
    final choice = await showGlassMenu<LikesSort>(
      context,
      position: RelativeRect.fromLTRB(at.dx - 168, at.dy, at.dx, at.dy),
      items: [
        for (final s in LikesSort.values)
          GlassMenuItem(s, s.label, checked: s == value),
      ],
    );
    if (choice != null) onChanged(choice);
  }
}
