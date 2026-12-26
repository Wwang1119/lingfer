import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/providers.dart';
import '../../../core/db/tables.dart';
import '../../../core/errors/app_error.dart';
import '../../../shared/widgets/widgets.dart';
import '../../importer/data/import_service.dart';
import '../../library/ui/library_pickers.dart';
import '../domain/vocab_source_resolver.dart';
import 'vocab_source_shelf.dart';

export 'vocab_context_card_and_edit.dart';

/// Editorial provenance pill distinguishing dictionary, AI contextual
/// inference, and user-revised meanings (`L1.1`).
class VocabSenseSourcePill extends StatelessWidget {
  const VocabSenseSourcePill({required this.senseSource, super.key});

  final String senseSource;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final label = switch (senseSource) {
      VocabSenseSource.user => LingferStrings.senseSourceUser,
      VocabSenseSource.ai => LingferStrings.senseSourceAi,
      VocabSenseSource.dictionary => LingferStrings.senseSourceDictionary,
      _ => '',
    };
    if (label.isEmpty) return const SizedBox.shrink();
    final isUser = senseSource == VocabSenseSource.user;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: isUser
            ? palette.brand.withValues(alpha: 0.12)
            : palette.background,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: isUser
              ? palette.brand.withValues(alpha: 0.35)
              : palette.divider,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: isUser ? palette.brand : palette.inkSecondary,
          fontSize: LingferTokens.fontSizeCaption - 2,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// Verifies reliable paragraph match before jumping to Reader, or presents
/// [MissingSourceRecoverySheet] (`在本机选择原文` / `继续复习`) (`L1.4`).
Future<void> navigateToVerifiedVocabSource({
  required BuildContext context,
  required WidgetRef ref,
  required VocabEntry entry,
  VocabContext? targetContext,
  required String fallbackTitle,
  VoidCallback? onBeforePushReader,
}) async {
  final bookId = targetContext?.bookId ?? entry.bookId;
  final paragraphId = targetContext?.paragraphId ?? entry.paragraphId;
  final sentence = targetContext?.sentence ?? entry.sentence;
  final surface = targetContext?.surface ?? entry.surface;

  final db = ref.read(appDatabaseProvider);
  bool cancelled() =>
      !context.mounted ||
      ModalRoute.of(context)?.isCurrent == false ||
      !identical(db, ref.read(appDatabaseProvider));
  Future<void> showError(String message) => showLingferPlatformAlertDialog(
    context: context,
    title: LingferStrings.jumpToSource,
    message: message,
    confirmLabel: LingferStrings.confirm,
  );
  SourceJumpResolution? result;
  try {
    result = await VocabSourceResolver.resolveJump(
      booksDao: db.booksDao,
      readerDao: db.readerDao,
      vocabDao: db.vocabDao,
      vocabId: entry.id,
      contextId: targetContext?.id,
      bookId: bookId,
      paragraphId: paragraphId,
      sentence: sentence,
      surface: surface,
      lemma: entry.lemma,
      fallbackTitle: fallbackTitle,
      cancelled: cancelled,
    );
  } catch (_) {
    if (!cancelled()) await showError(LingferVocabStrings.sourceFailed);
    return;
  }
  if (!context.mounted || cancelled()) return;
  if (result.kind == SourceJumpResolutionKind.changed) {
    await showError(LingferVocabStrings.sourceChanged);
    return;
  }
  if (!result.canJump) {
    final unreliable =
        result.kind == SourceJumpResolutionKind.unreliableLocation;
    result = await LingferBottomSheetShell.show<SourceJumpResolution>(
      context: context,
      builder: (_) => MissingSourceRecoverySheet(
        entry: entry,
        targetContext: targetContext,
        sourceTitle: fallbackTitle,
        initialUnreliableHint: unreliable,
        fromReview: onBeforePushReader == null,
      ),
    );
  }
  if (!context.mounted || cancelled() || result == null || !result.canJump) {
    return;
  }
  final router = GoRouter.of(context);
  final location = LingferRoutes.readerPath(
    result.bookId,
    paragraphId: result.paragraphId,
    highlightWord: result.highlightWord,
    wordOffset: result.wordOffset,
  );
  onBeforePushReader?.call();
  await router.push<void>(location);
}

class MissingSourceRecoverySheet extends ConsumerStatefulWidget {
  const MissingSourceRecoverySheet({
    required this.entry,
    required this.sourceTitle,
    this.fromReview = false,
    this.targetContext,
    this.initialUnreliableHint = false,
    super.key,
  });

  final VocabEntry entry;
  final VocabContext? targetContext;
  final String sourceTitle;
  final bool initialUnreliableHint;
  final bool fromReview;

  @override
  ConsumerState<MissingSourceRecoverySheet> createState() =>
      _MissingSourceRecoverySheetState();
}

class _MissingSourceRecoverySheetState
    extends ConsumerState<MissingSourceRecoverySheet> {
  bool _isBusy = false;
  bool _checking = false;
  String? _statusMessage;

  Future<void> _choose({required bool shelf}) async {
    if (_isBusy) return;
    final db = ref.read(appDatabaseProvider);
    bool cancelled() =>
        !mounted ||
        ModalRoute.of(context)?.isCurrent == false ||
        !identical(db, ref.read(appDatabaseProvider));
    setState(() {
      _isBusy = true;
      _statusMessage = null;
    });
    var opening = !shelf;
    try {
      final String? id;
      if (shelf) {
        id = await LingferBottomSheetShell.show<String>(
          context: context,
          builder: (_) => const VocabSourceShelf(),
        );
      } else {
        final path = await ref
            .read(libraryFilePickerProvider)
            .pickVerifiedBookFile();
        if (path == null || cancelled()) return;
        opening = false;
        setState(() => _checking = true);
        id = await ref
            .read(importServiceProvider)
            .importFromFile(File(path), cancelled: cancelled);
      }
      if (id == null || cancelled()) return;
      if (shelf && mounted) setState(() => _checking = true);
      final row = widget.targetContext;
      final entry = widget.entry;
      final result = await VocabSourceResolver.tryRelinkToBook(
        booksDao: db.booksDao,
        readerDao: db.readerDao,
        vocabDao: db.vocabDao,
        vocabId: entry.id,
        contextId: row?.id,
        candidateBookId: id,
        sentence: row?.sentence ?? entry.sentence,
        surface: row?.surface ?? entry.surface,
        lemma: entry.lemma,
        expectedSource: (
          bookId: row?.bookId ?? entry.bookId,
          paragraphId: row?.paragraphId ?? entry.paragraphId,
        ),
        cancelled: cancelled,
      );
      if (!mounted || cancelled()) return;
      if (result.canJump) {
        Navigator.of(context).pop(result);
      } else {
        _statusMessage = result.kind == SourceJumpResolutionKind.changed
            ? LingferVocabStrings.sourceChanged
            : LingferStrings.relinkNoReliableMatch;
      }
    } on LingferError catch (err) {
      _statusMessage = err.userMessage;
    } catch (_) {
      _statusMessage = opening
          ? LingferVocabStrings.pickerFailed
          : shelf
          ? LingferVocabStrings.sourceFailed
          : LingferVocabStrings.importFailed;
    } finally {
      if (mounted) {
        setState(() {
          _isBusy = false;
          _checking = false;
        });
      }
    }
  }

  Widget _actions(LingferPalette palette) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_statusMessage != null)
        Semantics(
          liveRegion: true,
          child: Text(
            _statusMessage!,
            style: TextStyle(
              color: palette.danger,
              fontSize: LingferTokens.fontSizeCaption,
            ),
          ),
        ),
      const SizedBox(height: LingferTokens.space12),
      LingferPrimaryButton(
        key: const Key('missing_source_shelf_button'),
        label: _checking
            ? LingferVocabStrings.checkSource
            : LingferVocabStrings.fromShelf,
        icon: CupertinoIcons.book,
        isLoading: _checking,
        onPressed: _isBusy ? null : () => _choose(shelf: true),
      ),
      const SizedBox(height: LingferTokens.space8),
      LingferSecondaryButton(
        key: const Key('missing_source_relink_button'),
        label: LingferStrings.relinkLocalSourceFile,
        icon: CupertinoIcons.folder,
        onPressed: _isBusy ? null : () => _choose(shelf: false),
      ),
      const SizedBox(height: LingferTokens.space8),
      Text(
        LingferVocabStrings.importedSource,
        style: TextStyle(
          color: palette.inkSecondary,
          fontSize: LingferTokens.fontSizeCaption,
        ),
      ),
      CupertinoButton(
        minimumSize: const Size(48, 48),
        key: const Key('missing_source_continue_button'),
        onPressed: () => Navigator.of(context).pop(),
        child: Text(
          widget.fromReview
              ? LingferStrings.continueReviewAction
              : LingferVocabStrings.back,
          style: TextStyle(color: palette.brand),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final sentence = widget.targetContext?.sentence ?? widget.entry.sentence;

    return LingferBottomSheetShell(
      title: widget.initialUnreliableHint
          ? LingferVocabStrings.anotherEdition
          : LingferStrings.missingSourceSheetTitle,
      maxHeightFactor: 0.86,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              widget.initialUnreliableHint
                  ? LingferVocabStrings.uncertainSource
                  : LingferStrings.missingSourceSheetDesc,
              style: TextStyle(
                color: palette.inkSecondary,
                fontSize: LingferTokens.fontSizeCaption,
                height: 1.45,
              ),
            ),
            const SizedBox(height: LingferTokens.space12),
            LingferSurfaceCard(
              padding: const EdgeInsets.all(LingferTokens.space12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    LingferStrings.reviewFromBook(widget.sourceTitle),
                    style: TextStyle(
                      color: palette.brand,
                      fontSize: LingferTokens.fontSizeCaption,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (sentence.trim().isNotEmpty) ...<Widget>[
                    const SizedBox(height: LingferTokens.space8),
                    Text(
                      sentence,
                      style: TextStyle(
                        fontFamily: LingferTokens.bodySerifFamily,
                        fontFamilyFallback: LingferTokens.mixedTextFallback,
                        color: palette.ink,
                        fontSize: LingferTokens.fontSizeBody - 1,
                        height: 1.45,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: LingferTokens.space8),
            _actions(palette),
          ],
        ),
      ),
    );
  }
}
