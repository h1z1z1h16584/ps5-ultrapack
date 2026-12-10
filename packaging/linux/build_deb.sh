#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2024-2026 Knutwurst, https://github.com/knutwurst/ps5-ultrapack
# Additional terms under section 7 of the GPL apply, see the NOTICE file.
# Builds a .deb from the already-built "dist/PS5 UltraPack" folder.
# Run from repo root, after BUILD_LINUX_APP.sh. Needs dpkg-deb (Ubuntu/Debian).
set -euo pipefail
cd "$(dirname "$0")/../.."

APP_SRC="dist/PS5 UltraPack"
[[ -d "${APP_SRC}" ]] || {
    echo "build_deb.sh: ${APP_SRC} not found. Run ./BUILD_LINUX_APP.sh first." >&2
    exit 1
}

VERSION="$(python3 -c 'import re; m = re.search(r"^APP_VERSION\s*=\s*[\x22\x27]([^\x22\x27]+)[\x22\x27]", open("PS5_UltraPack.py", encoding="utf-8").read(), re.M); print(m.group(1) if m else "1.0")')"
PKG_NAME="ps5-ultrapack"
ARCH="amd64"
MAINTAINER="Knutwurst <https://github.com/knutwurst/ps5-ultrapack>"

STAGE="build/deb/${PKG_NAME}"
rm -rf "${STAGE}"
mkdir -p "${STAGE}/DEBIAN" \
         "${STAGE}/opt/${PKG_NAME}" \
         "${STAGE}/usr/bin" \
         "${STAGE}/usr/share/applications" \
         "${STAGE}/usr/share/icons/hicolor/256x256/apps" \
         "${STAGE}/usr/share/doc/${PKG_NAME}"

# Codespaces/workspace mounts can hand us 0777 dirs; dpkg-deb refuses DEBIAN/
# outside 0755..0775. Normalise permissions before staging anything.
chmod 755 "${STAGE}" "${STAGE}/DEBIAN" \
          "${STAGE}/opt" "${STAGE}/opt/${PKG_NAME}" \
          "${STAGE}/usr" "${STAGE}/usr/bin" \
          "${STAGE}/usr/share" "${STAGE}/usr/share/applications" \
          "${STAGE}/usr/share/icons" "${STAGE}/usr/share/icons/hicolor" \
          "${STAGE}/usr/share/icons/hicolor/256x256" \
          "${STAGE}/usr/share/icons/hicolor/256x256/apps" \
          "${STAGE}/usr/share/doc" "${STAGE}/usr/share/doc/${PKG_NAME}"

cp -a "${APP_SRC}/." "${STAGE}/opt/${PKG_NAME}/"
rm -f "${STAGE}/opt/${PKG_NAME}/install.sh"

cat > "${STAGE}/usr/bin/${PKG_NAME}" <<'INNER_EOF'
#!/bin/sh
exec "/opt/ps5-ultrapack/PS5 UltraPack" "$@"
INNER_EOF
chmod 755 "${STAGE}/usr/bin/${PKG_NAME}"

cat > "${STAGE}/usr/share/applications/${PKG_NAME}.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=PS5 UltraPack
Comment=PS5/PS4 package builder, packer and backporter
Exec=${PKG_NAME}
Icon=${PKG_NAME}
Terminal=false
Categories=Utility;
EOF

if [[ -f assets/icon/app-icon-256.png ]]; then
    cp assets/icon/app-icon-256.png \
       "${STAGE}/usr/share/icons/hicolor/256x256/apps/${PKG_NAME}.png"
else
    echo "build_deb.sh: assets/icon/app-icon-256.png missing, building without icon" >&2
fi

cp LICENSE NOTICE "${STAGE}/usr/share/doc/${PKG_NAME}/"

INSTALLED_SIZE="$(du -sk "${STAGE}/opt/${PKG_NAME}" | cut -f1)"
cat > "${STAGE}/DEBIAN/control" <<EOF
Package: ${PKG_NAME}
Version: ${VERSION}
Section: utils
Priority: optional
Architecture: ${ARCH}
Installed-Size: ${INSTALLED_SIZE}
Maintainer: ${MAINTAINER}
Depends: libx11-6, libxext6, libxrender1, libxrandr2, libxi6
Recommends: gio, libnotify-bin, p7zip-full
Description: PS5 UltraPack
 Desktop app that packs, converts, patches, backports and signs
 PS5/PS4 games, builds installable .pkg files, and works with
 .ffpfsc/.ffpfs/.exfat images.
EOF

cat > "${STAGE}/DEBIAN/postinst" <<'INNER_EOF'
#!/bin/sh
set -e
if command -v update-desktop-database >/dev/null; then
    update-desktop-database -q /usr/share/applications || true
fi
if command -v gtk-update-icon-cache >/dev/null; then
    gtk-update-icon-cache -q -t /usr/share/icons/hicolor || true
fi
exit 0
INNER_EOF
chmod 755 "${STAGE}/DEBIAN/postinst"

# final permission sweep: DEBIAN/ and everything above it must be 0755
chmod -R u+rwX,go+rX,go-w "${STAGE}"
chmod 755 "${STAGE}" "${STAGE}/DEBIAN"
find "${STAGE}/DEBIAN" -type f -exec chmod 644 {} +
find "${STAGE}/DEBIAN" -type d -exec chmod 755 {} +
chmod 755 "${STAGE}/DEBIAN/postinst"

DEB="dist/${PKG_NAME}_${VERSION}_${ARCH}.deb"
dpkg-deb --root-owner-group --build "${STAGE}" "${DEB}"
(cd dist && sha256sum "$(basename "${DEB}")" > "$(basename "${DEB}").sha256")

echo "Built: ${DEB}"
cat "${DEB}.sha256"
