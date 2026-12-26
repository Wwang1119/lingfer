import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:lingfer/app/developer_strings.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/ai/ai_client.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/features/settings/ui/dev_ai_config_sheet.dart';
import 'package:lingfer/shared/widgets/widgets.dart';

import '../../test/core/ai/development_fixture.dart';
import 'capture.dart';

void main() {
  setUpAll(preparePreviewFonts);
  for (final (name, platform, size, theme, scale) in [
    (
      'phone',
      TargetPlatform.iOS,
      const Size(390, 812),
      LingferThemeKind.light,
      1.0,
    ),
    (
      'compact',
      TargetPlatform.android,
      const Size(320, 640),
      LingferThemeKind.dark,
      1.5,
    ),
  ]) {
    testWidgets('development proxy $name', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      final db = AppDatabase.inMemory();
      final ai = AiClient(
        vocabDao: db.vocabDao,
        proxyUrl: '',
        appSecret: '',
        devStore: DevelopmentFixture(),
        httpClient: MockClient((_) async => fail('No network')),
      );
      addTearDown(() async {
        tester.view.reset();
        tester.platformDispatcher.clearTextScaleFactorTestValue();
        ai.dispose();
        await db.close();
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [aiClientProvider.overrideWithValue(ai)],
          child: RepaintBoundary(
            key: previewBoundary,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: LingferAppTheme.buildMaterialTheme(
                theme,
              ).copyWith(platform: platform),
              home: Scaffold(
                body: Builder(
                  builder: (context) => TextButton(
                    onPressed: () => LingferBottomSheetShell.show<void>(
                      context: context,
                      builder: (_) => const DevAiConfigSheet(),
                    ),
                    child: const Text(LingferDeveloperStrings.panel),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byType(TextButton));
      await capture(tester, 'developer-$name');
      final connect = find.byKey(const Key('dev_ai_activate_button'));
      await Scrollable.ensureVisible(tester.element(connect), alignment: .5);
      await tester.pumpAndSettle();
      await tester.tap(connect);
      await capture(tester, 'developer-consent-$name');
    });
  }
}
