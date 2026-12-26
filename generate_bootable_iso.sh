#!/bin/sh

set -eu

usage() {
	echo "Usage: $0 standard|extended x86_64" >&2
	exit 2
}

[ $# -eq 2 ] || usage
PROFILE=$1
ARCH=$2
# These end up in a shell command inside the container, so accept known values only
case "$PROFILE/$ARCH" in
standard/x86_64 | extended/x86_64) ;;
*) usage ;;
esac

set -x
cd "$(dirname "$0")"
IMAGE=bootable-frozenkrill-$ARCH
docker build -t "$IMAGE" scripts
# Created here so that it belongs to the caller, not to root
mkdir -p iso_output
# --rm: the container holds the private key that signed the packages
docker run --rm -v "$PWD/iso_output:/iso_output" -t "$IMAGE" \
	su - build -c "/build_iso.sh /iso_output $PROFILE $ARCH"
