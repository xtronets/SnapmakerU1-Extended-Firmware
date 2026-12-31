#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# SPDX-FileCopyrightText: Copyright (c) 2026 @xtronets
#
# Add the Polish GUI to a finished paxx12 image, and the features of this fork that paxx12 does not have yet
# (EXTRA_OVERLAYS). Nothing else in the image changes.

if [[ $# -ne 4 ]]; then
  echo "Usage: $0 <firmware-repo-with-built-tools> <in.bin> <out.bin> <todo.json>"
  exit 1
fi
if [[ $(id -u) -ne 0 ]]; then
  echo "Error: must run as root, squashfs has to keep file owners"
  exit 1
fi

set -eo pipefail

REPO="$(realpath "$1")"
IN="$(realpath "$2")"
OUT="$(realpath -m "$3")"
TODO="$(realpath -m "$4")"
OVERLAY="$(realpath "$(dirname "$0")/..")"
FORK="$(realpath "$OVERLAY/../../../..")"
# Overlays of this fork with only new files (`root/`), copied as `create_firmware.sh` does. Drop one when a
# paxx12 release includes it. auto_release.sh rebuilds when they change.
EXTRA_OVERLAYS=(
  overlays/firmware-extended/43-feature-switch-print-extruder   # SWITCH_PRINT_EXTRUDER, paxx12 PR #1054
)

WORK="$(mktemp -d -p "$(dirname "$OUT")")"
trap 'rm -rf "$WORK"' EXIT
BUILD="$WORK/fw"
ROOTFS="$BUILD/rootfs"

"$REPO/scripts/helpers/unpack_firmware.sh" "$IN" "$BUILD" > /dev/null
unsquashfs -q -n -d "$ROOTFS" "$BUILD/rk-unpacked/rootfs.img"

CREATE_FIRMWARE=1 ROOTFS_DIR="$ROOTFS" I18N_TODO="$TODO" \
  "$OVERLAY/scripts/01-gui-polish.sh"

for extra in "${EXTRA_OVERLAYS[@]}"; do
  if [[ -e "$FORK/$extra/patches" || -e "$FORK/$extra/scripts" ]]; then
    echo "Error: $extra has patches or scripts, which this script does not apply"
    exit 1
  fi
  echo ">> Adding $extra..."
  cp -r "$FORK/$extra/root/." "$ROOTFS/"
done

echo ">> Repacking..."
rm "$BUILD/rk-unpacked/rootfs.img"
mksquashfs "$ROOTFS" "$BUILD/rk-unpacked/rootfs.img" -comp zstd -quiet -no-progress
"$REPO/scripts/helpers/pack_firmware.sh" "$BUILD" "$OUT" > /dev/null

echo ">> Verifying the new image..."
"$REPO/scripts/helpers/unpack_firmware.sh" "$OUT" "$WORK/check" > /dev/null
cmp "$BUILD/rk-unpacked/rootfs.img" "$WORK/check/rk-unpacked/rootfs.img"
unsquashfs -cat "$WORK/check/rk-unpacked/rootfs.img" home/lava/resource/locales/tr-TR.json |
  python3 -c 'import json, sys; assert json.load(sys.stdin)["language_name"] == "Polski"'
for extra in "${EXTRA_OVERLAYS[@]}"; do
  (cd "$FORK/$extra/root" && find . -type f) | while read -r f; do
    unsquashfs -cat "$WORK/check/rk-unpacked/rootfs.img" "${f#./}" | cmp - "$FORK/$extra/root/$f"
  done
done
echo ">> Done: $OUT"
