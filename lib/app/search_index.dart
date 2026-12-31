import '../core/models.dart';

class SearchIndex {
  SearchIndex(Iterable<Track> tracks) {
    final seen = <int>{};
    for (final t in tracks) {
      if (!seen.add(t.id)) continue;
      _tracks.add(t);
      final artist = t.artistName == t.artist
          ? t.artist
          : '${t.artist} ${t.artistName}';
      _hay.add(normalize('${t.title} $artist'));
    }
  }

  final List<Track> _tracks = [];
  final List<String> _hay = [];

  int get length => _tracks.length;

  static String normalize(String s) =>
      s.toLowerCase().trim().replaceAll('ё', 'е');

  // Only try the other keyboard layout when the literal search found nothing.
  static String otherLayout(String query) {
    const en = "qwertyuiop[]asdfghjkl;'zxcvbnm,.";
    const ru = 'йцукенгшщзхъфывапролджэячсмитьбю';
    final s = query.trim().toLowerCase();
    if (s.length < 3) return s;
    final fromRussian = RegExp('[а-яё]').hasMatch(s);
    final (from, to) = fromRussian ? (ru, en) : (en, ru);
    return s.split('').map((ch) {
      final i = from.indexOf(ch);
      return i < 0 ? ch : to[i];
    }).join();
  }

  List<Track> search(String query) => matches(query).toList();

  Iterable<Track> matches(String query) sync* {
    final words = normalize(query)
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return;
    for (var i = 0; i < _hay.length; i++) {
      final h = _hay[i];
      var ok = true;
      for (final w in words) {
        if (!h.contains(w)) {
          ok = false;
          break;
        }
      }
      if (ok) yield _tracks[i];
    }
  }
}

enum LikesSort {
  dateLiked('Date liked'),
  title('Title'),
  artist('Artist'),
  duration('Duration');

  const LikesSort(this.label);
  final String label;
}

List<LikedTrack> sortLikes(List<LikedTrack> items, LikesSort sort) {
  return [...items]..sort(
    (a, b) => sort == LikesSort.dateLiked
        ? b.likedAt.compareTo(a.likedAt)
        : compareTracks(a.track, b.track, sort),
  );
}

int compareTracks(Track a, Track b, LikesSort sort) {
  int byText(String a, String b) => a.toLowerCase().compareTo(b.toLowerCase());
  int first(int result, String a, String b) =>
      result != 0 ? result : byText(a, b);
  return switch (sort) {
    LikesSort.dateLiked => 0,
    LikesSort.title => first(byText(a.title, b.title), a.artist, b.artist),
    LikesSort.artist => first(byText(a.artist, b.artist), a.title, b.title),
    LikesSort.duration => a.durationMs.compareTo(b.durationMs),
  };
}
