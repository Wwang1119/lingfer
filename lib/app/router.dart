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
import '../features/reader/ui/original_pdf_sheet.dart';
import '../features/reader/ui/reader_screen.dart';
import '../features/settings/data/reading_prefs.dart';
import '../features/settings/ui/component_preview_screen.dart';
import '../features/settings/ui/settings_screen.dart';
import '../features/vocab/ui/review_screen.dart';
import '../features/vocab/ui/vocab_screen.dart';
import '../shared/widgets/widgets.dart';
import 'strings.dart';
import 'theme/app_theme.dart';
import 'theme/tokens.dart';

abstract final class LingferRoutes {
  static const String library = '/library';
  static const String vocab = '/vocab';
  static const String settings = '/settings';
  static const String review = '/review';
  static const String onboarding = '/onboarding';
  static const String debugComponents = '/debug/components';

  static String readerPath(String bookId, {String? paragraphId}) {
    if (paragraphId != null && paragraphId.isNotEmpty) {
      return '/reader/$bookId?paragraphId=${Uri.encodeQueryComponent(paragraphId)}';
    }
    return '/reader/$bookId';
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final hasPrefs = ref.read(sharedPreferencesProvider) != null;
  final onboardingDone = ref.read(readingPrefsProvider).onboardingCompleted;
  final startAtOnboarding = hasPrefs && !onboardingDone;

  return GoRouter(
    initialLocation:
        startAtOnboarding ? LingferRoutes.onboarding : LingferRoutes.library,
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
            trailingToolbarActionBuilder: (ctx, book) =>
                _buildReaderSourceAction(ctx, ref, book),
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

Widget? _buildReaderSourceAction(
  BuildContext context,
  Ref ref,
  Book book,
) {
  final palette = LingferAppTheme.paletteOf(context);
  if (book.sourceType == 'pdf') {
    return CupertinoButton(
      padding: const EdgeInsets.symmetric(horizontal: LingferTokens.space8),
      onPressed: () => LingferBottomSheetShell.show<void>(
        context: context,
        builder: (_) => OriginalPdfSheet(
          pdfPath: book.filePath,
          title: book.title,
        ),
      ),
      child: Text(
        LingferStrings.viewOriginalPdf,
        style: TextStyle(
          color: palette.brand,
          fontSize: LingferTokens.fontSizeCaption,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
  if (book.sourceType == 'scan') {
    return CupertinoButton(
      padding: const EdgeInsets.symmetric(horizontal: LingferTokens.space8),
      onPressed: () async {
        final picked = await ImagePicker().pickMultiImage();
        if (picked.isEmpty) {
          return;
        }
        await ref.read(scanImportServiceProvider).appendImagesToScanBook(
              bookId: book.id,
              imagePaths: picked.map((f) => f.path).toList(),
            );
      },
      child: Icon(CupertinoIcons.camera_on_rectangle, color: palette.brand),
    );
  }
  return null;
}

class _MainTabScaffold extends StatelessWidget {
  const _MainTabScaffold({required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);

    return Scaffold(
      backgroundColor: palette.background,
      body: Stack(
        children: <Widget>[
          Positioned.fill(child: navigationShell),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: FloatingCapsuleNavBar(
              currentIndex: navigationShell.currentIndex,
              onTap: (index) {
                navigationShell.goBranch(
                  index,
                  initialLocation: index == navigationShell.currentIndex,
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
