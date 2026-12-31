# ContextKit

Prepare a compact, reviewed context pack for another AI session.

ContextKit is a macOS window app. You choose files and changes, inspect every
character that would leave the machine, and copy or export Markdown, plain text
or XML. Nothing is sent to a model automatically. There are no API keys,
accounts or telemetry.

## Requirements

- macOS 14 or later
- Xcode and XcodeGen

## Build from source

```sh
git clone https://github.com/3tonua/contextkit.git
cd contextkit
swift test --package-path Packages/ContextKitCore
xcodegen generate
xcodebuild -project ContextKit.xcodeproj -scheme ContextKit -configuration Debug \
  -destination 'platform=macOS' -derivedDataPath "$PWD/.build/DerivedData" build
open .build/DerivedData/Build/Products/Debug/ContextKit.app
```

Screenshots below use a temporary fixture and Demo mode.

![Real mode, light appearance](docs/screenshots/real-light.png)

![Demo mode, dark appearance](docs/screenshots/demo-dark.png)

Demo mode, with fictional files and an isolated pasteboard:

```sh
open .build/DerivedData/Build/Products/Debug/ContextKit.app --args --demo
```

## First launch

1. Drop a project folder onto the window, or choose **Open Folder…**.
2. Select files in the tree. Use **Changed Files** when the folder is a Git repository.
3. Pick a mode: Selected Files, Review Changes, or Continue Elsewhere.
4. Edit the short task. Read the preview — it is the exact text that Copy and Export use.
5. Check size, the approximate token count, skipped files and masked findings.
6. Copy or export only after the preview is current. If files changed on disk, rebuild first.

Changing the selection marks the previous preview stale. Copy and export stay off until a new pack is built.

## What stays out of a pack

By default ContextKit skips binaries, oversized files, dependency and build folders, service files, outward symlinks, `.env` variants, private keys, certificates and credential stores. Custom exclusion patterns can be added in Settings.

The whole pack text is scanned, including deleted diff lines, path names, the task and metadata. Suspicious values are masked. Findings show the risk type and location without repeating the secret. Unresolved high risk blocks copy and export.

The detector cannot guarantee finding every secret. Review the preview yourself.

## Limits

- Default file limit: 512 KiB. Default pack limit: 5 MiB. Both are adjustable.
- Token counts are approximate (`bytes / 4`) and shown next to the exact byte count.
- Files are never silently truncated. If the pack is over budget, exclude items.
- Demo mode does not open real folders, the system pasteboard, or the network.

## Data

ContextKit keeps the current session in memory. It does not write pack contents, diffs or detected values to a history log. Removing the app is enough to uninstall it. Temporary demo folders live under the system temporary directory.

## License

MIT. See [LICENSE](LICENSE).
