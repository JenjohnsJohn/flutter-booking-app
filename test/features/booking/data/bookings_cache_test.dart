import 'dart:io';

import 'package:booking_app/features/booking/data/local/bookings_cache.dart';
import 'package:flutter_test/flutter_test.dart';

final _savedAt = DateTime.utc(2026, 12, 7, 17, 5);

const _payload = <Map<String, Object?>>[
  {'id': 'bkg-7', 'service_id': 'svc-1', 'start': '2026-12-08T10:00:00Z'},
];

void main() {
  late Directory directory;
  late File file;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('bookings_cache_test');
    file = File('${directory.path}/cache/bookings.json');
  });

  tearDown(() => directory.delete(recursive: true));

  group('the file', () {
    test('has no copy before the first one was written', () async {
      expect(await FileBookingsCache(file).read(), isNull);
    });

    test('gives back what was written, also after a restart', () async {
      await FileBookingsCache(file)
          .write((savedAt: _savedAt, bookings: _payload));

      // A second object on the same file is what a restart is.
      final copy = await FileBookingsCache(file).read();

      expect(copy?.bookings, _payload);
      expect(copy?.savedAt.isAtSameMomentAs(_savedAt), isTrue);
    });

    test('keeps the moment, whatever time zone it was given in', () async {
      await FileBookingsCache(file)
          .write((savedAt: _savedAt.toLocal(), bookings: _payload));

      expect(await file.readAsString(), contains('2026-12-07T17:05:00.000Z'));
    });

    test('replaces the copy as a whole', () async {
      final cache = FileBookingsCache(file);
      await cache.write((savedAt: _savedAt, bookings: _payload));

      final later = _savedAt.add(const Duration(hours: 1));
      await cache.write((savedAt: later, bookings: const []));

      final copy = await cache.read();
      expect(copy?.bookings, isEmpty);
      expect(copy?.savedAt.isAtSameMomentAs(later), isTrue);
      expect(File('${file.path}.next').existsSync(), isFalse);
    });

    for (final (what, content) in [
      (
        'cut off',
        '{"saved_at": "2026-12-07T17:05:00.000Z", "bookings": [{"id"',
      ),
      ('something else', '["not", "ours"]'),
      ('without a time', '{"bookings": []}'),
      ('with a time that is none', '{"saved_at": "soon", "bookings": []}'),
      (
        'with bookings that are none',
        '{"saved_at": "$_savedAt", "bookings": [7]}',
      ),
    ]) {
      test('treats a file that is $what as no copy', () async {
        await file.create(recursive: true);
        await file.writeAsString(content);

        expect(await FileBookingsCache(file).read(), isNull);
      });
    }

    test('can be written again after it was damaged', () async {
      await file.create(recursive: true);
      await file.writeAsString('{"saved_at"');
      final cache = FileBookingsCache(file);

      await cache.write((savedAt: _savedAt, bookings: _payload));

      expect((await cache.read())?.bookings, _payload);
    });

    test('does not throw when it cannot be written', () async {
      // A file where the directory should be.
      await File('${directory.path}/cache').create();
      final cache = FileBookingsCache(file);

      await cache.write((savedAt: _savedAt, bookings: _payload));

      expect(await cache.read(), isNull);
    });
  });

  group('opening', () {
    test('keeps the copy in a file below the directory', () async {
      final cache = await openBookingsCache(() async => directory);

      await cache.write((savedAt: _savedAt, bookings: _payload));

      expect(File('${directory.path}/bookings.json').existsSync(), isTrue);
    });

    test('keeps the copy in memory when there is no directory', () async {
      final cache = await openBookingsCache(
        () => throw const FileSystemException('no directory'),
      );

      await cache.write((savedAt: _savedAt, bookings: _payload));

      expect(cache, isA<InMemoryBookingsCache>());
      expect((await cache.read())?.bookings, _payload);
    });
  });
}
