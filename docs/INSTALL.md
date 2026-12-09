# Installing Campaign Forge

The builds are **unsigned**. Signing needs a paid developer identity (Apple
Developer Program, a Windows code-signing certificate), and this is a free
student project. Your system will warn you the first time. The warnings are
about "we don't know who made this", not about a scan that found something.
Check your download against `SHA256SUMS` from the same release page:

```bash
shasum -a 256 -c SHA256SUMS --ignore-missing      # macOS
sha256sum -c SHA256SUMS --ignore-missing          # Linux
```

```powershell
Get-FileHash .\CampaignForge-0.1.0-windows-x64-setup.exe   # Windows: compare by eye
```

## macOS: `CampaignForge-<version>-macos.dmg`

1. Open the DMG and drag **Campaign Forge** onto **Applications**.
2. The first launch is blocked with a message that Apple cannot check the app
   for malware. Close it, open **System Settings > Privacy & Security**, scroll
   down and press **Open Anyway** next to the Campaign Forge message, then
   confirm. On older macOS versions, right-click the app and choose **Open**
   instead.
3. Or, from a terminal, remove the "downloaded from the internet" mark:

```bash
xattr -dr com.apple.quarantine "/Applications/Campaign Forge.app"
```

The app carries an "ad hoc" signature (no developer identity). That is what
lets it start on Apple Silicon at all. It is not notarized.
*Tested on this project's own Mac: the DMG opens, the signature verifies and
Gatekeeper rejects it as expected. The exact wording of the warning differs
between macOS versions and was not checked on every one.*

## Windows: `CampaignForge-<version>-windows-x64-setup.exe` (or the portable zip)

1. Run the installer. It installs for your user only, so no administrator
   password is needed.
2. SmartScreen shows **Windows protected your PC** with "Unknown publisher".
   Press **More info**, then **Run anyway**.
3. The portable zip needs no install: unzip it and run `campaign_forge.exe`.
   It triggers the same SmartScreen screen the first time.

*UNTESTED LOCALLY, verified only by CI: the installer is built, installed
silently and the installed app is started on a Windows runner. The SmartScreen
screens are described from Microsoft's documentation, not seen by me.*

## Linux: `.deb` or `.tar.gz`

```bash
sudo apt install ./campaign-forge_<version>_amd64.deb   # then run: campaign-forge
```

Or unpack `CampaignForge-<version>-linux-x64.tar.gz` anywhere and run
`./CampaignForge/campaign_forge`. Linux shows no signature warning. You need
GTK 3 (`libgtk-3-0`), which almost every desktop already has.

*UNTESTED LOCALLY, verified only by CI: the .deb is built, installed with `apt`
and the installed program is started under a virtual display on an Ubuntu
runner. AppImage was not chosen: it needs a third-party tool downloaded at build
time, and the .deb and tarball need only what the runner already has.*

## Where your data is

Campaigns are ordinary folders you pick. The app keeps only its window size and
a few settings in your user profile. Uninstalling never touches your campaigns.
