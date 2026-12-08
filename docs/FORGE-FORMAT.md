# Forge Format v1

The contract between Campaign Forge and any AI. The code in `lib/domain/format/`
and `lib/domain/pack/` implements it; the tests in `test/domain/` check it.

## Campaign folder

```
campaign.yaml                    app-owned; imports ignore it
entities/<plural-type>/<id>.md
assets/<kind>/<file>             images only
.forge/                          app-owned
```

## Entity file

UTF-8, `---`, YAML front matter, `---`, Markdown body. CRLF line endings and a
byte-order mark are normalized and reported.

| Key | Rules |
| --- | --- |
| `forge` | `1` |
| `type` | a type key of the pack; must match the folder |
| `id` | `^[a-z0-9]+(-[a-z0-9]+)*$`, up to 64, equals the file name; Windows device names such as `con` are not allowed |
| `name` | required, up to 120 characters |
| `summary` | one line, up to 200 characters (missing is a warning) |
| `tags` | up to 12, each `^[a-z0-9][a-z0-9-]*$` |
| `visibility` | `dm` (default) or `players` |
| `links` | list of `type/id` or `{ref: "type/id", rel: "label"}` |
| `images` | list of `{file: "assets/...", caption?, alt?, role?}`; role is portrait, token, handout or map |
| `image_prompt` | optional text |

Type-specific keys come from the pack. Unknown keys are kept. Provenance-like
keys (`origin`, `provenance`, `reviewedAt`, …) are ignored and reported.

### YAML subset

Maps with text keys, lists, strings, finite numbers, booleans, null. Rejected:
anchors, aliases, tags, directives, several documents, duplicate keys, more than
64 KB, more than 20 levels. Broken YAML is reported with a line number, never
repaired. Always double-quote strings.

### How the app writes files

Common keys in the order above, then pack fields in pack order, then unknown keys
in the order they already had. Strings are double-quoted. **YAML comments are not preserved.**

## Body

Allowed: headings 1-4, paragraphs, bold, italic, strikethrough, inline code,
bullet, numbered and task lists, blockquotes, fenced code, `http`, `https` and
`mailto` links, images from `assets/` on their own line, horizontal rules,
wikilinks and DM-only blocks.

- Wikilink: `[[type/id]]` or `[[type/id|display text]]`.
- DM-only block: a blockquote whose first line is exactly `> [!dm]`.
- Raw HTML is never rendered; it stays visible as text.

Not supported: tables, headings 5-6, images inside a line of text, link or image
titles, remote images, other link schemes. A file containing one of these opens
read-only so nothing is destroyed.

When the app saves a body it uses one style: `-` bullets, `*italic*`,
`**bold**`, fenced code, one blank line between blocks. Footnotes and link
reference definitions are not interpreted.

Known limit: Markdown cannot express bold, italic or strikethrough punctuation
glued straight onto a word, such as bold "(x)" right after "ab". The app refuses
to save that and says so, instead of writing something that reads back
differently. Adding a space fixes it.

## Forge Paste

One reply holding many files:

```
=====FORGE FILE: entities/npcs/marta-ironvale.md=====
---
forge: 1
...
---
Body
=====END FORGE FILE=====
```

- Header: `^=====FORGE FILE: (.+?)=====\s*$`. Footer: `^=====END FORGE FILE=====\s*$`.
- Text outside blocks is kept and shown as "AI notes".
- A code fence around the whole reply, or around one file, is removed and reported.
- Curly quotes are straightened only on delimiter lines.
- Errors: unterminated block, duplicate path (case ignored), over 200 files, over
  2 MB, or any path other than `entities/<folder of a pack type>/<id>.md`.
