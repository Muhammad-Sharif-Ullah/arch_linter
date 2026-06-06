import 'dart:io';

import 'package:arch_linter/src/arch_linter_core.dart';
import 'package:arch_linter/src/config/arch_linter_config.dart';
import 'package:arch_linter/src/lint_issue.dart';
import 'package:test/test.dart';

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('arch_linter_test'));
  tearDown(() => dir.deleteSync(recursive: true));

  String write(String name, String content) {
    final f = File('${dir.path}/$name')..writeAsStringSync(content);
    return f.path;
  }

  test('defaults: long file is flagged', () {
    final path = write('big.dart', List.filled(600, '//').join('\n'));
    final issues = ArchLinterCore().lintFile(path);
    expect(issues.any((i) => i.rule == LintRule.fileLength), isTrue);
  });

  test('disabling file_length via config silences it', () {
    final path = write('big.dart', List.filled(600, '//').join('\n'));
    const cfg = ArchLinterConfig(
      fileLength: FileLengthConfig(
        enabled: false,
        maxLines: 500,
        severity: LintSeverity.warning,
      ),
      methodLength: MethodLengthConfig.defaults(),
      widgetMethodLength: WidgetMethodLengthConfig.defaults(),
      dispose: DisposeConfig.defaults(),
      memoryLeak: MemoryLeakConfig.defaults(),
      unsafeCode: UnsafeCodeConfig.defaults(),
    );
    final issues = ArchLinterCore(config: cfg).lintFile(path);
    expect(issues.any((i) => i.rule == LintRule.fileLength), isFalse);
  });
}
