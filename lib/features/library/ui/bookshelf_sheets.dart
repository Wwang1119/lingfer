import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/db/providers.dart';
import '../../importer/data/import_service.dart';
import '../../../core/db/app_database.dart';
import '../../../shared/widgets/widgets.dart';

export '../../../core/books/catalog_editions.dart' show isCuratedCatalogBook;

export '../domain/bookshelf_filter.dart';

/// Bottom sheet allowing the user to rename a book's title and author/note (`Phase D`).
class RenameBookSheet extends StatefulWidget {
  const RenameBookSheet({required this.book, required this.onSave, super.key});

  final Book book;
  final Future<void> Function(String title, String author) onSave;

  @override
  State<RenameBookSheet> createState() => _RenameBookSheetState();
}

class _RenameBookSheetState extends State<RenameBookSheet> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _authorCtrl;
  bool _isSaving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.book.title);
    _authorCtrl = TextEditingController(text: widget.book.author);
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _authorCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final nextTitle = _titleCtrl.text.trim();
    if (_isSaving) return;
    if (nextTitle.isEmpty) {
      setState(() => _error = LingferShelfStrings.missingTitle);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _error = null;
      _isSaving = true;
    });
    try {
      await widget.onSave(nextTitle, _authorCtrl.text.trim());
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop();
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = LingferShelfStrings.renameFailed;
          _isSaving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return LingferBottomSheetShell(
      title: LingferStrings.renameBookTitle,
      maxHeightFactor: .86,
      child: SingleChildScrollView(
        primary: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            CupertinoTextField(
              controller: _titleCtrl,
              enabled: !_isSaving,
              textInputAction: TextInputAction.next,
              placeholder: LingferStrings.bookTitlePlaceholder,
              padding: const EdgeInsets.all(LingferTokens.space12),
              style: TextStyle(color: palette.ink),
            ),
            const SizedBox(height: LingferTokens.space12),
            CupertinoTextField(
              controller: _authorCtrl,
              enabled: !_isSaving,
              onSubmitted: (_) => _submit(),
              placeholder: LingferStrings.bookAuthorPlaceholder,
              padding: const EdgeInsets.all(LingferTokens.space12),
              style: TextStyle(color: palette.ink),
            ),
            if (_error != null) ...[
              const SizedBox(height: LingferTokens.space12),
              Semantics(
                liveRegion: true,
                child: Text(_error!, style: TextStyle(color: palette.danger)),
              ),
            ],
            const SizedBox(height: LingferTokens.space16),
            LingferPrimaryButton(
              label: LingferStrings.saveChanges,
              onPressed: _isSaving ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }
}

void manageShelfBook(
  BuildContext context,
  WidgetRef ref,
  Book book, {
  required ValueChanged<String> onFailure,
}) {
  showBookManagementMenu(
    context: context,
    book: book,
    onRename: () => LingferBottomSheetShell.show<void>(
      context: context,
      builder: (_) => RenameBookSheet(
        book: book,
        onSave: (title, author) => ref
            .read(booksDaoProvider)
            .updateBookMetadata(
              bookId: book.id,
              expected: book,
              title: title,
              author: author,
            ),
      ),
    ),
    onDelete: () => _confirmDeleteBook(context, ref, book, onFailure),
  );
}

Future<void> _confirmDeleteBook(
  BuildContext context,
  WidgetRef ref,
  Book book,
  ValueChanged<String> onFailure,
) async {
  final confirmed = await showLingferPlatformAlertDialog(
    context: context,
    title: LingferStrings.deleteBookTitle,
    message: LingferShelfStrings.deletionPrompt(
      book.title,
      LingferStrings.deleteBookMessage,
    ),
    cancelLabel: LingferStrings.cancel,
    confirmLabel: LingferStrings.delete,
    isDestructive: true,
  );
  if (confirmed == true && context.mounted) {
    try {
      await ref.read(importServiceProvider).deleteBookAndFiles(book);
    } catch (_) {
      if (context.mounted) onFailure(LingferShelfStrings.deleteFailed);
    }
  }
}

/// Shows book management options (Rename / Delete) (`Phase D`).
void showBookManagementMenu({
  required BuildContext context,
  required Book book,
  required VoidCallback onRename,
  required VoidCallback onDelete,
}) {
  LingferBottomSheetShell.show<void>(
    context: context,
    builder: (sheetCtx) {
      return LingferBottomSheetShell(
        title: book.title,
        maxHeightFactor: .86,
        child: SingleChildScrollView(
          primary: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              LingferSecondaryButton(
                label: LingferStrings.renameBookAction,
                icon: CupertinoIcons.pencil,
                onPressed: () {
                  Navigator.of(sheetCtx).pop();
                  onRename();
                },
              ),
              const SizedBox(height: LingferTokens.space12),
              LingferSecondaryButton(
                label: LingferStrings.delete,
                icon: CupertinoIcons.trash,
                isDestructive: true,
                onPressed: () {
                  Navigator.of(sheetCtx).pop();
                  onDelete();
                },
              ),
            ],
          ),
        ),
      );
    },
  );
}
