# NexaOS

A custom Linux distribution (based on Ubuntu 24.04, Xfce desktop) where you can **double-click
`.exe`, `.msi`, `.apk` and `.dmg` files** and NexaOS opens each one with the right handler.

| File | How NexaOS runs it | What to expect |
|------|--------------------|----------------|
| `.exe`, `.msi` | **Wine** (32- and 64-bit) | Most Windows apps and many games work. Anti-cheat games and some DRM don't. |
| `.apk` | **Waydroid**: a full Android system in a container, sharing the Linux kernel | Most apps run at near-native speed. On first use it downloads Android (~1 GB). |
| `.dmg` | Extracts the disk image and unpacks any `.pkg` installers inside. Then it opens the Linux or Windows build if the DMG includes one, or tries **Darling** if installed | **Limited.** No Linux system can run macOS apps reliably. Darling is experimental and only runs simple command-line programs. |

![NexaOS desktop](screenshot-desktop.png)

## Download

Get the ISO from the [Releases page](https://github.com/shahzeenhassan/nexaos/releases).
GitHub limits release files to 2 GB, so the ISO comes in two parts. A GitHub Actions workflow builds it and publishes each release (push a `v*` tag, or run it from the Actions tab). Join the parts after downloading:

```bash
cat nexaos-*-amd64.iso.part-* > nexaos-amd64.iso
sha256sum nexaos-amd64.iso   # compare with SHA256SUMS on the release
```

On Windows (Command Prompt):

```
copy /b nexaos-*.part-aa + nexaos-*.part-ab nexaos-amd64.iso
```

## Build the ISO yourself

You need an Ubuntu or Debian machine (or VM) with about 20 GB free and internet access.

```bash
sudo ./build.sh
```

The output is `out/nexaos-YYYYMMDD-amd64.iso`, a hybrid BIOS and UEFI ISO.

Test it in a VM:

```bash
qemu-system-x86_64 -enable-kvm -m 4096 -smp 4 -cdrom out/nexaos-*-amd64.iso
```

Or write it to a USB stick with balenaEtcher or Ventoy, then boot from it. Pick **Try or Install NexaOS**.
The desktop has an installer that puts NexaOS on your disk.

## Run on iPhone or iPad (UTM)

`utm/NexaOS.utm.zip` is a ready-made UTM virtual machine: x86_64 (Q35), 2 CPU cores, 2 GB RAM,
a 25 GB disk, VirtIO graphics, e1000 network and BIOS boot.

1. Install **UTM SE** from the App Store, or the full UTM from getutm.app (much faster with JIT).
2. Download `NexaOS.utm.zip` and tap it in the Files app to unzip it into `NexaOS.utm`.
3. In UTM tap **+** › **Open…** and pick `NexaOS.utm`.
4. Tap the VM, tap the CD/DVD drive › **Browse…** and pick `nexaos-amd64.iso`, then press play.

Expect it to be slow: iOS doesn't let UTM use hardware virtualization, so it emulates a whole PC.
To rebuild the bundle with other settings, edit and run `python3 utm/make-utm.py utm` (needs `qemu-img`).

## Layout

```
build.sh                    # host side: debootstrap → chroot → squashfs → ISO
config/chroot-setup.sh      # inside the image: desktop, Wine, Waydroid, DMG tools, branding, file associations
overlay/                    # copied into the root filesystem as-is
  usr/local/bin/nexa-open           # universal launcher (detects type by extension or magic bytes)
  usr/local/bin/nexa-apk            # installs and launches APKs in Waydroid (nested Weston on X11)
  usr/local/bin/nexa-android-setup  # first-run Android image download (GAPPS=1 for Play Store)
  usr/local/bin/nexa-dmg            # DMG and .pkg extractor, Darling hook
  usr/share/applications/*.desktop  # file associations and the "Android" menu entry
```

## Command line

```bash
nexa-open setup.exe
nexa-open whatsapp.apk
nexa-open SomeApp.dmg
```

## Notes

- **Android with the Play Store:** run `sudo GAPPS=1 nexa-android-setup` before you open your first APK.
- **Waydroid** needs a CPU with SSE4.2 and works best on Intel or AMD graphics. NVIDIA cards need software rendering.
- **Darling (macOS layer)** isn't in the Ubuntu repositories. To add it, build it from https://github.com/darlinghq/darling
  inside `config/chroot-setup.sh`, or install a release `.deb`.
- Customise the image by editing the package lists in `config/chroot-setup.sh`.
  Rebuilds reuse `work/chroot`. Delete `work/` to start fresh.
