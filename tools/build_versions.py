#!/usr/bin/env python3
"""Render web_app/versions.html from web_app/versions.json.

Only the newest release carries download buttons, because /downloads/ holds one
rolling file per platform: an older card pointing at it would hand over the
newest build while claiming an old version. Older releases stay on the page as
a changelog with their date and notes and no links.

Run from the repository root: python3 tools/build_versions.py
"""
import json
import pathlib
import re

ROOT = pathlib.Path(__file__).resolve().parent.parent
DATA = ROOT / "web_app" / "versions.json"
PAGE = ROOT / "web_app" / "versions.html"

APK = "downloads/sada-android.apk"
EXE = "downloads/sada-windows-setup.exe"


def card(release, is_current):
    version = release["version"]
    date = release["date"]
    notes = release["notes"]
    head = (
        f'<article class="card{" current" if is_current else ""}">'
        f"<h3>{version}</h3>"
        f'<p class="small">{date}</p>'
        f"<p>{notes}</p>"
    )
    if is_current:
        body = (
            '<p class="tag">الإصدار الحالي</p>'
            f'<a class="btn" href="{APK}" download="SADA.apk">أندرويد APK</a>'
            '<div class="small" style="margin-top:10px">'
            f'<a href="{EXE}" download="SADA-Windows-Setup.exe" style="color:#9bcbf4">ويندوز EXE</a>'
            "</div>"
        )
    else:
        body = '<p class="small">إصدار قديم — للعلم فقط، مفيش تنزيل.</p>'
    return head + body + "</article>"


def main():
    releases = json.loads(DATA.read_text(encoding="utf-8"))
    page = PAGE.read_text(encoding="utf-8")
    cards = "\n".join(
        card(release, index == 0) for index, release in enumerate(releases)
    )
    new_section = '<section class="grid">\n' + cards + "\n</section>"
    page, count = re.subn(
        r'<section class="grid">.*?</section>', new_section, page, flags=re.S
    )
    if count != 1:
        raise SystemExit(f"expected one release section, found {count}")
    PAGE.write_text(page, encoding="utf-8")
    print(f"wrote {len(releases)} releases, newest {releases[0]['version']}")


if __name__ == "__main__":
    main()
