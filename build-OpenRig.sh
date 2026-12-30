#!/bin/bash
# Build OpenRig on the dev Pi 5 (full screen "kms" version). Builds only;
# install-OpenRig.sh installs, start-openrig.sh runs it from this checkout.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "$0")" && pwd)"
JOBS="${JOBS:-4}"
FEATURES="kms"
USE_SWAP=0
SWAPFILE=/swapfile-build
PACKAGES=(build-essential cmake pkg-config libjack-jackd2-dev liblilv-dev
    lv2-dev libasound2-dev libfontconfig1-dev libxkbcommon-dev
    libinput-dev libgbm-dev libegl-dev libudev-dev)

usage() {
    cat <<EOF
Usage: [JOBS=n] ./build-OpenRig.sh [options]

  (no options)  build the full-screen version for the Pi 5
  --swap        add 8 GB temporary swap while building (uses sudo),
                for a Pi with 4 GB memory
  --gpio        also build footswitch / encoder support
  -?, --help    show this help

  JOBS=n        parallel compile jobs (default 4)

Result: $REPO_DIR/target/release/pedalboard
EOF
}

for arg in "$@"; do
    case "$arg" in
        --swap) USE_SWAP=1 ;;
        --gpio) FEATURES="kms,gpio" ;;
        -\?|-h|--help) usage; exit 0 ;;
        *) echo "Unknown option: $arg" >&2; usage >&2; exit 2 ;;
    esac
done

step() { printf '\n[%s/5] %s\n' "$1" "$2"; }

SWAP_ADDED=0
cleanup() {
    if [ "$SWAP_ADDED" = 1 ]; then
        echo "Removing the temporary swap"
        sudo swapoff "$SWAPFILE" 2>/dev/null || true
        sudo rm -f "$SWAPFILE"
    fi
}
trap cleanup EXIT

cd "$REPO_DIR"
[ -f "$HOME/.cargo/env" ] && . "$HOME/.cargo/env"

step 1 "Checking system packages"
missing=()
for p in "${PACKAGES[@]}"; do
    dpkg-query -W -f='${Status}' "$p" 2>/dev/null | grep -q 'ok installed' || missing+=("$p")
done
if [ "${#missing[@]}" -gt 0 ]; then
    echo "Installing: ${missing[*]}"
    sudo apt-get install -y "${missing[@]}"
fi

step 2 "Checking the Rust version"
command -v cargo >/dev/null || { echo "Rust is not installed, see https://rustup.rs" >&2; exit 1; }
need="$(sed -n 's/^rust-version *= *"\(.*\)"/\1/p' Cargo.toml | head -1)"
rust_ok() {
    local have
    have="$(rustc --version | awk '{print $2}')"
    echo "Have Rust $have, need $need or newer"
    [ "$(printf '%s\n%s\n' "$need" "$have" | sort -V | head -1)" = "$need" ]
}
if ! rust_ok; then
    command -v rustup >/dev/null || { echo "Rust is too old and rustup is not installed" >&2; exit 1; }
    rustup update stable
    rust_ok || { echo "Rust is still too old; try: rustup default stable" >&2; exit 1; }
fi

step 3 "Fetching submodules"
git submodule update --init --recursive

step 4 "Checking memory"
if [ "$USE_SWAP" = 1 ]; then
    if swapon --show=NAME --noheadings | grep -qx "$SWAPFILE"; then
        echo "$SWAPFILE is already active, leaving it as it is"
    elif [ -e "$SWAPFILE" ]; then
        echo "Switching on the existing $SWAPFILE"
        sudo swapon "$SWAPFILE"
    else
        echo "Adding 8 GB temporary swap"
        SWAP_ADDED=1
        sudo fallocate -l 8G "$SWAPFILE"
        sudo chmod 600 "$SWAPFILE"
        sudo mkswap "$SWAPFILE" >/dev/null
        sudo swapon "$SWAPFILE"
    fi
fi
total_mb="$(awk '/^(MemTotal|SwapTotal):/ {s += $2} END {print int(s / 1024)}' /proc/meminfo)"
echo "Memory and swap together: ${total_mb} MB"
if [ "$total_mb" -lt 12000 ]; then
    echo "The last step needs about 10 GB; use --swap."
fi

step 5 "Compiling with $JOBS jobs (features: $FEATURES)"
echo "The last step, pedalboard itself, can stand still for a long time. That is normal."
# Same as the official Pi image: LTO costs build time and gains nothing
CARGO_PROFILE_RELEASE_LTO=off cargo build --release --features "$FEATURES" -j "$JOBS"

echo
echo "Done: $REPO_DIR/target/release/pedalboard"
