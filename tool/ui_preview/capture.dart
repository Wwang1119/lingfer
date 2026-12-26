import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';

final previewBoundary = GlobalKey();

Future<void> preparePreviewFonts() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final fonts = {
    'Literata': 'assets/fonts/literata/Literata-Regular.ttf',
    'LingferDisplay': 'assets/fonts/lingfer-display-semibold.ttf',
    'MaterialIcons': 'build/unit_test_assets/fonts/MaterialIcons-Regular.otf',
    'packages/cupertino_icons/CupertinoIcons':
        'build/unit_test_assets/packages/cupertino_icons/assets/CupertinoIcons.ttf',
    for (final family in [
      'PingFang SC',
      '.SF Pro Text',
      '.SF UI Text',
      'CupertinoSystemText',
      'CupertinoSystemDisplay',
      '.SF Pro Display',
      '.SF UI Display',
      'Roboto',
      'Ahem',
    ])
      family: const String.fromEnvironment('PREVIEW_CJK'),
  };
  for (final item in fonts.entries) {
    final file = File(item.value);
    if (!file.existsSync()) continue;
    final loader = FontLoader(item.key)
      ..addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
    await loader.load();
  }
}

class _PreviewTheme extends ThemeKindNotifier {
  _PreviewTheme(this.initial);
  final LingferThemeKind initial;
  @override
  LingferThemeKind build() => initial;
}

Widget previewApp({
  required Widget child,
  required LingferThemeKind kind,
  double scale = 1,
}) {
  return ProviderScope(
    overrides: [themeKindProvider.overrideWith(() => _PreviewTheme(kind))],
    child: Consumer(
      builder: (context, ref, _) {
        final base = LingferAppTheme.buildMaterialTheme(
          ref.watch(themeKindProvider),
        );
        return RepaintBoundary(
          key: previewBoundary,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: base.copyWith(
              textTheme: base.textTheme.apply(fontFamily: 'PingFang SC'),
            ),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: child,
          ),
        );
      },
    ),
  );
}

Future<void> capture(WidgetTester tester, String name) async {
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
  await tester.runAsync(() async {
    final root =
        previewBoundary.currentContext!.findRenderObject()!
            as RenderRepaintBoundary;
    final image = await root.toImage(pixelRatio: 1.5);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    final out = File('artifacts/previews/$name.png');
    await out.parent.create(recursive: true);
    await out.writeAsBytes(data!.buffer.asUint8List());
  });
}
