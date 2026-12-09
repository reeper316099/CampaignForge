/// Pack files name icons; this is the fixed set they can use.
library;

import 'package:material_ui/material_ui.dart';

const Map<String, IconData> _icons = {
  'auto_fix_high': Icons.auto_fix_high,
  'auto_stories': Icons.auto_stories,
  'description': Icons.description,
  'event': Icons.event,
  'flag': Icons.flag,
  'groups': Icons.groups,
  'inventory_2': Icons.inventory_2,
  'map': Icons.map,
  'person': Icons.person,
  'pets': Icons.pets,
  'place': Icons.place,
  'sticky_note_2': Icons.sticky_note_2,
  'swords': Icons.sports_martial_arts,
};

/// The icon called [name], or a generic page.
IconData typeIcon(String? name) => _icons[name] ?? Icons.article;
