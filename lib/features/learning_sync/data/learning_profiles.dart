import 'dart:io';
import 'dart:isolate';

import 'package:drift/drift.dart' show LazyDatabase;
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as sqlite;

import '../../../core/db/app_database.dart';
import '../../../core/storage/book_storage_paths.dart';
import '../domain/sync_models.dart';
import 'learning_journal.dart';

/// The guest shelf and each opted-in profile have disjoint files. A profile
/// folder is published only after the entire snapshot and all copies succeed.
class LearningProfiles {
  LearningProfiles(this.root);
  final Directory root;
  static const _dbName = 'learning.sqlite3';

  Directory directory(String owner) {
    if (!SyncKeys.hash.hasMatch(owner)) throw SyncFailure.unauthorized;
    return Directory(p.join(root.path, 'profiles', owner));
  }

  Directory books(String owner) =>
      Directory(p.join(directory(owner).path, 'books'));
  File database(String owner) => File(p.join(directory(owner).path, _dbName));
  bool exists(String owner) {
    final folder = directory(owner);
    if (FileSystemEntity.isLinkSync(folder.parent.path) ||
        FileSystemEntity.isLinkSync(folder.path) ||
        FileSystemEntity.isLinkSync(books(owner).path) ||
        FileSystemEntity.isLinkSync(database(owner).path)) {
      throw SyncFailure.unauthorized;
    }
    return database(owner).existsSync();
  }

  AppDatabase open(String owner) {
    final file = database(owner);
    final db = AppDatabase(
      LazyDatabase(() async {
        if (!exists(owner)) {
          throw const SyncFailure(
            'missing_profile',
            '本机账号资料暂不可用，请重新登录并检查存储空间。',
          );
        }
        preservePreUpgradeDatabaseSnapshotIfNeeded(file, targetVersion: 6);
        return NativeDatabase.createInBackground(file);
      }),
    );
    LearningJournal(db, owner);
    return db;
  }

  Future<void> prepare({
    required AppDatabase guest,
    required String owner,
    required bool copyGuest,
    required void Function() check,
  }) async {
    final destination = directory(owner);
    check();
    if (guest.learningChanges != null) throw SyncFailure.unauthorized;
    if (exists(owner)) return;
    if (await destination.exists()) {
      throw const SyncFailure('incomplete', '本机账号目录不完整。已保留原文件，请检查存储空间。');
    }
    await destination.parent.create(recursive: true);
    if (await FileSystemEntity.isLink(destination.parent.path)) {
      throw SyncFailure.unauthorized;
    }
    final temporary = await destination.parent.createTemp('.creating-');
    try {
      final file = File(p.join(temporary.path, _dbName));
      await Directory(p.join(temporary.path, 'books')).create();
      if (copyGuest) {
        // Serialize with guest writes and include committed WAL records.
        await guest.customStatement('VACUUM INTO ?', [file.path]);
        check();
        await _migrateSnapshot(root.path, temporary.path, owner);
      } else {
        final empty = AppDatabase(NativeDatabase.createInBackground(file));
        try {
          await empty.customSelect('SELECT 1').get();
        } finally {
          await empty.close();
        }
      }
      check();
      if (await destination.exists()) throw SyncFailure.stopped;
      await temporary.rename(destination.path);
    } finally {
      if (await temporary.exists()) await temporary.delete(recursive: true);
    }
  }
}

Future<void> _migrateSnapshot(String root, String staged, String owner) =>
    Isolate.run(() {
      final db = sqlite.sqlite3.open(
        p.join(staged, LearningProfiles._dbName),
        mode: sqlite.OpenMode.readWrite,
      );
      try {
        if (db
            .select("SELECT 1 FROM sqlite_master WHERE name='learning_state'")
            .isNotEmpty) {
          throw SyncFailure.unauthorized;
        }
        db.execute('PRAGMA secure_delete=ON');
        db.execute('DELETE FROM ai_cache');
        // The guest-only upgrade log is never part of an account profile.
        db.execute('DROP TABLE IF EXISTS v1_migration_history');
        final rows = db.select('SELECT id,file_path,cover_path FROM books');
        for (final row in rows) {
          final id = row['id'] as String;
          if (!BookStoragePaths.validManagedId(id)) {
            throw const SyncFailure('unmanaged', '这本书的旧路径无法安全复制。请改用空白账号书架。');
          }
          String? copy(String? path, {bool cover = false}) {
            if (path == null || path.isEmpty || path.startsWith('scan://')) {
              return path;
            }
            final name = BookStoragePaths.toStoredRelativePath(
              path,
              booksRoot: root,
            );
            final expected = cover
                ? {'${id}_cover.img', '${id}_cover.png'}
                : {'$id.txt', '$id.pdf', '$id.epub'};
            if (!expected.contains(name)) {
              if (cover) return null;
              throw const SyncFailure(
                'unmanaged',
                '本机含未迁入书库的旧文件。请先重新导入，或使用空白账号书架。',
              );
            }
            final original = File(p.join(root, name));
            if (FileSystemEntity.typeSync(original.path, followLinks: false) !=
                FileSystemEntityType.file) {
              if (cover) return null;
              throw const SyncFailure(
                'missing_file',
                '有书籍缺少原文件。请重新导入，或选择使用空白账号书架。',
              );
            }
            final copied = original.copySync(p.join(staged, 'books', name));
            if (copied.lengthSync() != original.lengthSync()) {
              throw const SyncFailure('copy', '复制中断，已保留原书架。');
            }
            return p.posix.join('profiles', owner, 'books', name);
          }

          db.execute('UPDATE books SET file_path=?,cover_path=? WHERE id=?', [
            copy(row['file_path'] as String),
            copy(row['cover_path'] as String?, cover: true),
            id,
          ]);
        }
        db.execute('VACUUM');
        if (db.select('PRAGMA quick_check').single.values.first != 'ok') {
          throw const SyncFailure('copy', '复制后未通过完整性检查，已保留原书架。');
        }
      } finally {
        db.close();
      }
    });
