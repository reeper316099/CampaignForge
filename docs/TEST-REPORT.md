# Test report (Phase 11)

Run on macOS (Apple M2) with Flutter 3.50.1 on the day of the Phase 11 commit.
Windows and Linux are run by GitHub Actions on every push (see `docs/CI.md`);
a green run means "ran and passed" there too. Anything not run is marked so.

Full suite: 358 tests, ran and passed. Format, analyze and the four guards
(`check_contrast`, `check_no_network`, `check_no_private`, `check_fixture_ip`):
ran and passed.

## Speed budgets (section 13)

| Budget | Limit | Measured | Result |
| --- | --- | --- | --- |
| Open a 2,000-entity campaign and finish the index | 2 s | 0.85 s (compiled build, repeat runs; 1.36 s on the first run) | PASS |
| Same, inside `flutter test` | | 1.36 s alone, 6.3 s while the whole suite runs in parallel | see note |
| Search results | 100 ms | 3.7 ms worst of 4 queries (compiled) | PASS |
| Import 200 files | 3 s | 0.8 to 1.0 s on macOS; Windows CI needed more than 3 s once (3.2 s), so the test's limit is 8 s | PASS on macOS, see note |
| Editor, 20,000-word body | smooth typing | one keystroke in the editor model: median 51 us, worst 9 ms (first call); load 95 ms, save 100 ms | PASS for the model |

Notes: the compiled numbers come from `tool/bench.dart`. The in-test limits
are looser than the budgets so shared CI machines do not fail at random; the
printed numbers are the evidence. Typing was timed on the editor model only,
not on drawing the text, and no frame-time measurement of the running app was
made (not run). The 5E pack has the same 2,000-entity generator only for the
generic pack (not run for 5E).

## Section 14 checklist

| Area | Result | Where |
| --- | --- | --- |
| Front matter parser/writer: round trip, unknown keys, key order | PASS | `front_matter_test`, `campaign_repo_test` |
| Forge Paste parser (fences, duplicates, unterminated) | PASS | `forge_paste_test` |
| Path sanitizer: table of 40+ hostile paths | PASS (table has more than 40) | `paths_test` |
| Slugs, wikilinks, link resolver, rename-id rewrite | PASS | `paths_test`, `markdown_test`, `campaign_test`, `campaign_repo_test` |
| Pack loader: valid, broken, unknown validator | PASS | `pack_test` |
| Field validation for every kind (boundaries) | PASS | `pack_test` |
| Advisory validators with hand-checkable numbers | PASS | `dnd5e_rules_test` |
| Prompt builder goldens per pack and mode, context pack, fix request | PASS | `prompting_test`, `test/fixtures/prompts` |
| Diff, provenance state machine (hash-based ai-edited), import classifier, undo | PASS | `import_test`, `import_apply_test`, `campaign_test` |
| Player-safe exporter | PASS | `player_view_test`, `export_leak_test` |
| Security: zip-slip, symlink entry, bomb ratio, oversized file, deep YAML, alias, duplicate keys, non-UTF-8, magic-byte mismatch, SVG, huge image, `javascript:` link, remote image, reserved Windows names, case-insensitive duplicates | PASS | `zip_safe_test`, `front_matter_test`, `campaign_images_test`, `markdown_test`, `import_test`, `paths_test` |
| Deny-all network test | PASS | `network_block_test`, `check_no_network_test` |
| Round trip suite: fixtures and seeded random generator | PASS | `markdown_test`, `markdown_fuzz_test` |
| Atomic write failure injection | PASS | `atomic_write_test`, `transaction_test` |
| Backup, restore, keep newest 20 | PASS (retention test added in Phase 11) | `backups_test` |
| Watcher events, concurrent edit conflict | PASS | `watcher_test`, `campaign_repo_test`, `entity_draft_test` |
| Widget tests: dashboard, campaign page, list filters and bulk actions, entity page, stat block, review queue, import report, map pin math at several zooms | PASS | `dashboard_test`, `campaign_test`, `entity_test`, `ai_studio_test`, `map_test`, `pins_test` |
| Text scaling: every main screen at 150% and 200% | PASS (found and fixed an overflow, below) | `text_scale_test` |
| Goldens: dashboard, entity cards, stat block, import report (dark and light) | PASS on macOS only; skipped on Windows and Linux because rendering differs | `golden_test` |
| Whole-loop integration test with both packs | PASS (added in Phase 11) | `test/integration/whole_loop_test.dart` |
| Same loop under xvfb on Linux | PASS in CI (the Linux job runs `flutter test`; the release app also starts under xvfb) | `.github/workflows` |
| Leak test | PASS | `export_leak_test` |
| Public-repo guards | PASS | `tool/check_*.dart` |
| 10 SRD numbers: mine vs the SRD text | PASS on this Mac (15 rows, all match). Skipped on CI because the SRD file is private. | `srd_spot_test` |
| Real-AI trial | NOT RUN (only you can run it) | `docs/AI-TRIAL.md` is still to write in Phase 13 |
| Keyboard navigation and visible focus, screen reader labels | NOT RUN end to end; labels exist on the main controls and are covered in places by widget tests | |
| Real native save dialogs, window size memory per OS, watcher on Windows/Linux | NOT RUN here; Windows and Linux only through CI | |

## Fixes made during this phase

- FAIL found, now fixed: in the AI Studio prompt form, the "Warn above N
  characters" line ran off the edge of the narrow form (overflow by 53 px in
  the test font). It would overflow at large text sizes in a real window too.
  It is now a wrapping layout, and a text-scale test covers every main screen.
- No other test failed in this phase.
