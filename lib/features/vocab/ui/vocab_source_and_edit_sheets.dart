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

  final resolution = await VocabSourceResolver.resolveJump(
    booksDao: ref.read(booksDaoProvider),
    readerDao: ref.read(readerDaoProvider),
    vocabDao: ref.read(vocabDaoProvider),
    vocabId: entry.id,
    contextId: targetContext?.id,
    bookId: bookId,
    paragraphId: paragraphId,
    sentence: sentence,
    surface: surface,
    lemma: entry.lemma,
    fallbackTitle: fallbackTitle,
  );

  if (!context.mounted) return;
  if (resolution.canJump) {
    onBeforePushReader?.call();
    context.push(
      LingferRoutes.readerPath(
        resolution.bookId,
        paragraphId: resolution.paragraphId,
        highlightWord: resolution.highlightWord,
        wordOffset: resolution.wordOffset,
      ),
    );
    return;
  }

  await LingferBottomSheetShell.show<void>(
    context: context,
    useRootNavigator: true,
    builder: (_) => MissingSourceRecoverySheet(
      entry: entry,
      targetContext: targetContext,
      sourceTitle: fallbackTitle,
      initialUnreliableHint:
          resolution.kind == SourceJumpResolutionKind.unreliableLocation,
      onRelinkedJump: (res) {
        onBeforePushReader?.call();
        context.push(
          LingferRoutes.readerPath(
            res.bookId,
            paragraphId: res.paragraphId,
            highlightWord: res.highlightWord,
            wordOffset: res.wordOffset,
          ),
        );
      },
    ),
  );
}

class MissingSourceRecoverySheet extends ConsumerStatefulWidget {
  const MissingSourceRecoverySheet({
    required this.entry,
    required this.sourceTitle,
    required this.onRelinkedJump,
    this.targetContext,
    this.initialUnreliableHint = false,
    super.key,
  });

  final VocabEntry entry;
  final VocabContext? targetContext;
  final String sourceTitle;
  final bool initialUnreliableHint;
  final ValueChanged<SourceJumpResolution> onRelinkedJump;

  @override
  ConsumerState<MissingSourceRecoverySheet> createState() =>
      _MissingSourceRecoverySheetState();
}

class _MissingSourceRecoverySheetState
    extends ConsumerState<MissingSourceRecoverySheet> {
  bool _isBusy = false;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    if (widget.initialUnreliableHint) {
      _statusMessage = LingferStrings.relinkNoReliableMatch;
    }
  }

  Future<void> _pickAndRelink() async {
    if (_isBusy) return;
    setState(() => _statusMessage = null);
    final String? pickedPath;
    try {
      pickedPath = await ref
          .read(libraryFilePickerProvider)
          .pickVerifiedBookFile();
    } catch (_) {
      if (mounted) {
        setState(() => _statusMessage = '无法打开系统文件选择器，请稍后重试。');
      }
      return;
    }
    if (pickedPath == null || !mounted) return;

    setState(() => _isBusy = true);
    try {
      final importedId = await ref
          .read(importServiceProvider)
          .importFromFile(File(pickedPath));
      final sentence = widget.targetContext?.sentence ?? widget.entry.sentence;
      final surface = widget.targetContext?.surface ?? widget.entry.surface;
      final res = await VocabSourceResolver.tryRelinkToBook(
        booksDao: ref.read(booksDaoProvider),
        readerDao: ref.read(readerDaoProvider),
        vocabDao: ref.read(vocabDaoProvider),
        vocabId: widget.entry.id,
        contextId: widget.targetContext?.id,
        candidateBookId: importedId,
        sentence: sentence,
        surface: surface,
        lemma: widget.entry.lemma,
      );
      if (!mounted) return;
      if (res.canJump) {
        Navigator.of(context).pop();
        widget.onRelinkedJump(res);
      } else {
        setState(() {
          _isBusy = false;
          _statusMessage = LingferStrings.relinkNoReliableMatch;
        });
      }
    } on LingferError catch (err) {
      if (mounted) {
        setState(() {
          _isBusy = false;
          _statusMessage = err.userMessage;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isBusy = false;
          _statusMessage = '导入所选原文失败，请检查文件后重试。';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final sentence = widget.targetContext?.sentence ?? widget.entry.sentence;

    return LingferBottomSheetShell(
      title: LingferStrings.missingSourceSheetTitle,
      maxHeightFactor: 0.86,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              LingferStrings.missingSourceSheetDesc,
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
                        color: palette.ink,
                        fontSize: LingferTokens.fontSizeBody - 1,
                        height: 1.45,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (_statusMessage != null) ...<Widget>[
              const SizedBox(height: LingferTokens.space12),
              Text(
                _statusMessage!,
                style: TextStyle(
                  color: palette.danger,
                  fontSize: LingferTokens.fontSizeCaption,
                ),
              ),
            ],
            const SizedBox(height: LingferTokens.space24),
            LingferPrimaryButton(
              key: const Key('missing_source_relink_button'),
              label: LingferStrings.relinkLocalSourceFile,
              icon: CupertinoIcons.folder,
              isLoading: _isBusy,
              onPressed: _isBusy ? null : _pickAndRelink,
            ),
            const SizedBox(height: LingferTokens.space12),
            LingferSecondaryButton(
              key: const Key('missing_source_continue_button'),
              label: LingferStrings.continueReviewAction,
              onPressed: _isBusy ? null : () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}
