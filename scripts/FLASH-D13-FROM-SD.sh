#!/bin/bash
# Run ON the UCK (root). Flashes the D13 squashfs from the SD card to p44 and
# refreshes the p46 overlay. Does NOT touch the kernel (p42) — that is a separate step.
set -u
SD=/dev/mmcblk1p1
MNT=/mnt/sd
# pick the image: prefer the packaged "offgrid" snapshot, else the trixie build
IMG=""
for cand in "$MNT/p44-offgrid.squashfs" "$MNT/debian12-final-zlib.squashfs"; do
  [ -f "$cand" ] && { IMG="$cand"; break; }
done
mkdir -p "$MNT"
mountpoint -q "$MNT" || mount "$SD" "$MNT"
[ -n "$IMG" ] || { echo "FATAL: no image found on $MNT"; exit 1; }
echo "image: $IMG"
mount -t squashfs -o ro "$IMG" /mnt/probe 2>/dev/null && {
  echo "image os-release:"; grep -E 'PRETTY_NAME|VERSION_ID' /mnt/probe/etc/os-release; umount /mnt/probe; }
cd /
for m in /mnt/.rwfs /mnt/.rofs /persistent /data; do umount -l "$m" 2>/dev/null; done
sync
echo "writing image -> /dev/mmcblk0p44"; dd if="$IMG" of=/dev/mmcblk0p44 bs=1M conv=fsync
sync
echo "refreshing overlay /dev/mmcblk0p46"
mkfs.ext4 -F -q -m 1 -L overlay /dev/mmcblk0p46
sync
echo "DONE — rebooting"; (sleep 2; reboot -f) >/dev/null 2>&1 &
