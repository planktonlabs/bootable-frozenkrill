#!/bin/sh

set -ex

PROFILE=${1:?"Give profile: standard or extended"}
ARCH=${2:?"Give the arch"}

docker build -t bootable-frozenkrill-$ARCH scripts

docker run -v $(pwd)/iso_output:/iso_output -t bootable-frozenkrill-$ARCH:latest su - build -c "/build_iso.sh /iso_output $PROFILE $ARCH"