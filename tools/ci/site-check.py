#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Kraze Tech
"""Checks site/: EN/MS page parity, local links, #anchors, image assets, and lang attributes."""

from html.parser import HTMLParser
from pathlib import Path
import sys
from urllib.parse import unquote


class PageInspector(HTMLParser):
    def __init__(self):
        super().__init__()
        self.html_lang = None
        self.ids = set()
        self.refs = []  # (tag, attr, value, line)
        self.missing_alt = []

    def handle_starttag(self, tag, attrs):
        amap = dict(attrs)
        line = self.getpos()[0]
        if tag == "html" and self.html_lang is None:
            self.html_lang = amap.get("lang")
        if amap.get("id"):
            self.ids.add(amap["id"])
        if tag == "img" and "alt" not in amap:
            self.missing_alt.append((amap.get("src", ""), line))
        for attr in ("href", "src"):
            val = amap.get(attr)
            if val:
                self.refs.append((tag, attr, val, line))


def check_site(site_dir: Path) -> list[str]:
    errors = []
    en_pages = sorted(p.name for p in site_dir.glob("*.html"))
    ms_dir = site_dir / "ms"
    ms_pages = sorted(p.name for p in ms_dir.glob("*.html")) if ms_dir.is_dir() else []

    if not en_pages:
        return [f"no HTML pages found in {site_dir}"]
    if en_pages != ms_pages:
        only_en = sorted(set(en_pages) - set(ms_pages))
        only_ms = sorted(set(ms_pages) - set(en_pages))
        if only_en:
            errors.append(f"pages in site/ missing in site/ms/: {', '.join(only_en)}")
        if only_ms:
            errors.append(f"pages in site/ms/ missing in site/: {', '.join(only_ms)}")

    parsed: dict[Path, PageInspector] = {}
    all_html = [site_dir / n for n in en_pages] + [ms_dir / n for n in ms_pages]
    for path in all_html:
        rel = path.relative_to(site_dir)
        p = PageInspector()
        p.feed(path.read_text(encoding="utf-8"))
        parsed[path.resolve()] = p
        want_lang = "ms" if path.parent == ms_dir else "en"
        if p.html_lang != want_lang:
            errors.append(f"{rel}: expected <html lang=\"{want_lang}\">, got {p.html_lang!r}")
        for src, line in p.missing_alt:
            errors.append(f"{rel}:{line}: <img> missing alt attribute ({src})")

    site_resolved = site_dir.resolve()
    for path in all_html:
        rel = path.relative_to(site_dir)
        p = parsed[path.resolve()]
        for tag, attr, val, line in p.refs:
            if val.startswith(("http://", "https://", "mailto:", "data:", "javascript:")):
                continue
            if val.startswith("/"):
                errors.append(f"{rel}:{line}: root-relative {attr}=\"{val}\" breaks /krissos/ subpath")
                continue
            target_part, _, frag = val.partition("#")
            target_part = unquote(target_part.split("?", 1)[0])
            if not target_part:
                target = path.resolve()
            else:
                target = (path.parent / target_part).resolve()
                if target.is_dir():
                    target = (target / "index.html").resolve()
            try:
                target.relative_to(site_resolved)
            except ValueError:
                errors.append(f"{rel}:{line}: {attr}=\"{val}\" escapes site/")
                continue
            if not target.is_file():
                errors.append(f"{rel}:{line}: broken {tag} {attr}=\"{val}\"")
                continue
            if frag and target in parsed and frag not in parsed[target].ids:
                errors.append(f"{rel}:{line}: missing anchor #{frag} in {target.relative_to(site_resolved)}")
    return errors


def main() -> int:
    root = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[2] / "site"
    errs = check_site(root)
    if errs:
        for e in errs:
            print(f"FAIL: {e}", file=sys.stderr)
        return 1
    print("site-check: ok")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
