#!/bin/zsh
# Local Release packaging. Writes dist/ContextKit-<version>.zip and a SHA-256 file.
# Ad hoc signing is not a public installable build.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

VERSION="$(awk '/MARKETING_VERSION:/ { gsub(/"/, "", $2); print $2; exit }' project.yml)"
if [[ -z "${VERSION}" || "${VERSION}" == *'$'* ]]; then
  VERSION="0.1.0"
fi

/Users/3ton/WEB/.grok-four-apps/scripts/with-mac-lock.sh ContextKit \
  xcodegen generate

/Users/3ton/WEB/.grok-four-apps/scripts/with-mac-lock.sh ContextKit \
  xcodebuild -project ContextKit.xcodeproj -scheme ContextKit -configuration Release \
    -destination 'platform=macOS' -derivedDataPath "$PWD/.build/DerivedData" build

APP="$ROOT/.build/DerivedData/Build/Products/Release/ContextKit.app"
if [[ ! -d "$APP" ]]; then
  echo "Release app not found at $APP" >&2
  exit 1
fi

mkdir -p "$ROOT/dist"
STAGE="$ROOT/dist/stage"
rm -rf "$STAGE"
mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/ContextKit.app"
ZIP="$ROOT/dist/ContextKit-${VERSION}.zip"
rm -f "$ZIP"
ditto -c -k --keepParent "$STAGE/ContextKit.app" "$ZIP"
(
  cd "$ROOT/dist"
  shasum -a 256 "ContextKit-${VERSION}.zip" | tee "ContextKit-${VERSION}.zip.sha256"
)
rm -rf "$STAGE"
echo "Wrote $ZIP"
