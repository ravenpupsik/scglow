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

  File _file(String name) => File('${dir.path}${Platform.pathSeparator}$name.json');

  @override
  Future<Map<String, dynamic>?> read(String name, {bool strict = false}) async {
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
  }

  @override
  Future<void> write(String name, Map<String, dynamic> data) async {
    await dir.create(recursive: true);
    final f = _file(name);
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(jsonEncode(data), flush: true);
    await tmp.rename(f.path);
  }

  @override
  Future<void> delete(String name) async {
    try {
      await _file(name).delete();
    } catch (_) {}
  }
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
