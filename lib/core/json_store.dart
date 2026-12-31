import 'dart:async';
import 'dart:convert';
import 'dart:io';

abstract class JsonStore {
  /// With [strict], only a missing file counts as an empty store.
  Future<Map<String, dynamic>?> read(String name, {bool strict = false});
  Future<void> write(String name, Map<String, dynamic> data);
  Future<void> delete(String name);
}

class FileJsonStore implements JsonStore {
  FileJsonStore(this.dir);

  final Directory dir;

  // Focus changes, autosave and shutdown can touch the same .tmp file.
  // Keep different files independent and release the next operation on error.
  final _pending = <String, Future<void>>{};

  Future<T> _ordered<T>(String name, Future<T> Function() operation) async {
    final previous = _pending[name];
    final done = Completer<void>();
    _pending[name] = done.future;
    try {
      if (previous != null) await previous;
      return await operation();
    } finally {
      if (_pending[name] == done.future) _pending.remove(name);
      done.complete();
    }
  }

  File _file(String name) =>
      File('${dir.path}${Platform.pathSeparator}$name.json');

  @override
  Future<Map<String, dynamic>?> read(String name, {bool strict = false}) =>
      _ordered(name, () async {
        try {
          final data = jsonDecode(await _file(name).readAsString());
          if (data is Map<String, dynamic>) return data;
          throw const FormatException('Expected a JSON object');
        } on PathNotFoundException {
          return null;
        } catch (_) {
          if (strict) rethrow;
          return null;
        }
      });

  @override
  Future<void> write(String name, Map<String, dynamic> data) =>
      _ordered(name, () async {
        await dir.create(recursive: true);
        final f = _file(name);
        final tmp = File('${f.path}.tmp');
        await tmp.writeAsString(jsonEncode(data), flush: true);
        await tmp.rename(f.path);
      });

  @override
  Future<void> delete(String name) => _ordered(name, () async {
    try {
      await _file(name).delete();
    } catch (_) {}
  });
}

class MemoryJsonStore implements JsonStore {
  final Map<String, String> data = {};

  @override
  Future<Map<String, dynamic>?> read(String name, {bool strict = false}) async {
    final s = data[name];
    return s == null ? null : jsonDecode(s) as Map<String, dynamic>;
  }

  @override
  Future<void> write(String name, Map<String, dynamic> value) async =>
      data[name] = jsonEncode(value);

  @override
  Future<void> delete(String name) async => data.remove(name);
}
