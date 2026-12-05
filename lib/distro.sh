#!/usr/bin/env bash
# Which Linux this is, and how to install packages on it. Sourced by install.sh
# after lib/common.sh and lib/packages.sh.
#
#   DISTRO_FAMILY  arch | fedora | debian | nixos
#   DISTRO_NAME    pretty name from /etc/os-release
#   IS_OMARCHY     1 on Omarchy (Arch with the Omarchy desktop)
#   IS_KALI        1 on Kali Linux (Debian testing based: the debian family)

detect_distro() {
  local id="" like="" pretty=""
  if [ -r /etc/os-release ]; then
    # shellcheck disable=SC1091
    id=$(. /etc/os-release && echo "${ID:-}")
    like=$(. /etc/os-release && echo "${ID_LIKE:-}")
    pretty=$(. /etc/os-release && echo "${PRETTY_NAME:-$ID}")
  fi
  DISTRO_NAME=${pretty:-unknown}
  IS_OMARCHY=0 IS_KALI=0
  [ "$id" = kali ] && IS_KALI=1
  case " $id $like " in
    *" nixos "*) DISTRO_FAMILY=nixos ;;
    *" arch "*|*" archlinux "*|*" endeavouros "*|*" manjaro "*|*" cachyos "*|*" garuda "*) DISTRO_FAMILY=arch ;;
    *" fedora "*|*" nobara "*|*" ultramarine "*) DISTRO_FAMILY=fedora ;;
    *" debian "*|*" kali "*|*" ubuntu "*|*" linuxmint "*|*" pop "*|*" elementary "*|*" zorin "*) DISTRO_FAMILY=debian ;;
    *) DISTRO_FAMILY=unknown ;;
  esac
  [ -f /etc/NIXOS ] && DISTRO_FAMILY=nixos
  if [ "$DISTRO_FAMILY" = arch ] && { [ -d /usr/share/omarchy ] || [ -d "$HOME/.local/share/omarchy" ] || command -v omarchy >/dev/null 2>&1; }; then
    IS_OMARCHY=1
    DISTRO_NAME="Omarchy ($DISTRO_NAME)"
  fi
}

# --- package manager per family ----------------------------------------------

pkg_installed() {
  case $DISTRO_FAMILY in
    arch) pacman -Qq "$1" >/dev/null 2>&1 ;;
    fedora) rpm -q --whatprovides "$1" >/dev/null 2>&1 ;;
    debian) dpkg-query -W -f='${Status}' "$1" 2>/dev/null | grep -q 'install ok installed' ;;
    *) return 1 ;;
  esac
}

pkg_available() {
  case $DISTRO_FAMILY in
    arch) pacman -Si "$1" >/dev/null 2>&1 || { command -v yay >/dev/null && yay -Si "$1" >/dev/null 2>&1; } ;;
    fedora) dnf -q repoquery --available "$1" 2>/dev/null | grep -q . ;;
    # apt-cache show also succeeds for names that are only referenced (Kali and
    # Debian testing: policykit-1-gnome, network-manager-gnome); a real
    # candidate is needed.
    debian) apt-cache policy "$1" 2>/dev/null | awk '/Candidate:/ {print $2; exit}' | grep -qv '^(none)$' ;;
    *) return 1 ;;
  esac
}

pkg_install() {
  [ $# -gt 0 ] || return 0
  case $DISTRO_FAMILY in
    arch) run yay -S --needed --noconfirm "$@" ;;
    fedora) run sudo dnf install -y --skip-unavailable "$@" ;;
    debian) run sudo env DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends "$@" ;;
  esac
}

# Extra repositories, before anything is installed.
prepare_repos() {
  case $DISTRO_FAMILY in
    fedora)
      run sudo dnf install -y dnf-plugins-core
      # Hyprland 0.57 and its tools, and Quickshell, are not in Fedora itself.
      run sudo dnf copr enable -y sdegler/hyprland
      run sudo dnf copr enable -y errornointernet/quickshell
      ;;
    debian)
      run sudo apt-get update
      ;;
  esac
}

# resolve_packages: turns the table column for this distribution into
#   RESOLVED_PKGS   packages to install with the package manager
#   RESOLVED_EXTRAS installers to run (from "@name" entries)
# An "a,b" entry takes the first alternative the distribution has.
resolve_packages() {
  RESOLVED_PKGS=() RESOLVED_EXTRAS=()
  local entry alt picked
  while IFS= read -r entry; do
    [ -n "$entry" ] || continue
    picked=""
    IFS=',' read -ra alts <<<"$entry"
    for alt in "${alts[@]}"; do
      if [ "$alt" = - ]; then picked=-; break; fi
      if [[ $alt == @* ]]; then picked=$alt; break; fi
      if pkg_installed "$alt" || pkg_available "$alt"; then picked=$alt; break; fi
    done
    if [ -z "$picked" ]; then
      warn "no package for $entry on $DISTRO_NAME, skipped"
    elif [[ $picked == @* ]]; then
      [[ " ${RESOLVED_EXTRAS[*]} " == *" ${picked#@} "* ]] || RESOLVED_EXTRAS+=("${picked#@}")
    elif [ "$picked" != - ]; then
      RESOLVED_PKGS+=("$picked")
    fi
  done < <(packages_for "$DISTRO_FAMILY")
}

# --- installers for what a distribution lacks ---------------------------------

LOCAL_BIN="$HOME/.local/bin"
LOCAL_ICONS="$HOME/.local/share/icons"
LOCAL_FONTS="$HOME/.local/share/fonts"

has_cmd() { command -v "$1" >/dev/null 2>&1 || [ -x "$LOCAL_BIN/$1" ] || [ -x "/usr/local/bin/$1" ]; }

# apt_candidate_at_least PKG VERSION: apt would install PKG at VERSION or newer.
# Kali rolling and Debian testing/sid package Hyprland 0.57 and Quickshell 0.3,
# so nothing has to be built there; Debian 13 and Ubuntu do not.
apt_candidate_at_least() {
  [ "$DISTRO_FAMILY" = debian ] || return 1
  local v
  v=$(apt-cache policy "$1" 2>/dev/null | awk '/Candidate:/ {print $2; exit}')
  [ -n "$v" ] && [ "$v" != "(none)" ] && dpkg --compare-versions "$v" ge "$2"
}

github_latest() {  # github_latest owner/repo -> tag of the latest release
  curl -fsSL "https://api.github.com/repos/$1/releases/latest" | sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p' | head -1
}

install_extra_hyprland() {
  if has_cmd Hyprland && [ "$(Hyprland --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+' | head -1 | cut -d. -f2)" -ge 55 ] 2>/dev/null; then
    ok "Hyprland $(Hyprland --version | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1) already installed"
    return
  fi
  if apt_candidate_at_least hyprland 0.55; then
    info "Hyprland 0.55+ is packaged here: installing it with apt, no build needed"
    local p pkgs=()
    for p in hyprland xdg-desktop-portal-hyprland hypridle hyprlock hyprsunset hyprpicker xwayland; do
      pkg_available "$p" && pkgs+=("$p")
    done
    pkg_install "${pkgs[@]}"
    return
  fi
  warn "Hyprland 0.55 or newer is not packaged here: it is built from source (15 to 40 minutes)"
  confirm "Build Hyprland 0.57.2 and its tools now?" y || { warn "skipped: this desktop needs Hyprland 0.55+"; return; }
  local rc=0
  run bash "$DOTFILES_DIR/lib/build-from-source.sh" hyprland || rc=$?
  if [ "$rc" = 3 ]; then
    warn "this release's compiler is too old for Hyprland 0.57 (see above); the rest is installed"
  elif [ "$rc" != 0 ]; then
    warn "the Hyprland build failed; the log is above, sources in ~/.cache/hyprland-latto-build"
  fi
}

install_extra_quickshell() {
  has_cmd qs && { ok "quickshell already installed"; return; }
  if apt_candidate_at_least quickshell 0.3; then
    info "Quickshell 0.3+ is packaged here: installing it with apt"
    pkg_install quickshell
    return
  fi
  info "Quickshell is not packaged here: building it from source (about 5 minutes)"
  run bash "$DOTFILES_DIR/lib/build-from-source.sh" quickshell
}

install_extra_awww() {
  has_cmd awww && return
  if pkg_available awww; then pkg_install awww; return; fi
  info "awww (wallpapers) is not packaged here: building it with cargo"
  run bash "$DOTFILES_DIR/lib/build-from-source.sh" awww
}

# Python tools: pip for the user, outside the system's packages.
pip_user() {
  local py=python3
  run "$py" -m pip install --user --upgrade --break-system-packages "$@" 2>/dev/null \
    || run "$py" -m pip install --user --upgrade "$@"
}
install_extra_pywal() { python3 -c 'import pywal' 2>/dev/null || pip_user pywal; }
install_extra_pyprland() { has_cmd pypr || pip_user pyprland; }

install_extra_whitesur() {
  [ -d "$LOCAL_ICONS/WhiteSur-dark" ] || [ -d /usr/share/icons/WhiteSur-dark ] && return
  local tmp; tmp=$(mktemp -d)
  run git clone --depth 1 https://github.com/vinceliuice/WhiteSur-icon-theme "$tmp/whitesur"
  run mkdir -p "$LOCAL_ICONS"
  run bash "$tmp/whitesur/install.sh" -d "$LOCAL_ICONS"
  rm -rf "$tmp"
}

install_extra_bibata() {
  [ -d "$LOCAL_ICONS/Bibata-Modern-Ice" ] || [ -d /usr/share/icons/Bibata-Modern-Ice ] && return
  local tmp tag; tmp=$(mktemp -d)
  tag=$(github_latest ful1e5/Bibata_Cursor); tag=${tag:-v2.0.7}
  run curl -fsSL -o "$tmp/bibata.tar.xz" "https://github.com/ful1e5/Bibata_Cursor/releases/download/$tag/Bibata-Modern-Ice.tar.xz"
  run mkdir -p "$LOCAL_ICONS"
  run tar -xJf "$tmp/bibata.tar.xz" -C "$LOCAL_ICONS"
  rm -rf "$tmp"
}

install_extra_nerdfont() {
  fc-list 2>/dev/null | grep -qi 'JetBrainsMono Nerd Font' && return
  local tmp; tmp=$(mktemp -d)
  run curl -fsSL -o "$tmp/jbm.tar.xz" https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.tar.xz
  run mkdir -p "$LOCAL_FONTS/JetBrainsMonoNerd"
  run tar -xJf "$tmp/jbm.tar.xz" -C "$LOCAL_FONTS/JetBrainsMonoNerd"
  run fc-cache -f "$LOCAL_FONTS"
  rm -rf "$tmp"
}

install_extra_yazi() {
  has_cmd yazi && return
  local tmp; tmp=$(mktemp -d)
  run curl -fsSL -o "$tmp/yazi.zip" https://github.com/sxyazi/yazi/releases/latest/download/yazi-x86_64-unknown-linux-gnu.zip
  run unzip -q "$tmp/yazi.zip" -d "$tmp"
  run install -Dm755 "$tmp"/yazi-x86_64-unknown-linux-gnu/yazi "$tmp"/yazi-x86_64-unknown-linux-gnu/ya -t "$LOCAL_BIN"
  rm -rf "$tmp"
}

install_extra_starship() {
  has_cmd starship && return
  local tmp tag; tmp=$(mktemp -d)
  tag=$(github_latest starship/starship); tag=${tag:-v1.24.1}
  run curl -fsSL -o "$tmp/starship.tar.gz" "https://github.com/starship/starship/releases/download/$tag/starship-x86_64-unknown-linux-gnu.tar.gz"
  run tar -xzf "$tmp/starship.tar.gz" -C "$tmp"
  run install -Dm755 "$tmp/starship" -t "$LOCAL_BIN"
  rm -rf "$tmp"
}

install_extra_lazydocker() {
  has_cmd lazydocker && return
  local tmp tag; tmp=$(mktemp -d)
  tag=$(github_latest jesseduffield/lazydocker); tag=${tag:-v0.25.2}
  run curl -fsSL -o "$tmp/ld.tar.gz" "https://github.com/jesseduffield/lazydocker/releases/download/$tag/lazydocker_${tag#v}_Linux_x86_64.tar.gz"
  run tar -xzf "$tmp/ld.tar.gz" -C "$tmp" lazydocker
  run install -Dm755 "$tmp/lazydocker" -t "$LOCAL_BIN"
  rm -rf "$tmp"
}

# --- NixOS --------------------------------------------------------------------

# Writes a NixOS module with every package of the table, and offers to import it
# into /etc/nixos/configuration.nix and rebuild. Packages are never installed
# imperatively on NixOS.
nixos_setup() {
  local module="$HOME/.config/hyprland-latto/latto.nix" attrs
  attrs=$(packages_for nixos | tr ',' '\n' | grep -vE '^[@-]' | awk '!seen[$0]++' | sed 's/^/    /')
  run mkdir -p "$(dirname "$module")"
  if [ "$DRY_RUN" = 1 ]; then
    info "would write $module"
  else
    cat > "$module" <<EOF
# Generated by hyprland-latto's install.sh. Import it from configuration.nix:
#   imports = [ /home/$USER/.config/hyprland-latto/latto.nix ];
{ pkgs, ... }:
{
  programs.hyprland.enable = true;
  programs.hyprland.xwayland.enable = true;
  services.upower.enable = true;
  services.power-profiles-daemon.enable = true;
  hardware.bluetooth.enable = true;
  networking.networkmanager.enable = true;
  security.polkit.enable = true;
  services.pipewire = { enable = true; pulse.enable = true; wireplumber.enable = true; };
  i18n.supportedLocales = [ "en_US.UTF-8/UTF-8" "fr_FR.UTF-8/UTF-8" ];
  fonts.packages = with pkgs; [ jetbrains-mono nerd-fonts.jetbrains-mono noto-fonts noto-fonts-color-emoji adwaita-fonts ];
  environment.systemPackages = with pkgs; [
$attrs
  ];
}
EOF
    ok "NixOS module: $module"
  fi
  local conf=/etc/nixos/configuration.nix
  if [ -f "$conf" ] && ! grep -q 'hyprland-latto/latto.nix' "$conf"; then
    para "Add this module to $conf and rebuild now?"
    if confirm "sudo nixos-rebuild switch (adds the import line first)" y; then
      run sudo cp "$conf" "$conf.bak-latto-$(date +%s)"
      run sudo sed -i "0,/imports *= *\[/s##imports = [ $module#" "$conf"
      grep -q 'hyprland-latto/latto.nix' "$conf" 2>/dev/null || [ "$DRY_RUN" = 1 ] \
        || { warn "no imports = [ ... ] list found: add $module to your imports by hand"; return; }
      run sudo nixos-rebuild switch
    else
      info "Later: add $module to imports in $conf, then sudo nixos-rebuild switch"
    fi
  fi
}
