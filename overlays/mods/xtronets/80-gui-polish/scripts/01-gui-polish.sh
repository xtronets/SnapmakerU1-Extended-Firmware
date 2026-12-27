#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# SPDX-PackageHomePage: https://github.com/paxx12-snapmaker-u1/SnapmakerU1-Extended-Firmware
# SPDX-FileCopyrightText: Copyright (c) 2026 @xtronets
#
# Polish language for the stock Snapmaker touchscreen GUI.
#
# The stock GUI (/usr/bin/gui) reads its texts from JSON files, but the list
# of languages and their menu names are compiled into the binary. Polish
# therefore takes over the Turkish slot (tr-TR):
#   1. the tr-TR UI and error-message JSON files are replaced with Polish,
#   2. the menu label "Türkçe" in /usr/bin/gui is changed to "Polski".
#   3. the Firmware Config web page gets its Polish texts (webui/).
# The label lives in a fixed-size, NUL-padded slot, so the binary layout does
# not change. The build fails if the label is not found exactly once.

set -eo pipefail

if [[ -z "$CREATE_FIRMWARE" ]]; then
  echo "Error: This script should be run within the create_firmware.sh environment."
  exit 1
fi

CUR_DIR="$(realpath "$(dirname "$0")")"
RES_DIR="$ROOTFS_DIR/home/lava/resource"
GUI_BIN="$ROOTFS_DIR/usr/bin/gui"

install_as() {
  local src="$1" dst="$2"
  if [[ ! -f "$dst" ]]; then
    echo "!! Expected stock file $dst not found, refusing to continue."
    exit 1
  fi
  # Keep owner and mode of the stock file
  install -m "$(stat -c '%a' "$dst")" -o "$(stat -c '%u' "$dst")" -g "$(stat -c '%g' "$dst")" "$src" "$dst"
  echo "[+] Installed $(basename "$src") as ${dst#"$ROOTFS_DIR"}"
}

echo ">> Matching the Polish translation to this firmware's English texts..."
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT
mkdir "$WORK_DIR/stock"
cp "$RES_DIR/locales/en-GB.json" "$RES_DIR/text/exception_en-GB.json" "$WORK_DIR/stock/"
python3 "$CUR_DIR/../i18n/i18n.py" merge "$WORK_DIR/stock" "$WORK_DIR/out"
# Set by i18n/patch_image.sh to get the list of texts left in English
todo_web="$WORK_DIR/out/todo_web.json"
python3 "$CUR_DIR/../webui/webui.py" install "$ROOTFS_DIR/usr/local/share/firmware-config" "$todo_web"
if [[ -n "$I18N_TODO" ]]; then
  jq --slurpfile web "$todo_web" '. + {web: $web[0]}' "$WORK_DIR/out/todo.json" > "$I18N_TODO"
fi

install_as "$WORK_DIR/out/pl.json" "$RES_DIR/locales/tr-TR.json"
install_as "$WORK_DIR/out/exception_pl.json" "$RES_DIR/text/exception_tr-TR.json"

echo ">> Renaming the Turkish menu entry to Polski in /usr/bin/gui..."
python3 - "$GUI_BIN" <<'EOF'
import sys

path = sys.argv[1]
old = "Türkçe".encode() + b"\0"
new = "Polski".encode()
new += b"\0" * (len(old) - len(new))

data = open(path, "rb").read()
count = data.count(old)
if count != 1:
    sys.exit(f"!! Expected exactly one 'Türkçe' label in {path}, found {count}")

with open(path, "r+b") as f:
    f.seek(data.index(old))
    f.write(new)
print("[+] Patched language label at offset", hex(data.index(old)))
EOF
