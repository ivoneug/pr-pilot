# PR Pilot

**English** · [Русский](README.ru.md)

![PR Pilot app icon](PRPilot/Resources/Assets/Images.xcassets/AppIcon.appiconset/icon_128x128@1x.png)

A menu bar app for macOS 14+ that tracks the open pull requests you authored on GitHub.

## Features

- **Menu bar counters** show how many PRs are awaiting a review decision, have changes requested,
  or are approved. Requests for changes are marked in red and approvals in green.
- **The panel groups pull requests by repository** and shows each status alongside its timestamp. A
  repeated request for changes updates the timestamp. Click a row to open the pull request on GitHub.
- **Automatic refresh** checks GitHub once a minute while the app is running and when your Mac
  wakes. If a refresh fails, the panel keeps the last successful results and shows an error.
- **Quick actions** in the right-click menu let you refresh, open settings, or quit. You can also
  detach the panel into a separate window and configure PR Pilot to launch at login.

## Building

You need Xcode, XcodeGen, SwiftGen, and SwiftLint. Install the command-line tools with Homebrew.

```bash
brew install xcodegen swiftgen swiftlint
bash Scripts/generateProject.sh
open PRPilot.xcodeproj
```

Run the **PRPilot** scheme on **My Mac**. Local builds use ad-hoc signing.

### Running tests

```bash
xcodebuild -project PRPilot.xcodeproj -scheme PRPilot -configuration Debug \
  -destination 'platform=macOS' -derivedDataPath /private/tmp/PRPilot-build test
```

## Connecting GitHub

1. Create a GitHub personal access token. For a fine-grained token, set **Resource owner** to the
   user or organization that owns the repositories, select the repositories, and grant
   **Pull requests → Read-only**. To use Merge, also grant **Contents → Read and write**.
   **All repositories** applies to the selected owner. If the
   organization requires approval, a pending token can access its private repositories after approval.
2. Open PR Pilot from the menu bar, choose **Connect GitHub**, and paste the token. PR Pilot stores
   it in macOS Keychain.
3. Check the displayed GitHub account. The panel automatically groups its open pull requests from
   repositories the token can access.

To include another project, choose **Settings → GitHub tokens → Add token**. You can give each token a project name. PR Pilot combines their pull requests and counts each PR once.

A fine-grained token can cover several repositories under one owner. A classic token with the
`repo` scope can cover private repositories across owners when their organization policies allow it.
The `repo` scope grants broader access than read-only pull request permissions. A classic token can
read public repositories with no additional scopes. [GitHub's token documentation](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/managing-your-personal-access-tokens)

## Review notifications

In **Settings → Review notifications**, click **Allow Notifications** and confirm the macOS prompt.
PR Pilot sends a notification for each newly detected review that requests changes, even when the
overall status stays the same. It sends an approval notification when the overall status becomes
**Approved**.

The first successful refresh after launch or account connection records current statuses and
existing reviews. Click a notification to open the pull request on GitHub.

## Updates and releases

PR Pilot checks the public [GitHub Releases feed](https://github.com/ivoneug/pr-pilot/releases)
on launch and every six hours. Choose **Check for Updates** from the menu bar icon’s right-click
menu or from **Settings → Updates**. For a newer release, **Quit and Install** downloads and
verifies the package, opens macOS Installer, and closes PR Pilot. Confirm the installation in
Installer, then launch PR Pilot from Applications.

To publish an update, set the version and build number in `Scripts/xcodegen/Application.yml`.
The release build needs Developer ID Application and Developer ID Installer identities for the
team in `Scripts/project.env`, plus a notarytool Keychain profile named `pr-pilot-notary` by
default. Set `NOTARY_PROFILE` to use an existing profile.

```bash
bash Scripts/release.sh
```

Attach the signed and notarized `build/release/PRPilot.pkg` to a stable GitHub release tagged
`vMAJOR.MINOR.PATCH`, matching the version of the app in the package.

## Architecture

PR Pilot follows the Xcode Pilot project structure. It uses SwiftUI, Combine, and AppKit.
Views call ViewModels, providers manage app behavior, and core services handle GitHub, Keychain,
and system notifications. XcodeGen generates the project and SwiftGen generates accessors for
localized strings and colors. [Project guidelines in Russian](AGENTS.md)
