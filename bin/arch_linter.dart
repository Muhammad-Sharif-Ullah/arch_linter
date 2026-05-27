import 'dart:io';

import 'package:arch_linter/arch_linter.dart';
import 'package:mason_logger/mason_logger.dart';
import 'package:path/path.dart' as p;

final _logger = Logger();

void main(List<String> args) {
  if (args.contains('--help') || args.contains('-h')) {
    _printHelp();
    exit(0);
  }

  final targetPath = args.isNotEmpty ? args.first : 'lib';

  if (!FileSystemEntity.isFileSync(targetPath) &&
      !FileSystemEntity.isDirectorySync(targetPath)) {
    _logger.err('Path not found: $targetPath');
    exit(1);
  }

  _printBanner();

  final linter = ArchLinterCore();
  final progress = _logger.progress('Scanning $targetPath ...');

  final issues = FileSystemEntity.isDirectorySync(targetPath)
      ? linter.lintDirectory(targetPath)
      : linter.lintFile(targetPath);

  progress.complete('Scan complete.');

  if (issues.isEmpty) {
    _logger.success('No issues found. Your code looks clean!');
    exit(0);
  }

  _printIssues(issues, targetPath);

  final warnings = issues.where((i) => i.severity == LintSeverity.warning).length;
  final errors = issues.where((i) => i.severity == LintSeverity.error).length;

  _logger.info('');
  _logger.info(
    '${lightCyan.wrap('Summary:')} '
    '${lightYellow.wrap('$warnings warning${warnings == 1 ? '' : 's'}')}  '
    '${errors > 0 ? red.wrap('$errors error${errors == 1 ? '' : 's'}') : '0 errors'}',
  );

  exit(issues.isNotEmpty ? 1 : 0);
}

// ── Output ────────────────────────────────────────────────────────────────────

void _printIssues(List<LintIssue> issues, String rootPath) {
  String? currentFile;

  for (final issue in issues) {
    final rel = _relativePath(issue.file, rootPath);

    if (rel != currentFile) {
      _logger.info('');
      _logger.info(lightCyan.wrap('  $rel') ?? rel);
      currentFile = rel;
    }

    final severityLabel = issue.severity == LintSeverity.error
        ? red.wrap('[${issue.ruleLabel}]')!
        : lightYellow.wrap('[${issue.ruleLabel}]')!;

    _logger.info(
      '    ${darkGray.wrap('line ${issue.line}')} '
      '$severityLabel '
      '${issue.message}',
    );
  }
}

void _printBanner() {
  _logger.info('');
  _logger.info(lightCyan.wrap('  arch_linter') ?? 'arch_linter');
  _logger.info(darkGray.wrap('  Flutter/Dart static analysis') ?? '');
  _logger.info('');
}

void _printHelp() {
  _logger.info('''
Usage: arch_linter [path]

  path   Dart file or directory to lint (default: lib/)

Rules
  missing_dispose       Controller / FocusNode declared but not disposed.
  memory_leak           Disposable object allocated in build(), listener leak.
  method_length         Non-widget method exceeds 50 lines.
  widget_method_length  Widget method exceeds 500 lines.
  file_length           File exceeds 500 lines.
  unsafe_code           Empty catch, dynamic type, unsafe cast, null-assert.

Exit codes
  0  No issues found.
  1  One or more issues detected.
''');
}

String _relativePath(String filePath, String root) {
  final abs = p.absolute(filePath);
  final rootAbs = p.absolute(root);
  if (abs.startsWith(rootAbs)) {
    return abs.substring(rootAbs.length).replaceAll(RegExp(r'^[\\/]'), '');
  }
  return p.relative(filePath);
}
