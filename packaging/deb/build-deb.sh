#!/usr/bin/env bash
# =========================================================================
# DocuSpace Debian wrapper package builder
# Packages the repository as /opt/docuspace plus a systemd unit and the
# `docuspace` management CLI. Runtime services are provided by Docker Compose.
# =========================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
OUTPUT_DIR="${DOCUSPACE_DEB_OUTPUT_DIR:-${PROJECT_ROOT}/dist}"

VERSION="$(sed -n 's/^## \[\([^]]*\)\].*/\1/p' "${PROJECT_ROOT}/CHANGELOG.md" | grep -m1 '^[0-9]')"
if [ -z "${VERSION}" ]; then
  echo "[!] Unable to derive package version from CHANGELOG.md" >&2
  exit 1
fi

STAGE="$(mktemp -d)"
trap 'rm -rf "${STAGE}"' EXIT

echo "[*] Packaging DocuSpace ${VERSION} (all architecture)..."

install -d \
  "${STAGE}/DEBIAN" \
  "${STAGE}/usr/bin" \
  "${STAGE}/usr/lib/systemd/system" \
  "${STAGE}/opt/docuspace"

# --- Application tree in /opt/docuspace (sources + compose stack) ---------
tar -C "${PROJECT_ROOT}" \
  --exclude='./.git' \
  --exclude='./.github' \
  --exclude='./node_modules' \
  --exclude='./dist' \
  --exclude='./.env' \
  --exclude='./packaging' \
  --exclude='*__pycache__*' \
  --exclude='*.pyc' \
  --exclude='*.pytest_cache*' \
  -cf - . | tar -C "${STAGE}/opt/docuspace" -xf -

# --- Management CLI and systemd unit --------------------------------------
install -m 0755 "${SCRIPT_DIR}/docuspace" "${STAGE}/usr/bin/docuspace"
install -m 0644 "${SCRIPT_DIR}/docuspace.service" "${STAGE}/usr/lib/systemd/system/docuspace.service"

# --- control ---------------------------------------------------------------
INSTALLED_SIZE_KB="$(du -sk "${STAGE}/opt/docuspace" | cut -f1)"
sed -e "s/@VERSION@/${VERSION}/g" \
    -e "s/@INSTALLED_SIZE@/${INSTALLED_SIZE_KB}/g" \
    "${SCRIPT_DIR}/control" > "${STAGE}/DEBIAN/control"

for maintainer_script in postinst prerm postrm; do
  install -m 0755 "${SCRIPT_DIR}/${maintainer_script}" "${STAGE}/DEBIAN/${maintainer_script}"
done

install -d "${OUTPUT_DIR}"
DEB_PATH="${OUTPUT_DIR}/docuspace_${VERSION}_all.deb"
if dpkg-deb --root-owner-groups --help > /dev/null 2>&1; then
  dpkg-deb --root-owner-groups --build "${STAGE}" "${DEB_PATH}" > /dev/null
else
  dpkg-deb --build "${STAGE}" "${DEB_PATH}" > /dev/null
fi

echo "[+] Built ${DEB_PATH}"
dpkg-deb --info "${DEB_PATH}"
