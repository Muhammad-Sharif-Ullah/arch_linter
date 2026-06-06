import 'dart:io';

import 'package:path/path.dart' as p;

import 'config/arch_linter_config.dart';
import 'lint_issue.dart';
import 'rules/dispose_rule.dart';
import 'rules/file_length_rule.dart';
import 'rules/memory_leak_rule.dart';
import 'rules/method_length_rule.dart';
import 'rules/unsafe_code_rule.dart';

class ArchLinterCore {
  final ArchLinterConfig config;

  final _fileLength = FileLengthRule();
  final _methodLength = MethodLengthRule();
  final _dispose = DisposeRule();
  final _memoryLeak = MemoryLeakRule();
  final _unsafeCode = UnsafeCodeRule();

  ArchLinterCore({ArchLinterConfig? config})
      : config = config ?? const ArchLinterConfig.defaults();

  /// Lints every `.dart` file under [dirPath] recursively.
  List<LintIssue> lintDirectory(String dirPath) {
    final dir = Directory(dirPath);
    if (!dir.existsSync()) return [];

    final issues = <LintIssue>[];
    for (final entity in dir.listSync(recursive: true).whereType<File>()) {
      if (entity.path.endsWith('.dart')) {
        issues.addAll(lintFile(entity.path));
      }
    }
    issues.sort(_byFileAndLine);
    return issues;
  }

  /// Lints a single [filePath].
  List<LintIssue> lintFile(String filePath) {
    final file = File(filePath);
    if (!file.existsSync()) return [];

    final content = file.readAsStringSync();
    final issues = <LintIssue>[];

    issues.addAll(_fileLength.check(filePath, content, config.fileLength));
    issues.addAll(
      _methodLength.check(
        filePath,
        content,
        config.methodLength,
        config.widgetMethodLength,
      ),
    );
    issues.addAll(_dispose.check(filePath, content, config.dispose));
    issues.addAll(_memoryLeak.check(filePath, content, config.memoryLeak));
    issues.addAll(_unsafeCode.check(filePath, content, config.unsafeCode));

    issues.sort(_byFileAndLine);
    return issues;
  }

  static int _byFileAndLine(LintIssue a, LintIssue b) {
    final cmp = p.basename(a.file).compareTo(p.basename(b.file));
    return cmp != 0 ? cmp : a.line.compareTo(b.line);
  }
}
