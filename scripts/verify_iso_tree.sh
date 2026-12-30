#!/bin/sh
# Check the files of a built ISO. Alpine's image scripts change over time, so
# this looks at the result instead of trusting the profile.

set -eu

TREE=${1:?"Give the directory with the ISO files"}
PACKAGE=${2:?"Give the frozenkrill package that was just built"}

fail() {
	echo "ISO check failed: $1" >&2
	exit 1
}

blacklist=cfg80211,bluetooth,wwan,nfc,ieee802154
blacklist=$blacklist,usbnet,catc,hso,ipheth,kaweth,lan78xx,pegasus,r8152,rtl8150
blacklist=$blacklist,thunderbolt_net,firewire_core

# BIOS and UEFI boot each have their own configuration
for cfg in boot/syslinux/syslinux.cfg boot/grub/grub.cfg; do
	# Every menu entry needs every option
	entries=$(grep -E "^[[:space:]]*(APPEND|linux)[[:space:]]" "$TREE/$cfg") ||
		fail "$cfg has no menu entry"
	# Options after a # would be a comment
	! echo "$entries" | grep -q '#' || fail "$cfg has a comment in an entry"
	for flag in apkovl=none init_on_free=1 "module_blacklist=$blacklist"; do
		! echo "$entries" | grep -qvE " $flag( |\$)" ||
			fail "$cfg has an entry without $flag"
	done
done

# The blacklist has no effect on what is built into the kernel or renamed, and
# the initramfs would always read the drives of what is built in
modules=$(unsquashfs -l "$TREE/boot/modloop-lts") || fail "can't read the kernel modules"
for name in $(echo "$blacklist" | tr , ' ') ahci ata_piix mmc_block nvme ufshcd_pci vmd; do
	echo "$modules" | tr - _ | grep -q "/$name\.ko" || fail "$name is not a kernel module"
done

# With their drivers, the initramfs would trust what is on internal drives.
# mmc_core comes with a USB driver, and reads no cards without mmc_block
gzip -t "$TREE/boot/initramfs-lts" || fail "the initramfs is damaged"
drivers=$(zcat "$TREE/boot/initramfs-lts" | cpio -t 2>/dev/null) || fail "can't read the initramfs"
echo "$drivers" | grep -q '/usb-storage\.ko' || fail "the initramfs can't read USB drives"
others=$(echo "$drivers" | grep -E '/drivers/(ata|block|md|message|mmc|nvdimm|nvme|scsi|ufs|virtio)/.*\.ko' |
	grep -vE '/(loop|mmc_core|scsi_common|scsi_mod|sd_mod|sr_mod)\.ko') || true
[ -z "$others" ] || fail "the initramfs has drivers for internal drives: $others"

[ -z "$(find "$TREE" -name 'tiny-cloud*.apk')" ] || fail "tiny-cloud is included"

# A package with the same name in the Alpine repositories could replace ours
found=$(find "$TREE/apks" -name 'frozenkrill-*.apk')
[ -f "$found" ] || fail "expected one frozenkrill package, found: $found"
cmp "$found" "$PACKAGE" || fail "$found is not the package that was built"
