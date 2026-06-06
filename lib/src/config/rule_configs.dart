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
