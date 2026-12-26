import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/features/importer/data/legacy_folders.dart';
import 'package:lingfer/features/importer/data/legacy_recovery.dart';
import 'package:lingfer/features/importer/data/legacy_scan_manifest.dart';
import 'package:lingfer/features/importer/data/v1_migration_models.dart';
import 'package:path/path.dart' as p;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('lingfer/test-legacy');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Directory root, imported, docs, scans;
  late LegacyRecovery store;
  late LegacyFolders roots;
  const old =
      '/private/var/mobile/Containers/Data/Application/OLDER/Library/Application Support/Lingfer';
  final calls = <MethodCall>[];
  var saved = true;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('legacy-export-');
    imported = await Directory(
      p.join(root.path, 'Lingfer', 'ImportedBooks'),
    ).create(recursive: true);
    docs = await Directory(p.join(root.path, 'Documents')).create();
    scans = await Directory(p.join(root.path, 'Lingfer', 'ScanBooks')).create();
    roots = {
      LegacyFolder.imported: imported,
      LegacyFolder.documents: docs,
      LegacyFolder.scans: scans,
    };
    store = LegacyRecovery(directories: () async => roots, channel: channel);
    calls.clear();
    saved = true;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return saved;
    });
  });
  tearDown(() async {
    messenger.setMockMethodCallHandler(channel, null);
    await root.delete(recursive: true);
  });
  V1UnsupportedPreservedFile item(String path) => V1UnsupportedPreservedFile(
    fileName: p.basename(path),
    preservedPath: path,
    extension: p.extension(path),
  );
  File file(Directory dir, String leaf) => File(p.join(dir.path, leaf));

  test(
    'Relocated DOCX retains the original, picker receives only the source identity and can be cancelled',
    () async {
      final doc = await file(
        imported,
        '4a0f860c_第 三章.DOCX',
      ).writeAsString('fixture');
      final oldDoc = item('$old/ImportedBooks/${p.basename(doc.path)}');
      final original = (await store.inspect(oldDoc)).single!;
      expect(original.size, 7);
      expect(original.folder, LegacyFolder.imported);
      saved = false;
      expect(await store.saveCopy(original, current: () => true), isFalse);
      saved = true;
      expect(await store.saveCopy(original, current: () => true), isTrue);
      expect(calls, hasLength(2));
      expect(calls.last.method, 'saveCopy');
      expect(calls.last.arguments, {
        'folder': 'imported',
        'leaf': p.basename(doc.path),
        'size': 7,
        'modified': (await doc.lastModified()).millisecondsSinceEpoch ~/ 1000,
      });
      expect(await doc.readAsString(), 'fixture');
      expect(await store.saveCopy(original, current: () => false), isFalse);
      var checks = 0;
      expect(
        await store.saveCopy(original, current: () => ++checks == 1),
        isFalse,
      );
      expect(calls, hasLength(2));
      await doc.writeAsString('different');
      await expectLater(
        store.saveCopy(original, current: () => true),
        throwsFormatException,
      );
      expect(calls, hasLength(2));
    },
  );

  test(
    'Never fall back to a namesake, nested directory, disguised format, linked file or other profile',
    () async {
      final other = await file(docs, 'same.docx').writeAsString('other');
      final outside = await file(root, 'same.docx').writeAsString('private');
      final link = await Link(
        p.join(imported.path, 'linked.docx'),
      ).create(outside.path);
      final nested = await Directory(
        p.join(docs.path, 'books', 'profiles', 'account'),
      ).create(recursive: true);
      final secret = await file(
        nested,
        'private.docx',
      ).writeAsString('private');
      for (final path in [
        '$old/ImportedBooks/same.docx',
        link.path,
        outside.path,
        secret.path,
        '${imported.path}/../ImportedBooks/same.docx',
        (await file(docs, 'empty.docx').create()).path,
        (await file(docs, 'cache.sqlite').writeAsString('private')).path,
        (await file(docs, 'test\u202e.docx').writeAsString('private')).path,
        (await file(docs, 'picture.png').writeAsString('unlisted')).path,
      ]) {
        expect((await store.inspect(item(path))).single, isNull);
      }
      expect(
        (await store.inspect(item(other.path))).single!.folder,
        LegacyFolder.documents,
      );
      expect(
        (await store.inspect(
          item(
            '/var/mobile/Containers/Data/Application/OLD/Documents/same.docx',
          ),
        )).single!.folder,
        LegacyFolder.documents,
      );
      expect(calls, isEmpty);
    },
  );

  test(
    'Reject old directory aliases and invalidate a changed image before a new scan',
    () async {
      final photo = await file(imported, 'page.png').writeAsString('test');
      final manifest = await file(scans, 'book.lingfer_scan.json')
          .writeAsString(
            jsonEncode({
              'pages': [
                {'path': photo.path},
              ],
            }),
          );
      final page = (await store.inspect(item(manifest.path))).single!;
      final other = await imported.rename(p.join(root.path, 'elsewhere'));
      await Link(imported.path).create(other.path);
      expect((await store.inspect(item(manifest.path))).single, isNull);
      await expectLater(store.localImages([page]), throwsFormatException);
      await expectLater(
        store.saveCopy(page, current: () => true),
        throwsFormatException,
      );
      expect(calls, isEmpty);
    },
  );

  test(
    'Damaged caches and missing photos do not collapse the original page numbers or expose metadata',
    () async {
      final photo = await file(imported, 'page.HEIC').writeAsString('image');
      final photo2 = await file(imported, 'page2.JPG').writeAsString('image2');
      final file1 = await file(scans, 'book.lingfer_scan.json').writeAsString(
        jsonEncode({
          'title': 'private scan',
          'pages': [
            {
              'path': '$old/ImportedBooks/page.HEIC',
              'cache': {'cleanedText': 0, 'rawText': ' A '},
            },
            {'path': '$old/ImportedBooks/missing.jpg'},
            null,
            {
              'path': photo2.path,
              'cache': {
                'lines': [
                  {'text': null},
                  {'text': 'B'},
                  false,
                ],
              },
            },
            {
              'path': (await file(
                imported,
                'secret.docx',
              ).writeAsString('unsafe')).path,
            },
          ],
        }),
      );
      final scan = await LegacyScanManifest.load(file1);
      expect(scan.pages.map((page) => page.text), ['A', '', '', 'B', '']);
      final pages = await store.inspect(
        item('$old/ScanBooks/book.lingfer_scan.json'),
      );
      expect(pages.map((page) => page?.leaf), [
        'page.HEIC',
        null,
        null,
        'page2.JPG',
        null,
      ]);
      expect(await store.localImages(pages.nonNulls.toList()), [
        photo.path,
        photo2.path,
      ]);
      expect(await store.saveCopy(pages[3]!, current: () => true), isTrue);
      final wire = jsonEncode(calls.single.arguments);
      for (final text in [
        root.path,
        'private scan',
        'page.HEIC',
        'secret.docx',
        'cache',
        'image2',
      ]) {
        expect(wire, isNot(contains(text)));
      }
      expect(await file1.exists(), isTrue);
    },
  );

  test(
    'Oversized or corrupt metadata is never removed and no file is shared automatically',
    () async {
      final source = await file(
        scans,
        'bad.lingfer_scan.json',
      ).writeAsString('{"pages":[');
      await expectLater(
        store.inspect(item(source.path)),
        throwsFormatException,
      );
      final handle = await source.open(mode: FileMode.append);
      await handle.truncate(32 * 1024 * 1024 + 1);
      await handle.close();
      await expectLater(
        store.inspect(item(source.path)),
        throwsFormatException,
      );
      expect(await source.length(), 32 * 1024 * 1024 + 1);
      expect(calls, isEmpty);
    },
  );
}
