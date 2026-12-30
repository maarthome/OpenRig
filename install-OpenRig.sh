#!/bin/bash
# Install the OpenRig build on this Pi 5. Builds nothing;
# run build-OpenRig.sh first. OpenRig is a full-screen app, not a plugin,
# so there is no deploy script for the other devices.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "$0")" && pwd)"
BINARY="$REPO_DIR/target/release/pedalboard"
DEST="$HOME/.local/bin/openrig"

usage() {
    cat <<EOF
Usage: ./install-OpenRig.sh

  (no options)  install the build on this Pi 5
  -?, --help    show this help

Paths on the dev Pi 5:
  program                           $DEST
  presets, setlists, NAM models     ~/.local/share/pedalboard (not touched)
  LV2 plugins                       ~/.lv2 and the system folders (not touched)
EOF
}

case "${1:-}" in
    "") ;;
    -\?|-h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
esac

[ -x "$BINARY" ] || { echo "Nothing built yet, run ./build-OpenRig.sh first" >&2; exit 1; }

echo "Installing OpenRig as $DEST"
install -D -m 755 "$BINARY" "$DEST"
echo "Done"
