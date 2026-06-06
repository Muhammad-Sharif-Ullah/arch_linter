# Configurable Rules Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make every `arch_linter` rule configurable (enable/disable, thresholds, severity, `unsafe_code` sub-checks, extra disposable types) from the host project's `analysis_options.yaml`, shared by both the CLI and the `custom_lint` IDE plugin.

**Architecture:** A typed config layer (`ArchLinterConfig` + one config class per rule) with two adapters — `fromYaml` (CLI) and `fromCustomLint` (IDE) — that both normalize into per-rule `RuleEntry` records and build the same typed config. Each rule's `check()` takes its typed config; `ArchLinterCore` and the plugin pass the sub-configs through. No config → today's behavior.

**Tech Stack:** Dart 3, `package:test`, `package:yaml` (new), `custom_lint_builder`, `analyzer`.

---

## File Structure

```
NEW  lib/src/config/arch_linter_config.dart   library: ArchLinterConfig, RuleEntry, adapters, parse helpers
NEW  lib/src/config/rule_configs.dart         part: the 6 per-rule config classes
MOD  lib/src/lint_issue.dart                  add LintSeverity.info
MOD  lib/src/rules/file_length_rule.dart      check() takes FileLengthConfig
MOD  lib/src/rules/method_length_rule.dart    check() takes Method+Widget configs
MOD  lib/src/rules/dispose_rule.dart          check() takes DisposeConfig (+extra_types)
MOD  lib/src/rules/memory_leak_rule.dart      check() takes MemoryLeakConfig (+extra_types)
MOD  lib/src/rules/unsafe_code_rule.dart      check() takes UnsafeCodeConfig (+sub-toggles)
MOD  lib/src/arch_linter_core.dart            holds ArchLinterConfig, passes sub-configs
MOD  lib/src/plugin.dart                       build config, severity-aware LintCodes, omit disabled
MOD  lib/arch_linter.dart                      export config
MOD  bin/arch_linter.dart                      load analysis_options.yaml, --config flag
MOD  pubspec.yaml                              add yaml dependency
MOD  README.md                                 Configuration section
NEW  test/config/arch_linter_config_test.dart  adapter/defaults tests
NEW  test/rules/rules_config_test.dart         per-rule config behavior tests
NEW  test/arch_linter_core_test.dart           core end-to-end with config
```

Note on `fromCustomLint`: `CustomLintConfigs` has an `@internal` constructor and its `.parse` needs a non-`dart:io` filesystem abstraction, so it is not unit-tested directly. All config-building logic is shared with `fromYaml` (which is fully tested); `fromCustomLint` is a 6-line mapping verified by `dart analyze` and a manual `dart run custom_lint`.

---

## Task 1: Add `LintSeverity.info`

**Files:**
- Modify: `lib/src/lint_issue.dart:1`
- Test: `test/config/arch_linter_config_test.dart`

- [ ] **Step 1: Write the failing test**

Create `test/config/arch_linter_config_test.dart`:

```dart
import 'package:arch_linter/src/lint_issue.dart';
import 'package:test/test.dart';

void main() {
  test('LintSeverity has info, warning, error', () {
    expect(LintSeverity.values, contains(LintSeverity.info));
    expect(LintSeverity.values, contains(LintSeverity.warning));
    expect(LintSeverity.values, contains(LintSeverity.error));
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `dart test test/config/arch_linter_config_test.dart`
Expected: FAIL — `LintSeverity.info` is not defined (compile error).

- [ ] **Step 3: Add the enum value**

In `lib/src/lint_issue.dart` line 1, change:

```dart
enum LintSeverity { info, warning, error }
```

(`LintIssue.severity` keeps its `LintSeverity.warning` default — unchanged.)

- [ ] **Step 4: Run test to verify it passes**

Run: `dart test test/config/arch_linter_config_test.dart`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add lib/src/lint_issue.dart test/config/arch_linter_config_test.dart
git commit -m "feat: add LintSeverity.info"
```

---

## Task 2: Per-rule config classes (the part file)

**Files:**
- Create: `lib/src/config/rule_configs.dart`
- Create: `lib/src/config/arch_linter_config.dart` (minimal shell so the part compiles)
- Test: `test/config/arch_linter_config_test.dart`

- [ ] **Step 1: Write the failing test**

Append to `test/config/arch_linter_config_test.dart` inside `main()`:

```dart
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
      expect(c.emptyCatch && c.broadCatch && c.dynamicType && c.unsafeCast && c.nullAssert, isTrue);
    });
    test('DisposeConfig.defaults has empty extraTypes', () {
      expect(const DisposeConfig.defaults().extraTypes, isEmpty);
    });
  });
```

Add the import at the top of the file:

```dart
import 'package:arch_linter/src/config/arch_linter_config.dart';
```

- [ ] **Step 2: Run test to verify it fails**

Run: `dart test test/config/arch_linter_config_test.dart`
Expected: FAIL — config classes / library not found.

- [ ] **Step 3: Create the library shell**

Create `lib/src/config/arch_linter_config.dart`:

```dart
import '../lint_issue.dart';

part 'rule_configs.dart';

// ── Option-reading helpers (shared with the part file) ────────────────────────

int _intOpt(Map json, String key, int fallback) {
  final v = json[key];
  if (v is int) return v;
  if (v is num) return v.toInt();
  return fallback;
}

bool _boolOpt(Map json, String key, bool fallback) {
  final v = json[key];
  return v is bool ? v : fallback;
}

LintSeverity _severityOpt(Map json, LintSeverity fallback) {
  final v = json['severity'];
  if (v is String) {
    switch (v.toLowerCase()) {
      case 'info':
        return LintSeverity.info;
      case 'warning':
        return LintSeverity.warning;
      case 'error':
        return LintSeverity.error;
    }
  }
  return fallback;
}

Set<String> _stringSetOpt(Map json, String key) {
  final v = json[key];
  if (v is List) return v.map((e) => e.toString()).toSet();
  return const {};
}
```

- [ ] **Step 4: Create the per-rule config classes**

Create `lib/src/config/rule_configs.dart`:

```dart
part of 'arch_linter_config.dart';

class FileLengthConfig {
  final bool enabled;
  final int maxLines;
  final LintSeverity severity;

  const FileLengthConfig({
    required this.enabled,
    required this.maxLines,
    required this.severity,
  });

  const FileLengthConfig.defaults()
      : enabled = true,
        maxLines = 500,
        severity = LintSeverity.warning;

  factory FileLengthConfig.fromEntry(RuleEntry e) => FileLengthConfig(
        enabled: e.enabled,
        maxLines: _intOpt(e.json, 'max_lines', 500),
        severity: _severityOpt(e.json, LintSeverity.warning),
      );
}

class MethodLengthConfig {
  final bool enabled;
  final int maxLines;
  final LintSeverity severity;

  const MethodLengthConfig({
    required this.enabled,
    required this.maxLines,
    required this.severity,
  });

  const MethodLengthConfig.defaults()
      : enabled = true,
        maxLines = 50,
        severity = LintSeverity.warning;

  factory MethodLengthConfig.fromEntry(RuleEntry e) => MethodLengthConfig(
        enabled: e.enabled,
        maxLines: _intOpt(e.json, 'max_lines', 50),
        severity: _severityOpt(e.json, LintSeverity.warning),
      );
}

class WidgetMethodLengthConfig {
  final bool enabled;
  final int maxLines;
  final LintSeverity severity;

  const WidgetMethodLengthConfig({
    required this.enabled,
    required this.maxLines,
    required this.severity,
  });

  const WidgetMethodLengthConfig.defaults()
      : enabled = true,
        maxLines = 500,
        severity = LintSeverity.warning;

  factory WidgetMethodLengthConfig.fromEntry(RuleEntry e) =>
      WidgetMethodLengthConfig(
        enabled: e.enabled,
        maxLines: _intOpt(e.json, 'max_lines', 500),
        severity: _severityOpt(e.json, LintSeverity.warning),
      );
}

class DisposeConfig {
  final bool enabled;
  final LintSeverity severity;
  final Set<String> extraTypes;

  const DisposeConfig({
    required this.enabled,
    required this.severity,
    required this.extraTypes,
  });

  const DisposeConfig.defaults()
      : enabled = true,
        severity = LintSeverity.warning,
        extraTypes = const {};

  factory DisposeConfig.fromEntry(RuleEntry e) => DisposeConfig(
        enabled: e.enabled,
        severity: _severityOpt(e.json, LintSeverity.warning),
        extraTypes: _stringSetOpt(e.json, 'extra_types'),
      );
}

class MemoryLeakConfig {
  final bool enabled;
  final LintSeverity severity;
  final Set<String> extraTypes;

  const MemoryLeakConfig({
    required this.enabled,
    required this.severity,
    required this.extraTypes,
  });

  const MemoryLeakConfig.defaults()
      : enabled = true,
        severity = LintSeverity.warning,
        extraTypes = const {};

  factory MemoryLeakConfig.fromEntry(RuleEntry e) => MemoryLeakConfig(
        enabled: e.enabled,
        severity: _severityOpt(e.json, LintSeverity.warning),
        extraTypes: _stringSetOpt(e.json, 'extra_types'),
      );
}

class UnsafeCodeConfig {
  final bool enabled;
  final LintSeverity severity;
  final bool emptyCatch;
  final bool broadCatch;
  final bool dynamicType;
  final bool unsafeCast;
  final bool nullAssert;

  const UnsafeCodeConfig({
    required this.enabled,
    required this.severity,
    required this.emptyCatch,
    required this.broadCatch,
    required this.dynamicType,
    required this.unsafeCast,
    required this.nullAssert,
  });

  const UnsafeCodeConfig.defaults()
      : enabled = true,
        severity = LintSeverity.warning,
        emptyCatch = true,
        broadCatch = true,
        dynamicType = true,
        unsafeCast = true,
        nullAssert = true;

  factory UnsafeCodeConfig.fromEntry(RuleEntry e) => UnsafeCodeConfig(
        enabled: e.enabled,
        severity: _severityOpt(e.json, LintSeverity.warning),
        emptyCatch: _boolOpt(e.json, 'empty_catch', true),
        broadCatch: _boolOpt(e.json, 'broad_catch', true),
        dynamicType: _boolOpt(e.json, 'dynamic_type', true),
        unsafeCast: _boolOpt(e.json, 'unsafe_cast', true),
        nullAssert: _boolOpt(e.json, 'null_assert', true),
      );
}
```

NOTE: `RuleEntry` is referenced here but defined in Task 3. The library will not compile until Task 3 adds it. Run the test at the end of Task 3, not here.

- [ ] **Step 5: Commit (compiles after Task 3)**

Defer running tests/commit to Task 3 — these two files form one library and `RuleEntry` lands in Task 3.

```bash
git add lib/src/config/rule_configs.dart lib/src/config/arch_linter_config.dart
git commit -m "feat: add per-rule config classes (wip, needs RuleEntry)"
```

---

## Task 3: `RuleEntry`, `ArchLinterConfig`, and the two adapters

**Files:**
- Modify: `lib/src/config/arch_linter_config.dart`
- Test: `test/config/arch_linter_config_test.dart`

- [ ] **Step 1: Write the failing tests**

Append to `test/config/arch_linter_config_test.dart` inside `main()`:

```dart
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
        'custom_lint': {'rules': ['file_length']}
      });
      expect(c.fileLength.enabled, isTrue);
      expect(c.fileLength.maxLines, 500);
    });

    test('rule: false disables it', () {
      final c = parse({
        'custom_lint': {'rules': [{'widget_method_length': false}]}
      });
      expect(c.widgetMethodLength.enabled, isFalse);
    });

    test('options map sets threshold and severity', () {
      final c = parse({
        'custom_lint': {
          'rules': [
            {'file_length': {'max_lines': 400, 'severity': 'error'}}
          ]
        }
      });
      expect(c.fileLength.enabled, isTrue);
      expect(c.fileLength.maxLines, 400);
      expect(c.fileLength.severity, LintSeverity.error);
    });

    test('unsafe_code sub-toggle off', () {
      final c = parse({
        'custom_lint': {
          'rules': [
            {'unsafe_code': {'null_assert': false}}
          ]
        }
      });
      expect(c.unsafeCode.enabled, isTrue);
      expect(c.unsafeCode.nullAssert, isFalse);
      expect(c.unsafeCode.emptyCatch, isTrue);
    });

    test('extra_types parsed into a set', () {
      final c = parse({
        'custom_lint': {
          'rules': [
            {'missing_dispose': {'extra_types': ['MyBlocController', 'X']}}
          ]
        }
      });
      expect(c.dispose.extraTypes, {'MyBlocController', 'X'});
    });

    test('rule absent from list keeps defaults', () {
      final c = parse({
        'custom_lint': {'rules': [{'file_length': {'max_lines': 100}}]}
      });
      expect(c.methodLength.enabled, isTrue);
      expect(c.methodLength.maxLines, 50);
    });

    test('unknown rule id ignored', () {
      final c = parse({
        'custom_lint': {'rules': [{'not_a_rule': true}]}
      });
      expect(c.fileLength.enabled, isTrue);
    });

    test('invalid severity string falls back to default', () {
      final c = parse({
        'custom_lint': {'rules': [{'file_length': {'severity': 'loud'}}]}
      });
      expect(c.fileLength.severity, LintSeverity.warning);
    });
  });
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `dart test test/config/arch_linter_config_test.dart`
Expected: FAIL — `RuleEntry` / `ArchLinterConfig` not defined.

- [ ] **Step 3: Add `RuleEntry`, `ArchLinterConfig`, adapters**

In `lib/src/config/arch_linter_config.dart`, add the `custom_lint` import at the top (after the existing `import '../lint_issue.dart';`):

```dart
import 'package:custom_lint_builder/custom_lint_builder.dart' show CustomLintConfigs;
```

Then append below the helper functions (still above nothing — order among top-level decls is free):

```dart
/// Known rule ids that may appear in the `custom_lint: rules:` block.
const _ruleIds = {
  'file_length',
  'method_length',
  'widget_method_length',
  'missing_dispose',
  'memory_leak',
  'unsafe_code',
};

/// Normalized config for one rule: whether it is enabled plus its raw options.
class RuleEntry {
  final bool enabled;
  final Map json;

  const RuleEntry({required this.enabled, this.json = const {}});
}

/// Aggregate configuration for every arch_linter rule.
class ArchLinterConfig {
  final FileLengthConfig fileLength;
  final MethodLengthConfig methodLength;
  final WidgetMethodLengthConfig widgetMethodLength;
  final DisposeConfig dispose;
  final MemoryLeakConfig memoryLeak;
  final UnsafeCodeConfig unsafeCode;

  const ArchLinterConfig({
    required this.fileLength,
    required this.methodLength,
    required this.widgetMethodLength,
    required this.dispose,
    required this.memoryLeak,
    required this.unsafeCode,
  });

  const ArchLinterConfig.defaults()
      : fileLength = const FileLengthConfig.defaults(),
        methodLength = const MethodLengthConfig.defaults(),
        widgetMethodLength = const WidgetMethodLengthConfig.defaults(),
        dispose = const DisposeConfig.defaults(),
        memoryLeak = const MemoryLeakConfig.defaults(),
        unsafeCode = const UnsafeCodeConfig.defaults();

  factory ArchLinterConfig._fromEntries(Map<String, RuleEntry> e) =>
      ArchLinterConfig(
        fileLength: e.containsKey('file_length')
            ? FileLengthConfig.fromEntry(e['file_length']!)
            : const FileLengthConfig.defaults(),
        methodLength: e.containsKey('method_length')
            ? MethodLengthConfig.fromEntry(e['method_length']!)
            : const MethodLengthConfig.defaults(),
        widgetMethodLength: e.containsKey('widget_method_length')
            ? WidgetMethodLengthConfig.fromEntry(e['widget_method_length']!)
            : const WidgetMethodLengthConfig.defaults(),
        dispose: e.containsKey('missing_dispose')
            ? DisposeConfig.fromEntry(e['missing_dispose']!)
            : const DisposeConfig.defaults(),
        memoryLeak: e.containsKey('memory_leak')
            ? MemoryLeakConfig.fromEntry(e['memory_leak']!)
            : const MemoryLeakConfig.defaults(),
        unsafeCode: e.containsKey('unsafe_code')
            ? UnsafeCodeConfig.fromEntry(e['unsafe_code']!)
            : const UnsafeCodeConfig.defaults(),
      );

  /// CLI adapter — builds config from a parsed `analysis_options.yaml` map.
  factory ArchLinterConfig.fromYaml(Map analysisOptions) =>
      ArchLinterConfig._fromEntries(_parseRulesBlock(analysisOptions));

  /// IDE adapter — builds config from custom_lint's resolved configs.
  factory ArchLinterConfig.fromCustomLint(CustomLintConfigs configs) {
    final entries = <String, RuleEntry>{};
    for (final id in _ruleIds) {
      final opt = configs.rules[id];
      if (opt != null) {
        entries[id] = RuleEntry(enabled: opt.enabled, json: opt.json);
      }
    }
    return ArchLinterConfig._fromEntries(entries);
  }
}

/// Parses `custom_lint: rules:` into normalized [RuleEntry]s keyed by rule id.
Map<String, RuleEntry> _parseRulesBlock(Map analysisOptions) {
  final result = <String, RuleEntry>{};
  final customLint = analysisOptions['custom_lint'];
  if (customLint is! Map) return result;
  final rules = customLint['rules'];
  if (rules is! List) return result;

  for (final item in rules) {
    if (item is String) {
      if (_ruleIds.contains(item)) {
        result[item] = const RuleEntry(enabled: true);
      }
    } else if (item is Map && item.length == 1) {
      final id = item.keys.first.toString();
      if (!_ruleIds.contains(id)) continue;
      final value = item.values.first;
      if (value is bool) {
        result[id] = RuleEntry(enabled: value);
      } else if (value is Map) {
        result[id] = RuleEntry(enabled: true, json: value);
      } else {
        result[id] = const RuleEntry(enabled: true);
      }
    }
  }
  return result;
}
```

- [ ] **Step 4: Run tests to verify they pass**

Run: `dart test test/config/arch_linter_config_test.dart`
Expected: PASS (all groups: enum, defaults, fromYaml).

- [ ] **Step 5: Commit**

```bash
git add lib/src/config/arch_linter_config.dart test/config/arch_linter_config_test.dart
git commit -m "feat: add ArchLinterConfig with fromYaml/fromCustomLint adapters"
```

---

## Task 4: `FileLengthRule` takes config

**Files:**
- Modify: `lib/src/rules/file_length_rule.dart`
- Test: `test/rules/rules_config_test.dart`

- [ ] **Step 1: Write the failing test**

Create `test/rules/rules_config_test.dart`:

```dart
import 'package:arch_linter/src/config/arch_linter_config.dart';
import 'package:arch_linter/src/lint_issue.dart';
import 'package:arch_linter/src/rules/file_length_rule.dart';
import 'package:test/test.dart';

String _lines(int n) => List.filled(n, 'x').join('\n');

void main() {
  group('FileLengthRule', () {
    final rule = FileLengthRule();

    test('disabled → no issues even when over limit', () {
      const cfg = FileLengthConfig(enabled: false, maxLines: 10, severity: LintSeverity.warning);
      expect(rule.check('a.dart', _lines(50), cfg), isEmpty);
    });

    test('custom maxLines fires below the default', () {
      const cfg = FileLengthConfig(enabled: true, maxLines: 10, severity: LintSeverity.error);
      final issues = rule.check('a.dart', _lines(20), cfg);
      expect(issues, hasLength(1));
      expect(issues.first.rule, LintRule.fileLength);
      expect(issues.first.severity, LintSeverity.error);
    });

    test('under custom limit → no issue', () {
      const cfg = FileLengthConfig(enabled: true, maxLines: 1000, severity: LintSeverity.warning);
      expect(rule.check('a.dart', _lines(600), cfg), isEmpty);
    });
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `dart test test/rules/rules_config_test.dart`
Expected: FAIL — `check` does not accept a `FileLengthConfig` argument.

- [ ] **Step 3: Update the rule**

Replace `lib/src/rules/file_length_rule.dart` with:

```dart
import '../config/arch_linter_config.dart';
import '../lint_issue.dart';

class FileLengthRule {
  List<LintIssue> check(String filePath, String content, FileLengthConfig config) {
    if (!config.enabled) return [];
    final count = content.split('\n').length;
    if (count > config.maxLines) {
      return [
        LintIssue(
          file: filePath,
          line: 1,
          rule: LintRule.fileLength,
          message:
              'File has $count lines (max ${config.maxLines}). Consider splitting it.',
          severity: config.severity,
        ),
      ];
    }
    return [];
  }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `dart test test/rules/rules_config_test.dart`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add lib/src/rules/file_length_rule.dart test/rules/rules_config_test.dart
git commit -m "feat: FileLengthRule reads config (enabled, maxLines, severity)"
```

---

## Task 5: `MethodLengthRule` takes both configs

**Files:**
- Modify: `lib/src/rules/method_length_rule.dart`
- Test: `test/rules/rules_config_test.dart`

- [ ] **Step 1: Write the failing test**

Add to `test/rules/rules_config_test.dart` (add import for the rule at top:
`import 'package:arch_linter/src/rules/method_length_rule.dart';`), inside `main()`:

```dart
  group('MethodLengthRule', () {
    final rule = MethodLengthRule();

    // A non-widget method spanning ~8 lines.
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
      const m = MethodLengthConfig(enabled: true, maxLines: 3, severity: LintSeverity.error);
      const w = WidgetMethodLengthConfig.defaults();
      final issues = rule.check('a.dart', src, m, w);
      expect(issues.where((i) => i.rule == LintRule.methodLength), hasLength(1));
      expect(issues.first.severity, LintSeverity.error);
    });

    test('method rule disabled → no method issues', () {
      const m = MethodLengthConfig(enabled: false, maxLines: 3, severity: LintSeverity.warning);
      const w = WidgetMethodLengthConfig.defaults();
      expect(rule.check('a.dart', src, m, w), isEmpty);
    });
  });
```

- [ ] **Step 2: Run test to verify it fails**

Run: `dart test test/rules/rules_config_test.dart`
Expected: FAIL — `check` signature mismatch.

- [ ] **Step 3: Update the rule**

Replace `lib/src/rules/method_length_rule.dart` with:

```dart
import '../config/arch_linter_config.dart';
import '../lint_issue.dart';
import '../source_scanner.dart';

class MethodLengthRule {
  List<LintIssue> check(
    String filePath,
    String content,
    MethodLengthConfig methodConfig,
    WidgetMethodLengthConfig widgetConfig,
  ) {
    if (!methodConfig.enabled && !widgetConfig.enabled) return [];

    final scanner = SourceScanner(content);
    final methods = scanner.findMethods();
    final issues = <LintIssue>[];

    for (final method in methods) {
      if (method.isWidgetMethod) {
        if (widgetConfig.enabled && method.lineCount > widgetConfig.maxLines) {
          issues.add(
            LintIssue(
              file: filePath,
              line: method.startLine,
              rule: LintRule.widgetMethodLength,
              message: 'Widget method "${method.name}" is ${method.lineCount} lines'
                  ' (max ${widgetConfig.maxLines}). Extract sub-widgets.',
              severity: widgetConfig.severity,
            ),
          );
        }
      } else {
        if (methodConfig.enabled && method.lineCount > methodConfig.maxLines) {
          issues.add(
            LintIssue(
              file: filePath,
              line: method.startLine,
              rule: LintRule.methodLength,
              message: 'Method "${method.name}" is ${method.lineCount} lines'
                  ' (max ${methodConfig.maxLines}). Consider breaking it up.',
              severity: methodConfig.severity,
            ),
          );
        }
      }
    }

    return issues;
  }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `dart test test/rules/rules_config_test.dart`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add lib/src/rules/method_length_rule.dart test/rules/rules_config_test.dart
git commit -m "feat: MethodLengthRule reads method + widget configs"
```

---

## Task 6: `DisposeRule` takes config + extra_types

**Files:**
- Modify: `lib/src/rules/dispose_rule.dart`
- Test: `test/rules/rules_config_test.dart`

- [ ] **Step 1: Write the failing test**

Add to `test/rules/rules_config_test.dart` (add import:
`import 'package:arch_linter/src/rules/dispose_rule.dart';`), inside `main()`:

```dart
  group('DisposeRule', () {
    final rule = DisposeRule();

    const src = '''
class S {
  final MyBlocController ctrl = MyBlocController();
  void dispose() {}
}
''';

    test('disabled → no issues', () {
      const cfg = DisposeConfig(enabled: false, severity: LintSeverity.warning, extraTypes: {'MyBlocController'});
      expect(rule.check('a.dart', src, cfg), isEmpty);
    });

    test('extra_types catches a custom disposable, severity applied', () {
      const cfg = DisposeConfig(enabled: true, severity: LintSeverity.error, extraTypes: {'MyBlocController'});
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
```

- [ ] **Step 2: Run test to verify it fails**

Run: `dart test test/rules/rules_config_test.dart`
Expected: FAIL — `check` signature mismatch.

- [ ] **Step 3: Update the rule**

In `lib/src/rules/dispose_rule.dart`:

1. Add import at top:

```dart
import '../config/arch_linter_config.dart';
```

2. Change the `check` signature and body header. Replace the method signature line and the start of the body:

```dart
  List<LintIssue> check(String filePath, String content, DisposeConfig config) {
    if (!config.enabled) return [];
    final disposeTypes = {..._disposeTypes, ...config.extraTypes};
    final issues = <LintIssue>[];
    final stripped = SourceScanner.stripSource(content);
    final originalLines = content.split('\n');
    final strippedLines = stripped.split('\n');
```

3. Pass `disposeTypes` into field detection — change the `_findDisposableFields` call:

```dart
      final fields = _findDisposableFields(classOrig, base, disposeTypes);
```

4. Update `_findDisposableFields` signature and its use of the dispose-type set:

```dart
  List<_DisposableField> _findDisposableFields(
    List<String> classLines,
    int baseLine,
    Set<String> disposeTypes,
  ) {
```

and inside it change the loop `for (final type in _disposeTypes)` to `for (final type in disposeTypes)`.

5. Apply `config.severity` to BOTH `LintIssue(...)` constructions in `check` (the "dispose() is missing" and "not disposed in dispose()" issues) by adding:

```dart
              severity: config.severity,
```

as the last field in each of those two `LintIssue(...)` calls.

- [ ] **Step 4: Run test to verify it passes**

Run: `dart test test/rules/rules_config_test.dart`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add lib/src/rules/dispose_rule.dart test/rules/rules_config_test.dart
git commit -m "feat: DisposeRule reads config (enabled, severity, extra_types)"
```

---

## Task 7: `MemoryLeakRule` takes config + extra_types

**Files:**
- Modify: `lib/src/rules/memory_leak_rule.dart`
- Test: `test/rules/rules_config_test.dart`

- [ ] **Step 1: Write the failing test**

Add to `test/rules/rules_config_test.dart` (add import:
`import 'package:arch_linter/src/rules/memory_leak_rule.dart';`), inside `main()`:

```dart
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
      const cfg = MemoryLeakConfig(enabled: false, severity: LintSeverity.warning, extraTypes: {'MyBlocController'});
      expect(rule.check('a.dart', src, cfg), isEmpty);
    });

    test('extra_types catches alloc-in-build, severity applied', () {
      const cfg = MemoryLeakConfig(enabled: true, severity: LintSeverity.error, extraTypes: {'MyBlocController'});
      final issues = rule.check('a.dart', src, cfg);
      expect(issues.where((i) => i.rule == LintRule.memoryLeak), isNotEmpty);
      expect(issues.first.severity, LintSeverity.error);
    });
  });
```

- [ ] **Step 2: Run test to verify it fails**

Run: `dart test test/rules/rules_config_test.dart`
Expected: FAIL — `check` signature mismatch.

- [ ] **Step 3: Update the rule**

In `lib/src/rules/memory_leak_rule.dart`:

1. Add import at top:

```dart
import '../config/arch_linter_config.dart';
```

2. Change `check`:

```dart
  List<LintIssue> check(String filePath, String content, MemoryLeakConfig config) {
    if (!config.enabled) return [];
    final allocTypes = {..._allocInBuildTypes, ...config.extraTypes};
    final issues = <LintIssue>[];
    final scanner = SourceScanner(content);
    final methods = scanner.findMethods();
    final originalLines = content.split('\n');
```

3. In the alloc loop, iterate `allocTypes` instead of `_allocInBuildTypes`:

```dart
          for (final type in allocTypes) {
```

4. Add `severity: config.severity,` as the last field of the alloc-in-build `LintIssue(...)`.

5. Pass severity into the listener check — change the call and signature:

```dart
    issues.addAll(_checkListeners(filePath, content, scanner, config.severity));
```

```dart
  List<LintIssue> _checkListeners(
    String filePath,
    String content,
    SourceScanner scanner,
    LintSeverity severity,
  ) {
```

and add `severity: severity,` as the last field of the listener `LintIssue(...)`.

- [ ] **Step 4: Run test to verify it passes**

Run: `dart test test/rules/rules_config_test.dart`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add lib/src/rules/memory_leak_rule.dart test/rules/rules_config_test.dart
git commit -m "feat: MemoryLeakRule reads config (enabled, severity, extra_types)"
```

---

## Task 8: `UnsafeCodeRule` takes config + sub-toggles

**Files:**
- Modify: `lib/src/rules/unsafe_code_rule.dart`
- Test: `test/rules/rules_config_test.dart`

- [ ] **Step 1: Write the failing test**

Add to `test/rules/rules_config_test.dart` (add import:
`import 'package:arch_linter/src/rules/unsafe_code_rule.dart';`), inside `main()`:

```dart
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
        enabled: false, severity: LintSeverity.warning,
        emptyCatch: true, broadCatch: true, dynamicType: true, unsafeCast: true, nullAssert: true,
      );
      expect(rule.check('a.dart', src, cfg), isEmpty);
    });

    test('dynamic_type toggle off suppresses only that check', () {
      const cfg = UnsafeCodeConfig(
        enabled: true, severity: LintSeverity.warning,
        emptyCatch: true, broadCatch: true, dynamicType: false, unsafeCast: true, nullAssert: true,
      );
      final issues = rule.check('a.dart', src, cfg);
      expect(issues.any((i) => i.message.contains('dynamic')), isFalse);
      expect(issues.any((i) => i.message.contains('Empty catch')), isTrue);
    });

    test('configured severity applied', () {
      const cfg = UnsafeCodeConfig(
        enabled: true, severity: LintSeverity.error,
        emptyCatch: true, broadCatch: true, dynamicType: true, unsafeCast: true, nullAssert: true,
      );
      final issues = rule.check('a.dart', src, cfg);
      expect(issues, isNotEmpty);
      expect(issues.every((i) => i.severity == LintSeverity.error), isTrue);
    });
  });
```

- [ ] **Step 2: Run test to verify it fails**

Run: `dart test test/rules/rules_config_test.dart`
Expected: FAIL — `check` signature mismatch.

- [ ] **Step 3: Update the rule**

In `lib/src/rules/unsafe_code_rule.dart`:

1. Add import at top:

```dart
import '../config/arch_linter_config.dart';
```

2. Change `check` signature:

```dart
  List<LintIssue> check(String filePath, String content, UnsafeCodeConfig config) {
    if (!config.enabled) return [];
    final issues = <LintIssue>[];
    final lines = content.split('\n');
```

3. Guard each of the five checks with its toggle and stamp `severity: config.severity`. Wrap each existing `if (_xRe.hasMatch(...))` block:

- Empty catch block: `if (config.emptyCatch && _emptyCatchRe.hasMatch(trimmed)) {`
- Broad catch block: `if (config.broadCatch && _broadCatchRe.hasMatch(trimmed) && !_emptyCatchRe.hasMatch(trimmed)) {`
- dynamic block: `if (config.dynamicType && _dynamicRe.hasMatch(trimmed)) {`
- unsafe cast block: `if (config.unsafeCast && _unsafeCastRe.hasMatch(trimmed)) {`
- null-assert block: `if (config.nullAssert && _nullAssertOnCallRe.hasMatch(trimmed)) {`

In each of the five `LintIssue(...)` bodies, add `severity: config.severity,` as the last field.

- [ ] **Step 4: Run test to verify it passes**

Run: `dart test test/rules/rules_config_test.dart`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add lib/src/rules/unsafe_code_rule.dart test/rules/rules_config_test.dart
git commit -m "feat: UnsafeCodeRule reads config (enabled, severity, sub-toggles)"
```

---

## Task 9: Wire `ArchLinterCore` to config

**Files:**
- Modify: `lib/src/arch_linter_core.dart`
- Test: `test/arch_linter_core_test.dart`

- [ ] **Step 1: Write the failing test**

Create `test/arch_linter_core_test.dart`:

```dart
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
      fileLength: FileLengthConfig(enabled: false, maxLines: 500, severity: LintSeverity.warning),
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
```

- [ ] **Step 2: Run test to verify it fails**

Run: `dart test test/arch_linter_core_test.dart`
Expected: FAIL — `ArchLinterCore` has no `config` parameter / rule calls mismatch.

- [ ] **Step 3: Update the core**

Replace `lib/src/arch_linter_core.dart` with:

```dart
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
    issues.addAll(_methodLength.check(
        filePath, content, config.methodLength, config.widgetMethodLength));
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
```

- [ ] **Step 4: Run test to verify it passes**

Run: `dart test test/arch_linter_core_test.dart`
Expected: PASS

- [ ] **Step 5: Run the full suite**

Run: `dart test`
Expected: PASS (all config, rule, and core tests).

- [ ] **Step 6: Commit**

```bash
git add lib/src/arch_linter_core.dart test/arch_linter_core_test.dart
git commit -m "feat: ArchLinterCore accepts ArchLinterConfig and passes sub-configs"
```

---

## Task 10: CLI config loading + `--config`

**Files:**
- Modify: `pubspec.yaml`
- Modify: `bin/arch_linter.dart`
- Modify: `lib/arch_linter.dart` (export config)

- [ ] **Step 1: Add the `yaml` dependency**

In `pubspec.yaml`, under `dependencies:` add:

```yaml
  yaml: ^3.1.2
```

Run: `dart pub get`
Expected: resolves successfully.

- [ ] **Step 2: Export config from the public library**

In `lib/arch_linter.dart`, add below the existing exports:

```dart
export 'src/config/arch_linter_config.dart';
```

- [ ] **Step 3: Add config loading to the CLI**

In `bin/arch_linter.dart`:

1. Add imports at top (after existing imports):

```dart
import 'package:yaml/yaml.dart';
```

2. In `main`, after `final targetPath = ...` and the path-existence check, build the linter with config. Replace:

```dart
  final linter = ArchLinterCore();
```

with:

```dart
  final config = _loadConfig(args, targetPath);
  final linter = ArchLinterCore(config: config);
```

3. Add these helpers near the other top-level functions:

```dart
ArchLinterConfig _loadConfig(List<String> args, String targetPath) {
  final explicit = _flagValue(args, '--config');
  final file = explicit != null
      ? File(explicit)
      : _findAnalysisOptions(targetPath);
  if (file == null || !file.existsSync()) {
    return const ArchLinterConfig.defaults();
  }
  try {
    final yaml = loadYaml(file.readAsStringSync());
    if (yaml is! Map) return const ArchLinterConfig.defaults();
    return ArchLinterConfig.fromYaml(yaml);
  } catch (_) {
    return const ArchLinterConfig.defaults();
  }
}

String? _flagValue(List<String> args, String flag) {
  final i = args.indexOf(flag);
  if (i >= 0 && i + 1 < args.length) return args[i + 1];
  return null;
}

File? _findAnalysisOptions(String targetPath) {
  var dir = FileSystemEntity.isDirectorySync(targetPath)
      ? Directory(targetPath)
      : File(targetPath).parent;
  while (true) {
    final candidate = File(p.join(dir.path, 'analysis_options.yaml'));
    if (candidate.existsSync()) return candidate;
    final parent = dir.parent;
    if (parent.path == dir.path) return null; // reached filesystem root
    dir = parent;
  }
}
```

4. Update `_printHelp()` — add below the `path` line and before `Rules`:

```
  --config <file>   Path to an analysis_options.yaml (default: search upward
                    from the target path).
```

and append a `Configuration` section at the end of the help string:

```
Configuration (analysis_options.yaml)
  custom_lint:
    rules:
      - file_length:
          max_lines: 400
          severity: warning   # warning | error | info
      - unsafe_code:
          null_assert: false
      - widget_method_length: false
```

- [ ] **Step 4: Verify the CLI still runs and honors config**

Run: `dart run arch_linter lib`
Expected: scans `lib/` and prints a report (or "No issues found").

Run a config smoke test:

```bash
mkdir -p /tmp/alt && printf 'class A {\n}\n%.0s' {1..1} > /tmp/alt/x.dart
printf 'custom_lint:\n  rules:\n    - file_length:\n        max_lines: 1\n' > /tmp/alt/analysis_options.yaml
dart run arch_linter /tmp/alt/x.dart
```
Expected: reports a `file_length` issue (max 1) — proving the CLI read the config. Then:

```bash
dart run arch_linter --config /tmp/alt/analysis_options.yaml /tmp/alt/x.dart
```
Expected: same `file_length` issue via explicit `--config`.

- [ ] **Step 5: Commit**

```bash
git add pubspec.yaml pubspec.lock bin/arch_linter.dart lib/arch_linter.dart
git commit -m "feat: CLI loads rule config from analysis_options.yaml (+ --config)"
```

---

## Task 11: Plugin — severity-aware codes, build config, omit disabled

**Files:**
- Modify: `lib/src/plugin.dart`

- [ ] **Step 1: Rewrite the plugin to be config-driven**

Replace `lib/src/plugin.dart` with:

```dart
import 'package:analyzer/error/error.dart' show ErrorSeverity;
import 'package:analyzer/error/listener.dart' show ErrorReporter;
import 'package:custom_lint_builder/custom_lint_builder.dart';

import 'config/arch_linter_config.dart';
import 'lint_issue.dart' as arch;
import 'rules/dispose_rule.dart';
import 'rules/file_length_rule.dart';
import 'rules/memory_leak_rule.dart';
import 'rules/method_length_rule.dart';
import 'rules/unsafe_code_rule.dart';

class ArchLinterPlugin extends PluginBase {
  @override
  List<LintRule> getLintRules(CustomLintConfigs configs) {
    final cfg = ArchLinterConfig.fromCustomLint(configs);
    return [
      if (cfg.dispose.enabled) _MissingDisposeLint(cfg.dispose),
      if (cfg.memoryLeak.enabled) _MemoryLeakLint(cfg.memoryLeak),
      if (cfg.methodLength.enabled)
        _MethodLengthLint(cfg.methodLength, cfg.widgetMethodLength),
      if (cfg.widgetMethodLength.enabled)
        _WidgetMethodLengthLint(cfg.methodLength, cfg.widgetMethodLength),
      if (cfg.fileLength.enabled) _FileLengthLint(cfg.fileLength),
      if (cfg.unsafeCode.enabled) _UnsafeCodeLint(cfg.unsafeCode),
    ];
  }
}

// ── Helpers ──────────────────────────────────────────────────────────────────

ErrorSeverity _sev(arch.LintSeverity s) => switch (s) {
      arch.LintSeverity.info => ErrorSeverity.INFO,
      arch.LintSeverity.warning => ErrorSeverity.WARNING,
      arch.LintSeverity.error => ErrorSeverity.ERROR,
    };

int _lineOffset(String content, int line) {
  if (line <= 1) return 0;
  var current = 1;
  for (var i = 0; i < content.length; i++) {
    if (content[i] == '\n') {
      current++;
      if (current == line) return i + 1;
    }
  }
  return content.length;
}

int _lineLength(String content, int line) {
  final lines = content.split('\n');
  if (line <= 0 || line > lines.length) return 1;
  return lines[line - 1].trimRight().length.clamp(1, lines[line - 1].length + 1);
}

void _report(
  List<arch.LintIssue> issues,
  String content,
  LintCode code,
  ErrorReporter reporter,
) {
  for (final issue in issues) {
    reporter.reportErrorForOffset(
      code,
      _lineOffset(content, issue.line),
      _lineLength(content, issue.line),
      [issue.message],
    );
  }
}

// ── Rules ─────────────────────────────────────────────────────────────────────

class _MissingDisposeLint extends DartLintRule {
  _MissingDisposeLint(this.config)
      : super(
          code: LintCode(
            name: 'missing_dispose',
            problemMessage: '{0}',
            errorSeverity: _sev(config.severity),
          ),
        );

  final DisposeConfig config;

  @override
  void run(CustomLintResolver resolver, ErrorReporter reporter,
      CustomLintContext context) {
    context.registry.addCompilationUnit((_) {
      final content = resolver.source.contents.data;
      _report(DisposeRule().check(resolver.path, content, config), content,
          code, reporter);
    });
  }
}

class _MemoryLeakLint extends DartLintRule {
  _MemoryLeakLint(this.config)
      : super(
          code: LintCode(
            name: 'memory_leak',
            problemMessage: '{0}',
            errorSeverity: _sev(config.severity),
          ),
        );

  final MemoryLeakConfig config;

  @override
  void run(CustomLintResolver resolver, ErrorReporter reporter,
      CustomLintContext context) {
    context.registry.addCompilationUnit((_) {
      final content = resolver.source.contents.data;
      _report(MemoryLeakRule().check(resolver.path, content, config), content,
          code, reporter);
    });
  }
}

class _MethodLengthLint extends DartLintRule {
  _MethodLengthLint(this.methodConfig, this.widgetConfig)
      : super(
          code: LintCode(
            name: 'method_length',
            problemMessage: '{0}',
            errorSeverity: _sev(methodConfig.severity),
          ),
        );

  final MethodLengthConfig methodConfig;
  final WidgetMethodLengthConfig widgetConfig;

  @override
  void run(CustomLintResolver resolver, ErrorReporter reporter,
      CustomLintContext context) {
    context.registry.addCompilationUnit((_) {
      final content = resolver.source.contents.data;
      final issues = MethodLengthRule()
          .check(resolver.path, content, methodConfig, widgetConfig)
          .where((i) => i.rule == arch.LintRule.methodLength)
          .toList();
      _report(issues, content, code, reporter);
    });
  }
}

class _WidgetMethodLengthLint extends DartLintRule {
  _WidgetMethodLengthLint(this.methodConfig, this.widgetConfig)
      : super(
          code: LintCode(
            name: 'widget_method_length',
            problemMessage: '{0}',
            errorSeverity: _sev(widgetConfig.severity),
          ),
        );

  final MethodLengthConfig methodConfig;
  final WidgetMethodLengthConfig widgetConfig;

  @override
  void run(CustomLintResolver resolver, ErrorReporter reporter,
      CustomLintContext context) {
    context.registry.addCompilationUnit((_) {
      final content = resolver.source.contents.data;
      final issues = MethodLengthRule()
          .check(resolver.path, content, methodConfig, widgetConfig)
          .where((i) => i.rule == arch.LintRule.widgetMethodLength)
          .toList();
      _report(issues, content, code, reporter);
    });
  }
}

class _FileLengthLint extends DartLintRule {
  _FileLengthLint(this.config)
      : super(
          code: LintCode(
            name: 'file_length',
            problemMessage: '{0}',
            errorSeverity: _sev(config.severity),
          ),
        );

  final FileLengthConfig config;

  @override
  void run(CustomLintResolver resolver, ErrorReporter reporter,
      CustomLintContext context) {
    context.registry.addCompilationUnit((_) {
      final content = resolver.source.contents.data;
      _report(FileLengthRule().check(resolver.path, content, config), content,
          code, reporter);
    });
  }
}

class _UnsafeCodeLint extends DartLintRule {
  _UnsafeCodeLint(this.config)
      : super(
          code: LintCode(
            name: 'unsafe_code',
            problemMessage: '{0}',
            errorSeverity: _sev(config.severity),
          ),
        );

  final UnsafeCodeConfig config;

  @override
  void run(CustomLintResolver resolver, ErrorReporter reporter,
      CustomLintContext context) {
    context.registry.addCompilationUnit((_) {
      final content = resolver.source.contents.data;
      _report(UnsafeCodeRule().check(resolver.path, content, config), content,
          code, reporter);
    });
  }
}
```

- [ ] **Step 2: Static-analyze the whole package**

Run: `dart analyze`
Expected: "No issues found!" (no errors; warnings about unused only if any — fix them).

- [ ] **Step 3: Run the full test suite**

Run: `dart test`
Expected: PASS.

- [ ] **Step 4: Commit**

```bash
git add lib/src/plugin.dart
git commit -m "feat: plugin builds config, maps severity to LintCode, omits disabled rules"
```

---

## Task 12: Update README + final verification

**Files:**
- Modify: `README.md`

- [ ] **Step 1: Add a Configuration section to README**

Insert a new `## Configuration` section after the existing `## Rules` section. Include:

- That config lives under `custom_lint:` in the host project's `analysis_options.yaml` and is shared by the CLI and IDE.
- The per-rule options table (enabled, max_lines, severity, sub-toggles, extra_types) from the spec.
- The full example YAML block from the spec.
- The CLI `--config <file>` flag and upward-search behavior.
- A note that omitted rules keep their defaults (backward compatible).

Use the schema and example verbatim from
`docs/superpowers/specs/2026-06-06-configurable-rules-design.md` so the docs match the code.

- [ ] **Step 2: Final full verification**

Run: `dart pub get && dart analyze && dart test`
Expected: deps resolve, "No issues found!", all tests PASS.

Run: `dart run arch_linter lib`
Expected: runs cleanly.

- [ ] **Step 3: Commit**

```bash
git add README.md
git commit -m "docs: document rule configuration (analysis_options.yaml + --config)"
```

---

## Self-Review Notes

- **Spec coverage:** schema (Tasks 3,10,12), config model + defaults (Tasks 2,3), `fromYaml` (Task 3), `fromCustomLint` (Tasks 3,11), `LintSeverity.info` (Task 1), all 6 rules read config incl. severity/sub-toggles/extra_types (Tasks 4–8), `ArchLinterCore` (Task 9), CLI loading + `--config` + upward search (Task 10), plugin severity mapping + omit-disabled (Task 11), `yaml` dep (Task 10), README (Task 12), tests (Tasks 1–9). `fromCustomLint` direct unit test intentionally omitted — documented above and in the spec, verified via analyze + manual custom_lint run.
- **Type consistency:** `check()` signatures match their call sites in `ArchLinterCore` (Task 9) and `plugin.dart` (Task 11). Config field names (`maxLines`, `extraTypes`, `emptyCatch`, …) are consistent across `rule_configs.dart`, the rules, and the tests. `RuleEntry.json` is typed `Map` (tolerates both `YamlMap` and plain `Map`).
- **Ordering caveat:** Task 2 introduces a file that does not compile until Task 3 adds `RuleEntry`; this is called out in Task 2 Step 5. If executing strictly task-by-task with a green-bar gate, treat Tasks 2+3 as one unit.
```
