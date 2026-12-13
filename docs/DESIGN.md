# Design system

Direction: "Ember Codex" (see `docs/redesign/DIRECTIONS.md`). Dark-first, warm, editorial.
Everything below lives in `lib/ui/theme/`. A screen never hard-codes a color, spacing,
radius or font size; `dart run tool/check_design.dart` fails CI when it does
(escape hatch for a real exception: end the line with `// design-ok: reason`).

## Files
| File | What |
|---|---|
| `palette.dart` | Raw 0xRRGGBB colors for both themes (plain Dart, read by the contrast script) |
| `tokens.dart` | `ForgeTokens`, the colors as a `ThemeExtension` + elevation levels |
| `scale.dart` | `Space` (4 px grid) and `Radii` |
| `motion.dart` | `Motion` durations (120 / 160 / 220 ms) and curves |
| `typography.dart` | The type scale, tabular figures, mono style |
| `theme.dart` | `buildForgeTheme`: ColorScheme, text theme, focus ring, scrollbars, component themes |
| `contrast.dart` | WCAG math and the list of pairs that must pass |

## Color roles (`ForgeTokens.of(context)`)
`bg` window, `surface` cards, `surface2` nested / selected, `surface3` hover / pressed,
`line` quiet separators, `border` control outlines (3:1), `text`, `textMuted`,
`primary` (ember), `secondary` (arcane), `accent` (teal, also the focus ring),
`success`, `warning`, `danger`, `info`, `onFill` (text on any filled color), `shadow`.
Both themes are designed separately; the system setting is the default and the choice is remembered.
Contrast of every pair: `docs/redesign/CONTRAST.md` (all pass).

## Spacing, radii, elevation, motion
- `Space`: 2 hair, 4 xs, 8 sm, 12 md, 16 lg, 20 xl, 24 x2, 32 x3, 40 x4, 48 x5, 64 x6.
- `Radii`: 4 xs, 8 sm, 12 md, 18 lg, 24 xl, 99 pill.
- Elevation: `tokens.elevation(1..4)` (two stacked shadows each). Cards rest at 1-2, lift to 3, dialogs 4.
- Motion: `Motion.fast` hover/press, `Motion.base` most things, `Motion.slow` panels and theme change.
  Every animation must collapse to `Duration.zero` when reduced motion is on.
- z-index: Flutter paints in tree order, so there is no token; use `Overlay`/`Stack` order.

## Type scale (`Theme.of(context).textTheme`)
display = headlineLarge 40, page title = headlineMedium 32, section = titleLarge 20,
card title = titleMedium 16, body = bodyMedium 14 (bodyLarge 16 for reading), caption = bodySmall 12,
overline = labelSmall 11 (uppercase, wide). Numbers that line up: add `fontFeatures: tabularFigures`.
Fonts: Inter (UI and body) and Fraunces (display headings), bundled under `assets/fonts/`, both SIL OFL 1.1.
The families are set in `typography.dart` (`bodyFontFamily`, `headingFontFamily`). Headings (display, page title,
section) use Fraunces; everything else Inter. No network font loading.

## Focus, scrollbars
Keyboard focus draws a 2 px accent ring on buttons (width change, so it is not color alone).
Scrollbars are 8 px, rounded, translucent, darker on hover.

## Adding a new screen in this style
1. Use `Theme.of(context).textTheme` for every text style and `ForgeTokens.of(context)` for every color.
2. Space with `Space.*`; round with `Radii.*`.
3. One page header (title, one line of description, primary action), then sections in cards.
4. Give every interactive control a label/tooltip and make sure Tab reaches it (`test/ui/redesign/semantics_test.dart`).
5. Run `dart run tool/check_design.dart` and `flutter test`.

## Component kit (`lib/ui/kit/`)
| Component | States covered |
|---|---|
| `ForgeButton` (primary, secondary, ghost, danger) | default, hover, pressed, keyboard focus ring, disabled, loading, with icon, long label |
| `ForgeIconButton` (tooltip is required) | default, hover, focus, selected, disabled |
| `ForgeBadge` (7 tones), `ForgeAvatar` | all tones, long text, sizes; icon plus words, never color alone |
| `PageHeader` | title, description, primary and secondary actions, ember forge line |
| `Skeleton` | shimmer (paint only), still under reduced motion |
| `NoticeBanner` (`lib/ui/common`) | info, success, warning, danger; with and without action |
| `ForgeCard`, `EmptyState` (`lib/ui/common`) | rest, hover, focus, selected; empty |
| Theme-level: text fields, checkbox, radio, switch, slider, segmented, tabs, chips, menus, tooltips, snackbars, dialogs, tables | styled in `theme.dart` |

Gallery: `flutter run -t lib/gallery_main.dart -d macos` shows every component in both themes (switch with the banner
button). It is development only: `lib/main.dart` never imports it, and `test/ui/redesign/gallery_test.dart` fails if
anything else does.

## Motion
Everything animates with `Motion` (120/160/220 ms, ease-out for arrivals, nothing longer than 220 ms). Reduced motion
(the system setting, read through `MediaQuery.disableAnimationsOf`) turns all of it into instant changes.

Moments (all in `lib/ui/kit/` or via `FadeSlideIn`):
1. Screens ease in when you switch section or open an entry.
2. Dashboard campaign cards arrive in a short stagger (first six only).
3. The ember forge line under each page title draws in.
4. Cards lift on hover or focus; primary buttons glow.
5. Skeleton shimmer while content loads (paint only).
Tests: `test/ui/redesign/motion_test.dart`.
