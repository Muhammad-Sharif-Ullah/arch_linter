import 'package:custom_lint_builder/custom_lint_builder.dart';

import 'src/plugin.dart';

export 'src/arch_linter_core.dart';
export 'src/config/arch_linter_config.dart';
export 'src/lint_issue.dart';

// Entry point for the custom_lint plugin — loaded automatically by the
// Dart analysis server when custom_lint is enabled in analysis_options.yaml.
PluginBase createPlugin() => ArchLinterPlugin();
