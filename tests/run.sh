#!/bin/sh
# Offline checks: no docker, network or root needed, only shellcheck

set -eu
cd "$(dirname "$0")/.."
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

fail() {
	echo "FAIL: $1" >&2
	exit 1
}

shellcheck generate_bootable_iso.sh scripts/*.sh tests/run.sh
# APKBUILD variables are read by abuild, which also sets srcdir and pkgdir
shellcheck -s busybox -e SC2034,SC2154 scripts/APKBUILD

# generate_bootable_iso.sh, with a docker that only records its arguments
mkdir "$TMP/bin"
printf '#!/bin/sh\necho "$*" >> "%s/docker.log"\n' "$TMP" > "$TMP/bin/docker"
chmod +x "$TMP/bin/docker"
cp -r generate_bootable_iso.sh scripts "$TMP"
for args in "" "extended" "extended aarch64" "all x86_64" 'extended;id x86_64' "extended x86_64;id"; do
	# shellcheck disable=SC2086 # split into arguments
	! PATH="$TMP/bin:$PATH" "$TMP/generate_bootable_iso.sh" $args 2>/dev/null ||
		fail "accepted arguments: $args"
done
[ ! -e "$TMP/docker.log" ] || fail "docker ran with bad arguments"
(cd / && PATH="$TMP/bin:$PATH" "$TMP/generate_bootable_iso.sh" extended x86_64 2>/dev/null)
grep -q "^run --rm .*/build_iso.sh /iso_output extended x86_64\$" "$TMP/docker.log" ||
	fail "unexpected docker command"

# The profiles, on top of stand-ins for Alpine's. Its boot menus are written
# from kernel_cmdline, so the result also feeds the ISO check below.
profile_standard() { apks="alpine-base tiny-cloud-alpine wget" kernel_cmdline="console=tty0"; }
profile_extended() { profile_standard; }
# shellcheck source=scripts/mkimg.frozenkrill.sh
. scripts/mkimg.frozenkrill.sh
for profile in standard extended; do
	"profile_frozenkrill_$profile"
	# shellcheck disable=SC2086,SC2116 # normalizes the spaces
	[ "$(echo $apks)" = "alpine-base wget e2fsprogs-extra partx sfdisk frozenkrill udisks2 file ecryptfs-utils rng-tools" ] ||
		fail "$profile packages: $apks"
	case "$kernel_cmdline" in "console=tty0 "*) ;; *) fail "$profile lost Alpine's boot options" ;; esac
done

# verify_iso_tree.sh accepts a good tree and rejects each kind of bad one
new_tree() {
	rm -rf "$TMP/iso"
	mkdir -p "$TMP/iso/boot/syslinux" "$TMP/iso/boot/grub" "$TMP/iso/apks/x86_64"
	echo "	APPEND quiet $kernel_cmdline" > "$TMP/iso/boot/syslinux/syslinux.cfg"
	echo "	linux	/boot/vmlinuz-lts quiet $kernel_cmdline" > "$TMP/iso/boot/grub/grub.cfg"
	echo ours | tee "$TMP/ours.apk" > "$TMP/iso/apks/x86_64/frozenkrill-1-r0.apk"
}
verify() { sh scripts/verify_iso_tree.sh "$TMP/iso" "$TMP/ours.apk" >/dev/null 2>&1; }
new_tree
verify || fail "rejected a good ISO"
for bad in \
	'echo "APPEND quiet" > boot/syslinux/syslinux.cfg' \
	'sed -i s/apkovl=none// boot/grub/grub.cfg' \
	'sed -i s/,bluetooth// boot/grub/grub.cfg' \
	'echo "linux /boot/other quiet" >> boot/grub/grub.cfg' \
	'sed -i "s/^/# /" boot/grub/grub.cfg' \
	'sed -i "s/quiet/quiet #/" boot/grub/grub.cfg' \
	'touch apks/x86_64/tiny-cloud-openrc-1-r0.apk' \
	'echo theirs > apks/x86_64/frozenkrill-1-r0.apk' \
	'touch apks/x86_64/frozenkrill-2-r0.apk' \
	'rm apks/x86_64/frozenkrill-1-r0.apk'; do
	new_tree
	(cd "$TMP/iso" && eval "$bad")
	! verify || fail "accepted an ISO after: $bad"
done

echo "All checks passed"
