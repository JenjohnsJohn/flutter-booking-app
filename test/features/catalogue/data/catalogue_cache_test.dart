import 'dart:io';

import 'package:booking_app/features/catalogue/data/local/catalogue_cache.dart';
import 'package:flutter_test/flutter_test.dart';

final _savedAt = DateTime.utc(2026, 12, 7, 17, 5);

const _payload = <Map<String, Object?>>[
  {'id': 'svc-1', 'name': 'Wash', 'duration_minutes': 30, 'price_cents': 1900},
];

void main() {
  late Directory directory;
  late File file;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('catalogue_cache_test');
    file = File('${directory.path}/cache/catalogue.json');
  });

  tearDown(() => directory.delete(recursive: true));

  group('the file', () {
    test('has no copy before the first one was written', () async {
      expect(await FileCatalogueCache(file).read(), isNull);
    });

    test('gives back what was written, also after a restart', () async {
      await FileCatalogueCache(file)
          .write((savedAt: _savedAt, services: _payload));

      // A second object on the same file is what a restart is.
      final copy = await FileCatalogueCache(file).read();

      expect(copy?.services, _payload);
      expect(copy?.savedAt.isAtSameMomentAs(_savedAt), isTrue);
    });

    test('keeps the moment, whatever time zone it was given in', () async {
      await FileCatalogueCache(file)
          .write((savedAt: _savedAt.toLocal(), services: _payload));

      expect(await file.readAsString(), contains('2026-12-07T17:05:00.000Z'));
    });

    test('replaces the copy as a whole', () async {
      final cache = FileCatalogueCache(file);
      await cache.write((savedAt: _savedAt, services: _payload));

      final later = _savedAt.add(const Duration(hours: 1));
      await cache.write((savedAt: later, services: const []));

      final copy = await cache.read();
      expect(copy?.services, isEmpty);
      expect(copy?.savedAt.isAtSameMomentAs(later), isTrue);
      expect(File('${file.path}.next').existsSync(), isFalse);
    });

    for (final (what, content) in [
      (
        'cut off',
        '{"saved_at": "2026-12-07T17:05:00.000Z", "services": [{"id"',
      ),
      ('something else', '["not", "ours"]'),
      ('without a time', '{"services": []}'),
      ('with a time that is none', '{"saved_at": "soon", "services": []}'),
      (
        'with services that are none',
        '{"saved_at": "$_savedAt", "services": [7]}',
      ),
    ]) {
      test('treats a file that is $what as no copy', () async {
        await file.create(recursive: true);
        await file.writeAsString(content);

        expect(await FileCatalogueCache(file).read(), isNull);
      });
    }

    test('can be written again after it was damaged', () async {
      await file.create(recursive: true);
      await file.writeAsString('{"saved_at"');
      final cache = FileCatalogueCache(file);

      await cache.write((savedAt: _savedAt, services: _payload));

      expect((await cache.read())?.services, _payload);
    });

    test('does not throw when it cannot be written', () async {
      // A file where the directory should be.
      await File('${directory.path}/cache').create();
      final cache = FileCatalogueCache(file);

      await cache.write((savedAt: _savedAt, services: _payload));

      expect(await cache.read(), isNull);
    });
  });

  group('opening', () {
    test('keeps the copy in a file below the directory', () async {
      final cache = await openCatalogueCache(() async => directory);

      await cache.write((savedAt: _savedAt, services: _payload));

      expect(File('${directory.path}/catalogue.json').existsSync(), isTrue);
    });

    test('keeps the copy in memory when there is no directory', () async {
      final cache = await openCatalogueCache(
        () => throw const FileSystemException('no directory'),
      );

      await cache.write((savedAt: _savedAt, services: _payload));

      expect(cache, isA<InMemoryCatalogueCache>());
      expect((await cache.read())?.services, _payload);
    });
  });
}
