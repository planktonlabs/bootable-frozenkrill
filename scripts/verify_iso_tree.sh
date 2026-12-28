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

# BIOS and UEFI boot each have their own configuration
for cfg in boot/syslinux/syslinux.cfg boot/grub/grub.cfg; do
	# Every menu entry needs every option
	entries=$(grep -E "^[[:space:]]*(APPEND|linux)[[:space:]]" "$TREE/$cfg") ||
		fail "$cfg has no menu entry"
	# Options after a # would be a comment
	! echo "$entries" | grep -q '#' || fail "$cfg has a comment in an entry"
	for flag in apkovl=none module_blacklist=cfg80211,bluetooth; do
		! echo "$entries" | grep -qvE " $flag( |\$)" ||
			fail "$cfg has an entry without $flag"
	done
done

[ -z "$(find "$TREE" -name 'tiny-cloud*.apk')" ] || fail "tiny-cloud is included"

# A package with the same name in the Alpine repositories could replace ours
found=$(find "$TREE/apks" -name 'frozenkrill-*.apk')
[ -f "$found" ] || fail "expected one frozenkrill package, found: $found"
cmp "$found" "$PACKAGE" || fail "$found is not the package that was built"
