#!/usr/bin/env bash
# Builds what Debian and Ubuntu do not package (or package too old) from upstream
# sources, into /usr/local:
#
#   lib/build-from-source.sh hyprland     Hyprland 0.57.2 + the hyprwm libraries, hypridle,
#                                         hyprlock, hyprsunset, hyprpicker, the portal
#   lib/build-from-source.sh quickshell   Quickshell 0.3.2
#   lib/build-from-source.sh awww         awww (wallpaper daemon), with cargo
#
# The versions are the ones this setup is tested with on Arch. Sources and build
# trees go to ~/.cache/hyprland-latto-build (BUILD_DIR); it can be deleted afterwards.
# Expect 15 to 40 minutes for Hyprland on a laptop. Kali rolling and Debian
# testing package Hyprland 0.57 and Quickshell 0.3 themselves: install.sh then
# uses apt and never calls this script for them (awww is still built there).
set -euo pipefail

BUILD_DIR=${BUILD_DIR:-$HOME/.cache/hyprland-latto-build}
PREFIX=${PREFIX:-/usr/local}
JOBS=${JOBS:-$(nproc)}
SUDO=${SUDO-sudo}
[ "$(id -u)" = 0 ] && SUDO=

# name  repository  tag  build system
HYPR_STACK=(
  "wayland-protocols   https://gitlab.freedesktop.org/wayland/wayland-protocols 1.50 meson_notests"
  "hyprwayland-scanner https://github.com/hyprwm/hyprwayland-scanner v0.4.5 cmake"
  "hyprutils           https://github.com/hyprwm/hyprutils           v0.14.4 cmake"
  "hyprlang            https://github.com/hyprwm/hyprlang            v0.6.8 cmake"
  "hyprcursor          https://github.com/hyprwm/hyprcursor          v0.1.14 cmake"
  "hyprgraphics        https://github.com/hyprwm/hyprgraphics        v0.7.0 cmake"
  "hyprwire            https://github.com/hyprwm/hyprwire            v0.3.1 cmake"
  "aquamarine          https://github.com/hyprwm/aquamarine          v0.16.0 cmake"
  "hyprland-protocols  https://github.com/hyprwm/hyprland-protocols  v0.8.0 meson"
  "Hyprland            https://github.com/hyprwm/Hyprland            v0.57.2 cmake"
  "hyprsunset          https://github.com/hyprwm/hyprsunset          v0.4.0 cmake"
  "hypridle            https://github.com/hyprwm/hypridle            v0.1.8 cmake"
  "hyprlock            https://github.com/hyprwm/hyprlock            v0.9.7 cmake"
  "hyprpicker          https://github.com/hyprwm/hyprpicker          v0.4.8 cmake"
  "xdg-desktop-portal-hyprland https://github.com/hyprwm/xdg-desktop-portal-hyprland v1.5.0 cmake"
)

APT_HYPRLAND=(
  build-essential cmake ninja-build meson pkg-config git ca-certificates
  wayland-protocols libwayland-dev libwayland-bin libpixman-1-dev libdrm-dev libinput-dev libudev-dev
  libseat-dev libdisplay-info-dev libgbm-dev libegl-dev libgles-dev libgl-dev libopengl-dev hwdata
  libcairo2-dev libpango1.0-dev librsvg2-dev libzip-dev libtomlplusplus-dev libjpeg-dev libjxl-dev
  libwebp-dev libpng-dev libmagic-dev libffi-dev libpugixml-dev libxkbcommon-dev libxcursor-dev
  libre2-dev libmuparser-dev liblua5.4-dev libsdbus-c++-dev glslang-dev glslang-tools liblcms2-dev
  libcanberra-dev libei-dev libeis-dev uuid-dev libglib2.0-dev libreadline-dev libsystemd-dev
  libxcb1-dev libxcb-errors-dev libxcb-icccm4-dev libxcb-composite0-dev libxcb-res0-dev
  libxcb-xfixes0-dev libxcb-render-util0-dev libxcb-image0-dev libxcb-keysyms1-dev libx11-xcb-dev
  libxrender-dev libxcomposite-dev libxfixes-dev libx11-dev xwayland
  libpam0g-dev libpipewire-0.3-dev qt6-base-dev libgbm-dev libspa-0.2-dev
)
APT_QUICKSHELL=(
  build-essential cmake ninja-build pkg-config git ca-certificates
  qt6-base-dev qt6-base-private-dev qt6-declarative-dev qt6-declarative-private-dev
  qt6-wayland-dev qt6-wayland-private-dev qt6-svg-dev qt6-shadertools-dev qml6-module-qtquick-controls
  qml6-module-qtquick-layouts qml6-module-qtquick-shapes qml6-module-qtquick-effects qml6-module-qt5compat-graphicaleffects
  qml6-module-qtquick-window qml6-module-qtqml-workerscript qml6-module-qtquick-templates
  spirv-tools libcli11-dev libjemalloc-dev libpipewire-0.3-dev libpam0g-dev libdrm-dev libgbm-dev
  libpolkit-gobject-1-dev libpolkit-agent-1-dev libglib2.0-dev libwayland-dev wayland-protocols
  libxcb1-dev libegl-dev
)
# awww-daemon generates its Wayland code from wayland.xml (libwayland-dev) and
# wayland-protocols; Kali has neither by default.
APT_AWWW=(build-essential pkg-config git ca-certificates curl cargo rustc liblz4-dev libdav1d-dev libwayland-dev wayland-protocols)

say() { printf '         %s\n' "$*"; }

apt_install() {
  local missing=() p
  for p in "$@"; do dpkg -s "$p" >/dev/null 2>&1 || missing+=("$p"); done
  [ ${#missing[@]} -eq 0 ] && return
  # Packages a release does not have are skipped instead of failing everything.
  local available=()
  for p in "${missing[@]}"; do
    if apt-cache policy "$p" 2>/dev/null | awk '/Candidate:/ {print $2; exit}' | grep -qv '^(none)$'; then available+=("$p"); else say "not in this release, skipped: $p"; fi
  done
  [ ${#available[@]} -eq 0 ] || $SUDO apt-get install -y --no-install-recommends "${available[@]}"
}

fetch() {  # fetch NAME URL TAG -> prints the source folder
  local name=$1 url=$2 tag=$3 dir="$BUILD_DIR/$1-$3"
  if [ ! -d "$dir/.git" ]; then
    rm -rf "$dir"
    git clone --quiet --depth 1 --branch "$tag" --recurse-submodules --shallow-submodules "$url" "$dir" >&2
  fi
  printf '%s\n' "$dir"
}

build_cmake() {
  local dir=$1
  cmake -S "$dir" -B "$dir/build" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$PREFIX" \
    -DCMAKE_PREFIX_PATH="$PREFIX" -Wno-dev >/dev/null
  cmake --build "$dir/build" -j "$JOBS"
  $SUDO cmake --install "$dir/build" >/dev/null
}

build_meson() {
  local dir=$1
  meson setup "$dir/build" "$dir" --prefix="$PREFIX" --buildtype=release >/dev/null
  meson compile -C "$dir/build"
  $SUDO meson install -C "$dir/build" >/dev/null
}

# wayland-protocols' tests need a newer wayland-scanner than Ubuntu 26.04 has.
build_meson_notests() {
  local dir=$1
  meson setup "$dir/build" "$dir" --prefix="$PREFIX" --buildtype=release -Dtests=false >/dev/null
  meson compile -C "$dir/build"
  $SUDO meson install -C "$dir/build" >/dev/null
}

build_hyprland() {
  apt_install "${APT_HYPRLAND[@]}"
  # Hyprland 0.57 and hyprwire use C++23 library features that need GCC 15
  # (Ubuntu 26.04 and Kali rolling have 15 or 16; Debian 13 stops at GCC 14).
  # The default g++ is used when it is new enough, else g++-15 if the release has it.
  local gxx=g++ v
  v=$(g++ -dumpversion 2>/dev/null | cut -d. -f1)
  if [ "${v:-0}" -lt 15 ]; then
    apt_install g++-15 2>/dev/null || true
    command -v g++-15 >/dev/null && gxx=g++-15
    v=$($gxx -dumpversion | cut -d. -f1)
  fi
  if [ "$v" -lt 15 ]; then
    say "GCC $v is too old to build Hyprland 0.57 (GCC 15 needed)."
    say "On Debian 13, switch to Debian testing, or use Kali rolling / Ubuntu 26.04+ / Fedora / Arch."
    exit 3
  fi
  export CXX=$gxx CC=${gxx/g++/gcc}
  mkdir -p "$BUILD_DIR"
  export PKG_CONFIG_PATH="$PREFIX/lib/pkgconfig:$PREFIX/lib/x86_64-linux-gnu/pkgconfig:$PREFIX/share/pkgconfig:${PKG_CONFIG_PATH:-}"
  local entry name url tag sys dir
  for entry in "${HYPR_STACK[@]}"; do
    read -r name url tag sys <<<"$entry"
    say "building $name $tag"
    dir=$(fetch "$name" "$url" "$tag")
    "build_$sys" "$dir"
    $SUDO ldconfig
  done
  # Display managers look for sessions in /usr/share/wayland-sessions.
  if [ -f "$PREFIX/share/wayland-sessions/hyprland.desktop" ] && [ ! -e /usr/share/wayland-sessions/hyprland.desktop ]; then
    $SUDO mkdir -p /usr/share/wayland-sessions
    $SUDO ln -s "$PREFIX/share/wayland-sessions/hyprland.desktop" /usr/share/wayland-sessions/hyprland.desktop
  fi
}

build_quickshell() {
  apt_install "${APT_QUICKSHELL[@]}"
  apt_install meson
  mkdir -p "$BUILD_DIR"
  local dir
  # Quickshell 0.3.2 needs protocols newer than Debian 13's wayland-protocols.
  if ! pkg-config --atleast-version=1.45 wayland-protocols 2>/dev/null; then
    say "building wayland-protocols 1.50"
    dir=$(fetch wayland-protocols https://gitlab.freedesktop.org/wayland/wayland-protocols 1.50)
    build_meson_notests "$dir"
  fi
  export PKG_CONFIG_PATH="$PREFIX/share/pkgconfig:${PKG_CONFIG_PATH:-}"
  say "building quickshell v0.3.2"
  dir=$(fetch quickshell https://github.com/quickshell-mirror/quickshell v0.3.2)
  cmake -S "$dir" -B "$dir/build" -G Ninja -DCMAKE_BUILD_TYPE=RelWithDebInfo -DCMAKE_INSTALL_PREFIX="$PREFIX" \
    -DDISTRIBUTOR="hyprland-latto installer" -DCRASH_HANDLER=OFF -DUSE_JEMALLOC=ON -Wno-dev >/dev/null
  cmake --build "$dir/build" -j "$JOBS"
  $SUDO cmake --install "$dir/build" >/dev/null
}

# awww needs Rust 1.89+; when the distribution's is older (Debian 13 has 1.85), a
# private toolchain is fetched with rustup into ~/.cargo, used only for this build.
ensure_rust() {
  local need=89 v
  if command -v dnf >/dev/null; then $SUDO dnf install -y cargo rust lz4-devel libdav1d-devel wayland-devel wayland-protocols-devel git gcc pkgconf-pkg-config >/dev/null
  else apt_install "${APT_AWWW[@]}"; fi
  v=$(rustc --version 2>/dev/null | grep -oE '^rustc 1\.[0-9]+' | cut -d. -f2)
  if [ -z "$v" ] || [ "$v" -lt "$need" ]; then
    if [ ! -x "$HOME/.cargo/bin/cargo" ]; then
      say "Rust ${v:+1.$v }is too old for awww: installing a private Rust toolchain (rustup, ~/.cargo)"
      curl -fsSL https://sh.rustup.rs | sh -s -- -y --profile minimal --no-modify-path >/dev/null
    fi
    export PATH="$HOME/.cargo/bin:$PATH"
  fi
}

build_awww() {
  ensure_rust
  mkdir -p "$BUILD_DIR"
  local dir
  say "building awww v0.12.1"
  dir=$(fetch awww https://codeberg.org/LGFae/awww v0.12.1)
  (cd "$dir" && cargo build --release --locked)
  $SUDO install -Dm755 "$dir/target/release/awww" "$dir/target/release/awww-daemon" -t "$PREFIX/bin"
}

case ${1:-} in
  hyprland) build_hyprland ;;
  quickshell) build_quickshell ;;
  awww) build_awww ;;
  *) sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;;
esac
