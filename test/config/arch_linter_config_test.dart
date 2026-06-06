import 'package:arch_linter/src/config/arch_linter_config.dart';
import 'package:arch_linter/src/lint_issue.dart';
import 'package:test/test.dart';

void main() {
  test('LintSeverity has info, warning, error', () {
    expect(LintSeverity.values, contains(LintSeverity.info));
    expect(LintSeverity.values, contains(LintSeverity.warning));
    expect(LintSeverity.values, contains(LintSeverity.error));
  });

  group('rule config defaults', () {
    test('FileLengthConfig.defaults', () {
      const c = FileLengthConfig.defaults();
      expect(c.enabled, isTrue);
      expect(c.maxLines, 500);
      expect(c.severity, LintSeverity.warning);
    });
    test('MethodLengthConfig.defaults maxLines is 50', () {
      expect(const MethodLengthConfig.defaults().maxLines, 50);
    });
    test('WidgetMethodLengthConfig.defaults maxLines is 500', () {
      expect(const WidgetMethodLengthConfig.defaults().maxLines, 500);
    });
    test('UnsafeCodeConfig.defaults has all sub-checks on', () {
      const c = UnsafeCodeConfig.defaults();
      expect(
        c.emptyCatch &&
            c.broadCatch &&
            c.dynamicType &&
            c.unsafeCast &&
            c.nullAssert,
        isTrue,
      );
    });
    test('DisposeConfig.defaults has empty extraTypes', () {
      expect(const DisposeConfig.defaults().extraTypes, isEmpty);
    });
  });

  group('ArchLinterConfig.defaults', () {
    test('all rules enabled with default thresholds', () {
      const c = ArchLinterConfig.defaults();
      expect(c.fileLength.enabled, isTrue);
      expect(c.fileLength.maxLines, 500);
      expect(c.methodLength.maxLines, 50);
      expect(c.widgetMethodLength.maxLines, 500);
      expect(c.unsafeCode.nullAssert, isTrue);
    });
  });

  group('ArchLinterConfig.fromYaml', () {
    ArchLinterConfig parse(Map yaml) => ArchLinterConfig.fromYaml(yaml);

    test('missing custom_lint block → defaults', () {
      final c = parse({'analyzer': {}});
      expect(c.fileLength.enabled, isTrue);
      expect(c.fileLength.maxLines, 500);
    });

    test('bare string entry enables with defaults', () {
      final c = parse({
        'custom_lint': {
          'rules': ['file_length'],
        },
      });
      expect(c.fileLength.enabled, isTrue);
      expect(c.fileLength.maxLines, 500);
    });

    test('rule: false disables it', () {
      final c = parse({
        'custom_lint': {
          'rules': [
            {'widget_method_length': false},
          ],
        },
      });
      expect(c.widgetMethodLength.enabled, isFalse);
    });

    test('options map sets threshold and severity', () {
      final c = parse({
        'custom_lint': {
          'rules': [
            {
              'file_length': {'max_lines': 400, 'severity': 'error'},
            }
          ],
        },
      });
      expect(c.fileLength.enabled, isTrue);
      expect(c.fileLength.maxLines, 400);
      expect(c.fileLength.severity, LintSeverity.error);
    });

    test('unsafe_code sub-toggle off', () {
      final c = parse({
        'custom_lint': {
          'rules': [
            {
              'unsafe_code': {'null_assert': false},
            }
          ],
        },
      });
      expect(c.unsafeCode.enabled, isTrue);
      expect(c.unsafeCode.nullAssert, isFalse);
      expect(c.unsafeCode.emptyCatch, isTrue);
    });

    test('extra_types parsed into a set', () {
      final c = parse({
        'custom_lint': {
          'rules': [
            {
              'missing_dispose': {
                'extra_types': ['MyBlocController', 'X'],
              },
            }
          ],
        },
      });
      expect(c.dispose.extraTypes, {'MyBlocController', 'X'});
    });

    test('rule absent from list keeps defaults', () {
      final c = parse({
        'custom_lint': {
          'rules': [
            {
              'file_length': {'max_lines': 100},
            }
          ],
        },
      });
      expect(c.methodLength.enabled, isTrue);
      expect(c.methodLength.maxLines, 50);
    });

    test('unknown rule id ignored', () {
      final c = parse({
        'custom_lint': {
          'rules': [
            {'not_a_rule': true},
          ],
        },
      });
      expect(c.fileLength.enabled, isTrue);
    });

    test('invalid severity string falls back to default', () {
      final c = parse({
        'custom_lint': {
          'rules': [
            {
              'file_length': {'severity': 'loud'},
            }
          ],
        },
      });
      expect(c.fileLength.severity, LintSeverity.warning);
    });
  });
}
