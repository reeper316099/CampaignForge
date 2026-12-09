# Export

Open the Overview page and press **Export…** for the whole campaign, or use the
**⋮** menu on an entry for just that entry. Pick who it is for and the format.
Nothing is ever written over an existing file: a folder export makes a new
folder inside the one you pick, and single files use the system save dialog.

| For | What is included |
| --- | --- |
| GM | Everything: all entries, DM notes, DM-only fields and pins. Markdown folders hold the stored files byte for byte, plus `campaign.yaml` and all of `assets/`. |
| Players | Only entries set to **Players**, filtered by the rules below. |

Formats: Markdown (a folder, or one file for one entry), one self-contained
HTML page (pictures embedded, no scripts, a security policy that blocks every
outside request), and PDF (Roboto embedded, see `NOTICE.md`).

`.forge/` (history, backups, import records) is never exported, for anyone.
The pack's attribution text is added to the end of every export: `README.md` in
a folder, the end of a single Markdown file, the footer of HTML, the last page
of a PDF. Packs without attribution add nothing.

## Player-safe rules

- Only `visibility: players` entries are exported.
- `dm_only` fields, `> [!dm]` blocks and DM-only map pins are removed. Any list
  of objects that has a `visibility` field keeps only the `players` items.
- A link to an entry that is not in the export becomes the plain text
  `(hidden)`. Its label and its id are dropped too, since either could give the
  secret away. Links between exported entries stay links.
- Tags, `links`, the image prompt and any key the pack does not know are
  dropped: the rules are a list of what is allowed, so new keys are hidden until
  someone allows them in `lib/domain/export/player_view.dart`.
- Pictures are included only when an exported entry uses them, so the names of
  other pictures never appear.
- The campaign brief and description are not exported for players.

## The leak test

`test/data/export_leak_test.dart` builds a campaign where each secret kind has
its own word starting with `qzx`: a DM block, every `dm_only` field kind
(string, text, list, object, map, ref, enum), a DM-only pin (label, note, link),
an image caption and file name on a DM-only entry, a picture inside a DM block,
a link label, tags, a DM-only entry's id, name and summary, an unknown key, the
image prompt and a file in `.forge/`. It exports for players as a Markdown
folder, HTML and PDF, for the whole campaign and for one entry, and fails if any
`qzx` word appears in a file name, file text or PDF text. A second part exports
for the GM and requires the secrets to be there, which proves the scanner can see
them. It also runs for the 5E pack.
