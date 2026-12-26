import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/auth/domain/auth_controller.dart';
import '../features/importer/data/incoming_file_service.dart';
import '../features/learning_sync/domain/learning_controller.dart';
import '../features/learning_sync/domain/learning_scope.dart';
import '../features/settings/data/reading_prefs.dart';
import '../shared/widgets/widgets.dart';
import 'router.dart';
import 'strings.dart';
import 'theme/app_theme.dart';

const Locale _kSimplifiedChineseLocale = Locale.fromSubtags(
  languageCode: 'zh',
  scriptCode: 'Hans',
  countryCode: 'CN',
);

class LingferApp extends ConsumerStatefulWidget {
  const LingferApp({super.key});

  @override
  ConsumerState<LingferApp> createState() => _LingferAppState();
}

class _LingferAppState extends ConsumerState<LingferApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (mounted &&
        ref.read(learningPilotProvider) &&
        state != AppLifecycleState.inactive) {
      ref
          .read(learningControllerProvider)
          ?.foreground(state == AppLifecycleState.resumed);
    }
  }

  StreamSubscription<IncomingFileOutcome>? _incomingSub;

  IncomingFileService? _incomingService;

  void _listenToInbox(IncomingFileService service) {
    if (identical(_incomingService, service)) return;
    _incomingService = service;
    _incomingSub?.cancel();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !identical(_incomingService, service)) return;
      _incomingSub = service.outcomes.listen((event) {
        if (identical(_incomingService, service)) _onIncomingOutcome(event);
      });
      service.initialize();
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
      if (!mounted || !identical(router, ref.read(routerProvider))) return;
      router.go(LingferRoutes.library);
      router.push(LingferRoutes.readerPath(outcome.bookId));
    } else if (outcome is IncomingFileRejected) {
      final navCtx = router.routerDelegate.navigatorKey.currentContext;
      if (navCtx != null && navCtx.mounted) {
        unawaited(
          showLingferPlatformAlertDialog(
            context: navCtx,
            title: outcome.title,
            message: outcome.message,
            confirmLabel: LingferStrings.confirm,
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _incomingSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pilot = ref.watch(learningPilotProvider);
    if (pilot &&
        ref.watch(authControllerProvider.select((s) => s.status)) ==
            AuthStatus.initializing) {
      // Do not drain native imports into the guest shelf during session restore.
      return const ColoredBox(
        color: Color(0xFFF5F3ED),
        child: Center(child: CircularProgressIndicator.adaptive()),
      );
    }
    if (pilot) {
      final runtime = ref.watch(learningControllerProvider);
      // Session restoration may finish after the app has been backgrounded.
      final lifecycle = WidgetsBinding.instance.lifecycleState;
      if (lifecycle != null && lifecycle != AppLifecycleState.inactive) {
        runtime?.foreground(lifecycle == AppLifecycleState.resumed);
      }
    }
    final profile = ref.watch(activeProfileProvider);
    _listenToInbox(ref.watch(incomingFileServiceProvider));
    final themeKind = ref.watch(themeKindProvider);
    final router = ref.watch(routerProvider);
    final overlayStyle = LingferAppTheme.systemOverlayStyleFor(themeKind);
    SystemChrome.setSystemUIOverlayStyle(overlayStyle);

    return MaterialApp.router(
      key: ValueKey(profile),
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
      locale: _kSimplifiedChineseLocale,
      supportedLocales: const <Locale>[
        _kSimplifiedChineseLocale,
        Locale('zh', 'CN'),
        Locale('en', 'US'),
      ],
    );
  }
}
