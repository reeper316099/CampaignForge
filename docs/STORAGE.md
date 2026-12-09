# Storage

Your files are the truth. The app keeps an index in memory and rebuilds it from
the files; there is no database.

## Campaign folder

```
campaign.yaml                 campaign title, system, brief
entities/<type>/<id>.md       one file per entry
assets/<kind>/<file>          images
.forge/provenance.json        which entries came from an AI
.forge/backups/               copies taken before risky changes
.forge/trash/                 deleted entries
.forge/pending.json           only present while a change is in progress
```

Only `.md` files exactly one folder deep under `entities/` are read. Hidden files
are ignored. Symbolic links are skipped and reported.

## The dashboard list

`campaigns.json` in the app data folder lists your campaign folders. Showing the
list reads only each campaign's `campaign.yaml`. Entries, images and AI labels
are loaded only when you open that campaign. Entry counts and the "to review"
number are therefore the ones from the last time it was open, and can be out of
date if the files changed since. A campaign never opened here shows none.

## Writing safely

- **One file:** written to a temporary file, flushed, then renamed over the old
  one. A crash leaves the old file or the new one.
- **Several files** (bulk edits, trash, restore, id rename): filesystems cannot
  change several files at once, so the app backs them up, writes a note of what it
  is about to do, makes the changes and removes the note. If something fails, the
  backup is restored. If the app is killed, the next open restores it. A file you
  edited by hand after such a crash is left alone and reported.
- **Editor saves** only happen if the file still matches what was loaded.
  Otherwise you get a conflict and nothing is written. A program writing in the
  instant between that check and the rename would not be noticed.

## Backups and trash

The newest **20** backups are kept; older ones are deleted. Ordinary typing is
not backed up. Trash is kept until you empty it. Neither replaces your own
backups of the campaign folder.

## AI labels (provenance)

| Label | Meaning |
| --- | --- |
| Human | written by you |
| AI draft | accepted from an AI, not yet reviewed |
| AI reviewed | you marked it reviewed |
| AI edited | from an AI, and the file has changed since it was accepted |

An edited draft therefore leaves the review list. Updating a link because you
renamed something else does not count as an edit. Only the app writes this file;
anything in an entry's own front matter is ignored.

## Renaming an id

Changing an entry's id renames its file and updates links, wikilinks, map pins
and other reference fields, driven by the system pack. Code blocks are left
alone. Files that cannot be read are listed so you can fix them by hand. Notes in
`campaign.yaml` are not rewritten.

YAML comments are lost in any file whose front matter the app rewrites.

## Outside edits

The app watches the folder. If the system cannot watch it, a rescan does the same
job. Watching is tested on macOS, Windows and Linux in CI, on local disks only;
network drives and cloud sync folders are untested.

## Imports

Each applied import has a folder `.forge/imports/<importId>/` with
`record.json` (what was written, with hashes), `input.txt` (the raw reply, up to
4 MB), `report.txt`, `notes.md` (the AI's own notes) and `before/<path>` (the
text of every file it replaced). Undo reads only these.
`.forge/ip-watchlist.yaml` optionally overrides the pack's watchlist.

## Pictures and pins

- Pictures live in `assets/<folder>/`. Adding one never overwrites a file.
  Removing it from an entry leaves the file in place.
- `.forge/thumbs/` holds small copies. Safe to delete; they are made again.
- `.forge/pins.json` lists pinned entries. It is not part of any entry file.

## The editor

Autosave runs 800 ms after the last change, and when you leave the entry, switch
windows or quit. If the file changed on disk meanwhile, nothing is written until
you choose. A body using Markdown the app cannot write back is read only; its
fields can still be edited, and the body is kept byte for byte.

## Speed

2,000 generated entries of about 700 bytes each, on an 8-core Apple Silicon Mac,
indexing code compiled ahead of time (not inside the app itself):

| | measured | budget |
| --- | --- | --- |
| Index | 1.5 s | 2 s |
| Search | under 6 ms | 100 ms |

Larger entries or slower disks will take longer. `test/perf/` prints its own
numbers, which are slower because tests compile code as it runs.
