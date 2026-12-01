#!/usr/bin/env bash
# Hibernation for this desktop. Run it with sudo:
#
#   sudo ./setup-hibernate.sh              # swap file as large as the RAM
#   sudo ./setup-hibernate.sh --swap 24    # or a size in GiB
#
# It makes a swap file big enough for the memory, teaches the boot image to
# resume from it, and sets the sleep rules: lid or idle suspends, on battery the
# machine hibernates after one hour asleep, and also when the battery reaches 5%.
#
# For: UEFI + systemd-boot with a unified kernel image, mkinitcpio, ext4 root,
# no disk encryption. The current boot image is kept as a second boot entry
# ("...-backup.efi"), and edited files are saved in /var/backups/.
# Safe to run again.

set -euo pipefail

SWAPFILE=/swapfile
ESP=/boot
UKI=$ESP/EFI/Linux/arch-linux.efi
UKI_BACKUP=$ESP/EFI/Linux/arch-linux-backup.efi
BACKUP=/var/backups/hibernate-setup/$(date +%Y%m%d-%H%M%S)

say()  { printf '\n== %s\n' "$*"; }
die()  { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

size_gib=
while [ $# -gt 0 ]; do
  case $1 in
    --swap) size_gib=${2:?--swap needs a size in GiB}; shift 2 ;;
    *) die "unknown option: $1" ;;
  esac
done

say "Checks"
[ "$(id -u)" = 0 ] || die "run it with sudo"
grep -qw disk /sys/power/state || die "this kernel cannot hibernate"
grep -q '\[none\]' /sys/kernel/security/lockdown 2>/dev/null || die "kernel lockdown (Secure Boot) blocks hibernation"
[ "$(findmnt -no FSTYPE /)" = ext4 ] || die "this script only handles an ext4 root"
[ -f "$UKI" ] || die "no unified kernel image at $UKI"
[ -f /etc/kernel/cmdline ] || die "no /etc/kernel/cmdline"
grep -Eq '^HOOKS=\(.*\budev\b.*\bblock\b.*\bfilesystems\b' /etc/mkinitcpio.conf \
  || die "unexpected HOOKS line in /etc/mkinitcpio.conf (needs udev, block, filesystems)"
if [ -z "$size_gib" ]; then
  size_gib=$(awk '/^MemTotal/ { printf "%d", ($2 + 1048575) / 1048576 }' /proc/meminfo)
fi
[[ $size_gib =~ ^[0-9]+$ ]] || die "the swap size must be a whole number of GiB"
want=$((size_gib * 1024 * 1024 * 1024))
have=0
[ -f "$SWAPFILE" ] && have=$(stat -c %s "$SWAPFILE")
free=$(df --output=avail -B1 / | tail -1)
[ "$have" -ge "$want" ] || [ $((free + have - want)) -gt $((10 * 1024 * 1024 * 1024)) ] \
  || die "not enough free disk space for a ${size_gib} GiB swap file"
echo "ok: swap file ${size_gib} GiB, $((free / 1024 / 1024 / 1024)) GiB free"

say "Backups in $BACKUP"
mkdir -p "$BACKUP"
cp -a /etc/mkinitcpio.conf /etc/kernel/cmdline /etc/fstab "$BACKUP/"
[ -f $ESP/loader/loader.conf ] && cp $ESP/loader/loader.conf "$BACKUP/"
# Kept as it is on later runs: it is the image from before hibernation.
if [ ! -f "$UKI_BACKUP" ]; then
  cp "$UKI" "$UKI_BACKUP.tmp" && mv "$UKI_BACKUP.tmp" "$UKI_BACKUP"
  echo "boot image copied to $UKI_BACKUP"
fi
# Two images side by side: name the one to boot by default.
if ! grep -q '^default ' $ESP/loader/loader.conf 2>/dev/null; then
  mkdir -p $ESP/loader
  printf 'default %s\n' "${UKI##*/}" >> $ESP/loader/loader.conf
fi

say "Swap file"
if [ "$have" -lt "$want" ]; then
  swapon --show=NAME --noheadings | grep -qx "$SWAPFILE" && swapoff "$SWAPFILE"
  rm -f "$SWAPFILE"
  if ! mkswap -U clear --size "${size_gib}G" --file "$SWAPFILE"; then
    rm -f "$SWAPFILE"
    die "could not create the swap file (the old one is gone: run the script again)"
  fi
fi
swapon --show=NAME --noheadings | grep -qx "$SWAPFILE" || swapon "$SWAPFILE"
grep -Eq "^$SWAPFILE[[:space:]]" /etc/fstab || printf '%s none swap defaults 0 0\n' "$SWAPFILE" >> /etc/fstab
swapon --show

say "Resume settings"
uuid=$(findmnt -no UUID -T "$SWAPFILE")
offset=$(filefrag -v "$SWAPFILE" | awk '$1 == "0:" { sub(/\.\.$/, "", $4); print $4 }')
[ -n "$uuid" ] && [[ $offset =~ ^[0-9]+$ ]] || die "could not locate the swap file on disk"
echo "resume=UUID=$uuid resume_offset=$offset"

restore_boot() {
  echo "Something failed: putting the previous boot files back." >&2
  cp -a "$BACKUP/mkinitcpio.conf" /etc/mkinitcpio.conf
  cp -a "$BACKUP/cmdline" /etc/kernel/cmdline
  cp "$UKI_BACKUP" "$UKI"
}
trap restore_boot ERR

line=$(tr '\n' ' ' < /etc/kernel/cmdline | sed -E 's/(^| )resume(_offset)?=[^ ]*//g; s/ +$//')
printf '%s resume=UUID=%s resume_offset=%s\n' "$line" "$uuid" "$offset" > /etc/kernel/cmdline
grep -Eq '^HOOKS=\(.*\b(resume|systemd)\b' /etc/mkinitcpio.conf \
  || sed -i -E '/^HOOKS=/ s/\bblock\b/block resume/' /etc/mkinitcpio.conf
grep '^HOOKS=' /etc/mkinitcpio.conf

say "Rebuilding the boot image"
mkinitcpio -P

say "Checking the new boot image"
check=$(mktemp -d)
objcopy -O binary --only-section=.cmdline "$UKI" "$check/cmdline"
tr -d '\0' < "$check/cmdline" | grep -q "resume_offset=$offset"
lsinitcpio "$UKI" > "$check/files"
grep -qx 'hooks/resume' "$check/files"
grep -qx 'usr/lib/systemd/systemd-hibernate-resume' "$check/files"
rm -rf "$check"
trap - ERR
echo "ok: resume hook and parameters are in $UKI"

say "Sleep rules"
mkdir -p /etc/systemd/sleep.conf.d /etc/systemd/logind.conf.d /etc/UPower/UPower.conf.d
cat > /etc/systemd/sleep.conf.d/50-hibernate.conf <<'EOF'
# Suspend, then hibernate after one hour asleep, on battery only.
[Sleep]
HibernateDelaySec=1h
HibernateOnACPower=no
EOF
cat > /etc/systemd/logind.conf.d/50-hibernate.conf <<'EOF'
# Lid and sleep key: suspend, then hibernate. The power button is left to
# Hyprland, which opens the power menu; holding it still powers off.
[Login]
HandleLidSwitch=suspend-then-hibernate
HandleLidSwitchExternalPower=suspend-then-hibernate
HandleSuspendKey=suspend-then-hibernate
HandlePowerKey=ignore
HandlePowerKeyLongPress=poweroff
EOF
cat > /etc/UPower/UPower.conf.d/50-hibernate.conf <<'EOF'
# Save the session to disk before the battery runs out.
# UPower needs Low > Critical > Action.
[UPower]
PercentageLow=20.0
PercentageCritical=10.0
PercentageAction=5.0
CriticalPowerAction=Hibernate
EOF
chmod 644 /etc/systemd/sleep.conf.d/50-hibernate.conf /etc/systemd/logind.conf.d/50-hibernate.conf \
  /etc/UPower/UPower.conf.d/50-hibernate.conf
# Reload, never restart, logind: a restart can end the graphical session.
systemctl reload systemd-logind
systemctl try-restart upower

say "Done"
echo "Reboot once to start on the new boot image. If it does not start, pick the"
echo "second Arch Linux entry (${UKI_BACKUP##*/}) in the boot menu."
