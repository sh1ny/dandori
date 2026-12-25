/// Host-side check registry entry point exporting neutral core checks and
/// assembling [defaultCheckRegistry] from the shipped modules.
library;

import 'core/checks.dart';
import 'modules/default/shipped_modules.dart';

export 'core/checks.dart';

final CheckRegistry defaultCheckRegistry = buildRegistryForModules(
  shippedModuleCatalog,
);
