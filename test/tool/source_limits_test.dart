import 'package:flutter_test/flutter_test.dart';

import '../../tool/source_limits.dart';

String _build(int lines, {String parameter = 'BuildContext context'}) {
  final nested = List.filled(lines - 3, '  call(() { return 1; });').join('\n');
  return '  Widget build($parameter) {\n$nested\n  return const Widget();\n}';
}

void main() {
  test(
    'count physical lines, including blank lines and a final unterminated line',
    () {
      final code = List.filled(400, '// words').join('\r\n');
      expect(sourceLimits(code), isEmpty);
      expect(sourceLimits('$code\r\n'), isEmpty);
      expect(sourceLimits('$code\r\n\r\n'), ['1 source 401/400']);
    },
  );

  test(
    'nested closures, two widgets and a namespaced BuildContext are counted separately',
    () {
      final short = _build(80);
      final long = _build(81, parameter: 'final ui.BuildContext ctx');
      final code = 'class A {\n$short\n}\nclass B {\n @override\n$long\n}';
      expect(sourceLimits(code), ['85 build 81/80']);
      expect(
        sourceLimits(code.replaceFirst('ui.BuildContext', 'OtherBuildContext')),
        isEmpty,
      );
    },
  );

  test('expression-bodied build spans and incomplete sources are checked', () {
    final children = List.filled(80, '      Text("}"),').join('\n');
    final code =
        'class C {\nWidget build(BuildContext c) => Column(children: [\n$children\n]);\n}';
    expect(sourceLimits(code), ['2 build 82/80']);
    expect(sourceLimits('class A {').single, contains('syntax error'));
  });
}
