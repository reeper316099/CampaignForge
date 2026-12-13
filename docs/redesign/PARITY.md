# Feature Parity Map

Every feature that existed before the redesign, where it lives now, and the test that proves it is reachable.
Updated each phase; status after Phase 7 below. "Test" names are in `test/ui/redesign/parity_test.dart`
unless another file is named.

| Area | Feature | Where it lives (after Phase 7) | Proof |
|---|---|---|---|
| Dashboard | Search, Recent/Name sort, cards, kebab, New campaign, Open folder, Settings | same controls, restyled header and cards (Phase 6) | parity: dashboard |
| Settings | Theme, new-campaign folder, Game systems, About and licenses | unchanged dialog | parity: settings |
| Shell | Back to all campaigns | campaign switcher at the top of the sidebar (tooltip "All campaigns") | parity: campaign |
| Shell | Command palette | search pill in the top bar (tooltip "Command palette"); Cmd/Ctrl+K | parity: command palette; app_shell_test: shortcuts |
| Shell | Players view | chip in the top bar; Cmd/Ctrl+Shift+P | parity: campaign; campaign_test: players view |
| Shell | Settings | gear in the top bar; Cmd/Ctrl+, | parity: campaign |
| Shell | Banners (notice, problem, not watching, export progress) | below the top bar, same behavior | campaign_test; app_shell_test |
| Navigation | Overview, AI Studio, Review | sidebar group "Workspace" | parity: campaign |
| Navigation | Every entry type with count | sidebar group "Library" | parity: campaign (all pack types) |
| Navigation | Stubs, Trash | sidebar group "Housekeeping" | parity: campaign; campaign_test: bulk tag, trash and restore |
| Navigation | Where am I | breadcrumbs: campaign > section/type > entry | semantics + window sizes tests |
| AI Studio | Prompt, Import, History tabs; paste, file, zip, folder | unchanged | parity: AI Studio |
| Entries | Everything on the entry page | unchanged (Phase 6) | parity: entry page |
| Maps | Pins, tray, create stub | unchanged | map_test |
| Export | Export campaign / one entry | unchanged | export_test |

Changes in Phase 3 that tests had to follow (no behavior change): the sidebar is now one scrolling list
(brand, switcher, groups), so tests that tapped an item far down now scroll to it first.

Result after Phase 7: all 15 rows are reachable and covered by a passing test on macOS. Phase 6 restyled the dashboard,
entry lists, overview, review and trash headers without changing any control; the parity test suite passed unchanged.
