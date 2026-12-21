#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yi Ding
# SPDX-License-Identifier: GPL-2.0-or-later
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
OUT="${OUT:-$ROOT/packaging/ppa/out}"
WORK="$OUT/work"
ARTIFACTS="$OUT/artifacts"
DOWNLOADS="$OUT/downloads/openssh"

# The Ubuntu development-series source this backport is cut from. Version
# strings below omit the 1: epoch, as Debian file names do.
UBUNTU_VERSION="10.6p2-1ubuntu2"
PPA_VERSION="10.6p2-1ubuntu2~rk1"
UPSTREAM_VERSION="10.6p2"
EPOCH="1"
SOURCE="openssh"
BASE_URL="https://launchpad.net/ubuntu/+archive/primary/+sourcefiles/$SOURCE/$EPOCH:$UBUNTU_VERSION"
SOURCE_DIR="$WORK/$SOURCE-$UPSTREAM_VERSION"

ORIG="$DOWNLOADS/${SOURCE}_${UPSTREAM_VERSION}.orig.tar.xz"
DEBIAN_TAR="$DOWNLOADS/${SOURCE}_${UBUNTU_VERSION}.debian.tar.xz"
DSC="$DOWNLOADS/${SOURCE}_${UBUNTU_VERSION}.dsc"

download() {
    local name="$1"
    local destination="$2"

    if [[ -f "$destination" ]]; then
        return
    fi

    curl --fail --location --retry 3 \
        --output "$destination" \
        "$BASE_URL/$name"
}

mkdir -p "$WORK" "$ARTIFACTS" "$DOWNLOADS"

download "$(basename "$ORIG")" "$ORIG"
download "$(basename "$DEBIAN_TAR")" "$DEBIAN_TAR"
download "$(basename "$DSC")" "$DSC"

(
    cd "$DOWNLOADS"
    sha256sum --check <<'CHECKSUMS'
20e8db19f30863121a539f469012711ba9333cbcbc3bf6b3fd493308d77a7d61  openssh_10.6p2.orig.tar.xz
147982737adf8fa5b47328e63e5cb958ae315a115d0221c049b96e586d10a5d2  openssh_10.6p2-1ubuntu2.debian.tar.xz
52ba51cdea0a617e76ce285e98d1544f70c72ddcbaf44e20db315205ac9e91c6  openssh_10.6p2-1ubuntu2.dsc
CHECKSUMS
)

rm -rf "$SOURCE_DIR"
# The pinned digests above are the trust anchor; the uploader's key is not in
# the local keyrings, so dpkg-source's own signature check cannot pass.
dpkg-source --no-check --extract "$DSC" "$SOURCE_DIR"

changelog_tmp="$SOURCE_DIR/debian/changelog.ysp"
{
    cat "$ROOT/packaging/ppa/openssh/debian/changelog.entry"
    printf '\n'
    cat "$SOURCE_DIR/debian/changelog"
} > "$changelog_tmp"
mv "$changelog_tmp" "$SOURCE_DIR/debian/changelog"

grep -Fq "openssh ($EPOCH:$PPA_VERSION) resolute" "$SOURCE_DIR/debian/changelog"
if [[ "$(dpkg-parsechangelog -l "$SOURCE_DIR/debian/changelog" -S Version)" \
        != "$EPOCH:$PPA_VERSION" ]]; then
    echo "backport changelog entry is not the newest entry" >&2
    exit 1
fi

# -nc: the tree was extracted a moment ago, and debian/rules clean would need
# dh-runit and the other build dependencies on the packaging host.
(
    cd "$SOURCE_DIR"
    PATH=/usr/sbin:/usr/bin:/sbin:/bin \
        dpkg-buildpackage -S -sa -us -uc -d -nc
)

cp -f "$ORIG" "$ARTIFACTS/"
find "$WORK" -maxdepth 1 -type f \
    \( -name "${SOURCE}_${PPA_VERSION}.dsc" \
    -o -name "${SOURCE}_${PPA_VERSION}.debian.tar.*" \
    -o -name "${SOURCE}_${PPA_VERSION}_source.changes" \
    -o -name "${SOURCE}_${PPA_VERSION}_source.buildinfo" \) \
    -exec mv -f {} "$ARTIFACTS/" \;

echo "OpenSSH source package:"
ls -1 "$ARTIFACTS/${SOURCE}_${PPA_VERSION}"*
