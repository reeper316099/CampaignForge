# Security

The threat model for untrusted AI output is added with the import features.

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
