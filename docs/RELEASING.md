# Publishing and releasing v0.1.0

Exact steps. Replace `<username>` and `<repo>` with yours. Do these in order.

## On GitHub

1. **Read the README's "What I learned" section** and write it, then search the
   repo for any other `TODO` you left. Check that `docs/AI-TRIAL.md` says what you
   want to say (it can stay blank).
2. **Create the empty repository** on github.com: *New repository*, name `<repo>`,
   public, no README, no license (the repo already has them).
3. **Check the working folder is clean and private files are ignored**:

   ```bash
   git status
   dart run tool/check_no_private.dart
   ```

   `scratch/`, `reference/` and `private-fixtures/` must not appear.
4. **Point the folder at the new repository and push**:

   ```bash
   git remote set-url origin https://github.com/<username>/<repo>.git
   git push -u origin main
   ```

5. **Wait for the CI run on `main` to go green** (the *Actions* tab, workflow
   *CI*). Fix anything red before tagging.
6. **Rehearse the release (optional but recommended)**: *Actions > Release > Run
   workflow*. It builds all three installers and keeps them as artifacts but
   publishes nothing.
7. **Check that the tag matches the app version.** `pubspec.yaml` says
   `version: 0.1.0+1`, so the tag is `v0.1.0`. The release workflow refuses a
   tag that doesn't match.
8. **Create and push the tag**:

   ```bash
   git tag -s v0.1.0 -m "Campaign Forge 0.1.0"
   git push origin v0.1.0
   ```

   (`-s` signs the tag. Use `-a` instead if you have no signing key.)
9. **Watch the *Release* workflow.** It runs the tests on Windows, macOS and
   Linux, builds the installers, starts each installed app once, then publishes.
10. **Find the installers** under **Releases > v0.1.0 > Assets**: the Windows
    `-setup.exe` and `.zip`, the macOS `.dmg`, the Linux `.deb` and `.tar.gz`, and
    `SHA256SUMS`. Check the page reads right, and edit the release text if you
    like.
11. **Fill in the README download link** (the `<username>/<repo>` placeholder) and
    push the fix to `main`.

If the workflow fails after the tag exists, fix the problem on `main`, delete the
tag (`git push origin :refs/tags/v0.1.0` and `git tag -d v0.1.0`), and tag again.

## On Gitea (self-hosted)

Same steps with these differences. The Gitea path is **not tested**; see
`docs/CI.md` for the details.

1. Create the empty repository in Gitea, and point `origin` at it:
   `git remote set-url origin https://<gitea-host>/<username>/<repo>.git`.
2. Enable Actions for the repository and register an `act_runner` with Linux
   (and, for the full matrix, Windows and macOS) labels.
3. Push `main` and the tag the same way. The CI workflow runs on a Linux runner
   as is.
4. The release workflow's last job uses the `gh` command, which talks to GitHub. On
   Gitea, replace that step with a call to Gitea's release API or the `tea`
   command line tool, and upload the files from `dist/` plus `SHA256SUMS`.
   The installers are in the workflow's artifacts until you do.
