# Redesign audit (Phase 0) and baseline

Stack: Dart + Flutter desktop (Material 3 via `material_ui`), tokens in
`lib/ui/theme/` (`palette.dart`, `tokens.dart`, `theme.dart`), bundled Roboto.
Brief defaults: forged, calm, editorial dark-first, slightly arcane; keep the
ember/arcane/teal identity and the anvil icon; no new packages; redesign on `main`;
bundled open-license fonts allowed; goldens regenerated after the redesign.

## Biggest design problems
1. Stock Material 3 look with a gradient; no signature.
2. The tall gradient header repeats on every screen (`forge_header.dart`).
3. The side rail mixes tools, review and the 12 entry types at one weight (`campaign_page.dart`).
4. The entry page header row is crowded; long ids wrap badly in the side panel.
5. The dashboard is bare; cards have an empty gradient "cover".
6. One font, no type scale, no tabular numbers.
7. No spacing / elevation / radius scale; values are hard-coded per widget.
8. Shortcuts (Cmd+Shift+P, Cmd+Shift+L) are not shown in the UI.
9. Banners stack above content and push the layout.
10. Plain empty and loading states.

## Baseline (macOS, real runs)
- `flutter analyze`: no issues
- `flutter test`: 376 passed (366 original + 10 new safety-net tests)
- `dart run tool/check_contrast.dart`: 0 failing pairs
- Installed app 61 MB, DMG 27 MB. Startup time: not measured yet.

## Safety net added in Phase 1
- `test/ui/redesign/parity_test.dart`: every destination, dialog and action by label/tooltip
- `test/ui/redesign/semantics_test.dart`: icon buttons have names and Tab reaches them
- `test/ui/redesign/window_sizes_test.dart`: no overflow at 960x640, 1280x800, 2560x1440
- `tool/redesign/shots_test.dart`: demo-data screenshots, both themes
  (`FLUTTER_ROOT=<sdk> SHOTS_DIR=scratch/redesign/before flutter test tool/redesign/shots_test.dart`)

Known screenshot limits: the rich-text body of an entry is not drawn (the editor
loads asynchronously), and the map screen has no demo map, so it is not captured.
