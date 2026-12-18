import 'models.dart';

abstract interface class MusicProvider {
  Future<LikesPage> trackLikes(int userId, {String? nextHref, int limit = 100});
  Future<List<Playlist>> playlists(int userId);
  Future<PlaylistPage> playlist(int id);
  Future<void> like(int userId, int trackId);
  Future<void> unlike(int userId, int trackId);
  Future<List<Object>> discover(String query, String kind, {int offset = 0});
  Future<List<Track>> artistTracks(int id, String? url, {int offset = 0});
  Future<List<Track>> related(int trackId, {int limit = 20});
  Future<ResolvedStream> resolveStream(
    Track track, {
    bool preferProgressive = false,
  });
}
