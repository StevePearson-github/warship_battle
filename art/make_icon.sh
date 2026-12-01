#!/bin/sh
# Regenerate the Windows .exe icon (game/icon.ico) from the source art (game/icon.svg).
# The macOS .icns and Android icons are derived from icon.svg by Godot at export time.
# Requires ImageMagick (magick) with an SVG delegate (librsvg).
set -e
cd "$(dirname "$0")/.."
magick -background none game/icon.svg -define icon:auto-resize=256,128,64,48,32,16 game/icon.ico
echo "wrote game/icon.ico"
