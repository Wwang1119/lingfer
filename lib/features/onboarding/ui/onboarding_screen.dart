import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../library/data/booklist_repository.dart';
import '../../settings/data/reading_prefs.dart';
import '../domain/onboarding_samples.dart';
import 'onboarding_choices.dart';
import 'onboarding_density_step.dart';
import 'onboarding_frame.dart';

/// English readers can set a goal and try the offline sample. All routes
/// allow opening the library without adding a bundled title.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});
  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  int _step = 0;
  bool _busy = false;
  String? _opening;
  BooklistDownloadCancelToken? _cancel;

  @override
  void dispose() {
    _cancel?.cancel();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action, {String? bookId}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _opening = bookId;
    });
    try {
      await action();
    } catch (_) {
      if (mounted) {
        final message = bookId == null
            ? LingferWelcomeStrings.saveFailed
            : LingferWelcomeStrings.openingFailed;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(message)));
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _opening = null;
          _cancel = null;
        });
      }
    }
  }

  void _move(int step) {
    if (mounted) setState(() => _step = step);
  }

  Future<void> _finish({String? bookId}) async {
    final saved = await ref
        .read(readingPrefsProvider.notifier)
        .setOnboardingCompleted(true);
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    if (!saved) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(LingferWelcomeStrings.sessionOnly)),
      );
    }
    if (bookId == null && context.canPop()) {
      context.pop();
      return;
    }
    context.go(LingferRoutes.library);
    if (bookId != null) context.push(LingferRoutes.readerPath(bookId));
  }

  Future<void> _language(ReadingLanguage lang) => _run(() async {
    await ref.read(readingPrefsProvider.notifier).setReadingLanguage(lang);
    if (!mounted) return;
    if (lang.isEnglish) {
      _move(1);
    } else {
      await _finish();
    }
  });

  Future<void> _goal(int index) => _run(() async {
    await ref
        .read(readingPrefsProvider.notifier)
        .setUserLevel(onboardingGoalOptions[index].level);
    _move(2);
  });

  Future<void> _start(BooklistItem book) => _run(() async {
    final token = BooklistDownloadCancelToken();
    _cancel = token;
    final id = await ref
        .read(booklistRepositoryProvider)
        .addCatalogBookCancelable(book, cancelToken: token);
    if (id != null && mounted && !token.isCancelled) await _finish(bookId: id);
  }, bookId: book.id);

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return PopScope(
      canPop: _step == 0 && !_busy,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_busy && _step > 0) _move(_step - 1);
      },
      child: Scaffold(
        backgroundColor: palette.background,
        body: OnboardingFrame(
          step: _step,
          onBack: _busy || _step == 0 ? null : () => _move(_step - 1),
          onExit: _busy ? null : () => _run(_finish),
          exitLabel: context.canPop()
              ? LingferWelcomeStrings.done
              : LingferWelcomeStrings.toShelf,
          child: AbsorbPointer(
            absorbing: _busy,
            child: switch (_step) {
              0 => OnboardingLanguages(onSelect: _language),
              1 => OnboardingGoals(onSelect: _goal),
              2 => OnboardingDensityStep(onNext: () => _move(3)),
              _ => OnboardingStarters(opening: _opening, onChoose: _start),
            },
          ),
        ),
      ),
    );
  }
}
