#!/usr/bin/env bash
# What this desktop needs, per distribution. One line per piece:
#
#   what ; Arch ; Fedora ; Debian/Ubuntu ; NixOS (nixpkgs attribute)
#
# A field can list several packages (space separated). "a,b" means "a, or b
# if a does not exist in this release". "@name" is installed by the function
# install_extra_<name> (lib/distro.sh): from upstream, when the distribution
# has no package. "-" means nothing to install there.
#
# Arch is the reference: lib/common.sh keeps its PACKAGES_* lists, and the
# Arch column here must say the same thing.

PACKAGE_TABLE='
hyprland            ; hyprland              ; hyprland                     ; @hyprland                         ; hyprland
portal              ; xdg-desktop-portal-hyprland ; xdg-desktop-portal-hyprland ; @hyprland                    ; xdg-desktop-portal-hyprland
hypridle            ; hypridle              ; hypridle                     ; @hyprland                         ; hypridle
hyprlock            ; hyprlock              ; hyprlock                     ; @hyprland                         ; hyprlock
hyprsunset          ; hyprsunset            ; hyprsunset                   ; @hyprland                         ; hyprsunset
hyprpicker          ; hyprpicker            ; hyprpicker                   ; @hyprland                         ; hyprpicker
quickshell          ; quickshell            ; quickshell                   ; @quickshell                       ; quickshell
awww                ; awww                  ; @awww                        ; @awww                             ; awww,swww
polkit-agent        ; polkit-gnome          ; polkit-gnome,mate-polkit     ; polkit-gnome,policykit-1-gnome,mate-polkit ; polkit_gnome
python              ; python                ; python3 python3-pip          ; python3 python3-pip python3-venv  ; python3
pywal               ; python-pywal          ; @pywal                       ; @pywal                            ; pywal
pyprland            ; pyprland              ; @pyprland                    ; @pyprland                         ; pyprland
rsync               ; rsync                 ; rsync                        ; rsync                             ; rsync
qt6ct               ; qt6ct                 ; qt6ct                        ; qt6ct                             ; qt6Packages.qt6ct
kvantum             ; kvantum               ; kvantum                      ; qt-style-kvantum                  ; kdePackages.qtstyleplugin-kvantum
papirus             ; papirus-icon-theme    ; papirus-icon-theme           ; papirus-icon-theme                ; papirus-icon-theme
whitesur-icons      ; whitesur-icon-theme   ; @whitesur                    ; @whitesur                         ; whitesur-icon-theme
bibata-cursor       ; bibata-cursor-theme-bin ; @bibata                    ; @bibata                           ; bibata-cursors
jetbrains-mono      ; ttf-jetbrains-mono    ; jetbrains-mono-fonts-all     ; fonts-jetbrains-mono              ; jetbrains-mono
nerd-font           ; ttf-jetbrains-mono-nerd ; @nerdfont                  ; @nerdfont                         ; nerd-fonts.jetbrains-mono
adwaita-fonts       ; adwaita-fonts         ; adwaita-sans-fonts,-         ; fonts-adwaita,-                   ; adwaita-fonts
noto                ; noto-fonts noto-fonts-emoji ; google-noto-sans-fonts google-noto-color-emoji-fonts ; fonts-noto-core fonts-noto-color-emoji ; noto-fonts noto-fonts-color-emoji
kitty               ; kitty                 ; kitty                        ; kitty                             ; kitty
dolphin             ; dolphin               ; dolphin                      ; dolphin                           ; kdePackages.dolphin
screenshot          ; grim slurp swappy     ; grim slurp swappy            ; grim slurp swappy                 ; grim slurp swappy
clipboard           ; wl-clipboard cliphist ; wl-clipboard cliphist        ; wl-clipboard cliphist,-           ; wl-clipboard cliphist
brightness          ; brightnessctl playerctl ; brightnessctl playerctl    ; brightnessctl playerctl           ; brightnessctl playerctl
recorder            ; gpu-screen-recorder   ; gpu-screen-recorder,-        ; -                                 ; gpu-screen-recorder
hotspot             ; iw dnsmasq qrencode   ; iw dnsmasq qrencode          ; iw dnsmasq-base qrencode          ; iw dnsmasq qrencode
audio               ; pamixer libpulse wireplumber pavucontrol ; pamixer pulseaudio-libs wireplumber pavucontrol ; pamixer libpulse0 wireplumber pavucontrol ; pamixer wireplumber pavucontrol
network             ; networkmanager network-manager-applet ; NetworkManager network-manager-applet nm-connection-editor ; network-manager network-manager-gnome,network-manager-applet ; networkmanagerapplet
bluetooth           ; bluez bluez-utils blueman ; bluez bluez-tools blueman    ; bluez blueman                     ; blueman
tools               ; jq libnotify imagemagick libvips libqalculate lm_sensors curl pciutils upower ; jq libnotify ImageMagick vips-tools libqalculate lm_sensors curl pciutils upower ; jq libnotify-bin imagemagick libvips-tools qalc lm-sensors curl pciutils upower ; jq libnotify imagemagick vips libqalculate lm_sensors curl pciutils
nwg                 ; nwg-look nwg-displays ; nwg-look,- nwg-displays,-    ; nwg-look,- nwg-displays,-         ; nwg-look nwg-displays
music               ; yt-dlp ffmpeg python-mutagen ; yt-dlp ffmpeg-free python3-mutagen ; yt-dlp ffmpeg python3-mutagen ; yt-dlp ffmpeg python3Packages.mutagen
lecture-notes       ; whisper-cpp ggml-vulkan ; whisper-cpp,-          ; whisper-cpp,-                     ; whisper-cpp
deno                ; deno                  ; -                            ; -                                 ; deno
shell-tools         ; neovim tmux cava git ripgrep fd unzip lsd go ; neovim tmux cava git ripgrep fd-find unzip lsd golang ; neovim tmux cava git ripgrep fd-find unzip lsd golang-go ; neovim tmux cava git ripgrep fd unzip lsd go
yazi                ; yazi                  ; @yazi                        ; @yazi                             ; yazi
starship            ; starship              ; @starship                    ; starship,@starship                ; starship
lazydocker          ; lazydocker            ; @lazydocker                  ; @lazydocker                       ; lazydocker
'

# packages_for FAMILY: prints one entry per line for that distribution
# (column 2 = arch, 3 = fedora, 4 = debian, 5 = nixos).
packages_for() {
  local col
  case $1 in arch) col=2 ;; fedora) col=3 ;; debian) col=4 ;; nixos) col=5 ;; *) return 1 ;; esac
  printf '%s\n' "$PACKAGE_TABLE" | awk -F';' -v c="$col" 'NF >= 5 {
    gsub(/^[ \t]+|[ \t]+$/, "", $c)
    n = split($c, items, /[ \t]+/)
    for (i = 1; i <= n; i++) if (items[i] != "" && items[i] != "-") print items[i]
  }'
}
