import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../core/db/app_database.dart';
import '../features/importer/data/scan_import_service.dart';
import '../features/library/ui/library_screen.dart';
import '../features/onboarding/ui/onboarding_screen.dart';
import '../features/reader/domain/reading_mode.dart';
import '../features/reader/ui/reader_screen.dart';
import '../features/learning_sync/domain/learning_scope.dart';
import '../features/settings/data/reading_prefs.dart';
import '../features/settings/ui/component_preview_screen.dart';
import '../features/settings/ui/settings_screen.dart';
import '../features/vocab/ui/review_screen.dart';
import '../features/vocab/ui/vocab_screen.dart';
import '../shared/widgets/widgets.dart';
import 'theme/app_theme.dart';
import 'theme/tokens.dart';

abstract final class LingferRoutes {
  static const String library = '/library';
  static const String vocab = '/vocab';
  static const String settings = '/settings';
  static const String review = '/review';
  static const String onboarding = '/onboarding';
  static const String debugComponents = '/debug/components';

  static String readerPath(
    String bookId, {
    String? paragraphId,
    String? highlightWord,
  }) {
    final params = <String, String>{
      if (paragraphId != null && paragraphId.isNotEmpty)
        'paragraphId': paragraphId,
      if (highlightWord != null && highlightWord.isNotEmpty)
        'word': highlightWord,
    };
    if (params.isEmpty) return '/reader/$bookId';
    return Uri(path: '/reader/$bookId', queryParameters: params).toString();
  }

  static String reviewPath({String? sourceKey, String? sourceTitle}) {
    final params = <String, String>{
      if (sourceKey != null && sourceKey.isNotEmpty) 'source': sourceKey,
      if (sourceTitle != null && sourceTitle.isNotEmpty) 'title': sourceTitle,
    };
    if (params.isEmpty) return review;
    return Uri(path: review, queryParameters: params).toString();
  }
}

/// Monotonic per-tab counter incremented whenever the user taps the already
/// active primary navigation tab (`P2 · 同标签再次点击`), driving smooth
/// scroll-to-top without disturbing cross-tab `IndexedStack` scroll preservation.
class TabRetapCounterNotifier extends Notifier<List<int>> {
  @override
  List<int> build() => const <int>[0, 0, 0];

  void notifyRetap(int branchIndex) {
    if (branchIndex < 0 || branchIndex >= state.length) return;
    final next = List<int>.of(state, growable: false);
    next[branchIndex] += 1;
    state = next;
  }
}

final tabRetapCounterProvider =
    NotifierProvider<TabRetapCounterNotifier, List<int>>(
      TabRetapCounterNotifier.new,
    );

final routerProvider = Provider<GoRouter>((ref) {
  // Drop the complete navigation stack on an account-space transition.
  ref.watch(activeProfileProvider);
  final hasPrefs = ref.read(sharedPreferencesProvider) != null;
  final onboardingDone = ref.read(readingPrefsProvider).onboardingCompleted;
  final startAtOnboarding = hasPrefs && !onboardingDone;

  final router = GoRouter(
    initialLocation: startAtOnboarding
        ? LingferRoutes.onboarding
        : LingferRoutes.library,
    routes: <RouteBase>[
      GoRoute(
        path: LingferRoutes.onboarding,
        builder: (context, state) => const OnboardingScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return _MainTabScaffold(navigationShell: navigationShell);
        },
        branches: <StatefulShellBranch>[
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: LingferRoutes.library,
                builder: (context, state) => const _BranchPrimaryScrollScope(
                  branchIndex: 0,
                  child: LibraryScreen(),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: LingferRoutes.vocab,
                builder: (context, state) => const _BranchPrimaryScrollScope(
                  branchIndex: 1,
                  child: VocabScreen(),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: LingferRoutes.settings,
                builder: (context, state) => const _BranchPrimaryScrollScope(
                  branchIndex: 2,
                  child: SettingsScreen(),
                ),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/reader/:bookId',
        pageBuilder: (context, state) {
          final bookId = state.pathParameters['bookId']!;
          final paragraphId = state.uri.queryParameters['paragraphId'];
          final targetWord = state.uri.queryParameters['word'];
          return _buildPlatformFullScreenPage(
            state: state,
            child: ReaderScreen(
              bookId: bookId,
              initialParagraphId: paragraphId,
              initialHighlightWord: targetWord,
              trailingToolbarActionBuilder: (ctx, book) =>
                  _buildReaderSourceAction(ctx, ref, book),
            ),
          );
        },
      ),
      GoRoute(
        path: LingferRoutes.review,
        pageBuilder: (context, state) => _buildPlatformFullScreenPage(
          state: state,
          child: ReviewScreen(
            sourceFilterKey: state.uri.queryParameters['source'],
            sourceFilterTitle: state.uri.queryParameters['title'],
          ),
        ),
      ),
      if (kDebugMode)
        GoRoute(
          path: LingferRoutes.debugComponents,
          builder: (context, state) => const ComponentPreviewScreen(),
        ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

Page<void> _buildPlatformFullScreenPage({
  required GoRouterState state,
  required Widget child,
}) {
  final isApple =
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.macOS;
  if (isApple) {
    return CupertinoPage<void>(key: state.pageKey, child: child);
  }
  return MaterialPage<void>(key: state.pageKey, child: child);
}

Widget? _buildReaderSourceAction(BuildContext context, Ref ref, Book book) {
  final palette = LingferAppTheme.paletteOf(context);
  if (book.sourceType == 'scan') {
    return CupertinoButton(
      padding: const EdgeInsets.symmetric(horizontal: LingferTokens.space8),
      onPressed: () async {
        try {
          final picked = await ImagePicker().pickMultiImage();
          if (picked.isEmpty) {
            return;
          }
          await ref
              .read(scanImportServiceProvider)
              .appendImagesToScanBook(
                bookId: book.id,
                imagePaths: picked.map((f) => f.path).toList(),
              );
        } catch (_) {
          // Ignore picker cancellation or denied photo library access.
        }
      },
      child: Icon(CupertinoIcons.camera_on_rectangle, color: palette.brand),
    );
  }
  return null;
}

class _BranchPrimaryScrollScope extends ConsumerStatefulWidget {
  const _BranchPrimaryScrollScope({
    required this.branchIndex,
    required this.child,
  });

  final int branchIndex;
  final Widget child;

  @override
  ConsumerState<_BranchPrimaryScrollScope> createState() =>
      _BranchPrimaryScrollScopeState();
}

class _BranchPrimaryScrollScopeState
    extends ConsumerState<_BranchPrimaryScrollScope> {
  final ScrollController _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _scrollToTop() {
    if (!_controller.hasClients) return;
    final pos = _controller.position;
    if (pos.pixels <= 0.5) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.jumpTo(0.0);
    } else {
      _controller.animateTo(
        0.0,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(
      tabRetapCounterProvider.select((list) => list[widget.branchIndex]),
      (prev, next) {
        if (prev != null && next != prev) {
          _scrollToTop();
        }
      },
    );

    return PrimaryScrollController(
      controller: _controller,
      automaticallyInheritForPlatforms: TargetPlatform.values.toSet(),
      child: widget.child,
    );
  }
}

class _MainTabScaffold extends ConsumerWidget {
  const _MainTabScaffold({required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  void _handleTabTap(WidgetRef ref, int index) {
    final isSameTab = index == navigationShell.currentIndex;
    navigationShell.goBranch(index, initialLocation: isSameTab);
    if (isSameTab) {
      ref.read(tabRetapCounterProvider.notifier).notifyRetap(index);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = LingferAppTheme.paletteOf(context);
    final dueCount = ref.watch(dueReviewCountStreamProvider).asData?.value ?? 0;
    final books = ref.watch(booksStreamProvider).asData?.value;
    final iosBarMode = ref.watch(
      readingPrefsProvider.select((p) => p.iosBottomBarMode),
    );
    final topMode = (books != null && books.isNotEmpty)
        ? ReadingMode.resolveForBook(books.first)
        : ReadingMode.study;
    final badgeCount = topMode.showReviewBadge ? dueCount : 0;

    final isAndroid = defaultTargetPlatform == TargetPlatform.android;
    final isAndroidWideRail =
        isAndroid &&
        MediaQuery.sizeOf(context).width >=
            LingferTokens.androidWideRailBreakpoint;

    // Keep `navigationShell` at the exact same `Row -> Expanded -> Stack ->
    // Positioned.fill` Element slot across foldable outer/inner width changes
    // (`344dp <-> 768dp`) so `IndexedStack` scroll offsets never reset!
    return Scaffold(
      backgroundColor: palette.background,
      body: Row(
        children: <Widget>[
          if (isAndroidWideRail)
            AndroidM3NavRail(
              currentIndex: navigationShell.currentIndex,
              vocabBadgeCount: badgeCount,
              onTap: (idx) => _handleTabTap(ref, idx),
            ),
          // Keep the branch route's modal barrier from suppressing the
          // preceding rail in the accessibility tree on large Android screens.
          Expanded(
            child: Semantics(
              container: true,
              explicitChildNodes: true,
              child: Stack(
                children: <Widget>[
                  Positioned.fill(child: navigationShell),
                  if (!isAndroidWideRail)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: isAndroid
                          ? AndroidM3BottomNavBar(
                              currentIndex: navigationShell.currentIndex,
                              vocabBadgeCount: badgeCount,
                              onTap: (idx) => _handleTabTap(ref, idx),
                            )
                          : IosNativeBottomBar(
                              mode: iosBarMode,
                              currentIndex: navigationShell.currentIndex,
                              vocabBadgeCount: badgeCount,
                              onTap: (idx) => _handleTabTap(ref, idx),
                            ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
