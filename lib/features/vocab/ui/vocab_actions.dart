import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/vocab_dao.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/vocab_service.dart';

/// Keep the visible card until its own database transaction commits. In
/// particular, never pop the route that replaced a dismissed detail sheet.
Future<bool> applyVocabChange(
  BuildContext context,
  Future<void> Function() change,
) async {
  try {
    await change();
    return true;
  } catch (error) {
    if (context.mounted && ModalRoute.of(context)?.isCurrent != false) {
      await showLingferPlatformAlertDialog(
        context: context,
        title: LingferStrings.vocabUpdateFailed,
        message: error is ReviewSnapshotChanged || error is VocabEditConflict
            ? LingferStrings.vocabEntryChanged
            : LingferStrings.vocabLocalWriteFailed,
        confirmLabel: LingferStrings.confirm,
      );
    }
    return false;
  }
}

Future<bool> confirmRemoveSavedCard(
  BuildContext context,
  WidgetRef ref,
  VocabWithSource item,
) async {
  final svc = ref.read(vocabServiceProvider);
  final confirmed = await showLingferPlatformAlertDialog(
    context: context,
    title: LingferStrings.removeCardTitle(item.entry.lemma),
    message: LingferStrings.removeCardDetails(item.isMastered),
    cancelLabel: LingferStrings.cancel,
    confirmLabel: LingferStrings.delete,
    isDestructive: true,
  );
  if (!context.mounted ||
      confirmed != true ||
      !identical(svc, ref.read(vocabServiceProvider))) {
    return false;
  }
  return applyVocabChange(context, () => svc.deleteSavedCard(item));
}

Future<bool> confirmRemoveExample(
  BuildContext context,
  WidgetRef ref,
  VocabWithSource item,
  VocabContext example,
) async {
  final svc = ref.read(vocabServiceProvider);
  final sentence = example.sentence.trim();
  final snippet = sentence.characters.take(120).toString();
  final preview = snippet.length < sentence.length ? '$snippet…' : snippet;
  final impact = item.contexts.length == 1
      ? LingferVocabStrings.lastImpact
      : example.isPrimary
      ? LingferVocabStrings.promoteImpact
      : LingferVocabStrings.removeImpact;
  final confirmed = await showLingferPlatformAlertDialog(
    context: context,
    title: LingferVocabStrings.removeTitle,
    message: preview.isEmpty ? impact : '$preview\n\n$impact',
    cancelLabel: LingferStrings.cancel,
    confirmLabel: LingferStrings.delete,
    isDestructive: true,
  );
  if (!context.mounted ||
      confirmed != true ||
      ModalRoute.of(context)?.isCurrent == false ||
      !identical(svc, ref.read(vocabServiceProvider))) {
    return false;
  }
  return applyVocabChange(
    context,
    () => svc.deleteSingleContext(
      vocabId: item.entry.id,
      contextId: example.id,
      expected: example,
    ),
  );
}
