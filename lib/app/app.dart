import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/storage/app_preferences.dart';
import '../features/auth/domain/auth_controller.dart';
import '../features/importer/data/incoming_file_service.dart';
import '../features/library/data/scan_recovery.dart';
import '../features/learning_sync/domain/learning_controller.dart';
import '../features/learning_sync/domain/learning_scope.dart';
import '../features/settings/data/reading_prefs.dart';
import '../shared/widgets/widgets.dart';
import 'launch_surface.dart';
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

  ScaffoldMessengerState? _noticeHost;
  bool _noticeVisible = false;

  void _onUnsaved(int? previous, int next) {
    if (next == 0) {
      final host = _noticeHost;
      if (_noticeVisible && host != null && host.mounted) {
        host.hideCurrentSnackBar();
      }
      return;
    }
    if (previous != 0 || (_noticeHost?.mounted ?? false)) return;
    final navigator = ref.read(routerProvider).routerDelegate.navigatorKey;
    final nav = navigator.currentContext;
    if (nav == null || !nav.mounted) return;
    final host = ScaffoldMessenger.maybeOf(nav);
    if (host == null) return;
    _noticeHost = host;
    _noticeVisible = false;
    final bar = host.showSnackBar(
      SnackBar(
        content: const Text(LaunchStrings.notSaved),
        onVisible: () {
          if (!mounted || !identical(host, _noticeHost)) return;
          _noticeVisible = true;
          if (ref.read(settingWritesProvider) == 0) host.hideCurrentSnackBar();
        },
        action: SnackBarAction(
          label: LingferStrings.retry,
          onPressed: () {
            if (mounted) ref.read(settingWritesProvider.notifier).retry();
          },
        ),
      ),
    );
    bar.closed.then((_) {
      if (identical(host, _noticeHost)) {
        _noticeVisible = false;
        _noticeHost = null;
      }
    });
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
    ref.listen(settingWritesProvider, _onUnsaved);
    final pilot = ref.watch(learningPilotProvider);
    if (pilot &&
        ref.watch(authControllerProvider.select((s) => s.status)) ==
            AuthStatus.initializing) {
      // Do not drain native imports into the guest shelf during session restore.
      return const LaunchSurface();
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
    ref.watch(recoveredPhotosProvider);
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
