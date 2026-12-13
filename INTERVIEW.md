# Talking points

First person, for interviews. Numbers come from `docs/TEST-REPORT.md`.

1. **What it does.** I built Campaign Forge, a desktop app for running tabletop
   RPG campaigns. It has no AI inside. It writes the perfect prompt for whatever
   chatbot you already use, you paste the reply back, and the app validates every
   file before anything touches your campaign. It's offline, and the campaign is a
   folder of Markdown files.

2. **Why copy and paste instead of calling an AI.** Calling an API means keys,
   accounts, a network permission and a privacy promise I'd have to keep. A
   copy-and-paste loop lets people use any model, including free or local ones,
   and means the app can honestly promise it never sends anything anywhere. A
   test proves the app can't open a network connection.

3. **The hardest problem: trusting output I didn't write.** The AI's reply is
   untrusted text that is about to become files on someone's disk. I treated it like
   a hostile upload: paths can't escape the folder, only `entities/<type>/<id>.md`
   is accepted, YAML aliases and tags are refused before parsing, and images are
   identified by their first bytes and capped. There's a test for every line of the
   threat model in `docs/SECURITY.md`.

4. **Why files instead of a database.** Plain Markdown with a YAML header means the
   user owns their data: they can open it in any editor, put it in git, sync it
   anywhere, and there's no lock-in. The cost is that I had to build indexing,
   atomic writes, backups and a file watcher myself. Opening a 2,000-entry campaign
   takes under a second in a compiled build.

5. **Why the prompt is generated from the pack.** The game system's pack
   (types, fields, validators) is the single source. The prompt, the validator and
   the docs are all built from it, so the instructions I give the AI can never
   disagree with what the importer accepts. Prompt goldens catch any drift.

6. **How untrusted output is handled end to end.** Parse, validate (errors
   block a file, warnings don't), show a diff, accept or skip per file, write
   atomically with a backup, and keep a copy for undo. Name collisions default to
   skip so the app never silently overwrites a human's edits.

7. **How I verified correctness.** 360 tests: round-trip and seeded random tests
   for the Markdown and YAML handling, a table of 40+ hostile paths, failure
   injection for writes, a whole-loop integration test per pack, goldens, and a
   leak test that proves DM-only text never reaches player exports. For the 5E rules I
   spot-checked my tables against the SRD text and the checks are advisory, since I
   can't prove every rule right.

8. **Tradeoffs.** Flutter gives one codebase for three desktops but the installers
   are 10 to 27 MB, bigger than Tauri or Wails, and the UI is drawn by Flutter
   rather than native widgets. Dart is niche outside Flutter. I kept the rules
   logic out of the UI layer so it's testable without Flutter.

9. **Legal care.** I used the SRD 5.2.1 under CC-BY-4.0 with the exact attribution it
   requires, added an IP watchlist that warns when a reply names things the SRD
   leaves out, and labeled the app as an unofficial fan tool.

10. **Limitations I'd say out loud.** It hasn't been tried against real chatbots
    yet (the trial procedure is written, results are blank), the builds are
    unsigned so users see SmartScreen and Gatekeeper warnings, image EXIF data is
    kept, and there's no initiative tracker or dice roller yet.

## The redesign, in eight points

1. **Goal.** I gave a working app a professional look without touching behavior,
   data or the file format. Every feature stayed reachable, and I proved it with a
   parity map and tests rather than by eye.
2. **Safety net first.** Before changing a pixel I added parity, semantics and
   window-size tests, so any lost feature or broken layout would fail the build.
3. **Choosing a direction.** I mocked three directions in HTML, checked contrast
   numbers for each, and picked one (warm ember on deep plum) with a couple of ideas
   borrowed from the others.
4. **Design system, not a coat of paint.** Colors, spacing, radii, type and motion
   are tokens. A lint in CI rejects hard-coded colors, off-scale spacing and
   hand-set font sizes, so the look can't drift.
5. **Accessibility as a gate.** A script checks contrast for every text and
   surface pair in both themes (0 failing), icon buttons need labels, and motion
   turns off under the reduced-motion setting.
6. **Fonts and licenses.** Two bundled open-license families, no network use, and
   the licenses are shipped and listed.
7. **Honest verification.** CI caught a Windows-only test bug I would not have seen
   on my Mac; I fixed it and wrote down what I did not verify (screen readers,
   startup time).
8. **What I'd do next.** See `docs/redesign/NEXT.md`: finish laying out the
   screens I only re-themed, then a real screen-reader pass.
