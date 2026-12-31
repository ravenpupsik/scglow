import '../core/models.dart';
import 'collection.dart';

typedef RankedTrack = ({Track track, int plays});
typedef RankedArtist = ({String name, List<Track> tracks, int plays});

/// A play is an entry in the existing local history. Durations are unknown.
/// Use UTC calendar dates as day keys so DST cannot merge or split days.
class ListeningStats {
  ListeningStats(Collection source, {required int days, required DateTime now})
    : daily = List.filled(days, 0),
      first = DateTime.utc(now.year, now.month, now.day - days + 1) {
    final counts = <int, int>{};
    final artistsByName = <String, List<Track>>{};
    for (final event in source.history) {
      final date = DateTime.fromMillisecondsSinceEpoch(event.at);
      final day = DateTime.utc(
        date.year,
        date.month,
        date.day,
      ).difference(first).inDays;
      if (day < 0 || day >= days || event.at > now.millisecondsSinceEpoch) {
        continue;
      }
      final t = source.lookup(event.id);
      if (t == null) continue;
      daily[day]++;
      total++;
      counts[t.id] = (counts[t.id] ?? 0) + 1;
    }
    for (final entry in counts.entries) {
      tracks.add((track: source.lookup(entry.key)!, plays: entry.value));
    }
    tracks.sort((a, b) => b.plays.compareTo(a.plays));
    for (final entry in tracks) {
      final artist = entry.track.artistName.trim().toLowerCase();
      if (artist.isNotEmpty) {
        (artistsByName[artist] ??= []).add(entry.track);
      }
    }
    for (final group in artistsByName.values) {
      artists.add((
        name: group.first.artistName.trim(),
        tracks: group,
        plays: group.fold<int>(0, (sum, t) => sum + counts[t.id]!),
      ));
    }
    artists.sort((a, b) => b.plays.compareTo(a.plays));
  }

  int total = 0;
  final DateTime first;
  final List<int> daily;
  final tracks = <RankedTrack>[];
  final artists = <RankedArtist>[];
}
