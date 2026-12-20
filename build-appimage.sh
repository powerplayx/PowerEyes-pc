#!/usr/bin/env bash
# Build dist/PowerEyes-<version>-x86_64.AppImage from source.
#
# Requirements:
#   - Free Pascal and a Lazarus installation that includes the GTK3 LCL units
#     (Lazarus 4.8 / FPC 3.2.4 is what this port is tested with).
#   - curl (or wget) for the AppImage build tools, plus ImageMagick's convert
#     only if packaging/linux/powereyes.png needs to be regenerated (it is
#     checked in, so normally it is not needed).
#
# Override LAZARUS_DIR to point at the folder containing lazbuild.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

# ------------------------------------------------------------------ version
BUILD_NUM="$(sed -n 's/.*"build"[[:space:]]*:[[:space:]]*\([0-9][0-9]*\).*/\1/p' version.json | head -n 1)"
BUILD_NUM="${BUILD_NUM:-0}"
TOTAL=$((90 + BUILD_NUM))
MAJOR=$((TOTAL / 100))
MINOR=$((TOTAL % 100))
if [ $((MINOR % 10)) -eq 0 ]; then
  VERSION="$MAJOR.$((MINOR / 10))"
else
  VERSION="$(printf '%d.%02d' "$MAJOR" "$MINOR")"
fi
APPIMAGE_NAME="PowerEyes-${VERSION}-x86_64.AppImage"

# ------------------------------------------------------------------- helpers
say() { printf '\033[1m==>\033[0m %s\n' "$*"; }
fail() { printf 'error: %s\n' "$*" >&2; exit 1; }

download() {
  local url="$1" dest="$2"
  say "Downloading $(basename "$dest")"
  if command -v curl >/dev/null 2>&1; then
    curl -L --fail --retry 3 -o "$dest" "$url"
  elif command -v wget >/dev/null 2>&1; then
    wget -O "$dest" "$url"
  else
    fail "curl or wget is required to download the AppImage build tools"
  fi
}

# ------------------------------------------------------------------- Lazarus
has_gtk3_units() {
  [ -f "$1/lcl/units/x86_64-linux/gtk3/interfaces.ppu" ] || \
  [ -f "$1/lcl/units/x86_64-linux/gtk3/gtk3ws.ppu" ]
}

if [ -z "${LAZARUS_DIR:-}" ]; then
  if command -v lazbuild >/dev/null 2>&1; then
    candidate="$(dirname "$(readlink -f "$(command -v lazbuild)")")"
    if has_gtk3_units "$candidate"; then LAZARUS_DIR="$candidate"; fi
  fi
fi
if [ -z "${LAZARUS_DIR:-}" ]; then
  for candidate in "$HOME/Lazarus" "/opt/lazarus" "/usr/lib/lazarus" \
                   "/usr/share/lazarus/4.8.0" "$ROOT/../Lazarus"; do
    if [ -x "$candidate/lazbuild" ] && has_gtk3_units "$candidate"; then
      LAZARUS_DIR="$candidate"
      break
    fi
  done
fi
[ -n "${LAZARUS_DIR:-}" ] || fail "Lazarus with GTK3 LCL units was not found. Set LAZARUS_DIR to the directory containing lazbuild."
LAZBUILD="$LAZARUS_DIR/lazbuild"
[ -x "$LAZBUILD" ] || fail "$LAZBUILD is not executable"
say "Using Lazarus at $LAZARUS_DIR"

# Keep lazbuild's per-user state inside the checkout.  This avoids touching a
# possibly read-only home directory and makes repeated builds self-contained.
LAZBUILD_HOME="$ROOT/.build/lazhome"
mkdir -p "$LAZBUILD_HOME"

say "Building the GTK3 GUI and headless CLI"
HOME="$LAZBUILD_HOME" "$LAZBUILD" --lazarusdir="$LAZARUS_DIR" --ws=gtk3 PowerEyes.linux.lpi
HOME="$LAZBUILD_HOME" "$LAZBUILD" --lazarusdir="$LAZARUS_DIR" --ws=gtk3 PowerEyesCli.linux.lpi
[ -x dist/PowerEyes ] || fail "Build did not produce dist/PowerEyes"
[ -x dist/PowerEyes-cli ] || fail "Build did not produce dist/PowerEyes-cli"

if command -v strip >/dev/null 2>&1; then
  strip -s dist/PowerEyes dist/PowerEyes-cli
fi
dist/PowerEyes-cli --version | head -n 1

# ------------------------------------------------------------------ AppImage tools
TOOLS="$ROOT/.build/tools"
mkdir -p "$TOOLS"

APPIMAGETOOL="${APPIMAGETOOL:-$TOOLS/appimagetool-x86_64.AppImage}"
LINUXDEPLOY="${LINUXDEPLOY:-$TOOLS/linuxdeploy-x86_64.AppImage}"
GTK_PLUGIN="$TOOLS/linuxdeploy-plugin-gtk.sh"

if [ ! -x "$APPIMAGETOOL" ]; then
  download "https://github.com/AppImage/AppImageKit/releases/download/continuous/appimagetool-x86_64.AppImage" "$APPIMAGETOOL"
  chmod +x "$APPIMAGETOOL"
fi
if [ ! -x "$LINUXDEPLOY" ]; then
  download "https://github.com/linuxdeploy/linuxdeploy/releases/download/continuous/linuxdeploy-x86_64.AppImage" "$LINUXDEPLOY"
  chmod +x "$LINUXDEPLOY"
fi
if [ ! -x "$GTK_PLUGIN" ]; then
  download "https://raw.githubusercontent.com/linuxdeploy/linuxdeploy-plugin-gtk/master/linuxdeploy-plugin-gtk.sh" "$GTK_PLUGIN"
  chmod +x "$GTK_PLUGIN"
fi

# ------------------------------------------------------------------- AppDir
APPDIR="$ROOT/build/appimage/AppDir"
rm -rf "$APPDIR"
mkdir -p "$APPDIR/usr/bin"
cp dist/PowerEyes dist/PowerEyes-cli "$APPDIR/usr/bin/"
chmod +x "$APPDIR/usr/bin/PowerEyes" "$APPDIR/usr/bin/PowerEyes-cli"

say "Deploying GTK3 and shared-library dependencies"
PATH="$TOOLS:$PATH" \
DEPLOY_GTK_VERSION=3 \
APPIMAGE_EXTRACT_AND_RUN=1 \
  "$LINUXDEPLOY" \
  --appdir="$APPDIR" \
  --executable="$ROOT/dist/PowerEyes" \
  --executable="$ROOT/dist/PowerEyes-cli" \
  --desktop-file="$ROOT/packaging/linux/powereyes.desktop" \
  --icon-file="$ROOT/packaging/linux/powereyes.png" \
  --icon-filename=powereyes \
  --plugin=gtk

# linuxdeploy already wrote its default wrapper; replace it with our launcher
# (which also routes --scan and friends to the headless executable).
if [ ! -e "$APPDIR/AppRun.wrapped" ]; then
  ln -s usr/bin/PowerEyes "$APPDIR/AppRun.wrapped"
fi
cp packaging/linux/AppRun "$APPDIR/AppRun"
chmod +x "$APPDIR/AppRun"

# Runtime data used by the Linux build.
mkdir -p "$APPDIR/usr/share/PowerEyes" \
         "$APPDIR/usr/share/doc/powereyes"
cp resources/vendor.tsv "$APPDIR/usr/share/PowerEyes/vendor.tsv"
cp README.md LICENSE NOTICE.md "$APPDIR/usr/share/doc/powereyes/"

# Optional bundled fallback fonts.  Pango uses the system fonts when these are
# absent; when present the AppImage looks the same on minimal installations.
FONT_DIR="$APPDIR/usr/share/fonts/truetype/powereyes"
FONT_FOUND=0
if command -v fc-match >/dev/null 2>&1; then
  mkdir -p "$FONT_DIR"
  while IFS= read -r pattern; do
    [ -n "$pattern" ] || continue
    font_file="$(fc-match -f '%{file}' "$pattern" 2>/dev/null || true)"
    if [ -n "$font_file" ] && [ -f "$font_file" ]; then
      cp "$font_file" "$FONT_DIR/"
      FONT_FOUND=1
    fi
  done <<'FONTS'
Noto Sans
Noto Sans:weight=bold
Noto Sans Symbols 2
DejaVu Sans Mono
DejaVu Sans Mono:weight=bold
FONTS
fi
if [ "$FONT_FOUND" -eq 1 ]; then
  LICDIR="$APPDIR/usr/share/doc/powereyes/font-licenses"
  mkdir -p "$LICDIR"
  for license in /usr/share/licenses/noto-fonts/LICENSE \
                 /usr/share/licenses/ttf-dejavu/LICENSE; do
    [ -f "$license" ] && cp "$license" "$LICDIR/$(basename "$(dirname "$license")")-LICENSE"
  done
fi

# ------------------------------------------------------------------- package
mkdir -p dist
OUTPUT="$ROOT/dist/$APPIMAGE_NAME"
rm -f "$OUTPUT"
say "Packaging $APPIMAGE_NAME"
ARCH=x86_64 APPIMAGE_EXTRACT_AND_RUN=1 \
  "$APPIMAGETOOL" --no-appstream "$APPDIR" "$OUTPUT"

say "Verifying the AppImage"
env -u DISPLAY APPIMAGE_EXTRACT_AND_RUN=1 "$OUTPUT" --version | head -n 1

say "Built $OUTPUT ($(du -h "$OUTPUT" | cut -f1))"
