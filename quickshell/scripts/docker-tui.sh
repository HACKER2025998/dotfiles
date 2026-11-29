#!/bin/sh
# Opened by the Docker desktop widget: every container, image, volume and
# network with their logs, stats and full config (networks, ports, mounts...).
# Started from a folder with no compose file, so every container and every
# compose project shows up (in a compose folder lazydocker shows only that one).
cd "${XDG_RUNTIME_DIR:-/tmp}" || cd /
if command -v lazydocker >/dev/null 2>&1; then
    exec lazydocker
fi
echo "lazydocker is not installed (it shows containers, logs, stats, networks)."
printf "Install it now with pacman? [Y/n] "
read -r answer
case "$answer" in
    n|N) ;;
    *) sudo pacman -S --needed lazydocker && exec lazydocker ;;
esac
echo
docker ps -a
printf "\nPress Enter to close. "
read -r _
