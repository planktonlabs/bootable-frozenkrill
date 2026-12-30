FROM alpine:3.25.1@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e
RUN apk add --no-cache alpine-sdk build-base apk-tools alpine-conf busybox \
	fakeroot syslinux xorriso squashfs-tools sudo mtools dosfstools grub-efi
# Pinned, because these scripts assemble the image. The commit hash also makes
# the mirror safe to use: gitlab.alpinelinux.org rejects GitHub Actions runners
# (HTTP 418), so fall back to Alpine's official GitHub mirror.
ARG APORTS_COMMIT=f081ef7b6f9f1bf3ae282b2d04f5b82a20e78adc
RUN git init -q aports && cd aports && \
	{ git fetch -q --depth=1 https://gitlab.alpinelinux.org/alpine/aports.git "$APORTS_COMMIT" || \
	git fetch -q --depth=1 https://github.com/alpinelinux/aports.git "$APORTS_COMMIT"; } && \
	git checkout -q FETCH_HEAD
RUN adduser build -G abuild --disabled-password && echo "%abuild ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/abuild
COPY mkimg.frozenkrill.sh aports/scripts/
COPY usbdisk.modules /etc/mkinitfs/features.d/
COPY build_iso.sh verify_iso_tree.sh list_packages.sh ./
COPY --chown=build APKBUILD aports/testing/frozenkrill/
RUN chown build: aports/testing/frozenkrill
