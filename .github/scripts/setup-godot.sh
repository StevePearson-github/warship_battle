#!/usr/bin/env bash
# Install the Godot editor (and optionally export templates) on a Linux CI runner.
# Downloads land in $GODOT_CACHE (restored by actions/cache) and are verified
# against Godot's published SHA-512 sums before use.
# Usage: setup-godot.sh [--templates]
set -euo pipefail

VERSION="${GODOT_VERSION:?GODOT_VERSION not set}"          # e.g. 4.7.2
TAG="${VERSION}-stable"
CACHE="${GODOT_CACHE:-$HOME/godot-cache}"
BASE="https://github.com/godotengine/godot/releases/download/${TAG}"
EDITOR_ZIP="Godot_v${TAG}_linux.x86_64.zip"
TEMPLATES="Godot_v${TAG}_export_templates.tpz"

mkdir -p "$CACHE"
fetch() {  # fetch <file>
  if [ ! -s "$CACHE/$1" ]; then
    echo "Downloading $1"
    # --retry-all-errors: GitHub's release CDN sometimes answers with transient
    # non-HTTP-standard errors (e.g. 618 "jwt:expired") that plain --retry ignores.
    curl -fsSL --retry 5 --retry-all-errors --retry-delay 3 -o "$CACHE/$1.part" "$BASE/$1"
    mv "$CACHE/$1.part" "$CACHE/$1"
  fi
}
verify() {  # verify <file>
  local want got
  want=$(awk -v f="$1" '$2==f {print $1}' "$CACHE/SHA512-SUMS.txt")
  got=$(sha512sum "$CACHE/$1" | awk '{print $1}')
  if [ -z "$want" ] || [ "$want" != "$got" ]; then
    echo "::error::Checksum mismatch for $1"; rm -f "$CACHE/$1"; exit 1
  fi
}

fetch "SHA512-SUMS.txt"   # cached with the downloads it verifies
fetch "$EDITOR_ZIP"; verify "$EDITOR_ZIP"
unzip -qo "$CACHE/$EDITOR_ZIP" -d "$RUNNER_TEMP/godot"
sudo install -m 0755 "$RUNNER_TEMP/godot/Godot_v${TAG}_linux.x86_64" /usr/local/bin/godot
godot --headless --version

if [ "${1:-}" = "--templates" ]; then
  fetch "$TEMPLATES"; verify "$TEMPLATES"
  dest="$HOME/.local/share/godot/export_templates/${VERSION}.stable"
  mkdir -p "$dest"
  unzip -qo "$CACHE/$TEMPLATES" -d "$RUNNER_TEMP/tpl"
  mv "$RUNNER_TEMP"/tpl/templates/* "$dest/"
  echo "Templates: $(cat "$dest/version.txt")"
fi
