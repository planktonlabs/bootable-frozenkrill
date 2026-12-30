#!/bin/sh
# Print the checksum and name of every Alpine package that is in the ISO, in
# the format of sha512sum. Not all of them are files there: some, like the
# processor updates, are only unpacked into it.

set -eu

TREE=${1:?"Give the directory with the ISO files"}
APKROOT=${2:?"Give the apkroot directory of mkimage.sh"}
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
mkdir "$TMP/fetched" "$TMP/all"

fail() {
	echo "Package list failed: $1" >&2
	exit 1
}

add() {
	[ -f "$1" ] || fail "no package at $1"
	if [ -e "$TMP/all/$2" ]; then
		cmp "$1" "$TMP/all/$2" >&2 || fail "there are two different $2"
	else
		ln -s "$1" "$TMP/all/$2"
	fi
}

# From the same package index as the build, so it's the same version
fetch() {
	apk fetch --quiet --root "$APKROOT" --output "$TMP/fetched" "$1" >&2
	set -- "$1" "$TMP/fetched/$1"-[0-9]*.apk
	add "$2" "${2##*/}"
}

# Compare a file of the last fetched package with the one in the ISO
same() {
	tar -xzOf "$TMP/fetched/$1"-[0-9]*.apk "$2" | cmp - "$TREE/$3" >&2 ||
		fail "$3 is not from the listed $1"
}

# What can be installed from the ISO
for file in "$TREE"/apks/*/*.apk; do
	add "$file" "${file##*/}"
done

# What the kernel, the modloop and the initramfs were made from. The names
# there have a hash, like musl-1.2.6-r9.4f2ed1a4.apk
for file in "$APKROOT"/etc/apk/cache/*.apk; do
	name=${file##*/}
	add "$file" "${name%.*.apk}.apk"
done
for name in linux-lts mkinitfs; do
	set -- "$APKROOT/etc/apk/cache/$name"-[0-9]*.apk
	[ -f "$1" ] || fail "$name is not in the cache of the build"
done

# The boot loaders and, in the extended profile, the processor updates
fetch grub-efi
fetch syslinux
same syslinux usr/share/syslinux/ldlinux.c32 boot/syslinux/ldlinux.c32
for name in amd-ucode intel-ucode; do
	[ -e "$TREE/boot/$name.img" ] || continue
	fetch "$name"
	same "$name" "boot/$name.img" "boot/$name.img"
done

cd "$TMP/all"
sha512sum -- *.apk
