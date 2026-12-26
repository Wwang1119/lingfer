import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/features/learning_sync/ui/learning_sheet.dart';
import 'package:lingfer/shared/widgets/widgets.dart';

import 'sheet_fixture.dart';
import 'sync_fixture.dart';

class _ExportPicker extends FilePicker {
  final exports = <String>[];
  @override
  Future<String?> saveFile({
    String? dialogTitle,
    String? fileName,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Uint8List? bytes,
    bool lockParentWindow = false,
  }) async {
    exports.add(utf8.decode(bytes!));
    return fileName;
  }
}

void main() {
  late _ExportPicker picker;
  setUp(() {
    picker = _ExportPicker();
    FilePicker.platform = picker;
  });
  final confirm = find.byKey(const Key('learning_confirm'));
  final choose = find.byKey(const Key('learning_choose'));
  final examples = find.byKey(const Key('learning_examples'));

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets(
      '$platform a replaced guest session discards every unconfirmed option and callback',
      (tester) async {
        final fixture = SheetFixture(tester, platform: platform);
        await fixture.open(options: null);
        await fixture.press(choose);
        for (final key in [
          'learning_copy',
          'learning_examples',
          'learning_positions',
        ]) {
          final toggle = find.byKey(Key(key));
          await fixture.press(toggle);
          expect(tester.widget<Switch>(toggle).value, isTrue);
        }
        final old = tester.widget<LingferPrimaryButton>(confirm).onPressed!;
        await fixture.switchSession();
        expect(find.byType(LearningSheet), findsNothing);
        old();
        await tester.pumpAndSettle();
        expect(fixture.other.requests, 0);
        expect(fixture.remote.enabled, isFalse);
        await fixture.press(find.byKey(const Key('learning_sync_card')));
        await fixture.press(choose);
        expect(tester.widget<Switch>(examples).value, isFalse);
        expect(find.textContaining('0 个词'), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
    testWidgets(
      '$platform cloud deletion cannot cross the confirmation session',
      (tester) async {
        final fixture = SheetFixture(tester, platform: platform);
        await fixture.open();
        await fixture.press(find.text('删除云端副本'));
        expect(find.text('删除全部云端学习记录？'), findsOneWidget);
        await fixture.switchSession();
        await fixture.press(find.text('删除云端副本').last);
        expect(fixture.remote.generation, sampleEpoch);
        expect(fixture.remote.enabled, isTrue);
        expect(fixture.other.requests, 0);
        expect(find.byType(LearningSheet), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
    testWidgets(
      '$platform data can only be exported from the same confirmed profile',
      (tester) async {
        final fixture = SheetFixture(tester, platform: platform);
        await fixture.open();
        await fixture.press(find.text('导出本机学习记录'));
        await fixture.press(find.text('选择保存位置'));
        expect(picker.exports.single, contains('The river bank is green.'));
        expect(picker.exports.single, isNot(contains('local-session')));
        expect(find.text('已导出本机学习记录。'), findsOneWidget);
        await fixture.press(find.text('导出本机学习记录'));
        await fixture.switchSession();
        await fixture.press(find.text('选择保存位置'));
        expect(picker.exports, hasLength(1));
        expect(find.byType(LearningSheet), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      '$platform a back gesture discards drafts and an actual confirmation updates only the selected scope',
      (tester) async {
        final fixture = SheetFixture(tester, platform: platform);
        await fixture.open();
        await fixture.press(find.text('调整同步内容'));
        await fixture.press(examples);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(fixture.remote.options.examples, isFalse);
        await fixture.press(find.text('调整同步内容'));
        expect(tester.widget<Switch>(examples).value, isFalse);
        await fixture.press(examples);
        await fixture.press(confirm);
        expect(fixture.control.active, isTrue);
        expect(fixture.remote.options.examples, isTrue);
        expect(fixture.remote.options.positions, isFalse);
        await fixture.press(find.text('暂停本机同步'));
        expect(fixture.control.active, isFalse);
        expect(fixture.remote.enabled, isFalse);
        expect(fixture.remote.pushes, 0);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
