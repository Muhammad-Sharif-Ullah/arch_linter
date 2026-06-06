import 'package:custom_lint_builder/custom_lint_builder.dart'
    show CustomLintConfigs;

import '../lint_issue.dart';

part 'rule_configs.dart';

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
