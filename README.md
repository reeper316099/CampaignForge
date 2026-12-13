# Campaign Forge

A desktop notebook for running tabletop RPG campaigns, built around one idea:
**you bring your own AI, and the app never talks to it.** Campaign Forge writes
the perfect prompt for the chatbot you already use, you copy it over, paste the
reply back, and the app checks every file before anything touches your campaign.

- **Offline and private.** No account, no network connection, no AI inside.
  Your campaign is a plain folder of Markdown files you can read in any editor.
- **Safe by design.** Whatever an AI writes is treated like an untrusted upload:
  validated, shown to you as a diff, and only saved when you accept it.
- **Made for the table.** NPCs, creatures, locations, quests, sessions, maps with
  pins, and a "players view" and player-safe export that leave DM secrets out.

> Campaign Forge is an unofficial fan tool. It is not affiliated with, endorsed
> or sponsored by Wizards of the Coast or any other game publisher. See
> [NOTICE.md](NOTICE.md).

| Dark | Light |
| --- | --- |
| ![Campaign list, dark](docs/screenshots/dashboard-dark.png) | ![Campaign list, light](docs/screenshots/dashboard-light.png) |
| ![Prompt builder, dark](docs/screenshots/studio-prompt-dark.png) | ![Prompt builder, light](docs/screenshots/studio-prompt-light.png) |
| ![An entry, dark](docs/screenshots/entry-dark.png) | ![An entry, light](docs/screenshots/entry-light.png) |
| ![Map with pins, dark](docs/screenshots/map-dark.png) | ![Map with pins, light](docs/screenshots/map-light.png) |

All screenshots show the built-in sample campaign, not real notes. (The map screenshots predate the redesign.)

Design rules and the component gallery are in [docs/DESIGN.md](docs/DESIGN.md).

## How the AI loop works

```
 your campaign folder            Campaign Forge               any chatbot
 (Markdown + YAML)                (no AI inside)            (you pick, you paste)
        |                               |                          |
        |   1. read pack + entries      |                          |
        |------------------------------>|                          |
        |                               | 2. build the prompt      |
        |                               |    (rules from the pack, |
        |                               |     your context, your   |
        |                               |     request)             |
        |                               |-- copy to clipboard ---->|
        |                               |                          | 3. AI writes
        |                               |<---- you paste reply ----|    files in the
        |                               | 4. validate: paths, YAML,|    Forge Paste
        |                               |    fields, links, rules  |    format
        |<--- 5. show a diff; you ------|                          |
        |      accept or skip each file |                          |
        |                               | 6. errors? build a "fix  |
        |                               |    request" to copy back |
        |-- atomic write + backup ----->|                          |
```

The prompt is generated from the game system's *pack* and the format spec, so
the prompt, the validator and the docs cannot drift apart. Imports never
overwrite your own edits silently: name collisions default to **skip**, and
every import can be undone.

## The Forge Format in brief

Every entry is a Markdown file with a YAML header:

```markdown
---
forge: 1
type: npc
id: marta-ironvale
name: "Marta Ironvale"
summary: "Harbor-master who keeps two sets of books."
tags: [harbor, ally]
visibility: dm
links: ["location/saltmarrow-docks"]
---
Marta knows where the missing grain went. See [[location/saltmarrow-docks]].

> [!dm]
> She is skimming from the ledger herself.
```

An AI sends many files in one reply, each wrapped in
`=====FORGE FILE: entities/npcs/marta-ironvale.md=====` markers. Players-view
and exports drop `> [!dm]` blocks and anything marked `visibility: dm`. Full
spec: [docs/FORGE-FORMAT.md](docs/FORGE-FORMAT.md).

## Supported systems

- **Generic**: ten entry types (NPC, creature, location, faction, item, quest,
  session, handout, map, note), no rules checks.
- **5E compatible (SRD 5.2.1)**: adds spells, encounters, adventures and stat
  block fields, plus *advisory* rules checks (see limitations).
  The SRD is used under CC-BY-4.0; see [NOTICE.md](NOTICE.md).

You can add your own system by writing a pack: [docs/PACK-FORMAT.md](docs/PACK-FORMAT.md).
Check the license of any game before writing a pack for it.

## Download

Releases are on the releases page:
`https://github.com/reeper316099/CampaignForge/releases`.

| System | File | Size (about) |
| --- | --- | --- |
| Windows 10/11 | `CampaignForge-<version>-windows-x64-setup.exe` or portable `.zip` | 12 MB (setup), 15 MB (zip) |
| macOS (Apple Silicon) | `CampaignForge-<version>-macos.dmg` | 27 MB |
| Linux (x64) | `campaign-forge_<version>_amd64.deb` or `.tar.gz` | 10 MB (deb), 13 MB (tarball) |

### The builds are unsigned

Signing costs money, so the builds are not signed. Windows SmartScreen and macOS
Gatekeeper will warn you the first time. Step by step instructions for each
system, and how to check the download against `SHA256SUMS`, are in
[docs/INSTALL.md](docs/INSTALL.md). In short: Windows: *More info* then *Run
anyway*. macOS: *System Settings > Privacy & Security > Open Anyway*.

## Run it from source

You need [Flutter](https://flutter.dev) 3.50.1 (a Dart-based toolkit for desktop
apps), plus on Linux `clang cmake ninja-build libgtk-3-dev`.

```bash
flutter pub get
flutter run -d macos      # or windows, linux
flutter test              # the whole suite
```

CI, releases and the Gitea runner path: [docs/CI.md](docs/CI.md). Steps to
publish your own copy and cut `v0.1.0`: [docs/RELEASING.md](docs/RELEASING.md).

## Security notes

- Nothing the AI sends is trusted: paths, YAML, links and images are all checked.
  Raw HTML is never rendered, remote images are never fetched, and the app opens
  no network connections (a test proves it).
- Writes are atomic with backups, so a crash can't half-write a campaign.
- **Images keep their EXIF data** (camera, time, maybe GPS location) because
  originals are stored byte for byte. Strip it before sharing a campaign folder.
- Players-view and player-safe export use an allow-list, backed by a leak test.

Full threat model: [docs/SECURITY.md](docs/SECURITY.md).

## Honest limitations

- **There is no AI inside.** The loop is copy and paste, so it is slower than an
  integrated assistant. The upside is you choose the AI and nothing is sent anywhere.
- **Rules checks are advisory.** The 5E checks (ability scores, challenge rating,
  XP, proficiency bonus and similar) warn "looks inconsistent, verify"; they never block a save and
  are not a rules engine.
- **I have not yet tried it with real chatbots.** The format is built to be
  easy for them, but that is unproven until the trial in
  [docs/AI-TRIAL.md](docs/AI-TRIAL.md) is filled in.
- **Installers are bigger than Tauri or Wails apps** (10 to 27 MB), the UI is
  drawn by Flutter rather than native widgets, and Dart is niche outside Flutter.
- Tables and headings 5-6 are not supported in entries (a file that uses them
  opens read-only so nothing is lost). YAML comments are not kept when the app saves.
- PDF export covers Latin, Greek and Cyrillic text only.
- Linux and Windows are tested by CI, not by hand; screenshots-based tests run on macOS only.
  See [docs/TEST-REPORT.md](docs/TEST-REPORT.md) for what was and was not run.

## What I learned

<!-- TODO(owner): This section is for you to write in your own words. Nothing
     below is filled in on purpose. Ideas: what surprised you, what you would do
     differently, what you got stuck on, what the AI got wrong. -->

**TODO: write this section yourself before publishing.**

## Stretch list

Ranked by impact against effort:

1. **Bundled SRD compendium with "clone into my campaign"** (high impact, high
   effort): needs its own verified data pipeline and attribution.
2. **Initiative tracker and dice roller** (high impact, medium effort): the
   most-used table tools, and creature stat blocks already exist.
3. **Player-character entity and party overview** (medium impact, medium
   effort): one page for the party's levels, passive scores and links.
4. **Relationship graph view** (medium impact, low effort): the link index
   already knows who is connected to whom.
5. **More system packs** (medium impact, low effort each): check each system's
   license first.

## License

MIT, see [LICENSE](LICENSE). Third-party material: [NOTICE.md](NOTICE.md) and
[THIRD-PARTY-LICENSES.md](THIRD-PARTY-LICENSES.md). The same texts are in the
app under *Settings > About and licenses*.
