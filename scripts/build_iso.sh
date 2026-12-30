#!/bin/sh

set -eux

OUT_DIR=${1:?"Give output dir"}
PROFILE=${2:?"Give profile: standard or extended"}
ARCH=${3:?"Provide the arch"}
REPO=/home/build/packages/testing
ISO_DIR=/home/build/iso
WORK_DIR=/home/build/work
TREE=/home/build/iso_tree
NAME=alpine-frozenkrill_$PROFILE-edge-$ARCH
ALPINE=https://dl-cdn.alpinelinux.org/alpine/edge
mkdir -p "$REPO" "$ISO_DIR" "$WORK_DIR"

# One signing key per build. The ISO trusts it, so it must not outlive the
# container or be stored in a layer of the docker image.
abuild-keygen -nia

cd /aports/testing/frozenkrill
abuild -r

# Run mkimage.sh as the build user, not root: apk-tools 3 rejects the
# --no-chown flag it passes (now an alias of --usermode) when run as root.
# As the build user it trusts the key from ~/.abuild/abuild.conf, the one
# that signed the local repository above, so our package stays
# signature-verified in the image.
sh /aports/scripts/mkimage.sh \
	--tag edge --workdir "$WORK_DIR" --outdir "$ISO_DIR" --arch "$ARCH" \
	--repository "$ALPINE/main" \
	--repository "$ALPINE/testing" \
	--repository "$ALPINE/community" \
	--repository "$REPO" \
	--profile "frozenkrill_$PROFILE"

xorriso -osirrox on -indev "$ISO_DIR/$NAME.iso" \
	-extract / "$TREE"
sh /verify_iso_tree.sh "$TREE" "$REPO/$ARCH"/frozenkrill-*.apk
sh /list_packages.sh "$TREE" "$WORK_DIR/apkroot-$ARCH" > "$ISO_DIR/$NAME.packages.txt"

# The output volume may belong to another user
sudo cp "$ISO_DIR"/* "$OUT_DIR/"
