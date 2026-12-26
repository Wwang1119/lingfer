import 'package:shared_preferences/shared_preferences.dart';

/// The preferences plugin updates its in-memory cache before dispatching a
/// platform write. A failed write must not look like a durable checkpoint.
Future<void> writePreferenceChecked(
  SharedPreferences prefs,
  Future<bool> Function() write,
) async {
  try {
    if (!await write()) throw StateError('Preferences write was rejected');
  } catch (_) {
    try {
      await prefs.reload();
    } catch (_) {
      // Keep the original write error for the caller.
    }
    rethrow;
  }
}
