#!/bin/sh
# Print the checksum and name of every Alpine package that is in the ISO, in
# the format of sha512sum. Not all of them are files there: some, like the
# processor updates, are only unpacked into it.

set -eu

TREE=${1:?"Give the directory with the ISO files"}
WORK=${2:?"Give the work directory of mkimage.sh"}
ARCH=${3:?"Provide the arch"}
APKROOT=$WORK/apkroot-$ARCH
CACHE=$APKROOT/etc/apk/cache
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

fetch() {
	apk fetch --quiet --root "$APKROOT" --output "$TMP/fetched" "$1" >&2
	set -- "$TMP/fetched/$1"-[0-9]*.apk
	add "$1" "${1##*/}"
}

# Unpack one path of a fetched package
unpack() {
	rm -rf "$TMP/unpacked"
	mkdir "$TMP/unpacked"
	tar -C "$TMP/unpacked" -xzf "$TMP/fetched/$1"-[0-9]*.apk "$2"
}

# The versions come from the package index of the build. If apk replaces it
# with a newer one, they can be others.
sha512sum "$CACHE"/APKINDEX.*.tar.gz > "$TMP/index"

# What can be installed from the ISO
for file in "$TREE"/apks/*/*.apk; do
	add "$file" "${file##*/}"
done

# What the kernel, the modloop and the initramfs were made from. The names
# there have a hash, like musl-1.2.6-r9.4f2ed1a4.apk
for file in "$CACHE"/*.apk; do
	name=${file##*/}
	add "$file" "${name%.*.apk}.apk"
done
# These are the packages of section_kernels in mkimg.base.sh. The extended
# profile also has the ones for ZFS, and those are in apks/, too.
apk fetch --root "$APKROOT" --simulate --recursive alpine-base linux-lts \
	linux-firmware wireless-regdb xtables-addons-lts > "$TMP/kernel"
grep -q "^Downloading linux-lts-[0-9]" "$TMP/kernel" || fail "no list of kernel packages"
while read -r _ package; do
	# apk doesn't cache empty packages, and only warns if it can't write
	[ -e "$TMP/all/$package.apk" ] || fetch "${package%-*-r*}"
	[ -e "$TMP/all/$package.apk" ] || fail "$package is missing"
done < "$TMP/kernel"

# The boot loaders
fetch grub-efi
unpack grub-efi usr/lib/grub
diff -r "$TMP/unpacked/usr/lib/grub" "$WORK/usr/lib/grub" >&2 ||
	fail "the ISO was made with another grub-efi"
fetch syslinux
unpack syslinux usr/share/syslinux/ldlinux.c32
cmp "$TMP/unpacked/usr/share/syslinux/ldlinux.c32" "$TREE/boot/syslinux/ldlinux.c32" >&2 ||
	fail "the ISO has another syslinux"

# The processor updates that the boot menu loads, only in the extended profile
grep -oE "/boot/[^ ]*ucode[^ ]*" "$TREE/boot/grub/grub.cfg" > "$TMP/ucode" ||
	[ $? -eq 1 ] || fail "can't read the boot menu"
while read -r image; do
	name=$(basename "$image" .img)
	fetch "$name"
	unpack "$name" "${image#/}"
	cmp "$TMP/unpacked$image" "$TREE$image" >&2 || fail "the ISO has another $name"
done < "$TMP/ucode"

sha512sum -c "$TMP/index" >&2 || fail "the package index changed"
cd "$TMP/all"
sha512sum -- *.apk
