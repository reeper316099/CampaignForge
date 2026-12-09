# CI

GitHub Actions is the primary runner. The workflow is `.github/workflows/ci.yml`.
It runs on pushes to `main` and on pull requests.

| Job | Runs on | Does |
| --- | --- | --- |
| checks | Ubuntu | format, analyze, private-file guard, network guard, contrast |
| build | Ubuntu, Windows, macOS | tests (on Linux under xvfb, which includes the whole-loop integration test), a release build and a 15-second launch check (Linux under xvfb) |

Flutter is installed by `tool/ci/install_flutter.sh`, which pins one version and
verifies the download's SHA-256. To upgrade, change the version and the three
checksums together.

## Releases

`.github/workflows/release.yml` runs when a tag like `v0.1.0` is pushed (the tag
must equal the version in `pubspec.yaml`), or by hand with **Run workflow**,
which builds everything and keeps the files as artifacts but publishes nothing.

| Platform | Installer | Made with | Checked in CI |
| --- | --- | --- | --- |
| Windows | `-setup.exe` and a portable `.zip` | Inno Setup 6 (preinstalled on the runner) | installs silently, starts the installed app |
| macOS | `.dmg` | `hdiutil` and `codesign --sign -` (ad hoc) | opens the DMG, starts the app inside it |
| Linux | `.deb` and `.tar.gz` | `dpkg-deb`, `tar` | `apt install` of the .deb, starts `/usr/bin/campaign-forge` under xvfb |

Scripts are in `tool/package/`. The `publish` job is the only one with
`contents: write`; everything else is read-only. It uploads all files plus
`SHA256SUMS`. Third-party actions are not used: only `actions/checkout`,
`actions/upload-artifact` and `actions/download-artifact`, each pinned to a
commit, and the `gh` command that is already on the runner. Flutter itself comes
from the pinned, checksummed script. What users see when opening the unsigned
apps is in `docs/INSTALL.md`.

MSIX was not chosen because an unsigned MSIX cannot be installed at all. Signing
and notarization are future work and need paid identities.

## Gitea act_runner

The steps are plain `run:` commands plus `actions/checkout`. This has **not been
run on Gitea**. A runner needs labels matching `ubuntu-24.04`, `windows-2025` and
`macos-15` (or edit the matrix), plus `bash`, `curl`, `git`, `tar` and `unzip`. For releases, replace the final `publish` job's `gh release create` with Gitea's release API (or the `tea` command line tool), and note that `actions/upload-artifact` v4 and newer may not work on older Gitea versions: copying the files with `scp` or a shared volume is the fallback. The Windows job also needs Inno Setup 6 installed on that runner.
The Linux job also needs `sudo` for `apt-get`.

## Screen tests

- **Golden tests** (`test/ui/golden_test.dart`) compare screenshots pixel by
  pixel, allowing 0.05% of pixels to differ. They run on macOS only, because rendering differs between systems. After
  an intended visual change, run `flutter test --update-goldens test/ui` and look
  at the new images before committing them. Text appears as blocks in them.
- Tests time out after 90 seconds (`dart_test.yaml`), so a hang fails quickly.
