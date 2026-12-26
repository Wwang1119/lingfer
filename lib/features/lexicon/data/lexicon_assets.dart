import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

final class _Asset {
  const _Asset(this.bytes, this.digest);
  final int bytes;
  final String digest;

  factory _Asset.parse(Object? data) {
    if (data case {'bytes': int length, 'sha256': String digest}
        when length > 0 &&
            length < 15 * 1024 * 1024 &&
            RegExp(r'^[a-f0-9]{64}$').hasMatch(digest)) {
      return _Asset(length, digest);
    }
    throw const FormatException('Invalid dictionary asset description');
  }
}

Future<bool> _matches(String path, _Asset expected) async {
  final file = File(path);
  if (await FileSystemEntity.type(path, followLinks: false) !=
          FileSystemEntityType.file ||
      await file.length() != expected.bytes) {
    return false;
  }
  final digest = await sha256.bind(file.openRead()).single;
  return digest.toString() == expected.digest;
}

Future<bool> _checkFile(String path, _Asset expected) =>
    Isolate.run(() => _matches(path, expected));

/// The bundled copy is authoritative. Publish a complete, verified file with a
/// same-directory rename. A crash must not turn a partial copy into a cache hit.
final class LexiconAssets {
  const LexiconAssets._(this.path, this.stopwords);

  final String path;
  final Set<String> stopwords;
  static const _root = 'assets/lexicon/';
  static final _pending = <String, Future<void>>{};

  static Future<LexiconAssets> load({
    required Directory support,
    required AssetBundle bundle,
  }) async {
    final metadata = jsonDecode(
      await bundle.loadString('${_root}manifest.json'),
    );
    if (metadata is! Map ||
        metadata['version'] != 1 ||
        metadata['files'] is! Map) {
      throw const FormatException('Unsupported dictionary manifest');
    }
    final files = metadata['files'] as Map;
    final db = _Asset.parse(files['lexicon.db']);
    final text = _Asset.parse(files['stopwords.txt']);
    final data = await bundle.load('${_root}stopwords.txt');
    final bytes = Uint8List.sublistView(data);
    if (bytes.length != text.bytes ||
        sha256.convert(bytes).toString() != text.digest) {
      throw const FormatException('Incorrect stopword asset');
    }
    final stopwords = utf8
        .decode(bytes)
        .split('\n')
        .map((s) => s.trim().toLowerCase())
        .where((s) => s.isNotEmpty)
        .toSet();
    final directory = Directory(p.join(support.path, 'LingferV2'));
    await directory.create(recursive: true);
    if (await FileSystemEntity.type(directory.path, followLinks: false) !=
        FileSystemEntityType.directory) {
      throw const FileSystemException('Unexpected dictionary directory');
    }
    final target = p.join(directory.path, 'lexicon_v2.db');
    final key = '${p.normalize(target)}:${db.digest}';
    final pending = _pending.putIfAbsent(
      key,
      () => _install(target, directory, db, bundle),
    );
    try {
      await pending;
    } finally {
      if (identical(_pending[key], pending)) _pending.remove(key);
    }
    return LexiconAssets._(target, Set.unmodifiable(stopwords));
  }

  static Future<void> _install(
    String path,
    Directory directory,
    _Asset expected,
    AssetBundle bundle,
  ) async {
    final type = await FileSystemEntity.type(path, followLinks: false);
    if (type != FileSystemEntityType.notFound &&
        type != FileSystemEntityType.file) {
      throw const FileSystemException('Unexpected dictionary path');
    }
    if (type == FileSystemEntityType.file && await _checkFile(path, expected)) {
      return;
    }
    final data = await bundle.load('${_root}lexicon.db');
    if (data.lengthInBytes != expected.bytes) {
      throw const FormatException('Incomplete dictionary asset');
    }
    final staging = await directory.createTemp('.dictionary-');
    try {
      final copy = File(p.join(staging.path, 'copy.db'));
      await copy.writeAsBytes(Uint8List.sublistView(data), flush: true);
      if (!await _checkFile(copy.path, expected)) {
        throw const FormatException('Incorrect dictionary asset');
      }
      await copy.rename(path);
    } finally {
      await staging.delete(recursive: true);
    }
  }
}
