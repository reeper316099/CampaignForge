/// The canonical `type/slug` reference used everywhere.
library;

import 'slug.dart';

/// A reference to one entity. Two refs with the same parts are equal.
class EntityRef {
  /// Creates a ref from already-validated parts.
  const EntityRef(this.type, this.slug);

  /// Parses `type/slug`, or returns null if the text isn't a valid ref.
  static EntityRef? tryParse(String text) {
    final parts = text.split('/');
    if (parts.length != 2 || !isValidSlug(parts[0]) || !isValidSlug(parts[1])) {
      return null;
    }
    return EntityRef(parts[0], parts[1]);
  }

  /// Entity type key, such as `npc`.
  final String type;

  /// Entity id.
  final String slug;

  /// Equal when both parts match.
  @override
  bool operator ==(Object other) =>
      other is EntityRef && other.type == type && other.slug == slug;

  /// Consistent with [operator ==].
  @override
  int get hashCode => Object.hash(type, slug);

  /// The canonical `type/slug` text.
  @override
  String toString() => '$type/$slug';
}
