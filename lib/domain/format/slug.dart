/// Slugs: the lowercase ids used in file names and references.
library;

/// The allowed shape of an id.
final RegExp slugPattern = RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$');

/// Longest allowed id.
const int maxSlugLength = 64;

/// Names Windows reserves for devices, so they can't be file names.
final RegExp windowsReservedName = RegExp(
  r'^(con|prn|aux|nul|com[0-9¹²³]|lpt[0-9¹²³])$',
  caseSensitive: false,
);

/// True if [value] can be used as an entity id on every operating system.
bool isValidSlug(String value) =>
    value.length <= maxSlugLength &&
    slugPattern.hasMatch(value) &&
    !windowsReservedName.hasMatch(value);

/// Makes a slug from a display name; non-ASCII letters are dropped.
String slugify(String name) {
  var slug = name
      .toLowerCase()
      .replaceAll(RegExp("['’]"), '')
      .replaceAll(RegExp('[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  if (slug.length > maxSlugLength) {
    slug = slug.substring(0, maxSlugLength).replaceAll(RegExp(r'-+$'), '');
  }
  if (slug.isEmpty) return 'untitled';
  return windowsReservedName.hasMatch(slug) ? '$slug-entry' : slug;
}

/// Returns [slug], or `slug-2`, `slug-3`… whichever [isTaken] rejects first.
String uniqueSlug(String slug, bool Function(String) isTaken) {
  if (!isTaken(slug)) return slug;
  for (var n = 2; ; n++) {
    final suffix = '-$n';
    var base = slug;
    if (base.length + suffix.length > maxSlugLength) {
      base = base
          .substring(0, maxSlugLength - suffix.length)
          .replaceAll(RegExp(r'-+$'), '');
    }
    if (!isTaken('$base$suffix')) return '$base$suffix';
  }
}
