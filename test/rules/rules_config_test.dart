import 'package:arch_linter/src/config/arch_linter_config.dart';
import 'package:arch_linter/src/lint_issue.dart';
import 'package:arch_linter/src/rules/dispose_rule.dart';
import 'package:arch_linter/src/rules/file_length_rule.dart';
import 'package:arch_linter/src/rules/memory_leak_rule.dart';
import 'package:arch_linter/src/rules/method_length_rule.dart';
import 'package:arch_linter/src/rules/unsafe_code_rule.dart';
import 'package:test/test.dart';

String _lines(int n) => List.filled(n, 'x').join('\n');

void main() {
  group('FileLengthRule', () {
    final rule = FileLengthRule();

    test('disabled → no issues even when over limit', () {
      const cfg = FileLengthConfig(
        enabled: false,
        maxLines: 10,
        severity: LintSeverity.warning,
      );
      expect(rule.check('a.dart', _lines(50), cfg), isEmpty);
    });

    test('custom maxLines fires below the default', () {
      const cfg = FileLengthConfig(
        enabled: true,
        maxLines: 10,
        severity: LintSeverity.error,
      );
      final issues = rule.check('a.dart', _lines(20), cfg);
      expect(issues, hasLength(1));
      expect(issues.first.rule, LintRule.fileLength);
      expect(issues.first.severity, LintSeverity.error);
    });

    test('under custom limit → no issue', () {
      const cfg = FileLengthConfig(
        enabled: true,
        maxLines: 1000,
        severity: LintSeverity.warning,
      );
      expect(rule.check('a.dart', _lines(600), cfg), isEmpty);
    });
  });

  group('MethodLengthRule', () {
    final rule = MethodLengthRule();

    const src = '''
class A {
  int compute() {
    var x = 0;
    x++;
    x++;
    x++;
    return x;
  }
}
''';

    test('custom method maxLines fires', () {
      const m = MethodLengthConfig(
        enabled: true,
        maxLines: 3,
        severity: LintSeverity.error,
      );
      const w = WidgetMethodLengthConfig.defaults();
      final issues = rule.check('a.dart', src, m, w);
      expect(
        issues.where((i) => i.rule == LintRule.methodLength),
        hasLength(1),
      );
      expect(issues.first.severity, LintSeverity.error);
    });

    test('method rule disabled → no method issues', () {
      const m = MethodLengthConfig(
        enabled: false,
        maxLines: 3,
        severity: LintSeverity.warning,
      );
      const w = WidgetMethodLengthConfig.defaults();
      expect(rule.check('a.dart', src, m, w), isEmpty);
    });
  });

  group('DisposeRule', () {
    final rule = DisposeRule();

    const src = '''
class S {
  final MyBlocController ctrl = MyBlocController();
  void dispose() {}
}
''';

    test('disabled → no issues', () {
      const cfg = DisposeConfig(
        enabled: false,
        severity: LintSeverity.warning,
        extraTypes: {'MyBlocController'},
      );
      expect(rule.check('a.dart', src, cfg), isEmpty);
    });

    test('extra_types catches a custom disposable, severity applied', () {
      const cfg = DisposeConfig(
        enabled: true,
        severity: LintSeverity.error,
        extraTypes: {'MyBlocController'},
      );
      final issues = rule.check('a.dart', src, cfg);
      expect(issues, hasLength(1));
      expect(issues.first.rule, LintRule.missingDispose);
      expect(issues.first.severity, LintSeverity.error);
    });

    test('without extra_types, custom type is ignored', () {
      const cfg = DisposeConfig.defaults();
      expect(rule.check('a.dart', src, cfg), isEmpty);
    });
  });

  group('MemoryLeakRule', () {
    final rule = MemoryLeakRule();

    const src = '''
class W {
  Widget build(context) {
    final c = MyBlocController();
    return c.view;
  }
}
''';

    test('disabled → no issues', () {
      const cfg = MemoryLeakConfig(
        enabled: false,
        severity: LintSeverity.warning,
        extraTypes: {'MyBlocController'},
      );
      expect(rule.check('a.dart', src, cfg), isEmpty);
    });

    test('extra_types catches alloc-in-build, severity applied', () {
      const cfg = MemoryLeakConfig(
        enabled: true,
        severity: LintSeverity.error,
        extraTypes: {'MyBlocController'},
      );
      final issues = rule.check('a.dart', src, cfg);
      expect(issues.where((i) => i.rule == LintRule.memoryLeak), isNotEmpty);
      expect(issues.first.severity, LintSeverity.error);
    });
  });

  group('UnsafeCodeRule', () {
    final rule = UnsafeCodeRule();

    const src = '''
void f() {
  dynamic x = 1;
  try { g(); } catch (e) {}
}
''';

    test('disabled → no issues', () {
      const cfg = UnsafeCodeConfig(
        enabled: false,
        severity: LintSeverity.warning,
        emptyCatch: true,
        broadCatch: true,
        dynamicType: true,
        unsafeCast: true,
        nullAssert: true,
      );
      expect(rule.check('a.dart', src, cfg), isEmpty);
    });

    test('dynamic_type toggle off suppresses only that check', () {
      const cfg = UnsafeCodeConfig(
        enabled: true,
        severity: LintSeverity.warning,
        emptyCatch: true,
        broadCatch: true,
        dynamicType: false,
        unsafeCast: true,
        nullAssert: true,
      );
      final issues = rule.check('a.dart', src, cfg);
      expect(issues.any((i) => i.message.contains('dynamic')), isFalse);
      expect(issues.any((i) => i.message.contains('Empty catch')), isTrue);
    });

    test('configured severity applied', () {
      const cfg = UnsafeCodeConfig(
        enabled: true,
        severity: LintSeverity.error,
        emptyCatch: true,
        broadCatch: true,
        dynamicType: true,
        unsafeCast: true,
        nullAssert: true,
      );
      final issues = rule.check('a.dart', src, cfg);
      expect(issues, isNotEmpty);
      expect(issues.every((i) => i.severity == LintSeverity.error), isTrue);
    });
  });
}
