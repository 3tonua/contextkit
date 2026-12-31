# Release checklist for ContextKit 0.1.0

This document prepares a local candidate. It does not publish a GitHub Release, tag, or Homebrew cask.

## Identity

- Bundle ID: `com.3tonua.contextkit`
- Version: 0.1.0 (build 1)
- Signing in this repository: ad hoc (`CODE_SIGN_IDENTITY = "-"`)
- Ad hoc signing is **not** a public installable build. Gatekeeper will warn on other Macs.

## Build

```sh
swift test --package-path Packages/ContextKitCore
xcodegen generate
xcodebuild -project ContextKit.xcodeproj -scheme ContextKit -configuration Debug \
  -destination 'platform=macOS' -derivedDataPath "$PWD/.build/DerivedData" build
xcodebuild -project ContextKit.xcodeproj -scheme ContextKit -configuration Release \
  -destination 'platform=macOS' -derivedDataPath "$PWD/.build/DerivedData" build
scripts/package.sh
```

`scripts/package.sh` writes `dist/ContextKit-0.1.0.zip` and `dist/ContextKit-0.1.0.zip.sha256`.

## Checks

- [x] Core tests pass, including the acceptance fixture (15 tests)
- [x] Debug and Release builds succeed
- [x] `--demo` shows the Demo label and does not use the system pasteboard
- [x] Real mode works on a temporary project created for the test
- [x] Exported file bytes match the preview
- [x] No synthetic test secret appears in the export
- [x] Copy and export stay disabled while the preview is stale or high risk is unresolved
- [x] `git diff --check` is clean

## Later, owner-only

Developer ID signing and notarization need the owner's Apple credentials. Do not reuse keys from other products. Do not disable Gatekeeper.

## Known limits in 0.1.0

- Secret detection is best-effort and cannot guarantee finding every secret.
- Git ignore uses Git when the folder is a repository, otherwise a local `.gitignore` parser.
- Presets are not persisted yet; custom exclusion rules last for the current session.
- No Sparkle updates, no public binary distribution.
