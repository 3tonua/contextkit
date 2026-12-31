# Working on ContextKit

ContextKit is a macOS window app that builds a reviewed local context pack.
Keep it independent from other apps.

## Project conventions

- Swift 6, strict concurrency, macOS 14+, bundle ID `com.3tonua.contextkit`.
  Use XcodeGen with a root `project.yml` and a shared `ContextKit` scheme.
  Keep generated projects out of Git. Use local ad hoc signing for Debug.
- `App/` owns the window, settings and lifecycle. Keep UI state on the main actor.
- `Packages/ContextKitCore/` is a local Swift package. It owns typed models,
  tree walking, ignore rules, diffs, secret detection and export. Keep it free
  of AppKit and SwiftUI. Inject clock, storage and filesystem where needed.
- Prefer Apple frameworks and small testable components. Keep UI strings
  localizable. Use English for public docs, identifiers and commit messages.

## Safety and privacy

- Public repository. Use invented examples in tests, screenshots and docs.
  Never commit real source trees, secrets or clipboard contents.
- Do not connect an LLM or send pack contents anywhere.
- Copy and export only the reviewed snapshot shown in the preview.
- Do not write raw content, diffs or detected secret values to logs or history.
- Demo and test runs must work offline, must not use the system pasteboard
  with real data, and must not read the user's working folders.

## Validation once the scaffold exists

```sh
swift test --package-path Packages/ContextKitCore
xcodegen generate
xcodebuild -project ContextKit.xcodeproj -scheme ContextKit -configuration Debug \
  -destination 'platform=macOS' -derivedDataPath "$PWD/.build/DerivedData" build
git diff --check
```
