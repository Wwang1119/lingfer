import 'dart:convert';
import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/source/line_info.dart';

const _maxSource = 400, _maxBuild = 80;

/// Measure declarations with the Dart parser. Indentation, nested closures and
/// multiline expressions must not hide long widgets or inflate short ones.
final class _BuildVisitor extends RecursiveAstVisitor<void> {
  static final _contextType = RegExp(r'(^|[\s.])BuildContext\b');
  _BuildVisitor(this.lines);
  final LineInfo lines;
  final findings = <String>[];

  @override
  void visitMethodDeclaration(MethodDeclaration node) {
    if (node.name.lexeme != 'build' ||
        !(node.parameters?.parameters.any(
              (p) => _contextType.hasMatch(p.toSource()),
            ) ??
            false)) {
      return;
    }
    final start = lines
        .getLocation(node.returnType?.offset ?? node.name.offset)
        .lineNumber;
    final end = lines.getLocation(node.end - 1).lineNumber;
    final length = end - start + 1;
    if (length > _maxBuild) findings.add('$start build $length/$_maxBuild');
  }
}

List<String> sourceLimits(String content) {
  final findings = <String>[];
  final size = const LineSplitter().convert(content).length;
  if (size > _maxSource) findings.add('1 source $size/$_maxSource');
  final result = parseString(content: content, throwIfDiagnostics: false);
  if (result.errors.isNotEmpty) {
    findings.add('1 syntax error, run flutter analyze');
  } else {
    final visitor = _BuildVisitor(result.lineInfo);
    result.unit.accept(visitor);
    findings.addAll(visitor.findings);
  }
  return findings;
}

void main() {
  final files =
      Directory('lib')
          .listSync(recursive: true, followLinks: false)
          .whereType<File>()
          .where(
            (file) =>
                file.path.endsWith('.dart') &&
                !file.path.endsWith('.g.dart') &&
                !file.path.endsWith('.freezed.dart'),
          )
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  var count = 0;
  for (final file in files) {
    final findings = sourceLimits(file.readAsStringSync());
    for (final finding in findings) {
      stdout.writeln('${file.path}:$finding');
    }
    if (findings.isNotEmpty) count++;
  }
  stdout.writeln(
    '${files.length} app sources checked, $count outside the limits.',
  );
  if (count != 0 || files.isEmpty) exitCode = 1;
}
