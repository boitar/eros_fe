#!/bin/bash
set -euo pipefail

# Package a built .app as a Sparkle archive and create an EdDSA-signed appcast.
# Expected environment: SPARKLE_TOOLS, SPARKLE_PRIVATE_KEY, SPARKLE_FEED_URL.
# Store SPARKLE_PRIVATE_KEY in CI secrets. Never commit the key or generated
# archive. For local validation, generate a dedicated temporary key with
# Sparkle's generate_keys and keep it separate from the production key.

if [[ $# -ne 3 ]]; then
  echo "Usage: $0 <app-bundle> <version> <output-directory>" >&2
  exit 2
fi

app_bundle=$1
version=$2
output_dir=$3

: "${SPARKLE_TOOLS:?Set SPARKLE_TOOLS to the Sparkle 2 bin directory}"
: "${SPARKLE_PRIVATE_KEY:?Set SPARKLE_PRIVATE_KEY from a CI secret or local test key}"
: "${SPARKLE_FEED_URL:?Set SPARKLE_FEED_URL to the published appcast URL}"

test -d "$app_bundle"
test -x "$SPARKLE_TOOLS/generate_appcast"
mkdir -p "$output_dir"
archive="$output_dir/Eros-FE_${version}-macos.zip"

/usr/bin/ditto -c -k --sequesterRsrc --keepParent "$app_bundle" "$archive"

archive_dir=$(mktemp -d "${TMPDIR:-/tmp}/eros-sparkle.XXXXXX")
trap 'rm -rf "$archive_dir"' EXIT
cp "$archive" "$archive_dir/"

download_prefix="${SPARKLE_FEED_URL%/}/"
printf '%s' "$SPARKLE_PRIVATE_KEY" | "$SPARKLE_TOOLS/generate_appcast" \
  --ed-key-file - \
  --download-url-prefix "$download_prefix" \
  "$archive_dir"

test -s "$archive_dir/appcast.xml"
python3 - "$archive_dir/appcast.xml" "$download_prefix" "$(basename "$archive")" <<'PY'
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path
from urllib.parse import unquote, urlsplit

appcast = Path(sys.argv[1]).read_text(encoding="utf-8")
if not re.search(r"edSignature:\s*[A-Za-z0-9+/]+={0,2}", appcast):
    raise SystemExit("Sparkle appcast is missing its EdDSA signature")
enclosures = ET.fromstring(appcast).findall("./channel/item/enclosure")
if len(enclosures) != 1 or not enclosures[0].get("{http://www.andymatuschak.org/xml-namespaces/sparkle}edSignature"):
    raise SystemExit("The update ZIP lacks its EdDSA signature. Check the public key embedded in the app.")
actual = urlsplit(enclosures[0].get("url", ""))
expected = urlsplit(sys.argv[2] + sys.argv[3])
if (actual.scheme, actual.netloc, unquote(actual.path), actual.query, actual.fragment) != (
    expected.scheme, expected.netloc, unquote(expected.path), "", ""
):
    raise SystemExit("The appcast enclosure URL does not match the release asset URL.")
PY
cp "$archive_dir/appcast.xml" "$output_dir/appcast.xml"
echo "Created $archive and signed appcast.xml"
