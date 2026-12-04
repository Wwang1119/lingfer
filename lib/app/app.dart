import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'router.dart';
import 'strings.dart';
import 'theme/app_theme.dart';

class LingferApp extends ConsumerWidget {
  const LingferApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeKind = ref.watch(themeKindProvider);
    final router = ref.watch(routerProvider);

    return MaterialApp.router(
      title: LingferStrings.appFullTitle,
      debugShowCheckedModeBanner: false,
      theme: LingferAppTheme.buildMaterialTheme(themeKind),
      routerConfig: router,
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
