# arch_linter

A Flutter/Dart static-analysis linter that catches the architectural and lifecycle
mistakes that the default Dart analyzer leaves alone — missing `dispose()` calls,
memory leaks, oversized methods and files, and unsafe code patterns.

It runs in **two modes**:

1. **CLI tool** — scan a file or directory from the terminal and get a colorized report.
2. **`custom_lint` plugin** — issues show up live in the **VS Code Problems tab** (and any
   IDE backed by the Dart analysis server) while you type.

- **Package:** `arch_linter`
- **Version:** `0.2.0`
- **SDK:** Dart `>=3.0.0 <4.0.0`
- **Homepage:** https://github.com/Muhammad-Sharif-Ullah/arch_linter

---

## Why this exists

The Flutter framework hands you disposable resources (`TextEditingController`,
`AnimationController`, `StreamSubscription`, …) and trusts you to clean them up. Forget a
`dispose()` and you get a slow memory leak that never shows up as a compile error. The same
goes for 1,000-line `build()` methods and `catch (e) {}` blocks that swallow every
exception. `arch_linter` encodes these rules so the analyzer flags them for you.

---

## Rules

| Rule ID | Trigger | Default limit |
|---|---|---|
| `missing_dispose` | A disposable field is declared but never `dispose()`d / `cancel()`d / `close()`d | — |
| `memory_leak` | A disposable allocated inside `build()`, or `addListener` without `removeListener` | — |
| `method_length` | A non-widget method is too long | **50 lines** |
| `widget_method_length` | A widget-returning method (`build`, anything returning `Widget`) is too long | **500 lines** |
| `file_length` | A `.dart` file is too long | **500 lines** |
| `unsafe_code` | Empty/broad catch, `dynamic`, unsafe `as` cast, or `!` on a call result | — |

### `missing_dispose`

Flags fields whose lifecycle resource is never released. The expected cleanup call depends
on the type:

- **`dispose()`** — `TextEditingController`, `AnimationController`, `FocusNode`,
  `PageController`, `ScrollController`, `TabController`, `OverlayEntry`, `Ticker`,
  `VideoPlayerController`, `ChangeNotifier`
- **`cancel()`** — `StreamSubscription`, `Timer`
- **`close()`** — `StreamController`

If the class has no `dispose()` method at all, the field is reported as *"declared but
dispose() is missing"*. If `dispose()` exists but doesn't call the expected method on the
field, it's reported as *"not disposed in dispose()"*.

### `memory_leak`

Catches leak patterns the dispose rule doesn't cover:

- A disposable (`TextEditingController`, `AnimationController`, `FocusNode`,
  `PageController`, `ScrollController`, `TabController`, `StreamController`, `GlobalKey`)
  **allocated inside a `build()`/widget method** — it gets recreated on every rebuild.
  Move it to `initState()` or a field.
- An `addListener(...)` call with **no matching `removeListener(...)`** anywhere in the file.

### `method_length` / `widget_method_length`

Methods are detected with a brace-depth scanner that first strips comments and string
literals, so braces inside strings don't skew the count. Methods returning a widget type
(`Widget`, `PreferredSizeWidget`, `SliverChildDelegate`, anything ending in `Widget`, or
named `build`) are held to the looser **500-line** widget limit; everything else to the
**50-line** limit.

### `file_length`

A file over **500 lines** is flagged once, on line 1.

### `unsafe_code`

Line-by-line pattern checks for:

- **Empty catch** — `catch (e) {}` silences every exception.
- **Broad catch** — `} catch (e) {` without re-throwing may hide unexpected errors.
- **`dynamic`** type annotations — bypasses type safety.
- **Unsafe `as` cast** — casting a call/subscript result (`foo() as Bar`) can throw `CastError`.
- **Null-assertion on a call** — `foo()!` may throw at runtime.

---

## Configuration

Every rule is configurable from the **host project's `analysis_options.yaml`**, under the
standard `custom_lint:` block. The **same config drives both the CLI and the IDE plugin**, so
behavior is identical everywhere. Anything you don't specify keeps its default — so adding
config is fully backward compatible.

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

### Per-rule options

| Rule ID | Options (defaults) |
|---|---|
| `file_length` | `enabled` (true), `max_lines` (500), `severity` (warning) |
| `method_length` | `enabled` (true), `max_lines` (50), `severity` (warning) |
| `widget_method_length` | `enabled` (true), `max_lines` (500), `severity` (warning) |
| `missing_dispose` | `enabled` (true), `severity` (warning), `extra_types` ([]) |
| `memory_leak` | `enabled` (true), `severity` (warning), `extra_types` ([]) |
| `unsafe_code` | `enabled` (true), `severity` (warning), `empty_catch` (true), `broad_catch` (true), `dynamic_type` (true), `unsafe_cast` (true), `null_assert` (true) |

- A rule entry written as `- rule_id: false` disables it; a bare `- rule_id` enables it with
  defaults.
- `severity` accepts `warning`, `error`, or `info`; an unrecognized value falls back to the
  default. In the IDE this maps to the squiggle severity; in the CLI it drives the colored
  tag and the warning/error counts.
- `missing_dispose.extra_types` are treated as `dispose()`-action types. `memory_leak.extra_types`
  are added to the "allocated in `build()`" detection set.

### CLI config resolution

The CLI reads the same block. By default it searches **upward from the target path** for the
nearest `analysis_options.yaml`; pass `--config <file>` to point at a specific one. If none is
found, built-in defaults apply.

```bash
arch_linter lib                                  # auto-discovers analysis_options.yaml
arch_linter --config tool/strict_options.yaml lib
```

---

## Installation

### As a `custom_lint` plugin (IDE integration)

In the **target project's** `pubspec.yaml`:

```yaml
dev_dependencies:
  custom_lint:
  arch_linter:
    git:
      url: https://github.com/Muhammad-Sharif-Ullah/arch_linter
    # or, for local development:
    # path: ../arch_linter
```

Enable the plugin in the target project's `analysis_options.yaml`:

```yaml
analyzer:
  plugins:
    - custom_lint
```

Then:

```bash
dart pub get
dart run custom_lint
```

Issues appear in the **Problems tab** in VS Code and inline in your editor.

### As a CLI tool

```bash
dart pub global activate --source git https://github.com/Muhammad-Sharif-Ullah/arch_linter
```

Or from a local clone:

```bash
dart pub get
dart run arch_linter [path]
```

---

## CLI usage

```text
Usage: arch_linter [path]

  path   Dart file or directory to lint (default: lib/)

Exit codes
  0  No issues found.
  1  One or more issues detected.
```

Examples:

```bash
arch_linter                # lint lib/ (default)
arch_linter lib/widgets    # lint a directory recursively
arch_linter lib/main.dart  # lint a single file
arch_linter --help         # show help
```

The CLI prints issues grouped by file with line numbers and a colorized severity tag, then
a summary of warning/error counts. It exits `1` when any issue is found — handy for CI.

---

## Programmatic API

```dart
import 'package:arch_linter/arch_linter.dart';

void main() {
  final linter = ArchLinterCore();

  // Lint a whole directory (recursive, .dart files only).
  final issues = linter.lintDirectory('lib');

  // Or a single file.
  final fileIssues = linter.lintFile('lib/main.dart');

  for (final issue in issues) {
    print('${issue.file}:${issue.line} [${issue.ruleLabel}] ${issue.message}');
  }
}
```

Each `LintIssue` carries `file`, `line`, `rule` (a `LintRule` enum), `message`, and
`severity` (`LintSeverity.warning` or `.error`). Results are sorted by file name, then line.

---

## Project layout

```text
bin/arch_linter.dart            CLI entry point (banner, scan, report, exit codes)
lib/arch_linter.dart            Public exports + custom_lint createPlugin()
lib/src/
  arch_linter_core.dart         ArchLinterCore — runs every rule over files/dirs
  plugin.dart                   custom_lint LintRule wrappers (IDE integration)
  lint_issue.dart               LintIssue model, LintRule + LintSeverity enums
  source_scanner.dart           Comment/string stripping + method/brace scanner
  rules/
    file_length_rule.dart       file_length
    method_length_rule.dart     method_length + widget_method_length
    dispose_rule.dart           missing_dispose
    memory_leak_rule.dart       memory_leak
    unsafe_code_rule.dart       unsafe_code
```

---

## How it works

Rules don't depend on the analyzer's resolved AST — they operate on source text via
`SourceScanner`, which replaces comments and string-literal contents with spaces (preserving
newlines and braces) so that brace-depth tracking and pattern matching stay accurate. This
keeps each rule fast and self-contained, and lets the exact same rule code power both the
CLI (`ArchLinterCore`) and the `custom_lint` plugin (`plugin.dart`).

---

## Development

```bash
dart pub get        # fetch dependencies
dart analyze        # analyze this package (lints/recommended + extra rules)
dart test           # run the test suite
dart run arch_linter lib   # dogfood the linter on itself
```

---

## Limitations

- Detection is text/heuristic based, not full semantic analysis, so it can produce false
  positives or miss aliased/indirect cases.
- The `addListener`/`removeListener` pairing is matched by receiver name across the whole
  file, not scoped per object instance.
- Thresholds (500-line file, 50/500-line methods) are currently constants in the rule
  classes, not yet configurable via `analysis_options.yaml`.

---

> **Note:** This README is kept in sync with the linter. Whenever a rule, threshold, or
> behavior changes, regenerate this document so it always reflects the current code.
