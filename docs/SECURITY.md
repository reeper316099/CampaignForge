# Security

Everything an AI wrote is treated like a hostile upload.

## Covered so far (each has a test)

| Threat | Defense |
| --- | --- |
| Paths escaping the folder, device names, odd characters | `checkRelativePath` and `resolveInside` |
| Writing app files through a paste | only `entities/<type>/<id>.md` is accepted |
| YAML aliases ("billion laughs"), tags, deep or huge documents | refused before the YAML parser runs |
| Duplicate or case-colliding names | errors |
| Oversized paste or body | 2 MB per paste, 200 files, 500 KB per body |
| Raw HTML, `javascript:` links, remote images | never rendered; reported |
| Symbolic links inside a campaign | skipped when reading, refused when writing |
| Oversized or non-UTF-8 files in a campaign | listed as unreadable, never rewritten |
| Crash or failure while writing | atomic writes, backup and recovery (`STORAGE.md`) |
| Fake or hostile images (SVG, disguised files, pixel bombs, huge files) | type read from the first bytes, 20 MB and 40 megapixel caps, decoded off the UI thread |
| Dropped or picked symbolic links | refused before reading |
| Links to `file:`, `javascript:` and other schemes | only `http`, `https`, `mailto`; the full address is confirmed first |
| DM text leaking into the players view | allow-list of what players see; DM blocks dropped, hidden links shown as "(hidden)" |
| Editing keys pulling DM text out of its box | selections stop at box edges; Backspace and Shift+Tab stay inside |

## Images

Only PNG, JPEG, WebP and GIF. Originals are stored byte for byte, so **EXIF data
(camera, time, possibly location) stays in them**. Thumbnails are re-encoded and
carry no metadata. Remember this before sharing a campaign folder.

## The editor package

`appflowy_editor` contains code that can use the network or open links. What the
app does about it:

- Its image block (`Image.network`) is replaced by one that reads local files only.
- Its link opener is replaced by the confirmation dialog, and its "open link"
  keyboard commands are removed.
- Its HTML-to-PDF exporter imports `package:http`; the app never calls it.

## Importing an AI reply

Everything arrives as untrusted text and is checked in memory first. Nothing
touches the campaign until the user accepts items. Each rule has a hostile
fixture and a test (`test/domain/zip_safe_test.dart`, `import_test.dart`,
`test/data/import_apply_test.dart`, `test/fixtures/ai-responses/hostile.txt`).

| Attack | What happens |
| --- | --- |
| `../` paths, absolute paths, drive letters, UNC, backslashes, empty segments, control characters, Windows reserved names (`con`), trailing dot or space, names over 100 characters | Entry refused and reported; never written |
| Two names differing only by case | Second one skipped; collisions with existing files are errors |
| Symlink entries in a zip, symlinks in a folder | Skipped and reported, never followed |
| More than 5,000 entries; 200 MB unpacked; image over 20 MB; text over 1 MB | Over the total or entry limits: whole import refused. Over a single file's limit: file skipped |
| Compression bomb (over 100:1) or a header lying about its size | Refused; inflating stops at the cap instead of finishing |
| Password-protected, zip64, damaged, or checksum-mismatched zips | Refused, no crash (including 300 randomly damaged zips) |
| `campaign.yaml`, `.forge/`, files outside `entities/` and `assets/` | Ignored and reported; a reply can never change them |
| YAML aliases, duplicate keys, non-UTF-8 | The item is invalid, other items continue |
| Claimed provenance (`origin`, `reviewedAt`, ...) | Stripped and reported; only the app sets labels |
| `javascript:` links, `<script>`, raw HTML | Stay inert text; only https, http and mailto links open, after confirmation |
| Remote images (`![](https://...)`) | Error: nothing is ever fetched |
| Fake or oversized pictures, SVG | Checked by magic bytes and size; refused |
| A file edited between review and apply | Skipped and reported; never overwritten |
| A crash half way through applying | Nothing written, nothing labelled (tested with an injected failure) |

Undo keeps its own copy of every replaced file in `.forge/imports/<id>/before/`,
so pruning old backups cannot break it, and it never discards files edited since.

The IP watchlist is advisory text matching. It cannot know whether a name is
protected and never claims to.

The symbolic link tests do not run on Windows, because creating links there needs
extra rights.

## No network at runtime

Campaign Forge installs a block as the first line of `main` (and in every
background isolate started through `runBlockedIsolate`).

| Dart call | Stopped at runtime |
| --- | --- |
| `HttpClient` (also used by `Image.network`) | yes |
| `Socket.connect`, `Socket.startConnect`, `ServerSocket.bind` | yes |
| `RawSocket`, `SecureSocket`, `RawDatagramSocket`, DNS lookup | **no** |
| Native code inside a plugin | **no** |

`tool/check_no_network.dart` fails CI if our own code uses the calls the runtime
block misses. It does not scan third-party packages.

So the honest claim is: the app's code does not use the network and the common
paths are blocked. It is not an operating-system-level guarantee. On macOS the app
ships without the App Sandbox (so it can reopen campaign folders), which means
the OS does not block network access either.
