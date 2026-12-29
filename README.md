# bootable frozenkrill
These are a set of scripts that create a very lean [Alpine Linux](https://www.alpinelinux.org/) ISO file with the [frozenkrill](https://github.com/planktonlabs/frozenkrill) package available for offline installation.

[Alpine Linux](https://www.alpinelinux.org/) is a small, simple and secure Linux distribution that perfectly matches the minimalist philosophy of [frozenkrill](https://github.com/planktonlabs/frozenkrill).

## What the ISO changes for cold storage

It is a stock Alpine live system that runs from RAM, with these differences:

- **No saved configuration is applied.** Alpine normally applies one (`*.apkovl.tar.gz`) found on any attached drive, as root. This is off, so every boot starts clean and settings aren't kept.
- **No cloud setup.** Alpine's `tiny-cloud`, which runs scripts from a drive labelled `cidata`, is not included in the ISO.
- **No Wi-Fi or Bluetooth.** The kernel refuses to load their drivers.

Wired network is not configured at boot, but it isn't blocked: keep the cable unplugged.

**Boot with no other drive attached than the ISO's USB stick.** During boot, other drives can still supply packages, drivers or a boot menu, so a prepared drive could take over the system. Plug in the drive with your transactions only after the login prompt appears. Internal drives count too: use a computer without one, or disconnect it, if others may have written to it.

## Getting the ISO

Download it from the [Releases page](https://github.com/planktonlabs/bootable-frozenkrill/releases) and [verify the signature](Release.md) before using it, or build it yourself.

### Building from scratch
You just need Linux and [Docker](https://docs.docker.com/desktop/install/linux-install/)

Then run:

```shell
$ ./generate_bootable_iso.sh extended x86_64
```

If everything goes fine, it will generate a `iso_output/alpine-frozenkrill_extended-edge-x86_64.iso`

Use `standard` instead of `extended` for a smaller ISO with fewer tools.

The ISO can also be locally tested with QEMU, like:
```shell
$ qemu-system-x86_64 -m 4096 -cdrom iso_output/alpine-frozenkrill_extended-edge-x86_64.iso
```

## Writing to a USB stick

Write the ISO byte by byte. Tools that unpack it instead, like UNetbootin, may drop the boot options that provide the protections above.

If you downloaded the ISO, decompress it first with `gunzip`. Then find the USB stick, checking its size and model:

```shell
$ lsblk -d -o NAME,SIZE,MODEL,TRAN
```

Write to it, replacing `sdX`. **This erases the whole drive**, so make sure that it's the right one:

```shell
$ ISO=alpine-frozenkrill_extended-edge-x86_64.iso
$ sudo dd if=$ISO of=/dev/sdX bs=4M conv=fsync status=progress
```

Unplug it, plug it again and check that it was written correctly (no output means that it was):

```shell
$ sudo cmp -n $(stat -c %s $ISO) $ISO /dev/sdX
```

## Booting up

Disconnect every other drive, boot the usb stick and when the prompt login appears, type `root` and press enter (there is no password)

Before anything, do a sanity check on the entropy source with:
```shell
$ apk add rng-tools
$ rngtest -c 1000 < /dev/random
```
It should run fast and generate a failure rate much smaller than 1%

Note: this doesn't guarantee that the system's entropy is perfect or even good, it just makes sure it isn't complete garbage

Then run:
```shell
$ apk add frozenkrill
```

Now the `frozenkrill` command is available, test it with:
```shell
$ frozenkrill --help
```

### Creating a wallet on a USB stick

The system runs from RAM: **a wallet that isn't saved to a drive is lost when the computer is turned off.**

After logging in, run `blkid`, plug in the USB stick that will keep the wallet, and run `blkid` again. The new line is the stick, like `/dev/sdb1: UUID="1234-ABCD" TYPE="vfat"`. If there are several new lines, use a stick with a single partition instead. Mount it, replacing `sdX1` with its name, and `vfat` with its `TYPE` if that's another one. This also tries to write to it:
```shell
$ mount -t vfat /dev/sdX1 /mnt && cd /mnt && rm "$(mktemp -p .)" && pwd
```

**Go on only if it prints `/mnt`.** After an error, the wallet wouldn't be saved to the stick. If it says that the drive is busy, the stick was probably plugged in during boot: turn the computer off and boot again without it.

Now use `frozenkrill` according to the [official documentation](https://github.com/planktonlabs/frozenkrill#quick-start-in-interactive-mode). It saves to the current directory, unless you give it another path.

**Save a copy of every keyfile that you pick to a drive, too.** The wallet doesn't open without them, and a keyfile that is only in RAM is lost when the computer is turned off.

When you're done, check that the wallet is on the stick, and that it opens with the saved copies of its keyfiles. Then unmount the stick before you unplug it or turn the computer off:
```shell
$ ls -l /mnt
$ cd / && umount /mnt
```

## Development

`tests/run.sh` checks the scripts offline and only needs [shellcheck](https://www.shellcheck.net/). Each build also checks the finished ISO with `scripts/verify_iso_tree.sh`.

The base image and Alpine's image scripts are pinned in `scripts/Dockerfile`. The packages come from Alpine edge, which keeps changing, so two builds are not identical.
