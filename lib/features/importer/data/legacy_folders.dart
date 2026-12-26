import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

enum LegacyFolder { imported, scans, documents }

typedef LegacyFolders = Map<LegacyFolder, Directory>;

/// 1.2.9 used the app's own support folder for ingested files and scans.
Future<LegacyFolders> legacyFolders() async {
  final support = await getApplicationSupportDirectory();
  return {
    LegacyFolder.imported: Directory(
      p.join(support.path, 'Lingfer', 'ImportedBooks'),
    ),
    LegacyFolder.scans: Directory(p.join(support.path, 'Lingfer', 'ScanBooks')),
    LegacyFolder.documents: await getApplicationDocumentsDirectory(),
  };
}
