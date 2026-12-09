/// Named advisory checks. Packs refer to them by name; packs can never ship
/// code of their own.
library;

import '../../format/issue.dart';
import 'dnd5e.dart';

/// Looks at one entity's front matter and returns warnings.
typedef EntityValidator = List<Issue> Function(Map<String, Object?> data);

/// Every validator the app knows. Packs can only name these.
const Map<String, EntityValidator> validatorRegistry = {
  'abilities_in_range': abilitiesInRange,
  'cr_xp_match': crXpMatch,
  'pb_matches_cr': pbMatchesCr,
  'hp_matches_dice': hpMatchesDice,
  'save_bonus_plausible': saveBonusPlausible,
  'skill_bonus_plausible': skillBonusPlausible,
  'passive_perception_matches': passivePerceptionMatches,
};

/// Special screens a pack type may ask for.
const Set<String> knownViews = {'generic', 'statblock', 'encounter', 'map'};
