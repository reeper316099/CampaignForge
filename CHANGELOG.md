# Changelog

## Unreleased

- **Choose folder** and **Choose zip** now accept a plain folder of `.md` files
  (any layout, any depth): each file is filed under the type and id in its
  header, and files without one are listed as ignored. Previously only the
  campaign's own `entities/<type>/<id>.md` layout worked.
- Importing files that already exist is easier: the review shows how many are
  new, changed and unchanged (identical files are marked and need no action),
  and **Replace all N changed** (with a confirmation) and **Skip all** save
  clicking each one. Nothing is written until you press Apply, and every import
  can still be undone.

## v0.1.1

### New

- An original app icon (an anvil with sparks) replaces the default Flutter logo
  on macOS, Windows and Linux.
- Import: a **Choose .md or text file…** button, and a single entry file saved
  on its own (no `=====FORGE FILE` lines) now imports instead of failing with
  "no files were found".
- Map pins whose entry is missing have a **Create stub** button on the pin card.

### Fixed

- The Windows build's Flutter install step no longer fails when `unzip` is
  missing on the runner.

## v0.1.0: first release

Campaign Forge is a desktop notebook for tabletop RPG campaigns that works with
any chatbot through copy and paste. It has no AI inside and makes no network
connections.

### New

- **Campaigns as plain folders** of Markdown files with a YAML header (the Forge
  Format). Atomic writes, automatic backups and crash recovery.
- **The AI loop**: a prompt builder that writes the instructions from the game
  system's pack, a paste importer for many files at once (also from a chosen `.md` or text
  file, a zip or a folder), a validation report, a
  diff for every file, per-file accept or skip, "fix request" text for errors,
  and undo for every import.
- **Two game systems**: Generic, and 5E compatible (SRD 5.2.1) with advisory
  rules checks and the required attribution.
- **Editing**: a rich-text editor with wikilinks (`[[type/id]]`), DM-only
  blocks, tags, links and backlinks, search, and a review queue for AI drafts.
- **Stat blocks, images and maps** with pins, with careful handling of untrusted
  images (type checks, size caps, decoding off the UI thread).
- **Players view and export**: Markdown folder, player-safe pack, HTML and PDF.
  Player-safe output uses an allow-list and is covered by a leak test.
- **Settings, themes (dark and light), About page** with the MIT license, the
  SRD notice and the open-source package licenses.
- **Installers**: Windows setup and portable zip, macOS DMG, Linux .deb and
  tarball, built by the release workflow with `SHA256SUMS`.

### Good to know

- The builds are **unsigned**: expect a SmartScreen or Gatekeeper warning the
  first time. See `docs/INSTALL.md`.
- 5E rules checks are advisory and never block a save.
- Image files keep their EXIF data.
- Not yet tried with real chatbots; `docs/AI-TRIAL.md` is the procedure.
- 363 automated tests; see `docs/TEST-REPORT.md` for what was and was not run.
