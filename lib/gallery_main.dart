/// DEVELOPMENT ONLY entry point for the component gallery.
///
///   flutter run -t lib/gallery_main.dart -d macos
///
/// `lib/main.dart` never imports this, so the shipped app does not contain it.
library;

import 'package:material_ui/material_ui.dart';

import 'ui/kit/gallery.dart';

/// Shows the gallery.
void main() => runApp(const GalleryApp());
