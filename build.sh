#!/usr/bin/env bash
# NexaOS ISO builder — builds a bootable live/installable ISO based on Ubuntu 24.04 (noble).
# Run on an Ubuntu/Debian machine as root:   sudo ./build.sh
# Output: out/nexaos-<date>-amd64.iso
set -euo pipefail

SUITE="${SUITE:-noble}"
MIRROR="${MIRROR:-http://archive.ubuntu.com/ubuntu}"
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="${WORK:-$HERE/work}"
CHROOT="$WORK/chroot"
IMAGE="$WORK/image"
OUT="${OUT:-$HERE/out}"
COMP="${COMP:-zstd -Xcompression-level 6}"   # fast; use COMP=xz for a ~10% smaller ISO
T0=$SECONDS
step() { echo "==> [$(( (SECONDS-T0)/60 ))m$(( (SECONDS-T0)%60 ))s] $*"; }
ISO="$OUT/nexaos-$(date +%Y%m%d)-amd64.iso"

[[ $EUID -eq 0 ]] || { echo "Run as root: sudo $0" >&2; exit 1; }

step "Installing host build tools"
apt-get update
apt-get install -y --no-install-recommends debootstrap squashfs-tools xorriso grub-pc-bin grub-efi-amd64-bin \
                   grub-efi-amd64-signed shim-signed mtools dosfstools

cleanup() {
  for m in dev/pts dev proc sys run; do
    mountpoint -q "$CHROOT/$m" && umount -lf "$CHROOT/$m" || true
  done
}
trap cleanup EXIT

if [[ ! -x "$CHROOT/bin/bash" ]]; then
  step "Bootstrapping Ubuntu $SUITE"
  mkdir -p "$CHROOT"
  debootstrap --arch=amd64 --variant=minbase "$SUITE" "$CHROOT" "$MIRROR"
fi

step "Copying overlay + setup script into chroot"
cp -a "$HERE/overlay/." "$CHROOT/"
install -m 0755 "$HERE/config/chroot-setup.sh" "$CHROOT/tmp/chroot-setup.sh"
cp /etc/resolv.conf "$CHROOT/etc/resolv.conf"

for m in dev dev/pts proc sys; do mount --bind "/$m" "$CHROOT/$m"; done
# Don't let package scripts start services inside the chroot.
printf '#!/bin/sh\nexit 101\n' > "$CHROOT/usr/sbin/policy-rc.d"; chmod +x "$CHROOT/usr/sbin/policy-rc.d"
# Skip fsync during package installs (big speedup; safe because a failed build is just rerun).
echo force-unsafe-io > "$CHROOT/etc/dpkg/dpkg.cfg.d/99build-unsafe-io"

# If the build host sits behind a TLS-intercepting proxy, trust its CA during the build only.
EXTRA_ENV=()
if [[ -n "${SSL_CERT_FILE:-}" && -f "$SSL_CERT_FILE" ]]; then
  cp "$SSL_CERT_FILE" "$CHROOT/etc/build-ca.crt"
  echo 'Acquire::https::CAInfo "/etc/build-ca.crt";' > "$CHROOT/etc/apt/apt.conf.d/99build-ca"
  EXTRA_ENV=(CURL_CA_BUNDLE=/etc/build-ca.crt SSL_CERT_FILE=/etc/build-ca.crt)
fi

step "Configuring system inside chroot (this takes a while)"
chroot "$CHROOT" env SUITE="$SUITE" MIRROR="$MIRROR" "${EXTRA_ENV[@]}" /tmp/chroot-setup.sh
rm -f "$CHROOT/etc/build-ca.crt" "$CHROOT/etc/apt/apt.conf.d/99build-ca"

rm -f "$CHROOT/usr/sbin/policy-rc.d" "$CHROOT/etc/dpkg/dpkg.cfg.d/99build-unsafe-io"
cleanup
trap - EXIT

step "Building image tree"
rm -rf "$IMAGE"
mkdir -p "$IMAGE"/{casper,boot/grub,isolinux,.disk}
cp "$(ls -1 "$CHROOT"/boot/vmlinuz-* | sort -V | tail -1)" "$IMAGE/casper/vmlinuz"
cp "$(ls -1 "$CHROOT"/boot/initrd.img-* | sort -V | tail -1)" "$IMAGE/casper/initrd"
echo "NexaOS" > "$IMAGE/.disk/info"
touch "$IMAGE/nexaos"

step "Squashing filesystem ($COMP)"
chroot "$CHROOT" dpkg-query -W --showformat='${Package} ${Version}\n' > "$IMAGE/casper/filesystem.manifest"
mksquashfs "$CHROOT" "$IMAGE/casper/filesystem.squashfs" -comp $COMP -noappend -no-progress \
  -e tmp/chroot-setup.sh
du -sx --block-size=1 "$CHROOT" | cut -f1 > "$IMAGE/casper/filesystem.size"

cat > "$IMAGE/boot/grub/grub.cfg" <<'EOF'
search --set=root --file /nexaos
insmod all_video
set default="0"
set timeout=5
menuentry "Try or Install NexaOS" {
  linux /casper/vmlinuz boot=casper quiet splash ---
  initrd /casper/initrd
}
menuentry "NexaOS (safe graphics)" {
  linux /casper/vmlinuz boot=casper nomodeset ---
  initrd /casper/initrd
}
EOF

step "Creating hybrid BIOS+UEFI ISO"
mkdir -p "$OUT"
grub-mkrescue -o "$ISO" "$IMAGE" -- -volid NEXAOS
step "Done"
echo "Done: $ISO"
echo "Test it:  qemu-system-x86_64 -enable-kvm -m 4096 -smp 4 -cdrom '$ISO'"
echo "Or flash to USB with balenaEtcher / Ventoy / dd."
