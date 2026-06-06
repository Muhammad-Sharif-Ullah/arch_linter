# Configurable Rules — Design Spec

**Date:** 2026-06-06
**Status:** Approved (design)
**Branch:** `feat/configurable-rules`

## Goal

Make `arch_linter` parameter-wise configurable. Users of the linter (in their own
Flutter/Dart project) can enable/disable each rule, tune its thresholds, set its severity,
toggle `unsafe_code` sub-checks, and register project-specific disposable types — all from
the host project's `analysis_options.yaml`. The same config drives **both** the IDE
(`custom_lint`) and the CLI (`arch_linter`), so behavior is identical everywhere.

Backward compatible: with no config, behavior is exactly as it is today.

## Config schema

Configuration lives under the standard `custom_lint:` block in the host project's
`analysis_options.yaml`:

```yaml
custom_lint:
  rules:
    - widget_method_length: false        # disable a rule entirely
    - file_length:
        max_lines: 400
        severity: warning                # warning | error | info
    - method_length:
        max_lines: 60
    - missing_dispose:
        severity: error
        extra_types: [MyBlocController]   # project-specific disposables
    - memory_leak:
        extra_types: [GlobalKey]
    - unsafe_code:
        severity: warning
        empty_catch: true
        broad_catch: true
        dynamic_type: true
        unsafe_cast: true
        null_assert: false               # turn off one sub-check
```

Rules omitted from the block keep their defaults (enabled, current thresholds, `warning`
severity, all `unsafe_code` sub-checks on).

### Per-rule options

| Rule ID | Options (defaults) |
|---|---|
| `file_length` | `enabled` (true), `max_lines` (500), `severity` (warning) |
| `method_length` | `enabled` (true), `max_lines` (50), `severity` (warning) |
| `widget_method_length` | `enabled` (true), `max_lines` (500), `severity` (warning) |
| `missing_dispose` | `enabled` (true), `severity` (warning), `extra_types` ([]) |
| `memory_leak` | `enabled` (true), `severity` (warning), `extra_types` ([]) |
| `unsafe_code` | `enabled` (true), `severity` (warning), `empty_catch` (true), `broad_catch` (true), `dynamic_type` (true), `unsafe_cast` (true), `null_assert` (true) |

- `severity` accepts `warning`, `error`, or `info`. (`info` is added to `LintSeverity`.)
- `missing_dispose.extra_types` are treated as `dispose()`-action types (the most common
  case); `cancel`/`close` buckets keep their built-in types.
- `memory_leak.extra_types` are added to the "allocated in build()" detection set.

## Architecture (Approach A — typed per-rule config)

### New: `lib/src/config/`

- `arch_linter_config.dart` — `ArchLinterConfig`, the aggregate holding one config object
  per rule. Provides:
  - `const ArchLinterConfig.defaults()` — all rules enabled with built-in defaults.
  - `factory ArchLinterConfig.fromCustomLint(CustomLintConfigs configs)` — IDE adapter.
  - `factory ArchLinterConfig.fromYaml(Map<String, Object?> analysisOptions)` — CLI adapter.
    Reads the `custom_lint > rules` list out of a parsed `analysis_options.yaml`.
- `rule_configs.dart` — the per-rule config classes, each owning its defaults:
  - `FileLengthConfig { bool enabled; int maxLines; LintSeverity severity; }`
  - `MethodLengthConfig { bool enabled; int maxLines; LintSeverity severity; }`
  - `WidgetMethodLengthConfig { bool enabled; int maxLines; LintSeverity severity; }`
  - `DisposeConfig { bool enabled; LintSeverity severity; Set<String> extraTypes; }`
  - `MemoryLeakConfig { bool enabled; LintSeverity severity; Set<String> extraTypes; }`
  - `UnsafeCodeConfig { bool enabled; LintSeverity severity; bool emptyCatch, broadCatch, dynamicType, unsafeCast, nullAssert; }`

Both adapters converge on the same `ArchLinterConfig`. Parsing helpers tolerate the three
shapes a `custom_lint` rule entry can take: a bare string (`method_length`), a
disable map (`{method_length: false}`), and an options map (`{method_length: {...}}`).

### Adapter details

- **`fromCustomLint`:** for each known rule id, look up `configs.rules[id]`. If the entry
  exists, `enabled = entry.enabled` and options come from `entry.json`. If absent, use the
  rule's default config. (We register all rules in `getLintRules` and let the config's
  `enabled` flag gate them, so CLI and IDE share one enable/disable code path.)
- **`fromYaml`:** navigate `analysisOptions['custom_lint']['rules']` (a `List`). Each item
  is parsed into `(id, enabled, optionsMap)`. Unknown ids are ignored. Missing block →
  `ArchLinterConfig.defaults()`.

### Rule changes

Each rule's `check` gains a typed config parameter:

```dart
List<LintIssue> check(String filePath, String content, FileLengthConfig config)
```

- A disabled rule returns `[]` immediately.
- Thresholds, sub-toggles, and extra types are read from the config.
- Each emitted `LintIssue` carries `config.severity`.
- `MethodLengthRule.check` takes both `MethodLengthConfig` and `WidgetMethodLengthConfig`
  (it produces both rule ids).

### `lint_issue.dart`

Add `info` to `LintSeverity`: `enum LintSeverity { info, warning, error }`.

### `ArchLinterCore`

- New field `final ArchLinterConfig config;`
- Constructor: `ArchLinterCore({ArchLinterConfig? config})` defaulting to
  `ArchLinterConfig.defaults()`.
- `lintFile` passes each sub-config to its rule.

### CLI (`bin/arch_linter.dart`)

- Resolve config: starting from the target path's directory, search upward for
  `analysis_options.yaml`; first match wins. Optional `--config <path>` flag overrides the
  search. No file found → `ArchLinterConfig.defaults()`.
- Parse the YAML (new `yaml` dependency) into a `Map<String, Object?>`, build config via
  `ArchLinterConfig.fromYaml`, pass to `ArchLinterCore(config: ...)`.
- `--help` text documents the config block and `--config`.
- The summary already counts by severity; `info` issues are counted/printed too.

### Plugin (`plugin.dart`)

- `getLintRules` builds `ArchLinterConfig.fromCustomLint(configs)` once.
- Construct each `LintCode` with the configured severity via
  `LintCode(name: ..., problemMessage: '{0}', errorSeverity: <mapped ErrorSeverity>)`.
  Map `LintSeverity` → `analyzer` `ErrorSeverity` (info/warning/error).
- Each rule object is built with its sub-config and only added to the list returned by
  `getLintRules` when `enabled == true` (disabled rules are simply omitted). Rule objects
  are no longer `const`; they hold their config.

## Testing

New `test/` coverage:
- **Adapter tests** — `fromYaml` parses each entry shape, applies defaults for omitted
  rules, handles a missing `custom_lint` block; `fromCustomLint` maps enabled/disabled and
  options. Severity strings parse (including invalid → default + ignored).
- **Rule-with-config tests** — `max_lines: 10` fires where default wouldn't; a disabled
  rule emits nothing; `null_assert: false` suppresses just that sub-check; `extra_types`
  catches a custom type; configured severity appears on the issue.
- **Regression** — existing default-behavior expectations still hold via
  `ArchLinterConfig.defaults()`.

## Dependencies

- Add `yaml: ^3.1.2` to `dependencies` (CLI YAML parsing).

## Files touched

```
NEW  lib/src/config/arch_linter_config.dart
NEW  lib/src/config/rule_configs.dart
MOD  lib/src/lint_issue.dart          (+ LintSeverity.info)
MOD  lib/src/rules/file_length_rule.dart
MOD  lib/src/rules/method_length_rule.dart
MOD  lib/src/rules/dispose_rule.dart
MOD  lib/src/rules/memory_leak_rule.dart
MOD  lib/src/rules/unsafe_code_rule.dart
MOD  lib/src/arch_linter_core.dart
MOD  lib/src/plugin.dart
MOD  lib/arch_linter.dart             (export config)
MOD  bin/arch_linter.dart             (config loading + --config flag)
MOD  pubspec.yaml                     (+ yaml dependency)
MOD  README.md                        (Configuration section)
NEW  test/...                         (adapter + rule-config tests)
```

## Out of scope (YAGNI)

- Per-directory / per-file config overrides.
- User-defined regex rules.
- Auto-fixes / quick-fixes.
- Configurable `cancel`/`close` extra-type buckets (only `dispose` extra_types for now).
