#!/bin/sh
# Shows why the boot animation is or is not seen. Only reads. Run it on the
# deck with sudo, best during a trial start.
export LC_ALL=C
hidden() { sed -E 's/([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}/<address>/g'; }
trial=/proc/device-tree/chosen/bootloader/tryboot
echo "trial start: $(od -An -tu1 $trial 2>/dev/null)"
systemd-analyze 2>&1 | head -n 2
journalctl --list-boots --no-pager 2>/dev/null | tail -n 4 | cut -c1-20
for b in -2 -1 0; do
    echo "=== start $b"
    journalctl -b "$b" -k -o cat --no-pager 2>/dev/null | grep -m1 -oE "console=tty1.*" | hidden
    journalctl -b "$b" -o short-monotonic --no-pager 2>/dev/null |
        grep -iE "plymouth|initialized (vc4|v3d|simpledrm)|drm.*(fb0|frame buffer)|simple-framebuffer|(starting|started) (sddm|simple desktop)|switch.?root|run /init" |
        cut -c1-170 | head -n 28
done
echo "=== pideckd"
journalctl -u pideckd -o cat --no-pager 2>/dev/null | grep -iE "tries|trial|splash|start screen" | tail -n 12
[ ! -r /var/lib/pideck/boot.json ] || tr -d '\n ' < /var/lib/pideck/boot.json | cut -c1-600
echo
echo "=== plymouth"
grep -vhE "^#|^$" /etc/plymouth/plymouthd.conf /usr/share/plymouth/plymouthd.defaults 2>/dev/null
dpkg-query -W -f '${Package} ${Version}\n' plymouth initramfs-tools 2>/dev/null
grep -rhE "^MODULES=" /etc/initramfs-tools/initramfs.conf /etc/initramfs-tools/conf.d /usr/share/initramfs-tools/conf.d 2>/dev/null
lsinitramfs "/boot/initrd.img-$(uname -r)" 2>/dev/null | grep -E "/(vc4|v3d|drm_kms_helper|drm_display_helper|simpledrm|script|drm|frame-buffer)\.(ko|so)" | sed 's|.*/||' | sort | tr '\n' ' '
echo
find /dev/dri -maxdepth 1 -name 'card*' 2>/dev/null
