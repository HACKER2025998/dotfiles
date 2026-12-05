#!/usr/bin/env bash
# Installs this Hyprland setup: the packages it needs, then the configs.
# Works on Arch / Omarchy / EndeavourOS / CachyOS, Fedora, Debian / Ubuntu / Mint
# / Pop!_OS / Kali, and NixOS. Your current configs are backed up first; restore.sh puts
# them back.
#
#   ./install.sh                 interactive install
#   ./install.sh --dry-run       show what would happen, change nothing
#   ./install.sh --yes           no questions, default answers
#   ./install.sh --skip-packages configs only
#   ./install.sh --with-zsh      also install .zshrc (oh-my-zsh, zoxide, fzf)
#   ./install.sh --with-kde-portal  KDE file dialogs in every app (about 50 KDE packages)

set -euo pipefail
source "$(dirname "$(readlink -f "$0")")/lib/common.sh"
source "$DOTFILES_DIR/lib/packages.sh"
source "$DOTFILES_DIR/lib/distro.sh"

SKIP_PACKAGES=0 WITH_ZSH=ask WITH_KDE_PORTAL=ask
for arg in "$@"; do
  case $arg in
    --dry-run) DRY_RUN=1 ;;
    --yes|-y) ASSUME_YES=1 ;;
    --skip-packages) SKIP_PACKAGES=1 ;;
    --with-zsh) WITH_ZSH=1 ;;
    --with-kde-portal) WITH_KDE_PORTAL=1 ;;
    -h|--help) sed -n '2,14p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) die "Unknown option: $arg (see --help)" ;;
  esac
done

# --- packages -----------------------------------------------------------------

ensure_yay() {
  command -v yay >/dev/null 2>&1 && return
  info "yay (the AUR helper) is not installed; installing it"
  local before=() tmp
  for p in git base-devel; do is_installed "$p" || before+=("$p"); done
  run sudo pacman -S --needed --noconfirm git base-devel
  tmp=$(mktemp -d)
  run git clone --depth 1 https://aur.archlinux.org/yay-bin.git "$tmp/yay-bin"
  if [ "$DRY_RUN" = 1 ]; then
    info "would run  makepkg -si (yay-bin)"
  else
    (cd "$tmp/yay-bin" && makepkg -si --noconfirm)
  fi
  rm -rf "$tmp"
  record_added yay-bin "${before[@]}"
}

# record_added PKG...: remembers packages this script installed, so restore.sh
# can offer to remove them. Packages you already had are never recorded.
record_added() {
  [ "$DRY_RUN" = 1 ] && return
  [ $# -gt 0 ] || return 0
  mkdir -p "$STATE_DIR"
  { cat "$ADDED_PACKAGES_FILE" 2>/dev/null || true; printf '%s\n' "$@"; } | sed '/^$/d' | sort -u > "$ADDED_PACKAGES_FILE.tmp"
  mv "$ADDED_PACKAGES_FILE.tmp" "$ADDED_PACKAGES_FILE"
}

install_packages() {
  local wanted=("$@") missing=() p
  for p in "${wanted[@]}"; do is_installed "$p" || missing+=("$p"); done
  if [ ${#missing[@]} -eq 0 ]; then
    ok "all ${#wanted[@]} packages already installed"
    return
  fi
  info "${#missing[@]} to install, $((${#wanted[@]} - ${#missing[@]})) already here"
  columns "${missing[@]}"
  run yay -S --needed --noconfirm "${missing[@]}"
  local added=()
  for p in "${missing[@]}"; do
    if [ "$DRY_RUN" = 1 ] || is_installed "$p"; then added+=("$p"); else warn "$p did not install"; fi
  done
  record_added "${added[@]}"
  if [ "$DRY_RUN" = 1 ]; then info "would install ${#added[@]} packages"; else ok "installed ${#added[@]} packages"; fi
}

# Fedora, Debian/Ubuntu: the distribution's packages from lib/packages.sh, then
# what it lacks, built or downloaded from upstream.
install_packages_other() {
  prepare_repos
  resolve_packages
  local missing=() p
  for p in "${RESOLVED_PKGS[@]}"; do pkg_installed "$p" || missing+=("$p"); done
  if [ ${#missing[@]} -eq 0 ]; then
    ok "all ${#RESOLVED_PKGS[@]} packages already installed"
  else
    info "${#missing[@]} to install, $((${#RESOLVED_PKGS[@]} - ${#missing[@]})) already here"
    columns "${missing[@]}"
    pkg_install "${missing[@]}"
  fi
  local extra
  for extra in "${RESOLVED_EXTRAS[@]}"; do
    if declare -F "install_extra_$extra" >/dev/null; then
      "install_extra_$extra" && ok "$extra" || warn "$extra could not be installed"
    fi
  done
}

# Services the bar and Settings talk to.
check_system_services() {
  [ "$DISTRO_FAMILY" = nixos ] && return
  local unit
  for unit in NetworkManager bluetooth upower; do
    systemctl list-unit-files "$unit.service" >/dev/null 2>&1 || continue
    systemctl is-enabled "$unit" >/dev/null 2>&1 && continue
    if confirm "Enable $unit (needed by the bar and Settings)?" y; then
      run sudo systemctl enable --now "$unit" && ok "$unit enabled"
    fi
  done
}

# After the copy: does Hyprland accept the config, and is every program the
# desktop starts on this machine?
verify_install() {
  [ "$DRY_RUN" = 1 ] && { info "would check the Hyprland config and the programs"; return; }
  local hyprland="" out
  hyprland=$(command -v Hyprland || command -v hyprland || true)
  if [ -n "$hyprland" ]; then
    out=$("$hyprland" --verify-config 2>&1 | tail -20 || true)
    if grep -q 'config ok' <<<"$out"; then ok "Hyprland config: ok"
    else warn "Hyprland reports config errors:"; printf '%s\n' "$out" | sed 's/^/           /'; fi
  else
    warn "Hyprland is not installed"
  fi
  local missing=() cmd
  for cmd in hyprctl qs awww awww-daemon hypridle hyprlock hyprsunset kitty jq pypr wl-paste cliphist grim slurp \
             nmcli brightnessctl wpctl python3 theme latto; do
    command -v "$cmd" >/dev/null 2>&1 || [ -x "$HOME/.local/bin/$cmd" ] || [ -x "/usr/local/bin/$cmd" ] || missing+=("$cmd")
  done
  if [ ${#missing[@]} -eq 0 ]; then ok "every program the desktop uses is here"
  else warn "missing: ${missing[*]}"; info "the desktop still starts; the parts that need these will not work"; fi
}

# --- configs ------------------------------------------------------------------

copy_configs() {
  local excludes=() pattern dir
  for pattern in "${SYNC_EXCLUDES[@]}"; do excludes+=(--exclude="$pattern"); done
  for dir in "${CONFIG_DIRS[@]}"; do
    [ -d "$DOTFILES_DIR/$dir" ] || { warn "$dir is missing from the repo, skipped"; continue; }
    run mkdir -p "$HOME/.config/$dir"
    # --delete removes files that are not in the repo, except the
    # machine-specific ones listed in SYNC_EXCLUDES.
    run rsync -a --delete "${excludes[@]}" "$DOTFILES_DIR/$dir/" "$HOME/.config/$dir/"
    ok "$dir"
  done
  local entry src dest
  for entry in "${CONFIG_FILES[@]}"; do
    src=${entry%%:*} dest=${entry#*:}
    [ -f "$DOTFILES_DIR/$src" ] || { warn "$src is missing from the repo, skipped"; continue; }
    run mkdir -p "$HOME/$(dirname "$dest")"
    run cp "$DOTFILES_DIR/$src" "$HOME/$dest"
    ok "$(basename "$dest")"
  done
  run find "$HOME/.config/hypr" "$HOME/.config/quickshell" "$HOME/.config/themes" -type f \( -name '*.sh' -o -name theme -o -name latto \) -exec chmod +x {} +
}

link_commands() {
  run mkdir -p "$HOME/.local/bin"
  run ln -sfn "$HOME/.config/themes/theme" "$HOME/.local/bin/theme"
  # The latto launcher finds its config through this marker file.
  if [ "$DRY_RUN" = 1 ]; then
    info "would mark ~/.config/quickshell/latto as latto's install"
  else
    printf '%s\n' "$HOME/.config/quickshell/latto/latto-island" > "$HOME/.config/quickshell/latto/.latto-install-source"
  fi
  run ln -sfn "$HOME/.config/quickshell/latto/latto-island/bin/latto" "$HOME/.local/bin/latto"
  ok "theme and latto commands in ~/.local/bin"
  case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) warn "~/.local/bin is not in your PATH; add it so 'theme' and 'latto' work in a terminal" ;; esac
}

# Apple-style icons (WhiteSur) and the Bibata Modern Ice cursor, for GTK, Qt and Hyprland.
apply_icons_and_cursor() {
  if [ "$DRY_RUN" = 1 ]; then
    info "would set WhiteSur-dark icons and the Bibata-Modern-Ice cursor"
    return
  fi
  if command -v gsettings >/dev/null 2>&1; then
    gsettings set org.gnome.desktop.interface icon-theme 'WhiteSur-dark' 2>/dev/null || true
    gsettings set org.gnome.desktop.interface cursor-theme 'Bibata-Modern-Ice' 2>/dev/null || true
    gsettings set org.gnome.desktop.interface cursor-size 24 2>/dev/null || true
  fi
  local kde="$HOME/.config/kdeglobals"
  touch "$kde"
  if grep -q '^\[Icons\]' "$kde"; then
    sed -i '/^\[Icons\]/,/^\[/{s/^Theme=.*/Theme=WhiteSur-dark/}' "$kde"
    grep -A1 '^\[Icons\]' "$kde" | grep -q '^Theme=' || sed -i 's/^\[Icons\]/[Icons]\nTheme=WhiteSur-dark/' "$kde"
  else
    printf '\n[Icons]\nTheme=WhiteSur-dark\n' >> "$kde"
  fi
  mkdir -p "$HOME/.local/share/icons/default"
  printf '[Icon Theme]\nName=Default\nInherits=Bibata-Modern-Ice\n' > "$HOME/.local/share/icons/default/index.theme"
  ok "WhiteSur-dark icons, Bibata-Modern-Ice cursor"
}

# tmux plugin manager (its plugins are not stored in the repo).
install_tpm() {
  [ -d "$HOME/.config/tmux/plugins/tpm" ] && return
  run git clone --depth 1 https://github.com/tmux-plugins/tpm "$HOME/.config/tmux/plugins/tpm"
  ok "tmux plugin manager (press prefix + I in tmux to fetch the plugins)"
}

make_folders() {
  run mkdir -p "$HOME/Pictures/Wallpapers" "$HOME/Pictures/wallpapers/Downloaded/walls" "$HOME/Pictures/Screenshots"
  ok "~/Pictures/Wallpapers (put wallpapers here) and ~/Pictures/Screenshots"
}

apply_theme() {
  local name=glass
  if [ -x "$HOME/.config/themes/theme" ] && [ -f "$HOME/.config/themes/current.json" ]; then
    name=$("$HOME/.config/themes/theme" current 2>/dev/null || echo glass)
  fi
  # The Wallpaper theme needs pywal colors, which only exist once a wallpaper was picked.
  [ "$name" = wallpaper ] && [ ! -f "$HOME/.cache/wal/colors.json" ] && name=glass
  if [ "$DRY_RUN" = 1 ]; then
    info "would apply the $name theme"
  else
    THEME_NO_REOPEN=1 "$HOME/.config/themes/theme" set "$name" >/dev/null
    ok "$name theme applied"
  fi
}

install_zsh() {
  case $DISTRO_FAMILY in
    arch) install_packages "${PACKAGES_ZSH[@]}" ;;
    fedora|debian) pkg_install zsh zoxide fzf lsd ;;
    nixos) info "NixOS: add zsh zoxide fzf lsd to environment.systemPackages" ;;
  esac
  if [ ! -d "$HOME/.oh-my-zsh" ]; then
    run git clone --depth 1 https://github.com/ohmyzsh/ohmyzsh.git "$HOME/.oh-my-zsh"
  fi
  local plugins="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}/plugins" name
  for name in zsh-autosuggestions zsh-syntax-highlighting; do
    [ -d "$plugins/$name" ] || run git clone --depth 1 "https://github.com/zsh-users/$name" "$plugins/$name"
  done
  run cp "$DOTFILES_DIR/.zshrc" "$HOME/.zshrc"
  ok ".zshrc installed (change your shell with: chsh -s /usr/bin/zsh)"
}

# --- main ---------------------------------------------------------------------

main() {
  [ "$EUID" -ne 0 ] || die "Run this as your normal user, not root. It asks for sudo when needed."
  detect_distro
  [ "$DISTRO_FAMILY" != unknown ] || die "Unsupported system ($DISTRO_NAME). Supported: Arch/Omarchy, Fedora, Debian/Ubuntu/Kali, NixOS."
  title "Hyprland dotfiles" "install"
  [ "$DRY_RUN" = 1 ] && { printf '\n'; warn "Dry run. Nothing will be changed."; }
  printf '\n'
  para "System: $DISTRO_NAME"
  [ "$IS_OMARCHY" = 1 ] && para "Omarchy: its Hyprland and shell configs are backed up, then replaced."
  para "Installs the packages this desktop needs, backs up your current"
  para "configs, then puts these in ~/.config (plus Dolphin's settings):"
  printf '\n'
  columns "${CONFIG_DIRS[@]}"
  printf '\n'
  para "Backups go to $BACKUP_ROOT. Run ./restore.sh to undo."
  confirm "Continue?" y || { info "Nothing changed."; exit 0; }

  if [ "$WITH_KDE_PORTAL" = ask ]; then
    confirm "Use KDE file dialogs everywhere (installs about 50 KDE packages)?" n && WITH_KDE_PORTAL=1 || WITH_KDE_PORTAL=0
  fi
  if [ "$WITH_ZSH" = ask ]; then
    confirm "Also install the zsh setup (.zshrc, oh-my-zsh, zoxide, fzf)? It replaces your .zshrc." n && WITH_ZSH=1 || WITH_ZSH=0
  fi

  if [ "$SKIP_PACKAGES" = 0 ]; then
    section "Packages ($DISTRO_FAMILY)"
    case $DISTRO_FAMILY in
      arch)
        ensure_yay
        install_packages "${PACKAGES_DESKTOP[@]}" "${PACKAGES_LOOK[@]}" "${PACKAGES_TOOLS[@]}" "${PACKAGES_APPS[@]}"
        [ "$WITH_KDE_PORTAL" = 1 ] && install_packages "${PACKAGES_KDE_PORTAL[@]}"
        ;;
      fedora|debian)
        install_packages_other
        ;;
      nixos)
        nixos_setup
        ;;
    esac
    check_system_services
  fi

  section "Backup"
  local backup
  backup=$(make_backup pre-install)
  if [ -z "$(original_backup)" ]; then
    # The first backup is the one restore.sh goes back to by default.
    [ "$DRY_RUN" = 1 ] || { mkdir -p "$STATE_DIR"; printf '%s\n' "$backup" > "$ORIGINAL_BACKUP_FILE"; }
    ok "your original configs: $backup"
  else
    ok "current configs: $backup"
  fi

  section "Configs"
  copy_configs
  link_commands
  make_folders
  install_tpm
  apply_icons_and_cursor
  [ "$WITH_ZSH" = 1 ] && install_zsh
  apply_theme

  section "Check"
  verify_install

  section "Done"
  if [ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ] && [ "$DRY_RUN" = 0 ]; then
    hyprctl reload >/dev/null 2>&1 && ok "Hyprland reloaded"
    "$HOME/.config/hypr/scripts/Refresh.sh" >/dev/null 2>&1 && ok "panels restarted"
  else
    info "Log out, pick Hyprland on the login screen, and log in."
    if [ "$DRY_RUN" = 0 ] && confirm "Reboot now?" n; then sudo systemctl reboot; fi
  fi
  printf '\n'
  para "Super+Ctrl+S  Settings (Wi-Fi, sound, battery, sleep, look, bar, keybinds, language…)"
  para "Super+F1      every keybind"
  para "Super+D       app launcher"
  para "Super+Shift+T themes"
  para "Super+W       wallpapers"
  para "Super+Shift+C center a window with a wide margin (again to restore)"
  printf '\n'
  para "Agent activity on the bar: ./setup-agents.sh (Claude Code, Codex)"
  printf '\n'
  para "Not happy with it? ./restore.sh brings back your previous setup."
  printf '\n'
}

main
