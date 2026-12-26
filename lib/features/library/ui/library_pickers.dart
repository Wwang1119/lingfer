import 'package:file_picker/file_picker.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/db/app_database.dart';
import '../../learning_sync/domain/learning_scope.dart';
import '../data/scan_recovery.dart';

/// Verified importable book extensions for the current build (`P1`).
const List<String> kVerifiedImportExtensions = <String>['epub', 'txt', 'pdf'];

/// Injectable system file picker wrapper so `LibraryScreen` only requests
/// verified formats (`epub / txt / pdf`) and tests can simulate pick/cancel/error.
abstract interface class LibraryFilePicker {
  Future<String?> pickVerifiedBookFile();
}

class PlatformLibraryFilePicker implements LibraryFilePicker {
  const PlatformLibraryFilePicker();

  @override
  Future<String?> pickVerifiedBookFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: kVerifiedImportExtensions,
    );
    return result?.files.singleOrNull?.path;
  }
}

/// Injectable camera & photo library picker wrapper (`P1`).
abstract interface class LibraryImagePicker {
  Future<String?> captureFromCamera();
  Future<List<String>> pickMultipleFromPhotos();
}

class PlatformLibraryImagePicker implements LibraryImagePicker {
  PlatformLibraryImagePicker({ImagePicker? picker})
    : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<String?> captureFromCamera() async {
    final one = await _picker.pickImage(
      source: ImageSource.camera,
      requestFullMetadata: false,
    );
    return one?.path;
  }

  @override
  Future<List<String>> pickMultipleFromPhotos() async {
    final files = await _picker.pickMultiImage(requestFullMetadata: false);
    return files.map((f) => f.path).where((p) => p.isNotEmpty).toList();
  }
}

Future<List<String>> pickScanImages(
  WidgetRef ref, {
  bool camera = false,
  Book? target,
}) async {
  final context = ref.context;
  final picker = ref.read(libraryImagePickerProvider);
  final inbox = ref.read(scanRecoveryProvider);
  final profile = ref.read(activeProfileProvider);
  bool current() =>
      context.mounted &&
      ref.read(activeProfileProvider) == profile &&
      (ModalRoute.of(context)?.isCurrent ?? true) &&
      TickerMode.valuesOf(context).enabled;
  Future<List<String>> open() async {
    if (!camera) return picker.pickMultipleFromPhotos();
    final path = await picker.captureFromCamera();
    return [?path];
  }

  if (!current()) return const [];
  if (inbox != null) {
    return inbox.pick(
      profile: profile,
      target: target,
      open: open,
      current: current,
    );
  }
  final paths = await open();
  return current() ? paths : const [];
}

final libraryFilePickerProvider = Provider<LibraryFilePicker>(
  (_) => const PlatformLibraryFilePicker(),
);

final libraryImagePickerProvider = Provider<LibraryImagePicker>(
  (_) => PlatformLibraryImagePicker(),
);
