# bootable frozenkrill
These are a set of scripts that create a very lean [Alpine Linux](https://www.alpinelinux.org/) ISO file with the [frozenkrill](https://github.com/planktonlabs/frozenkrill) package available for offline installation.

[Alpine Linux](https://www.alpinelinux.org/) is a small, simple and secure Linux distribution that perfectly matches the minimalist philosophy of [frozenkrill](https://github.com/planktonlabs/frozenkrill).

## What the ISO changes for cold storage

It is a stock Alpine live system that runs from RAM, with these differences:

- **No saved configuration is applied.** Alpine normally applies one (`*.apkovl.tar.gz`) found on any attached drive, as root. This is off, so every boot starts clean and settings aren't kept.
- **No cloud setup.** Alpine's `tiny-cloud`, which runs scripts from a drive labelled `cidata`, is not included in the ISO.
- **No internal drives during boot.** Alpine takes packages, drivers and settings from any drive that it can read while it starts. This ISO starts with the drivers for USB drives only, so what is installed on the computer can't use its SATA, NVMe or eMMC drives to change the system. They only show up later, and aren't mounted.
- **No Wi-Fi, Bluetooth or mobile network, and no network over USB, Thunderbolt or FireWire.** The kernel refuses to load their drivers.
- **Memory is wiped when it's freed,** so that less of your secrets stays in it.

A network card inside the computer or in a dock is not configured at boot, but it isn't blocked: keep the cable unplugged.

**Boot with no other USB drive attached than the ISO's stick.** During boot, another USB drive can still supply packages or drivers, so a prepared one could take over the system. A card in a card reader and a drive in a dock count, too, because most are connected by USB: take them out. Plug in the drive with your transactions only after the login prompt appears.

This doesn't protect you from a computer whose firmware (BIOS or UEFI) was changed, or that starts from its internal drive although the stick is plugged in. So always pick the stick in the computer's boot menu. If you can choose, use one that was never connected to the internet, or whose internal drives you can disconnect.

## Getting the ISO

Download it from the [Releases page](https://github.com/planktonlabs/bootable-frozenkrill/releases) and [verify the signature](Release.md) before using it, or build it yourself.

### Building from scratch
You just need Linux and [Docker](https://docs.docker.com/desktop/install/linux-install/)

Then run:

```shell
$ ./generate_bootable_iso.sh extended x86_64
```

If everything goes fine, it will generate a `iso_output/alpine-frozenkrill_extended-edge-x86_64.iso`, and next to it a `.packages.txt` with the packages that are in it.

Use `standard` instead of `extended` for a smaller ISO with fewer tools.

The ISO can also be locally tested with QEMU, like:
```shell
$ ISO=iso_output/alpine-frozenkrill_extended-edge-x86_64.iso
$ qemu-system-x86_64 -m 4096 -device qemu-xhci -device usb-storage,drive=stick \
    -drive if=none,id=stick,format=raw,readonly=on,file=$ISO
```

## Writing to a USB stick

Use a USB stick, an SD card in a USB reader, or a DVD in a USB drive. The ISO doesn't start from internal DVD drives, or from internal card readers that aren't connected by USB.

Write the ISO byte by byte. Tools that unpack it instead, like UNetbootin, may drop the boot options that provide the protections above. The ISO starts from Ventoy, too, but Ventoy's own software runs first then, so you have to trust it as well. Ventoy also copies a large file while it shows "Mounting boot media, please wait", which can take several minutes on a slow stick.

If you downloaded the ISO, decompress it first with `gunzip`. Then find the USB stick, checking its size and model:

```shell
$ lsblk -d -o NAME,SIZE,MODEL,TRAN
```

Write to it, replacing `sdX`. **This erases the whole drive**, so make sure that it's the right one:

```shell
$ ISO=alpine-frozenkrill_extended-edge-x86_64.iso
$ sudo dd if=$ISO of=/dev/sdX bs=4M conv=fsync status=progress
```

Unplug it, plug it in again, find its name with `lsblk` again, because it can be another one now, and check that it was written correctly (no output means that it was):

```shell
$ sudo cmp -n $(stat -c %s $ISO) $ISO /dev/sdX
```

## Booting up

Disconnect every other USB drive, and turn off Secure Boot in the UEFI settings if it's on. Open the computer's boot menu, which is often on F12, F11, F9 or Esc, and pick the USB stick there. When the prompt login appears, type `root` and press enter (there is no password). If a `grub>` prompt appears instead, the ISO didn't find its own drive. Don't go on with it, and try another USB port or computer.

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

When you're done, write down the first address of the wallet. Then unmount the stick, and go on only if there is no error. If it says that the drive is busy, leave `/mnt` on every console first:
```shell
$ cd / && umount /mnt
```

Now check that everything is really on the stick, and not only in memory. Unplug it, plug it in again, find its name with `blkid`, because it can be another one now, and mount it without writing to it. Again, replace `vfat` if it has another `TYPE`:
```shell
$ mount -o ro -t vfat /dev/sdX1 /mnt && ls -l /mnt
```

Open the wallet from there with the saved copies of its keyfiles, and check that the first address is the one that you wrote down. Then unmount the stick again, and turn the computer off with `poweroff`. **Don't restart it into another system right away:** leave it off for a minute, because memory keeps its contents for a while.

## Development

`tests/run.sh` checks the scripts offline and only needs [shellcheck](https://www.shellcheck.net/). Each build also checks the finished ISO with `scripts/verify_iso_tree.sh`.

The base image and Alpine's image scripts are pinned in `scripts/Dockerfile`. The packages come from Alpine edge, which keeps changing, so two builds are not identical. `scripts/list_packages.sh` lists the exact ones that each ISO was made from.
