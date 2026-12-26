import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/features/library/data/scan_recovery.dart';
import 'package:shared_preferences/shared_preferences.dart';

final now = DateTime.utc(2026, 12, 26, 11);
final target = Book(
  id: 'original',
  title: 'Private book',
  author: 'Private author',
  sourceType: 'scan',
  filePath: 'scan://original',
  progressPercent: .5,
  addedAt: now,
);

Future<SharedPreferences> fresh([Object? marker]) async {
  SharedPreferences.setMockInitialValues({ScanRecovery.markerKey: ?marker});
  return SharedPreferences.getInstance();
}

Future<String> interrupted({String? profile, Book? book}) async {
  final prefs = await fresh();
  final inbox = ScanRecovery(
    preferences: prefs,
    now: () => now,
    readLost: () async => [],
  );
  late String snapshot;
  await inbox.pick(
    profile: profile,
    target: book,
    current: () => true,
    open: () async {
      snapshot = prefs.getString(ScanRecovery.markerKey)!;
      return ['/photos/private.jpeg'];
    },
  );
  expect(prefs.containsKey(ScanRecovery.markerKey), false);
  return snapshot;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory base;
  late Directory dir;
  late File kept;
  setUp(() {
    base = Directory.systemTemp.createTempSync('scan-recovery-');
    dir = Directory('${base.path}/cache')..createSync();
    kept = File('${dir.path}/page.jpeg')..writeAsStringSync('content');
  });
  tearDown(() => base.deleteSync(recursive: true));

  test(
    'restart drains once and releases only to the correct shelf and original edition',
    () async {
      final raw = await interrupted(profile: 'private-profile', book: target);
      for (final secret in [
        'private',
        'Private',
        'original',
        'scan://',
        'jpeg',
        '/photos',
      ]) {
        expect(raw, isNot(contains(secret)));
      }
      final prefs = await fresh(raw);
      var count = 0;
      final inbox = ScanRecovery(
        preferences: prefs,
        now: () => now,
        cacheDirectory: () async => dir,
        readLost: () async {
          count++;
          return [kept.path];
        },
      );
      final attempts = await Future.wait([
        inbox.forShelf(null),
        inbox.forShelf('B'),
        inbox.forShelf('private-profile'),
      ]);
      expect(attempts.take(2), [null, null]);
      final item = attempts.last!;
      expect(item.paths, [kept.path]);
      expect(item.append, true);
      expect(item.accepts(target), true);
      expect(item.accepts(target.copyWith(title: 'Edited title')), true);
      expect(item.accepts(target.copyWith(id: 'replacement')), false);
      expect(
        item.accepts(
          target.copyWith(addedAt: now.add(const Duration(hours: 1))),
        ),
        false,
      );
      expect(item.accepts(target.copyWith(sourceType: 'txt')), false);
      expect(prefs.containsKey(ScanRecovery.markerKey), false);
      expect(inbox.consume(item, null), false);
      expect(inbox.consume(item, 'B'), false);
      expect(inbox.consume(item, 'private-profile'), true);
      expect(inbox.consume(item, 'private-profile'), false);
      expect(await inbox.forShelf('private-profile'), isNull);
      expect(count, 1);
    },
  );

  test(
    'recover only regular non-empty files in the picker cache, never mutate outside files',
    () async {
      final outside = File('${base.path}/original.jpg')
        ..writeAsStringSync('preserve');
      final empty = File('${dir.path}/empty.jpg')..createSync();
      final shortcut = Link('${dir.path}/shortcut.jpg')
        ..createSync(outside.path);
      final nested = Link('${dir.path}/nested')..createSync(base.path);
      final prefs = await fresh(await interrupted());
      final inbox = ScanRecovery(
        preferences: prefs,
        now: () => now,
        cacheDirectory: () async => dir,
        readLost: () async => [
          kept.path,
          '${dir.path}/reclaimed.jpg',
          empty.path,
          dir.path,
          shortcut.path,
          '${nested.path}/original.jpg',
          outside.path,
          '${dir.path}/../original.jpg',
          'relative.jpg',
        ],
      );
      final batch = (await inbox.forShelf(null))!;
      expect(batch.append, false);
      expect(batch.paths, [kept.path]);
      expect(batch.missing, 8);
      expect(outside.readAsStringSync(), 'preserve');
      expect(kept.existsSync(), true);
    },
  );

  test(
    'expired, future, absent or malformed intents drain but never reveal the result',
    () async {
      final raw = await interrupted();
      final data = jsonDecode(raw) as Map;
      for (final value in [
        null,
        5,
        'text',
        '{}',
        jsonEncode({...data, 'target': null}),
        jsonEncode({...data, 'shelf': 42}),
        jsonEncode({
          ...data,
          'at': now.subtract(const Duration(hours: 25)).millisecondsSinceEpoch,
        }),
        jsonEncode({
          ...data,
          'at': now.add(const Duration(hours: 1)).millisecondsSinceEpoch,
        }),
      ]) {
        final prefs = await fresh(value);
        var count = 0;
        final inbox = ScanRecovery(
          preferences: prefs,
          now: () => now,
          cacheDirectory: () async => dir,
          readLost: () async {
            count++;
            return [kept.path];
          },
        );
        expect(await inbox.forShelf(null), isNull);
        expect(prefs.containsKey(ScanRecovery.markerKey), false);
        expect(count, 1);
      }
    },
  );

  test(
    'a stale picker cannot publish after a profile change, nor overlap a new request',
    () async {
      final prefs = await fresh();
      final inbox = ScanRecovery(
        preferences: prefs,
        now: () => now,
        readLost: () async => [],
      );
      final opened = Completer<void>();
      final result = Completer<List<String>>();
      var visible = true;
      final first = inbox.pick(
        profile: 'A',
        current: () => visible,
        open: () {
          opened.complete();
          return result.future;
        },
      );
      await opened.future;
      expect(
        await inbox.pick(
          profile: 'B',
          current: () => true,
          open: () => fail('picker overlapped'),
        ),
        isEmpty,
      );
      visible = false;
      result.complete([kept.path]);
      expect(await first, isEmpty);
      expect(prefs.containsKey(ScanRecovery.markerKey), false);
      await expectLater(
        inbox.pick(
          profile: 'B',
          current: () => true,
          open: () => throw StateError('blocked'),
        ),
        throwsStateError,
      );
      expect(prefs.containsKey(ScanRecovery.markerKey), false);
      expect(
        await inbox.pick(
          profile: 'B',
          current: () => true,
          open: () async => [kept.path],
        ),
        [kept.path],
      );
    },
  );

  test(
    'cancelled selections stay silent and plugin failures give a recoverable notice',
    () async {
      for (final fail in [false, true]) {
        final prefs = await fresh(await interrupted());
        final inbox = ScanRecovery(
          preferences: prefs,
          now: () => now,
          readLost: () async {
            if (fail) throw const FileSystemException('gone');
            return [];
          },
        );
        final batch = await inbox.forShelf(null);
        if (fail) {
          expect(batch!.paths, isEmpty);
        } else {
          expect(batch, isNull);
        }
        expect(prefs.containsKey(ScanRecovery.markerKey), false);
      }
    },
  );
}
