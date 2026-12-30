# shellcheck shell=busybox
# Sourced by mkimage.sh after Alpine's own profiles. It reads the variables
# that are set here, so shellcheck sees them as unused.
# shellcheck disable=SC2034

# Cold storage additions to a stock Alpine profile
frozenkrill_common() {
	# tiny-cloud runs user-data as root, and brings the network up, when any
	# attached drive is labelled "cidata". The initramfs has no switch for
	# it, so don't ship it.
	local _apk _kept=
	for _apk in $apks; do
		case "$_apk" in
		tiny-cloud*) ;;
		*) _kept="$_kept $_apk" ;;
		esac
	done
	# The disk tools are in stock Alpine only as tiny-cloud dependencies
	apks="$_kept e2fsprogs-extra partx sfdisk"
	# rng-tools: for the entropy check in the README, which runs offline
	apks="$apks frozenkrill udisks2 file ecryptfs-utils rng-tools"

	# apkovl=none: otherwise the initramfs unpacks over the root filesystem
	# the first *.apkovl.tar.gz found on any attached drive.
	# module_blacklist: every Wi-Fi driver needs cfg80211, every Bluetooth
	# driver needs bluetooth, and so on, so the radios stay off. The second
	# line has the USB network adapters, phones and modems. FireWire and
	# Thunderbolt can also be networks.
	# init_on_free: memory is wiped as soon as it's freed.
	kernel_cmdline="$kernel_cmdline apkovl=none init_on_free=1"
	kernel_cmdline="$kernel_cmdline module_blacklist=cfg80211,bluetooth,wwan,nfc,ieee802154"
	kernel_cmdline="$kernel_cmdline,usbnet,catc,hso,ipheth,kaweth,lan78xx,pegasus,r8152,rtl8150"
	kernel_cmdline="$kernel_cmdline,thunderbolt_net,firewire_core"

	# The initramfs takes packages and kernel modules from any drive that it
	# can read. With only the drivers for USB, it can't read the internal
	# drives, which the installed system could have prepared.
	initfs_features="base cdrom squashfs usb usbdisk"
	grub_mod="$grub_mod regexp"
}

# Replaces Alpine's. That one takes the boot menu from the first drive with the
# right label, which can be an internal one. This one only uses the drive that
# GRUB was started from. $cmdpath is like (hd0,msdos2)/efi/boot. If it's not
# usable, GRUB stops at its prompt.
grub_gen_earlyconf() {
	cat <<-EOF
		regexp --set=1:boot_drive "^\\(([^,)]+)" "\$cmdpath"
		set root=\$boot_drive
		set prefix=(\$root)/boot/grub
	EOF
}

profile_frozenkrill_standard() {
	profile_standard
	frozenkrill_common
}

profile_frozenkrill_extended() {
	profile_extended
	frozenkrill_common
}
