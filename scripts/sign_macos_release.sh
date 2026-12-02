#!/bin/bash
set -euo pipefail

# Sign and optionally notarize the macOS bundle and DMG. The caller prepares
# MACOS_SIGNING_IDENTITY in a CI keychain and may provide a notarytool profile.
if [[ $# -ne 2 ]]; then
  echo "Usage: $0 <app-bundle> <dmg-path>" >&2
  exit 2
fi

app_bundle=$1
dmg_path=$2

if [[ -z "${MACOS_SIGNING_IDENTITY:-}" ]]; then
  echo "MACOS_SIGNING_IDENTITY is unset; retaining the ad-hoc build."
  exit 0
fi

codesign --deep --force --options runtime --timestamp \
  --entitlements macos/Runner/Release.entitlements \
  --sign "$MACOS_SIGNING_IDENTITY" "$app_bundle"
codesign --verify --deep --strict --verbose=2 "$app_bundle"

staging_dir=$(mktemp -d "${TMPDIR:-/tmp}/eros-macos-sign.XXXXXX")
trap 'rm -rf "$staging_dir"' EXIT
ditto "$app_bundle" "$staging_dir/$(basename "$app_bundle")"
ln -s /Applications "$staging_dir/Applications"
volume_name=$(basename "$app_bundle" .app)
hdiutil create -volname "$volume_name" -srcfolder "$staging_dir" \
  -ov -format UDZO "$dmg_path"
hdiutil verify "$dmg_path"

if [[ -n "${MACOS_NOTARY_PROFILE:-}" ]]; then
  xcrun notarytool submit "$dmg_path" --keychain-profile "$MACOS_NOTARY_PROFILE" --wait
  xcrun stapler staple "$dmg_path"
  xcrun stapler validate "$dmg_path"
fi
