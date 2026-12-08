/// Named advisory checks. Packs refer to them by name; packs can never ship
/// code of their own.
library;

import '../../format/issue.dart';

/// Looks at one entity's front matter and returns warnings.
typedef EntityValidator = List<Issue> Function(Map<String, Object?> data);

/// Every validator the app knows. The 5e rules checks are added with that pack.
const Map<String, EntityValidator> validatorRegistry = {};

/// Special screens a pack type may ask for.
const Set<String> knownViews = {'generic', 'statblock', 'encounter', 'map'};
