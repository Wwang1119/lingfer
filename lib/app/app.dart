import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/importer/data/incoming_file_service.dart';
import '../features/settings/data/reading_prefs.dart';
import 'router.dart';
import 'strings.dart';
import 'theme/app_theme.dart';

class LingferApp extends ConsumerStatefulWidget {
  const LingferApp({super.key});

  @override
  ConsumerState<LingferApp> createState() => _LingferAppState();
}

class _LingferAppState extends ConsumerState<LingferApp> {
  StreamSubscription<IncomingFileOutcome>? _incomingSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final svc = ref.read(incomingFileServiceProvider);
      _incomingSub = svc.outcomes.listen(_onIncomingOutcome);
      svc.initialize();
    });
  }

  Future<void> _onIncomingOutcome(IncomingFileOutcome outcome) async {
    if (!mounted) {
      return;
    }
    final router = ref.read(routerProvider);
    if (outcome is IncomingBookReady) {
      if (!ref.read(readingPrefsProvider).onboardingCompleted) {
        await ref
            .read(readingPrefsProvider.notifier)
            .setOnboardingCompleted(true);
      }
      router.go(LingferRoutes.library);
      router.push(LingferRoutes.readerPath(outcome.bookId));
    } else if (outcome is IncomingFileRejected) {
      final navCtx = router.routerDelegate.navigatorKey.currentContext;
      if (navCtx != null && navCtx.mounted) {
        showCupertinoDialog<void>(
          context: navCtx,
          builder: (dlgCtx) => CupertinoAlertDialog(
            title: Text(outcome.title),
            content: Text(outcome.message),
            actions: <CupertinoDialogAction>[
              CupertinoDialogAction(
                isDefaultAction: true,
                onPressed: () => Navigator.of(dlgCtx).pop(),
                child: const Text(LingferStrings.confirm),
              ),
            ],
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _incomingSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeKind = ref.watch(themeKindProvider);
    final router = ref.watch(routerProvider);
    final overlayStyle = LingferAppTheme.systemOverlayStyleFor(themeKind);
    SystemChrome.setSystemUIOverlayStyle(overlayStyle);

    return MaterialApp.router(
      title: LingferStrings.appFullTitle,
      debugShowCheckedModeBanner: false,
      theme: LingferAppTheme.buildMaterialTheme(themeKind),
      routerConfig: router,
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: overlayStyle,
        child: child ?? const SizedBox.shrink(),
      ),
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const <Locale>[
        Locale('zh', 'CN'),
        Locale('en', 'US'),
      ],
    );
  }
}
