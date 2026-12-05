import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/library/ui/library_screen.dart';
import '../features/reader/ui/reader_screen.dart';
import '../features/settings/ui/component_preview_screen.dart';
import '../features/settings/ui/settings_screen.dart';
import '../features/vocab/ui/review_screen.dart';
import '../features/vocab/ui/vocab_screen.dart';
import 'strings.dart';
import 'theme/app_theme.dart';

abstract final class LingferRoutes {
  static const String library = '/library';
  static const String vocab = '/vocab';
  static const String settings = '/settings';
  static const String review = '/review';
  static const String debugComponents = '/debug/components';

  static String readerPath(String bookId, {String? paragraphId}) {
    if (paragraphId != null && paragraphId.isNotEmpty) {
      return '/reader/$bookId?paragraphId=${Uri.encodeQueryComponent(paragraphId)}';
    }
    return '/reader/$bookId';
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: LingferRoutes.library,
    routes: <RouteBase>[
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return _MainTabScaffold(navigationShell: navigationShell);
        },
        branches: <StatefulShellBranch>[
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: LingferRoutes.library,
                builder: (context, state) => const LibraryScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: LingferRoutes.vocab,
                builder: (context, state) => const VocabScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: LingferRoutes.settings,
                builder: (context, state) => const SettingsScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/reader/:bookId',
        builder: (context, state) {
          final bookId = state.pathParameters['bookId']!;
          final paragraphId = state.uri.queryParameters['paragraphId'];
          return ReaderScreen(
            bookId: bookId,
            initialParagraphId: paragraphId,
          );
        },
      ),
      GoRoute(
        path: LingferRoutes.review,
        builder: (context, state) => const ReviewScreen(),
      ),
      if (kDebugMode)
        GoRoute(
          path: LingferRoutes.debugComponents,
          builder: (context, state) => const ComponentPreviewScreen(),
        ),
    ],
  );
});

class _MainTabScaffold extends StatelessWidget {
  const _MainTabScaffold({required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);

    return Scaffold(
      backgroundColor: palette.background,
      body: navigationShell,
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: palette.surface,
          border: Border(top: BorderSide(color: palette.divider)),
        ),
        child: CupertinoTabBar(
          backgroundColor: palette.surface,
          activeColor: palette.brand,
          inactiveColor: palette.inkSecondary,
          border: null,
          currentIndex: navigationShell.currentIndex,
          onTap: (index) {
            navigationShell.goBranch(
              index,
              initialLocation: index == navigationShell.currentIndex,
            );
          },
          items: const <BottomNavigationBarItem>[
            BottomNavigationBarItem(
              icon: Icon(CupertinoIcons.book),
              activeIcon: Icon(CupertinoIcons.book_fill),
              label: LingferStrings.tabLibrary,
            ),
            BottomNavigationBarItem(
              icon: Icon(CupertinoIcons.bookmark),
              activeIcon: Icon(CupertinoIcons.bookmark_fill),
              label: LingferStrings.tabVocab,
            ),
            BottomNavigationBarItem(
              icon: Icon(CupertinoIcons.slider_horizontal_3),
              activeIcon: Icon(CupertinoIcons.slider_horizontal_3),
              label: LingferStrings.tabSettings,
            ),
          ],
        ),
      ),
    );
  }
}
