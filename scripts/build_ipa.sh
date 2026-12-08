#!/usr/bin/env bash
# Build an UNSIGNED Porcie.ipa (SideStore signs it on the phone).
# Usage: scripts/build_ipa.sh [marketing-version] [build-number]
# Needs macOS + Xcode + xcodegen. Pattern from Aidoku's nightly workflow.
set -euo pipefail

VERSION="${1:-}"
BUILD="${2:-}"
cd "$(dirname "$0")/.."

xcodegen generate

extra=()
if [[ -n "$VERSION" ]]; then extra+=("MARKETING_VERSION=$VERSION"); fi
if [[ -n "$BUILD" ]]; then extra+=("CURRENT_PROJECT_VERSION=$BUILD"); fi

rm -rf build/Porcie.xcarchive Payload Porcie.ipa
xcodebuild archive \
  -project Porcie.xcodeproj \
  -scheme Porcie \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath build/Porcie.xcarchive \
  -skipPackagePluginValidation \
  CODE_SIGN_IDENTITY= CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO \
  "${extra[@]+"${extra[@]}"}" | xcbeautify

APP="build/Porcie.xcarchive/Products/Applications/Porcie.app"
test -d "$APP"
if [[ -d "$APP/PlugIns" ]]; then
  echo "ERROR: app extensions found; free Apple ID sideloading must stay extension-free" >&2
  exit 1
fi

mkdir Payload
cp -R "$APP" Payload/
zip -qry Porcie.ipa Payload
rm -rf Payload
ls -l Porcie.ipa
/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' -c 'Print :CFBundleShortVersionString' \
  -c 'Print :CFBundleVersion' -c 'Print :MinimumOSVersion' "$APP/Info.plist"
