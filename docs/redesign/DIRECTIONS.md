# Redesign directions (Phase 2)

Mockups are standalone HTML with demo data only, in `scratch/redesign/` (gitignored):
`direction-a.html`, `direction-b.html`, `direction-c.html` (add `?s=dashboard|list|entry&t=dark|light`),
screenshots in `scratch/redesign/shots/`. Palettes and the contrast report: `scratch/redesign/src/palettes.py`.
Fonts named below are the proposed bundled fonts; the mockups render with system fallbacks
(Georgia / system sans / Menlo), so real type will look a little different.

## A. Ember Codex (editorial, warm)
- **Idea:** a grimoire for a GM. Serif display headings, calm grouped sidebar, readable long text.
- **IA:** sidebar grouped into Workspace (Overview, AI Studio, Review), Library (the 10 types with counts),
  Housekeeping (Stubs, Trash). Campaign switcher on top. Slim top bar: breadcrumbs, search, Players view, settings.
  Entry page: article + right inspector (Images, Image prompt, Linked from).
- **Type:** Fraunces (headings) + Inter (UI). Tabular numerals for counts.
- **Shape:** radius 8/12/18, three soft shadow levels, hairline borders.
- **Signature:** an ember "forge line" under each page title, with a soft glow on the primary action.
- **Contrast (dark / light):** text on bg 15.8 / 14.7, muted on surface 8.0 / 7.1, primary on bg 7.5 / 4.9,
  on-primary on primary 7.5 / 5.5, control border on surface 3.6 / 4.0. Lowest pair 3.59 / 3.64 (borders, need 3.0).

## B. Forge Console (dense, technical)
- **Idea:** a power tool. Table lists, three-pane master-detail, always-visible command bar.
- **IA:** 52 px icon rail (Campaigns, Library, AI Studio, Review, Trash, Settings), a type tree, then
  list / detail / properties. Dashboard is a table with a preview panel. Tabs (Body, Details) on entries.
- **Type:** IBM Plex Sans + IBM Plex Mono (ids, counts, dates).
- **Shape:** radius 5/7/10, flat, almost no shadow; selection shown by an ember edge.
- **Signature:** the centered Cmd+K command bar and monospace metadata.
- **Contrast (dark / light):** text on bg 15.8 / 15.9, muted on surface 7.3 / 6.7, primary on bg 8.1 / 4.9,
  on-primary on primary 8.1 / 5.4, border on surface 3.9 / 3.7. Lowest pair 3.87 / 3.33.

## C. Lantern (cozy, cinematic)
- **Idea:** a campaign you want to open. Big covers, bento dashboard, no sidebar.
- **IA:** top navigation pills (Library, AI Studio, Review, Trash); the 10 types become a chip row;
  entries are cover cards; the entry page has a hero header and a centered reading column.
- **Type:** Newsreader (headings) + Manrope (UI).
- **Shape:** radius 10/16/24, pill buttons, warm glow behind the page.
- **Signature:** the amber lantern glow, generated cover art, "Pick up where you left off" bento.
- **Contrast (dark / light):** text on bg 15.5 / 14.7, muted on surface 7.8 / 7.1, primary on bg 10.3 / 5.2,
  on-primary on primary 10.3 / 5.7, border on surface 4.0 / 4.1. Lowest pair 3.96 / 3.73.

All 16 checked pairs per theme pass (text 4.5, borders 3.0).

## Trade-offs
| | A | B | C |
|---|---|---|---|
| Keeps today's structure (sidebar, ember/arcane/teal) | yes | partly | no (nav moves to the top) |
| Dense data / many entries | medium | best | weakest |
| Feels like a new product | strong | medium | strongest |
| Risk to parity and tests | low | medium | high (12 types in a chip row, covers need images) |
| Flutter cost | low | medium | highest (covers, bento, hero) |

## Recommendation: A as the base, with two borrowed ideas
- **A's shell** (grouped sidebar, breadcrumb top bar, inspector). It fixes problems 2, 3, 4, 5 and 7 from the audit
  and keeps every destination where users already look, so the parity tests stay meaningful.
- **From B:** an optional compact table view for long lists, and the shortcut hints in the command bar.
- **From C:** generated cover art on campaign cards only (fixes the bare dashboard), not a nav change.
Awaiting your pick (or a different mix).
