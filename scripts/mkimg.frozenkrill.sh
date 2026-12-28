# shellcheck shell=busybox
# Sourced by mkimage.sh, which reads $apks and $kernel_cmdline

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
	# module_blacklist: every Wi-Fi driver needs cfg80211 and every
	# Bluetooth driver needs bluetooth, so the radios stay off.
	kernel_cmdline="$kernel_cmdline apkovl=none module_blacklist=cfg80211,bluetooth"
}

profile_frozenkrill_standard() {
	profile_standard
	frozenkrill_common
}

profile_frozenkrill_extended() {
	profile_extended
	frozenkrill_common
}
