import 'dart:io';

import 'package:booking_app/features/booking/data/local/slots_cache.dart';
import 'package:flutter_test/flutter_test.dart';

final _savedAt = DateTime.utc(2026, 12, 7, 17, 5);

const _payload = <Map<String, Object?>>[
  {'start': '2026-12-08T10:00:00Z', 'is_taken': false},
  {'start': '2026-12-08T11:00:00Z', 'is_taken': true},
];

const _otherPayload = <Map<String, Object?>>[
  {'start': '2026-12-09T09:00:00Z', 'is_taken': false},
];

void main() {
  late Directory directory;
  late File file;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('slots_cache_test');
    file = File('${directory.path}/cache/slots.json');
  });

  tearDown(() => directory.delete(recursive: true));

  group('the file', () {
    test('has no copy before the first one was written', () async {
      expect(await FileSlotsCache(file).read('svc-1'), isNull);
    });

    test('gives back what was written, also after a restart', () async {
      await FileSlotsCache(file)
          .write('svc-1', (savedAt: _savedAt, slots: _payload));

      // A second object on the same file is what a restart is.
      final copy = await FileSlotsCache(file).read('svc-1');

      expect(copy?.slots, _payload);
      expect(copy?.savedAt.isAtSameMomentAs(_savedAt), isTrue);
    });

    test('keeps the moment, whatever time zone it was given in', () async {
      await FileSlotsCache(file)
          .write('svc-1', (savedAt: _savedAt.toLocal(), slots: _payload));

      expect(await file.readAsString(), contains('2026-12-07T17:05:00.000Z'));
    });

    test('keeps one copy per service', () async {
      final cache = FileSlotsCache(file);
      final later = _savedAt.add(const Duration(hours: 1));
      await cache.write('svc-1', (savedAt: _savedAt, slots: _payload));
      await cache.write('svc-2', (savedAt: later, slots: _otherPayload));

      final first = await cache.read('svc-1');
      final second = await cache.read('svc-2');

      expect(first?.slots, _payload);
      expect(first?.savedAt.isAtSameMomentAs(_savedAt), isTrue);
      expect(second?.slots, _otherPayload);
      expect(second?.savedAt.isAtSameMomentAs(later), isTrue);
      expect(await cache.read('svc-3'), isNull);
    });

    test('replaces the copy of a service as a whole', () async {
      final cache = FileSlotsCache(file);
      await cache.write('svc-1', (savedAt: _savedAt, slots: _payload));
      await cache.write('svc-2', (savedAt: _savedAt, slots: _otherPayload));

      final later = _savedAt.add(const Duration(hours: 1));
      await cache.write('svc-1', (savedAt: later, slots: const []));

      final copy = await cache.read('svc-1');
      expect(copy?.slots, isEmpty);
      expect(copy?.savedAt.isAtSameMomentAs(later), isTrue);
      expect((await cache.read('svc-2'))?.slots, _otherPayload);
      expect(File('${file.path}.next').existsSync(), isFalse);
    });

    test('loses no copy when two writes are started together', () async {
      final cache = FileSlotsCache(file);

      await Future.wait([
        cache.write('svc-1', (savedAt: _savedAt, slots: _payload)),
        cache.write('svc-2', (savedAt: _savedAt, slots: _otherPayload)),
      ]);

      expect((await cache.read('svc-1'))?.slots, _payload);
      expect((await cache.read('svc-2'))?.slots, _otherPayload);
    });

    for (final (what, content) in [
      ('cut off', '{"svc-1": {"saved_at": "2026-12-07T17:05:00.000Z", "slo'),
      ('something else', '["not", "ours"]'),
      ('without a time', '{"svc-1": {"slots": []}}'),
      (
        'with a time that is none',
        '{"svc-1": {"saved_at": "soon", "slots": []}}',
      ),
      (
        'with slots that are none',
        '{"svc-1": {"saved_at": "2026-12-07T17:05:00.000Z", "slots": [7]}}',
      ),
    ]) {
      test('treats a file that is $what as no copy', () async {
        await file.create(recursive: true);
        await file.writeAsString(content);

        expect(await FileSlotsCache(file).read('svc-1'), isNull);
      });
    }

    test('a damaged copy of one service does not hide another', () async {
      await file.create(recursive: true);
      await file.writeAsString(
        '{"svc-1": 7, "svc-2": {"saved_at": "2026-12-07T17:05:00.000Z", '
        '"slots": [{"start": "2026-12-09T09:00:00Z", "is_taken": false}]}}',
      );
      final cache = FileSlotsCache(file);

      expect(await cache.read('svc-1'), isNull);
      expect((await cache.read('svc-2'))?.slots, _otherPayload);
    });

    test('can be written again after it was damaged', () async {
      await file.create(recursive: true);
      await file.writeAsString('{"svc-1"');
      final cache = FileSlotsCache(file);

      await cache.write('svc-1', (savedAt: _savedAt, slots: _payload));

      expect((await cache.read('svc-1'))?.slots, _payload);
    });

    test('does not throw when it cannot be written', () async {
      // A file where the directory should be.
      await File('${directory.path}/cache').create();
      final cache = FileSlotsCache(file);

      await cache.write('svc-1', (savedAt: _savedAt, slots: _payload));

      expect(await cache.read('svc-1'), isNull);
    });
  });

  group('opening', () {
    test('keeps the copies in a file below the directory', () async {
      final cache = await openSlotsCache(() async => directory);

      await cache.write('svc-1', (savedAt: _savedAt, slots: _payload));

      expect(File('${directory.path}/slots.json').existsSync(), isTrue);
    });

    test('keeps the copies in memory when there is no directory', () async {
      final cache = await openSlotsCache(
        () => throw const FileSystemException('no directory'),
      );

      await cache.write('svc-1', (savedAt: _savedAt, slots: _payload));

      expect(cache, isA<InMemorySlotsCache>());
      expect((await cache.read('svc-1'))?.slots, _payload);
      expect(await cache.read('svc-2'), isNull);
    });
  });
}
