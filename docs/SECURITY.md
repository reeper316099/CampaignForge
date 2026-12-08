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

## Not built yet

Zip and folder import intake, image checks and the external-link confirmation
arrive with the import and image features.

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
