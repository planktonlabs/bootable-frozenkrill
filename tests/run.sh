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
profile_standard() {
	apks="alpine-base tiny-cloud-alpine wget" kernel_cmdline="console=tty0"
	initfs_features="ata base nvme usb" grub_mod="linux search"
}
profile_extended() { profile_standard; }
# shellcheck source=scripts/mkimg.frozenkrill.sh
. scripts/mkimg.frozenkrill.sh
for profile in standard extended; do
	"profile_frozenkrill_$profile"
	# shellcheck disable=SC2086,SC2116 # normalizes the spaces
	[ "$(echo $apks)" = "alpine-base wget e2fsprogs-extra partx sfdisk frozenkrill udisks2 file ecryptfs-utils rng-tools" ] ||
		fail "$profile packages: $apks"
	case "$kernel_cmdline" in "console=tty0 "*) ;; *) fail "$profile lost Alpine's boot options" ;; esac
	case "$initfs_features" in *ata* | *mmc* | *nvme* | *scsi*) fail "$profile reads internal drives" ;; esac
	[ "$grub_mod" = "linux search regexp" ] || fail "$profile GRUB modules: $grub_mod"
done

cat > "$TMP/early.cfg" <<'EOF'
regexp --set=1:boot_drive "^\(([^,)]+)" "$cmdpath"
set root=$boot_drive
set prefix=($root)/boot/grub
EOF
grub_gen_earlyconf | cmp - "$TMP/early.cfg" || fail "unexpected GRUB start configuration"

# These show the lists of files that stand in for the archives
cat > "$TMP/bin/unsquashfs" <<'EOF'
#!/bin/sh
cat "$2"
EOF
cat > "$TMP/bin/cpio" <<'EOF'
#!/bin/sh
cat
EOF
chmod +x "$TMP/bin/unsquashfs" "$TMP/bin/cpio"

printf '%s\n' ahci ata_piix mmc_block nvme ufshcd-pci vmd > "$TMP/drives"

# verify_iso_tree.sh accepts a good tree and rejects each kind of bad one
new_tree() {
	rm -rf "$TMP/iso"
	mkdir -p "$TMP/iso/boot/syslinux" "$TMP/iso/boot/grub" "$TMP/iso/apks/x86_64"
	echo "	APPEND quiet $kernel_cmdline" > "$TMP/iso/boot/syslinux/syslinux.cfg"
	echo "	linux	/boot/vmlinuz-lts quiet $kernel_cmdline" > "$TMP/iso/boot/grub/grub.cfg"
	echo "$kernel_cmdline" | sed 's/.*module_blacklist=//;s/ .*//;s/firewire_core/firewire-core/' | tr , '\n' |
		cat - "$TMP/drives" | sed 's#.*#modules/7/kernel/&.ko#' > "$TMP/iso/boot/modloop-lts"
	printf 'lib/modules/7/kernel/drivers/%s.ko\n' usb/storage/usb-storage scsi/sd_mod mmc/core/mmc_core | gzip > "$TMP/iso/boot/initramfs-lts"
	echo ours | tee "$TMP/ours.apk" > "$TMP/iso/apks/x86_64/frozenkrill-1-r0.apk"
}
verify() { PATH="$TMP/bin:$PATH" sh scripts/verify_iso_tree.sh "$TMP/iso" "$TMP/ours.apk" >/dev/null 2>&1; }
new_tree
verify || fail "rejected a good ISO"
for bad in \
	'echo "APPEND quiet" > boot/syslinux/syslinux.cfg' \
	'sed -i s/apkovl=none// boot/grub/grub.cfg' \
	'sed -i s/,bluetooth// boot/grub/grub.cfg' \
	'echo "linux /boot/other quiet" >> boot/grub/grub.cfg' \
	'sed -i "s/^/# /" boot/grub/grub.cfg' \
	'sed -i "s/quiet/quiet #/" boot/grub/grub.cfg' \
	'sed -i s/init_on_free=1// boot/grub/grub.cfg' \
	'sed -i /wwan/d boot/modloop-lts' \
	'sed -i /ahci/d boot/modloop-lts' \
	'rm boot/modloop-lts' \
	'rm boot/initramfs-lts' \
	'echo cut >> boot/initramfs-lts' \
	'echo lib/other | gzip > boot/initramfs-lts' \
	'echo lib/modules/7/kernel/drivers/nvme/host/nvme.ko | gzip >> boot/initramfs-lts' \
	'echo lib/modules/7/kernel/drivers/scsi/megaraid.ko.gz | gzip >> boot/initramfs-lts' \
	'echo lib/modules/7/kernel/drivers/mmc/core/mmc_block.ko | gzip >> boot/initramfs-lts' \
	'echo lib/modules/7/kernel/drivers/ata/ahci.ko | gzip >> boot/initramfs-lts' \
	'touch apks/x86_64/tiny-cloud-openrc-1-r0.apk' \
	'echo theirs > apks/x86_64/frozenkrill-1-r0.apk' \
	'touch apks/x86_64/frozenkrill-2-r0.apk' \
	'rm apks/x86_64/frozenkrill-1-r0.apk'; do
	new_tree
	(cd "$TMP/iso" && eval "$bad")
	! verify || fail "accepted an ISO after: $bad"
done

# list_packages.sh, with packages that are plain files. This apk "downloads"
# from a directory, and tar takes the contents of a package from its first line
cat > "$TMP/bin/apk" <<'EOF'
#!/bin/sh
[ "$1 $2 $3 $5" = "fetch --quiet --root --output" ] || exit 1
cp "$4/../mirror/$7"-[0-9]*.apk "$6"
EOF
cat > "$TMP/bin/tar" <<'EOF'
#!/bin/sh
[ "$1" = -xzOf ] && head -n 1 "$2"
EOF
chmod +x "$TMP/bin/apk" "$TMP/bin/tar"
new_build() {
	rm -rf "$TMP/build"
	mkdir -p "$TMP/build/iso/apks/x86_64" "$TMP/build/iso/boot/syslinux" \
		"$TMP/build/root/etc/apk/cache" "$TMP/build/mirror"
	(
		cd "$TMP/build"
		for name in frozenkrill-1-r0 musl-1-r0 syslinux-6-r0; do
			echo "$name" > "iso/apks/x86_64/$name.apk"
		done
		for name in linux-lts-7-r0 mkinitfs-3-r0 musl-1-r0; do
			echo "$name" > "root/etc/apk/cache/$name.4f2ed1a4.apk"
		done
		for name in amd-ucode-2-r0 grub-efi-2-r0 intel-ucode-2-r0 syslinux-6-r0; do
			echo "$name" > "mirror/$name.apk"
		done
		echo amd-ucode-2-r0 > iso/boot/amd-ucode.img
		echo syslinux-6-r0 > iso/boot/syslinux/ldlinux.c32
	)
}
list() {
	PATH="$TMP/bin:$PATH" sh scripts/list_packages.sh "$TMP/build/iso" "$TMP/build/root" 2>/dev/null
}
new_build
list > "$TMP/packages.txt" || fail "no package list"
for name in amd-ucode-2-r0 frozenkrill-1-r0 grub-efi-2-r0 linux-lts-7-r0 mkinitfs-3-r0 musl-1-r0 syslinux-6-r0; do
	echo "$(echo "$name" | sha512sum | cut -d " " -f 1)  $name.apk"
done | cmp - "$TMP/packages.txt" || fail "unexpected package list"
for bad in \
	'rm iso/apks/x86_64/*' \
	'rm root/etc/apk/cache/*' \
	'rm root/etc/apk/cache/linux-lts-*' \
	'rm mirror/grub-efi-*' \
	'rm mirror/amd-ucode-*' \
	'echo other > root/etc/apk/cache/musl-1-r0.4f2ed1a4.apk' \
	'echo other > iso/boot/amd-ucode.img' \
	'echo other > iso/boot/syslinux/ldlinux.c32'; do
	new_build
	(cd "$TMP/build" && eval "$bad")
	! list > /dev/null || fail "listed the packages after: $bad"
done

echo "All checks passed"
