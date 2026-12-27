#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# SPDX-FileCopyrightText: Copyright (c) 2026 @xtronets
"""Polish Firmware Config page (the web page by paxx12, not the touchscreen).

  web_pl.json   English text -> Polish text; {N} stands for a toolhead number

Commands:
  status  <firmware-config dir>               list page texts without a translation
  install <firmware-config dir> <todo.json>   add the Polish texts to the page, save the
                                              untranslated ones to todo.json
<firmware-config dir> is usr/local/share/firmware-config in the unpacked firmware.
"""
import json
import re
import sys
from html.parser import HTMLParser
from pathlib import Path

import yaml

HERE = Path(__file__).resolve().parent
TOOLHEAD = re.compile(r"Toolhead [1-4]\b")


def norm(s):
    return re.sub(r"\s+", " ", s).strip()


class PageTexts(HTMLParser):
    def __init__(self):
        super().__init__()
        self.skip, self.out = 0, []

    def handle_starttag(self, tag, attrs):
        self.skip += tag in ("script", "style", "title")
        self.out += [v for k, v in attrs if k == "placeholder"]

    def handle_endtag(self, tag):
        self.skip -= tag in ("script", "style", "title")

    def handle_data(self, data):
        if not self.skip:
            self.out.append(data)


def page_texts(root):
    """Every text the page shows from its HTML and from functions/*.yaml."""
    parser = PageTexts()
    parser.feed((root / "html/index.html").read_text(encoding="utf-8"))
    out = parser.out

    def take(d, *fields):
        out.extend(d[f] for f in fields if isinstance(d.get(f), str))

    for path in sorted((root / "functions").glob("*.y*ml")):
        cfg = yaml.safe_load(path.read_text(encoding="utf-8")) or {}
        for section in ("settings", "actions", "quick_actions"):
            for group in (cfg.get(section) or {}).values():
                take(group, "label")
                for item in (group.get("items") or {}).values():
                    take(item, "label", "description", "confirm")
                    for opt in (item.get("options") or {}).values():
                        take(opt, "label", "confirm")
                        for inp in opt.get("inputs") or []:
                            take(inp, "label", "placeholder")
        for link in (cfg.get("links") or {}).values():
            take(link, "label")
        for status in (cfg.get("status") or {}).values():
            take(status, "title")
            for item in status.get("items") or []:
                take(item, "label")
    # Addresses, camera modes, "sk-..." and arrows need no translation
    plain = re.compile(r"https?://\S+|sk-\S*|\d+x\d+ @ \d+fps")
    seen = dict.fromkeys(norm(t) for t in out)
    return [t for t in seen if re.search(r"[A-Za-z]{2}", t) and not plain.fullmatch(t)]


def missing(root, pl):
    keys = dict.fromkeys(TOOLHEAD.sub("Toolhead {N}", t) for t in page_texts(root))
    return [k for k in keys if k not in pl]


def install(root, pl):
    index = root / "html/index.html"
    html = index.read_text(encoding="utf-8")
    if html.count("</body>") != 1:
        sys.exit("!! index.html has no single </body>, cannot add the Polish texts")
    words = {}
    for en, text in pl.items():
        for n in "1234" if "{N}" in en else "0":
            words[en.replace("{N}", n)] = text.replace("{N}", n)
    data = json.dumps(words, ensure_ascii=False)
    js = (HERE / "polish.js").read_text(encoding="utf-8").replace("/*DICT*/{}", data)
    (root / "html/polish.js").write_text(js, encoding="utf-8")
    # Rewrite in place: owner and mode of the page stay
    index.write_text(html.replace("</body>", '<script src="polish.js"></script>\n</body>'), encoding="utf-8")


def main(argv):
    if len(argv) not in (2, 3) or argv[0] != ("status" if len(argv) == 2 else "install"):
        print(__doc__)
        return 2
    root = Path(argv[1])
    pl = json.loads((HERE / "web_pl.json").read_text(encoding="utf-8"))
    todo = missing(root, pl)
    if argv[0] == "status":
        for t in todo:
            print("   + " + json.dumps(t, ensure_ascii=False))
    else:
        install(root, pl)
        Path(argv[2]).write_text(json.dumps(todo, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f">> Firmware Config: {len(todo)} texts without a Polish translation")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
