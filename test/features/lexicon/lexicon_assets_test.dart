import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/features/lexicon/data/lexicon_repository.dart';
import 'package:path/path.dart' as p;

class _Assets extends CachingAssetBundle {
  final overrides = <String, Uint8List>{};
  int copies = 0;
  Completer<void>? waiting;
  bool fail = false;
  @override
  Future<ByteData> load(String key) async {
    if (key.endsWith('lexicon.db')) {
      copies++;
      await waiting?.future;
      if (fail) throw const FileSystemException('interrupted');
    }
    if (overrides[key] case final data?) return ByteData.sublistView(data);
    return rootBundle.load(key);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const dictionary = 'assets/lexicon/lexicon.db';
  const stopwords = 'assets/lexicon/stopwords.txt';
  late _Assets bundle;
  late Directory directory;
  late Directory support;
  late Directory parent;
  late File cached;
  late Uint8List expected;
  setUpAll(() async {
    expected = Uint8List.sublistView(await rootBundle.load(dictionary));
    final manifest = jsonDecode(
      await rootBundle.loadString('assets/lexicon/manifest.json'),
    );
    expect(
      manifest['files']['lexicon.db']['sha256'],
      sha256.convert(expected).toString(),
    );
  });
  setUp(() async {
    bundle = _Assets();
    directory = await Directory.systemTemp.createTemp('lingfer-dictionary-');
    support = Directory(p.join(directory.path, '双端 测试 # ? %'));
    await support.create();
    parent = Directory(p.join(support.path, 'LingferV2'));
    cached = File(p.join(parent.path, 'lexicon_v2.db'));
  });
  tearDown(() => directory.delete(recursive: true));
  Future<SqliteLexiconRepository> open() =>
      SqliteLexiconRepository.openFromAssets(bundle: bundle, support: support);

  void verify(SqliteLexiconRepository db) {
    try {
      expect(db.lemmaOf('went'), 'go');
      expect(db.lookup('significant')?.shortZh, isNotEmpty);
      expect(db.stopwords, contains('the'));
      expect(db.baseLemmasFor(['children', 'ran']), {'child', 'run'});
    } finally {
      db.close();
    }
  }

  test(
    'a verified dictionary can reopen without loading another asset copy',
    () async {
      verify(await open());
      expect(bundle.copies, 1);
      bundle.fail = true;
      verify(await open());
      expect(bundle.copies, 1);
      expect(await cached.length(), expected.length);
      expect(await parent.list().length, 1);
    },
  );

  test(
    'truncated and same-size stale copies recover before the first query',
    () async {
      await parent.create();
      await cached.writeAsBytes(expected.sublist(0, 65536));
      verify(await open());
      final damaged = Uint8List.fromList(expected)..[expected.length - 1] ^= 1;
      await cached.writeAsBytes(damaged);
      verify(await open());
      expect(bundle.copies, 2);
      expect(
        await sha256.bind(cached.openRead()).single,
        sha256.convert(expected),
      );
      expect(await parent.list().length, 1);
    },
  );

  test(
    'eight readers share an atomic install and own independent read-only connections',
    () async {
      bundle.waiting = Completer<void>();
      final readers = Future.wait(List.generate(8, (_) => open()));
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(await cached.exists(), isFalse);
      bundle.waiting!.complete();
      final loaded = await readers;
      for (final reader in loaded) {
        verify(reader);
      }
      expect(bundle.copies, 1);
      expect(loaded.toSet(), hasLength(8));
      expect(await parent.list().length, 1);
    },
  );

  test(
    'bad bundles and interrupted installs leave the old file intact and can retry',
    () async {
      await parent.create();
      await cached.writeAsString('previous-version');
      bundle.fail = true;
      await expectLater(open(), throwsA(isA<FileSystemException>()));
      bundle.fail = false;
      bundle.overrides[dictionary] = Uint8List(expected.length);
      await expectLater(open(), throwsFormatException);
      bundle.overrides[dictionary] = Uint8List(7000);
      await expectLater(open(), throwsFormatException);
      bundle.overrides[stopwords] = Uint8List(12);
      await expectLater(open(), throwsFormatException);
      expect(await cached.readAsString(), 'previous-version');
      expect(await parent.list().length, 1);
      bundle.overrides.clear();
      verify(await open());
      expect(await parent.list().length, 1);
    },
  );

  test(
    'unexpected links never redirect copies or overwrite an external file',
    () async {
      final external = await Directory(
        p.join(directory.path, 'outside'),
      ).create();
      final original = await File(
        p.join(external.path, 'source'),
      ).writeAsString('original');
      final redirect = await Link(parent.path).create(external.path);
      await expectLater(open(), throwsA(isA<FileSystemException>()));
      expect(await external.list().length, 1);
      await redirect.delete();
      await parent.create();
      await Link(cached.path).create(original.path);
      await expectLater(open(), throwsA(isA<FileSystemException>()));
      expect(await original.readAsString(), 'original');
      expect(await Link(cached.path).exists(), isTrue);
      expect(bundle.copies, 0);
    },
  );
}
