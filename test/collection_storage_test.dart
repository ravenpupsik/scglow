import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scglow/app/collection.dart';
import 'package:scglow/core/json_store.dart';

void main() {
  test(
    'a damaged collection cannot be overwritten by subsequent activity',
    () async {
      final dir = await Directory.systemTemp.createTemp('scglow-collection-');
      addTearDown(() => dir.delete(recursive: true));
      final store = FileJsonStore(dir);
      final collection = Collection(store);
      await collection.open(7);
      expect(collection.ready, isTrue);
      collection.create('Saved');
      await collection.saved;
      final file = File.fromUri(dir.uri.resolve('collection_7.json'));
      final original = await file.readAsString();
      collection.close();
      final orphan = jsonDecode(original) as Map<String, dynamic>;
      orphan['history'] = [
        [12, 0],
      ];
      for (final damaged in ['{"tracks":', '[]', 'null', jsonEncode(orphan)]) {
        await file.writeAsString(damaged);
        await collection.open(7);
        expect(collection.ready, isFalse);
        expect(collection.failed, isTrue);
        collection.search('new search');
        collection.save();
        await collection.saved;
        expect(await file.readAsString(), damaged);
      }
      await file.writeAsString(original);
      await collection.open(7);
      expect(collection.shelves.single.name, 'Saved');
      expect(collection.failed, isFalse);
    },
  );
}
