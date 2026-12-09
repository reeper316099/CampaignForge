# CI

GitHub Actions is the primary runner. The workflow is `.github/workflows/ci.yml`.
It runs on pushes to `main` and on pull requests.

| Job | Runs on | Does |
| --- | --- | --- |
| checks | Ubuntu | format, analyze, private-file guard, network guard, contrast |
| build | Ubuntu, Windows, macOS | tests, a release build and a 15-second launch check (Linux under xvfb) |

Flutter is installed by `tool/ci/install_flutter.sh`, which pins one version and
verifies the download's SHA-256. To upgrade, change the version and the three
checksums together.

## Gitea act_runner

The steps are plain `run:` commands plus `actions/checkout`. This has **not been
run on Gitea**. A runner needs labels matching `ubuntu-24.04`, `windows-2025` and
`macos-15` (or edit the matrix), plus `bash`, `curl`, `git`, `tar` and `unzip`.
The Linux job also needs `sudo` for `apt-get`.

## Screen tests

- **Golden tests** (`test/ui/golden_test.dart`) compare screenshots pixel by
  pixel, allowing 0.05% of pixels to differ. They run on macOS only, because rendering differs between systems. After
  an intended visual change, run `flutter test --update-goldens test/ui` and look
  at the new images before committing them. Text appears as blocks in them.
- Tests time out after 90 seconds (`dart_test.yaml`), so a hang fails quickly.
