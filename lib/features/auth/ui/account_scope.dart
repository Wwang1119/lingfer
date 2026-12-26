import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../learning_sync/domain/learning_scope.dart';
import '../data/auth_api_client.dart';
import '../domain/auth_controller.dart';

/// A destructive confirmation is valid only in the account, session and
/// local profile that supplied the disclosure. Token refresh preserves it.
typedef AccountScope = ({
  String origin,
  String user,
  String session,
  String? profile,
  bool pilot,
});

final accountScopeProvider = Provider.autoDispose<AccountScope?>((ref) {
  final auth = ref.watch(authControllerProvider);
  final user = auth.user;
  final session = auth.session;
  if (!auth.isSignedIn || user == null || session == null) return null;
  return (
    origin: ref.watch(authApiClientProvider).baseUrl,
    user: user.id,
    session: session.sessionId,
    profile: ref.watch(activeProfileProvider),
    pilot: ref.watch(learningPilotProvider),
  );
});
