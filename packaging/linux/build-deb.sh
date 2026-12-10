#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

SKIP_BUILD=false
CARGO_OFFLINE=false

for arg in "$@"; do
    case "$arg" in
        --skip-build)
            SKIP_BUILD=true
            ;;
        --offline)
            CARGO_OFFLINE=true
            ;;
        -h|--help)
            echo "Usage: $0 [--skip-build] [--offline]"
            exit 0
            ;;
        *)
            echo "Unknown option: $arg" >&2
            exit 1
            ;;
    esac
done

if [[ "$SKIP_BUILD" == false ]]; then
    BUILD_CMD=(cargo build --release)
    if [[ "$CARGO_OFFLINE" == true ]]; then
        BUILD_CMD+=(--offline)
    fi
    (cd "$REPO_ROOT" && "${BUILD_CMD[@]}")
fi

BINARY_PATH="${REPO_ROOT}/target/release/chromawall"
if [[ ! -f "$BINARY_PATH" ]]; then
    echo "Error: Release binary not found at $BINARY_PATH" >&2
    exit 1
fi

VERSION="$(sed -n 's/^version = "\([^"]*\)"/\1/p' "${REPO_ROOT}/Cargo.toml" | head -n 1)"
if [[ -z "$VERSION" ]]; then
    echo "Error: Could not extract version from Cargo.toml" >&2
    exit 1
fi

ARCH="$(dpkg --print-architecture)"
PKG_NAME="chromawall"
DEB_NAME="${PKG_NAME}_${VERSION}_${ARCH}.deb"
STAGING_DIR="${REPO_ROOT}/target/deb-staging/${PKG_NAME}_${VERSION}_${ARCH}"
OUT_DIR="${REPO_ROOT}/target/debian"
DEB_PATH="${OUT_DIR}/${DEB_NAME}"

rm -rf "$STAGING_DIR"
mkdir -p \
    "${STAGING_DIR}/DEBIAN" \
    "${STAGING_DIR}/usr/bin" \
    "${STAGING_DIR}/usr/share/applications" \
    "${STAGING_DIR}/usr/share/icons/hicolor/scalable/apps" \
    "${STAGING_DIR}/usr/share/doc/${PKG_NAME}" \
    "$OUT_DIR"

install -m 0755 "$BINARY_PATH" "${STAGING_DIR}/usr/bin/chromawall"
install -m 0644 "${SCRIPT_DIR}/chromawall.desktop" "${STAGING_DIR}/usr/share/applications/chromawall.desktop"
install -m 0644 "${SCRIPT_DIR}/chromawall.svg" "${STAGING_DIR}/usr/share/icons/hicolor/scalable/apps/chromawall.svg"
install -m 0644 "${REPO_ROOT}/README.md" "${STAGING_DIR}/usr/share/doc/${PKG_NAME}/README.md"

INSTALLED_SIZE="$(du -sk "${STAGING_DIR}/usr" | awk '{print $1}')"

cat > "${STAGING_DIR}/DEBIAN/control" <<EOF
Package: ${PKG_NAME}
Version: ${VERSION}
Section: utils
Priority: optional
Architecture: ${ARCH}
Maintainer: H N <nakturk@yahoo.com>
Homepage: https://github.com/nakturk/cw
Installed-Size: ${INSTALLED_SIZE}
Depends: libc6, libgtk-3-0t64 | libgtk-3-0, libayatana-appindicator3-1 | libappindicator3-1, libxdo3, libvulkan1, libx11-6, libxkbcommon0, libwayland-client0
Description: 4K GPU-accelerated procedural shader live wallpaper
 ChromaWall renders 4K procedural WGSL and Shadertoy-compatible GLSL
 shaders directly on the GPU via wgpu/Vulkan with near-zero CPU usage,
 hot-reload support, an on-demand egui settings UI, Smart Pause, and
 X11 desktop integration.
EOF

cat > "${STAGING_DIR}/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
    gtk-update-icon-cache -q -t -f /usr/share/icons/hicolor || true
fi
if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database -q /usr/share/applications || true
fi
EOF

cat > "${STAGING_DIR}/DEBIAN/postrm" <<'EOF'
#!/bin/sh
set -e
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
    gtk-update-icon-cache -q -t -f /usr/share/icons/hicolor || true
fi
if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database -q /usr/share/applications || true
fi
EOF

find "$STAGING_DIR" -type d -exec chmod 0755 {} +
chmod 0644 "${STAGING_DIR}/DEBIAN/control"
chmod 0755 "${STAGING_DIR}/DEBIAN/postinst" "${STAGING_DIR}/DEBIAN/postrm"

dpkg-deb --root-owner-group --build "$STAGING_DIR" "$DEB_PATH"

echo "Built package: ${DEB_PATH}"
echo "Install with:  sudo dpkg -i ${DEB_PATH}"
