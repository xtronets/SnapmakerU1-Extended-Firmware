#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# SPDX-FileCopyrightText: Copyright (c) 2026 @xtronets
#
# Watch paxx12 releases and publish each new `extended` image with the Polish GUI.
# Run by .github/workflows/polish_firmware.yaml (as root, needs gh, jq, squashfs-tools).
#
#   rolling build      -> release `pl-rolling`, replaced every time
#   versioned release  -> release `<tag>-pl`, one per version
#
# A release remembers its source in a comment in its notes:
#   <!-- polish-gui src=<sha256> i18n=<commit> todo=<count> -->
# It is rebuilt when the paxx12 image or the translation changes.
# FORCE=true always rebuilds.

set -eo pipefail

FW_REPO="$(realpath "${1:?Usage: $0 <firmware-repo-with-built-tools>}")"
UPSTREAM="${UPSTREAM:-paxx12-snapmaker-u1/SnapmakerU1-Extended-Firmware}"
: "${GITHUB_REPOSITORY:?}" "${TARGET_SHA:?}"
HERE="$(realpath "$(dirname "$0")")"
# The translation and the fork's extra overlays (patch_image.sh): a change to either rebuilds the releases
I18N_SHA="$(git -C "$HERE" log -1 --format=%h -- "$HERE/.." "$HERE/../../../../firmware-extended/43-feature-switch-print-extruder")"

process() {
  local rel="$1" tag name pre asset file src url pl_tag title body marker
  tag="$(jq -r .tag_name <<< "$rel")"
  name="$(jq -r .name <<< "$rel")"
  pre="$(jq -r .prerelease <<< "$rel")"
  asset="$(jq -c '[.assets[] | select(.name | test("^U1_extended_.*_upgrade\\.bin$"))][0] // empty' <<< "$rel")"
  if [[ -z "$asset" ]]; then
    echo ">> $name: no extended image (yet), skipping"
    return
  fi
  file="$(jq -r .name <<< "$asset")"
  url="$(jq -r .browser_download_url <<< "$asset")"
  src="$(jq -r '.digest // "" | ltrimstr("sha256:")' <<< "$asset")"
  if [[ ! "$src" =~ ^[0-9a-f]{64}$ ]]; then
    echo "!! $file has no SHA-256 digest on GitHub"
    return 1
  fi

  if [[ "$tag" == rolling ]]; then pl_tag=pl-rolling; else pl_tag="$tag-pl"; fi
  title="Polskie GUI: ${name#Rolling: }"

  body="$(jq -r --arg t "$pl_tag" '.[] | select(.tag_name == $t) | .body' <<< "$OWN")"
  marker="$(grep -o '<!-- polish-gui .*-->' <<< "$body" | head -n1 || true)"
  if [[ "$FORCE" != true && "$marker" == *"src=$src i18n=$I18N_SHA "* ]]; then
    echo ">> $name: already published as $pl_tag"
    return
  fi

  echo ">> $name: building $pl_tag"
  local work out todo count note sum
  work="$(mktemp -d -p "$PWD")"
  curl -fsSL --retry 3 -o "$work/in.bin" "$url"
  echo "$src  $work/in.bin" | sha256sum -c --quiet

  out="$work/${file%_upgrade.bin}-pl_upgrade.bin"
  todo="$work/todo.json"
  "$HERE/patch_image.sh" "$FW_REPO" "$work/in.bin" "$out" "$todo"
  count="$(jq '(.ui | length) + (.errors | length) + (.web | length)' "$todo")"
  sum="$(sha256sum "$out" | cut -d' ' -f1)"

  if [[ "$count" == 0 ]]; then
    note="Tłumaczenie jest kompletne."
  else
    note="**$count nowych lub zmienionych tekstów jest jeszcze po angielsku** (lista w \`todo.json\`)."
  fi
  cat > "$work/notes.md" <<NOTES
Polski ekran dotykowy i strona Firmware Config dla Snapmakera U1, doklejone automatycznie do wydania **[$name](https://github.com/$UPSTREAM/releases/tag/$tag)** od paxx12. $note

## Instalacja
1. Pobierz \`$(basename "$out")\`.
2. Wgraj jak zwykłą aktualizację lokalną (pendrive albo firmware-config).
3. Na ekranie wybierz język **Polski** (zajmuje miejsce tureckiego).
4. Strona Firmware Config jest od razu po polsku. Jeśli widać starą wersję, odśwież ją przez Ctrl+F5.

## Ręczna zmiana głowicy w trakcie druku
Obraz ma też polecenie \`SWITCH_PRINT_EXTRUDER EXTRUDER=<0-3>\`, zgłoszone do paxx12 w [PR #1054](https://github.com/$UPSTREAM/pull/1054). Wpisane w konsoli Fluidd lub Mainsail w trakcie druku pauzuje wydruk i kończy go na wybranej głowicy (0 = T1 … 3 = T4), tak jak fabryczne auto-uzupełnianie filamentu. Wymaga tej samej dyszy i tego samego typu filamentu, inny typ tylko z \`FORCE=1\`.

Poza tym firmware jest identyczny z wydaniem paxx12. Aktualizacja przez kanał paxx12 w firmware-config wgra wersję bez polskiego. Obraz powstał automatycznie i nie był testowany na drukarce.

SHA-256: \`$sum\`

*English: the paxx12 build linked above with a Polish translation of the stock touchscreen GUI (in the Turkish slot) and of the Firmware Config page, plus \`SWITCH_PRINT_EXTRUDER\` (paxx12 PR #1054). Built automatically, not tested on a printer.*

<!-- polish-gui src=$src i18n=$I18N_SHA todo=$count -->
NOTES

  local files=("$out")
  if [[ "$count" != 0 ]]; then files+=("$todo"); fi
  # The new image is ready, so the old release can go. Its tag moves along.
  if jq -e --arg t "$pl_tag" 'any(.[]; .tag_name == $t)' <<< "$OWN" > /dev/null; then
    gh release delete "$pl_tag" --repo "$GITHUB_REPOSITORY" --yes --cleanup-tag
  fi
  gh release create "$pl_tag" "${files[@]}" --repo "$GITHUB_REPOSITORY" --target "$TARGET_SHA" \
    --title "$title" --notes-file "$work/notes.md" --prerelease="$pre" --latest="$([[ "$pre" == true ]] && echo false || echo true)"
  rm -rf "$work"
  echo "- $title: $count tekstów po angielsku" >> "${GITHUB_STEP_SUMMARY:-/dev/null}"
}

ALL="$(gh api "repos/$UPSTREAM/releases?per_page=30")"
OWN="$(gh api "repos/$GITHUB_REPOSITORY/releases?per_page=100")"

ROLLING="$(jq -c '[.[] | select(.tag_name == "rolling" and (.draft | not))][0] // empty' <<< "$ALL")"
NEWEST="$(jq -c '[.[] | select(.tag_name != "rolling" and (.draft | not))] | sort_by(.published_at) | last // empty' <<< "$ALL")"

# Versioned release first, so a problem in a rolling build cannot hold it back
for rel in "$NEWEST" "$ROLLING"; do
  if [[ -n "$rel" ]]; then process "$rel"; fi
done
