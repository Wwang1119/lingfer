import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/app_preferences.dart';
import '../../../core/storage/preference_write.dart';
import '../../../core/storage/book_storage_paths.dart';
import '../../auth/data/auth_api_client.dart';
import '../../auth/domain/auth_controller.dart';
import '../data/learning_profiles.dart';
import 'sync_models.dart';

/// Private pilot. An enabled build still needs a matching authenticated service
/// and an affirmative selection by this session before sending learning data.
final learningPilotProvider = Provider<bool>(
  (ref) => const bool.fromEnvironment('LINGFER_LEARNING_SYNC'),
);

typedef LearningIdentity = ({
  String origin,
  String owner,
  String userId,
  String sessionId,
});

final learningIdentityProvider = Provider<LearningIdentity?>((ref) {
  if (!ref.watch(learningPilotProvider)) return null;
  final state = ref.watch(authControllerProvider);
  final user = state.user, session = state.session;
  final origin = ref.watch(authApiClientProvider).baseUrl;
  if (!state.isSignedIn ||
      user == null ||
      !user.isActive ||
      session == null ||
      origin.isEmpty ||
      session.sessionId.isEmpty ||
      user.id.isEmpty) {
    return null;
  }
  return (
    origin: origin,
    owner: profileDigest(origin, user.id),
    userId: user.id,
    sessionId: session.sessionId,
  );
});

final learningProfilesProvider = Provider<LearningProfiles>((ref) {
  final path = BookStoragePaths.booksRootPath;
  if (path == null) throw const SyncFailure('storage', '书库还未准备好，请稍后重试。');
  return LearningProfiles(Directory(path));
});

class ActiveProfile extends Notifier<String?> {
  String _key(String owner) => 'lingfer.v2.active.$owner';

  @override
  String? build() {
    final owner = ref.watch(
      learningIdentityProvider.select((identity) => identity?.owner),
    );
    if (owner == null) return null;
    final prefs = ref.watch(sharedPreferencesProvider);
    return prefs?.stored<bool>(_key(owner)) == true ? owner : null;
  }

  Future<void> activate(String owner) async {
    final prefs = ref.read(sharedPreferencesProvider);
    final identity = ref.read(learningIdentityProvider);
    if (identity == null ||
        identity.owner != owner ||
        prefs == null ||
        !ref.read(learningProfilesProvider).exists(owner)) {
      throw SyncFailure.stopped;
    }
    try {
      await writePreferenceChecked(
        prefs,
        () => prefs.setBool(_key(owner), true),
      );
    } catch (_) {
      throw const SyncFailure('storage', '无法记住本机账号，请检查剩余空间。');
    }
    if (!ref.mounted || ref.read(learningIdentityProvider) != identity) {
      throw SyncFailure.stopped;
    }
    state = owner;
  }
}

final activeProfileProvider = NotifierProvider<ActiveProfile, String?>(
  ActiveProfile.new,
);
