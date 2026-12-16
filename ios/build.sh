#!/usr/bin/env bash
# Build the Homelab iPad app with Theos in Docker, then (unless --no-install) install it on the iPad.
#   PANEL_URL=http://192.168.1.50:8099 IPAD_SSH=root@192.168.1.60 ios/build.sh [--no-install]
# Needs: Docker, and for installing: SSH to a jailbroken iPad with dpkg + uikittools (uicache, uiopen).
# Fonts come from $FONTS_DIR (default ../fonts = Inter; see fonts/make_fonts.py to use another font).
set -euo pipefail
cd "$(dirname "$0")"
APP=$PWD/app
PANEL_URL=${PANEL_URL:-http://192.168.1.50:8099}
IPAD_SSH=${IPAD_SSH:-ipad}
FONTS_DIR=${FONTS_DIR:-../fonts}
docker image inspect panel-theos >/dev/null 2>&1 || docker build -q -t panel-theos build

# resources generated at build time (fonts + chime + icons)
cp "$FONTS_DIR"/Panel-{Light,Regular,Medium,Semibold,Bold}.ttf "$APP/Resources/"
python3 assets/make_chime.py "$APP/Resources/chime.wav"
if [ ! -f "$APP/Resources/Icon-76@2x.png" ] || [ assets/icon.html -nt "$APP/Resources/Icon-76@2x.png" ]; then
  for spec in 29:Icon-29 58:Icon-29@2x 40:Icon-40 80:Icon-40@2x 76:Icon-76 152:Icon-76@2x; do
    px=${spec%%:*}; name=${spec#*:}
    docker run --rm -u "$(id -u):$(id -g)" -v "$PWD/assets":/in:ro -v "$APP/Resources":/out zenika/alpine-chrome:latest \
      --no-sandbox --hide-scrollbars --force-device-scale-factor=1 --window-size=$px,$px \
      --screenshot=/out/$name.png file:///in/icon.html >/dev/null 2>&1
  done
fi

rm -rf "$APP/packages"
docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -e PANEL_URL="$PANEL_URL" -v "$APP":/src panel-theos \
  make package FINALPACKAGE=1 2>&1 | grep -vE 'warning: building for iOS, but linking in .tbd' | grep -E 'error|warning|Built package' || true
DEB=$(ls "$APP"/packages/*.deb 2>/dev/null | head -1)
[ -n "$DEB" ] || { echo "build failed"; exit 1; }
echo "built $(basename "$DEB") for $PANEL_URL"
[ "${1:-}" = "--no-install" ] && exit 0

scp -q -O "$DEB" "$IPAD_SSH":/var/mobile/homelab-panel.deb
ssh -o BatchMode=yes "$IPAD_SSH" 'dpkg -i /var/mobile/homelab-panel.deb >/dev/null && rm /var/mobile/homelab-panel.deb
  killall Homelab 2>/dev/null; sleep 1; uiopen homelab://; sleep 4; launchctl list | grep -E "com.homelab.panel(\.keeper)?"'
