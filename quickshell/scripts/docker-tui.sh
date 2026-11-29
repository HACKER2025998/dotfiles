#!/bin/sh
# Opened by the Docker desktop widget: every container, image, volume and
# network with their logs, stats and full config (networks, ports, mounts...).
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
