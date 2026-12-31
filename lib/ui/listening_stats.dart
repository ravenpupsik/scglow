import 'package:flutter/material.dart';

import '../app/app_services.dart';
import '../app/listening_stats.dart';
import '../core/models.dart';
import 'motion.dart';
import 'strings.dart';
import 'theme/tokens.dart';
import 'widgets/art_image.dart';

Future<void> showListeningStats(BuildContext context) => showDialog<void>(
  context: context,
  animationStyle: MotionScope.menu(context),
  builder: (_) => const _StatsDialog(),
);

class _StatsDialog extends StatefulWidget {
  const _StatsDialog();
  @override
  State<_StatsDialog> createState() => _StatsDialogState();
}

class _StatsDialogState extends State<_StatsDialog> {
  int days = 7;
  bool artists = false;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final col = app.library.collection;
    final c = AgColors.of(context);
    String tr(String text) => context.tr(text);
    Widget toggle(String label, bool selected, VoidCallback tap) => Semantics(
      selected: selected,
      child: TextButton(
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 32),
          padding: const EdgeInsets.symmetric(horizontal: 13),
          foregroundColor: selected ? c.bg : c.ink2,
          backgroundColor: selected ? c.ink : Colors.transparent,
          textStyle: AgType.ui(12, c.ink, weight: 600),
        ),
        onPressed: tap,
        child: Text(tr(label)),
      ),
    );
    Widget metric(int number, String label) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$number', style: AgType.tnum(26, c.ink, weight: 650)),
          Text(tr(label), style: AgType.ui(12, c.ink2)),
        ],
      ),
    );
    VoidCallback? play(List<Track> tracks) {
      final playable = tracks
          .where((t) => app.library.unavailableOf(t) == null)
          .toList();
      if (playable.isEmpty) return null;
      return () {
        Navigator.pop(context);
        app.player.playTracks(playable, shuffle: false);
      };
    }

    return Dialog(
      backgroundColor: Color.alphaBlend(c.menuFill, c.bg),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: c.rim),
      ),
      child: SizedBox(
        width: 570,
        child: ListenableBuilder(
          listenable: col,
          builder: (ctx, _) {
            final stats = ListeningStats(col, days: days, now: DateTime.now());
            final top = stats.tracks.take(20).map((e) => e.track).toList();
            final count = (artists ? stats.artists.length : stats.tracks.length)
                .clamp(0, 5);
            Widget rank(int i) {
              final artist = artists ? stats.artists[i] : null;
              final track = artist?.tracks.first ?? stats.tracks[i].track;
              final plays = artist?.plays ?? stats.tracks[i].plays;
              final title = artist?.name ?? track.title;
              final action = artist != null
                  ? play(artist.tracks)
                  : app.library.unavailableOf(track) != null
                  ? null
                  : () {
                      Navigator.pop(ctx);
                      app.player.playNow(track);
                    };
              return InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: action,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 28,
                        child: Text(
                          '${i + 1}',
                          style: AgType.tnum(13, c.muted),
                        ),
                      ),
                      ArtImage(
                        url: track.artworkUrl,
                        size: 34,
                        radius: artists ? 17 : 8,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AgType.ui(14, c.ink, weight: 600),
                            ),
                            if (!artists)
                              Text(
                                track.artistName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AgType.ui(12, c.ink2),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text('$plays', style: AgType.tnum(13, c.ink2)),
                      const SizedBox(width: 10),
                      if (action == null)
                        Tooltip(
                          message: tr('Track unavailable'),
                          child: Icon(Icons.block, size: 19, color: c.disabled),
                        )
                      else
                        Icon(Icons.play_arrow_rounded, size: 19, color: c.ink2),
                    ],
                  ),
                ),
              );
            }

            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          tr('Listening stats'),
                          style: AgType.ui(20, c.ink, weight: 650),
                        ),
                      ),
                      for (final d in [7, 30])
                        toggle(
                          '$d days',
                          d == days,
                          () => setState(() => days = d),
                        ),
                      const SizedBox(width: 6),
                      const CloseButton(),
                    ],
                  ),
                  const SizedBox(height: 10),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [c.accent.withValues(alpha: .16), c.glassHover],
                      ),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: c.rim),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              metric(stats.total, 'Plays'),
                              metric(stats.tracks.length, 'Tracks'),
                              metric(stats.artists.length, 'Artists'),
                              metric(
                                stats.daily.where((n) => n > 0).length,
                                'Active days',
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),
                          _ActivityChart(stats),
                        ],
                      ),
                    ),
                  ),
                  if (stats.total == 0)
                    Padding(
                      padding: const EdgeInsets.all(26),
                      child: Text(
                        tr('Nothing played yet'),
                        style: AgType.ui(15, c.ink2),
                      ),
                    )
                  else ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        toggle(
                          'Top tracks',
                          !artists,
                          () => setState(() => artists = false),
                        ),
                        toggle(
                          'Top artists',
                          artists,
                          () => setState(() => artists = true),
                        ),
                        const Spacer(),
                        TextButton.icon(
                          onPressed: play(top),
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: Text(tr('Play top tracks')),
                          style: TextButton.styleFrom(foregroundColor: c.ink),
                        ),
                      ],
                    ),
                    for (var i = 0; i < count; i++) rank(i),
                  ],
                  const SizedBox(height: 12),
                  Text(
                    tr(
                      col.recording
                          ? 'Based on up to 1,000 saved plays on this device.'
                          : 'History is paused. Only saved plays are shown.',
                    ),
                    textAlign: TextAlign.center,
                    style: AgType.ui(12, c.ink2),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _ActivityChart extends StatelessWidget {
  const _ActivityChart(this.stats);
  final ListeningStats stats;
  @override
  Widget build(BuildContext context) {
    final c = AgColors.of(context);
    final l = MaterialLocalizations.of(context);
    final counts = stats.daily;
    final peak = counts.fold<int>(1, (a, b) => a > b ? a : b);
    String date(int i) =>
        l.formatShortMonthDay(stats.first.add(Duration(days: i)));
    return Column(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < counts.length; i++)
              Expanded(
                child: Tooltip(
                  message: '${date(i)} · ${counts[i]}',
                  child: Container(
                    height: 70,
                    alignment: Alignment.bottomCenter,
                    padding: EdgeInsets.symmetric(
                      horizontal: counts.length == 7 ? 4 : 2,
                    ),
                    color: Colors.transparent,
                    child: Container(
                      height: 4 + 66 * counts[i] / peak,
                      decoration: BoxDecoration(
                        color: counts[i] == 0
                            ? c.barRest
                            : counts[i] == peak
                            ? c.accent
                            : c.ink.withValues(alpha: .66),
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final i in [0, counts.length ~/ 2, counts.length - 1])
              Text(date(i), style: AgType.ui(11, c.ink2)),
          ],
        ),
      ],
    );
  }
}
