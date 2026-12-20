#!/usr/bin/env bash
# Runs INSIDE the chroot. Installs desktop + compatibility layers (Wine, Waydroid, DMG tools).
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
export HOME=/root LC_ALL=C

SUITE="${SUITE:-noble}"
MIRROR="${MIRROR:-http://archive.ubuntu.com/ubuntu}"

echo nexaos > /etc/hostname
cat > /etc/apt/sources.list <<EOF
deb $MIRROR $SUITE main restricted universe multiverse
deb $MIRROR $SUITE-updates main restricted universe multiverse
deb $MIRROR $SUITE-security main restricted universe multiverse
EOF

dpkg --add-architecture i386          # 32-bit Windows programs need i386 Wine libs
apt-get update
apt-get install -y --no-install-recommends \
  systemd-sysv linux-generic casper discover laptop-detect os-prober \
  network-manager sudo locales ca-certificates curl wget gnupg file xdg-utils
apt-get install -y ubiquity ubiquity-frontend-gtk ubiquity-casper ubiquity-slideshow-ubuntu \
  || echo "WARN: ubiquity installer not available; ISO will be live-only"

# Desktop: Xfce (light, fast) on Xorg, with LightDM.
# Waydroid needs Wayland, so we also ship Weston and run Waydroid inside it when you open an APK.
apt-get install -y \
  xubuntu-desktop-minimal lightdm lightdm-gtk-greeter epiphany-browser \
  thunar file-roller xfce4-terminal weston

# ---------- .exe / .msi: Wine ----------
apt-get install -y wine wine64 wine32:i386 winetricks

# ---------- .dmg: extraction tools ----------
apt-get install -y dmg2img p7zip-full hfsprogs hfsplus libarchive-tools cpio xz-utils gzip

# ---------- .apk: Waydroid ----------
# Prefer the official Waydroid repo (newer); fall back to Ubuntu universe's waydroid package.
if curl -fsSL --max-time 20 https://repo.waydro.id/waydroid.gpg -o /usr/share/keyrings/waydroid.gpg; then
  echo "deb [signed-by=/usr/share/keyrings/waydroid.gpg] https://repo.waydro.id/ $SUITE main" \
    > /etc/apt/sources.list.d/waydroid.list
  apt-get update || { rm -f /etc/apt/sources.list.d/waydroid.list; apt-get update; }
else
  echo "NOTE: repo.waydro.id unreachable; using Ubuntu's waydroid package"
fi
apt-get install -y aapt || true
apt-get purge -y firefox snapd 2>/dev/null || true
apt-get install -y waydroid || echo "WARN: waydroid package unavailable for $SUITE"
# The Android image (~1 GB) is downloaded on first use via `nexa-android-setup`,
# which keeps the ISO small.

# ---------- Branding ----------
cat > /etc/os-release <<'EOF'
NAME="NexaOS"
PRETTY_NAME="NexaOS 1.0 (runs .exe, .apk, .dmg)"
ID=nexaos
ID_LIKE="ubuntu debian"
VERSION="1.0"
VERSION_ID="1.0"
HOME_URL="https://example.invalid/nexaos"
EOF
echo "Welcome to NexaOS — double-click any .exe, .apk or .dmg to run it." > /etc/motd

# ---------- File associations ----------
chmod 0755 /usr/local/bin/nexa-*
update-desktop-database /usr/share/applications || true
mkdir -p /etc/xdg
cat > /etc/xdg/mimeapps.list <<'EOF'
[Default Applications]
application/x-ms-dos-executable=nexa-open.desktop
application/x-msdownload=nexa-open.desktop
application/x-msi=nexa-open.desktop
application/x-ms-installer=nexa-open.desktop
application/vnd.microsoft.portable-executable=nexa-open.desktop
application/vnd.android.package-archive=nexa-open.desktop
application/x-apple-diskimage=nexa-open.desktop
EOF

locale-gen en_US.UTF-8
update-locale LANG=en_US.UTF-8

# Live user is created automatically by casper; give it the nexa tools in its menu.
# Point the finished system at the public Ubuntu mirror, whatever mirror the build used.
cat > /etc/apt/sources.list <<EOF
deb http://archive.ubuntu.com/ubuntu $SUITE main restricted universe multiverse
deb http://archive.ubuntu.com/ubuntu $SUITE-updates main restricted universe multiverse
deb http://security.ubuntu.com/ubuntu $SUITE-security main restricted universe multiverse
EOF

apt-get autoremove -y
apt-get clean
rm -rf /var/lib/apt/lists/* /tmp/* /etc/resolv.conf
truncate -s 0 /etc/machine-id
