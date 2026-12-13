# Phase 8 verification

Everything below was run, not assumed. "Not verified" items are listed honestly at the end.

| Check | Result | How |
|---|---|---|
| Feature parity map (15 rows) | PASS | `test/ui/redesign/parity_test.dart` and the older suites, all green |
| Unit, widget and golden tests | PASS (macOS), see CI note | `flutter test`: 389 tests |
| Static analysis, format | PASS | `flutter analyze`, `dart format --set-exit-if-changed` |
| Design lint (no hard-coded colors, off-scale spacing, hand-set font sizes) | PASS, 0 problems | `dart run tool/check_design.dart` |
| Contrast, both themes | PASS, 0 failing pairs (text 4.5:1, UI 3:1) | `dart run tool/check_contrast.dart`; table in `CONTRAST.md` |
| No network use | PASS, 0 violations | `dart run tool/check_no_network.dart` |
| Icon-only buttons have labels | PASS | `semantics_test.dart` |
| Keyboard: Tab reaches every enabled icon button on the entry page | PASS (automated) | `semantics_test.dart` |
| 200% text | PASS, no overflow | `text_scale_test.dart`, `app_shell_test.dart` |
| Window sizes 960x640, 1280x800, 2560x1440 | PASS, no layout exceptions | `window_sizes_test.dart` |
| Reduced motion | PASS (automated) | `motion_test.dart` |
| Dev gallery excluded from the shipped app | PASS | test that nothing imports it; release binary contains no "Component gallery" string |
| Release build | PASS | `flutter build macos --release`: 65.0 MB app (61 MB before the redesign; fonts add 2.5 MB) |
| CI on Linux and macOS | PASS on the last green push (Phase 4); Phase 5 to 7 pushes were green there too | `gh run view` |
| CI on Windows | FAIL on Phase 5 to 7 pushes, cause found and fixed | my gallery test compared paths with `/`; Windows uses `\`. Fixed by normalizing separators |

## Not verified
- Windows CI after the fix: needs the next push to run.
- A real keyboard-only and screen-reader walkthrough (VoiceOver, Narrator). Only the automated checks above ran.
- Startup time and first paint: not measured (launching the app would take over the screen; needs a profile run).
- Hover, pressed and focus looks in the real app: reachable in the dev gallery, not captured as screenshots.
- Real Windows and Linux rendering of the new fonts.

## Known gaps
- The brand mark in the sidebar is a placeholder icon.
- AI Studio, entry page, settings and About were not re-laid-out; they pick up the theme only.
- Sidebar scrolls on windows shorter than about 850 px.
