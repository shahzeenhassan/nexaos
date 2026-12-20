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
  xubuntu-desktop-minimal lightdm lightdm-gtk-greeter \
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

# ---------- Web browser: Firefox from Mozilla's official APT repo (a real .deb, not a snap) ----------
install -d -m 0755 /etc/apt/keyrings
if curl -fsSL --max-time 30 https://packages.mozilla.org/apt/repo-signing-key.gpg \
     -o /etc/apt/keyrings/packages.mozilla.org.asc; then
  echo "deb [signed-by=/etc/apt/keyrings/packages.mozilla.org.asc] https://packages.mozilla.org/apt mozilla main" \
    > /etc/apt/sources.list.d/mozilla.list
  # Prefer Mozilla's firefox over Ubuntu's snap-installer stub.
  cat > /etc/apt/preferences.d/mozilla <<'EOF'
Package: *
Pin: origin packages.mozilla.org
Pin-Priority: 1000
EOF
  apt-get update
fi
if apt-get install -y firefox && [ -x /usr/lib/firefox/firefox ]; then
  BROWSER=firefox
else
  echo "WARN: Firefox unavailable; installing GNOME Web instead"
  rm -f /etc/apt/sources.list.d/mozilla.list /etc/apt/preferences.d/mozilla
  apt-get update; apt-get purge -y firefox || true
  apt-get install -y epiphany-browser
  BROWSER=epiphany
fi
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
chmod 0600 /etc/netplan/01-network-manager-all.yaml   # netplan refuses world-readable configs
update-desktop-database /usr/share/applications || true
mkdir -p /etc/xdg
# Make the browser the default everywhere (Xfce menu "Web Browser", links, downloads of web pages).
for f in /etc/xdg/xfce4/helpers.rc /etc/xdg/xdg-xubuntu/xfce4/helpers.rc; do
  [ -f "$f" ] && sed -i "s/^WebBrowser=.*/WebBrowser=$BROWSER/" "$f"
done
if [ "$BROWSER" = firefox ]; then BDESK=firefox.desktop; else BDESK=org.gnome.Epiphany.desktop; fi
update-alternatives --set x-www-browser "$(command -v $BROWSER)" 2>/dev/null || true

# Browser button on the panel, right after the menu button.
PANEL=/etc/xdg/xdg-xubuntu/xfce4/panel/default.xml
if [ -f "$PANEL" ] && ! grep -q 'plugin-20' "$PANEL"; then
  sed -i '/name="plugin-ids"/,/<\/property>/ s|^\(\s*\)<value type="int" value="1"/>|&\n\1<value type="int" value="20"/>|' "$PANEL"
  sed -i 's|^\(\s*\)<property name="plugin-1" type="string" value="whiskermenu"/>|&\n\1<property name="plugin-20" type="string" value="launcher"><property name="items" type="array"><value type="string" value="browser.desktop"/></property></property>|' "$PANEL"
  mkdir -p /etc/skel/.config/xfce4/panel/launcher-20
  cat > /etc/skel/.config/xfce4/panel/launcher-20/browser.desktop <<EOF
[Desktop Entry]
Type=Application
Name=Web Browser
Comment=Browse the web and download files
Exec=exo-open --launch WebBrowser %u
Icon=$BROWSER
Terminal=false
EOF
fi

cat > /etc/xdg/mimeapps.list <<EOF
[Default Applications]
x-scheme-handler/http=$BDESK
x-scheme-handler/https=$BDESK
text/html=$BDESK
application/xhtml+xml=$BDESK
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
