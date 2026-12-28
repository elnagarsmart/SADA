#!/usr/bin/env python3
"""One version bump, everywhere at once.

Version numbers live in four places (pubspec, version.json, release.json and the
changelog). Editing them by hand is how the site once announced a build the app
was not. This moves all four and pushes the previous release's notes into the
changelog history, so nothing is left to remember.

  python3 tool/bump_version.py 1.0.36 --notes-file /tmp/notes.txt [--date 2026-12-28]
"""
import argparse
import json
import re
import sys
from datetime import date
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("version")
    ap.add_argument("--notes-file", required=True)
    ap.add_argument("--date", default=None)
    args = ap.parse_args()

    new_version = args.version
    if not re.fullmatch(r"\d+\.\d+\.\d+", new_version):
        sys.exit("version must look like 1.0.36")
    notes = Path(args.notes_file).read_text(encoding="utf-8").strip()
    if not notes:
        sys.exit("notes are empty; the changelog would show a blank release")
    released = args.date or date.today().isoformat()

    pubspec = ROOT / "pubspec.yaml"
    text = pubspec.read_text(encoding="utf-8")
    m = re.search(r"^version:\s*([0-9.]+)\+([0-9]+)", text, re.M)
    if not m:
        sys.exit("pubspec.yaml has no version line")
    old_version, old_build = m.group(1), int(m.group(2))
    if old_version == new_version:
        sys.exit(f"pubspec is already {new_version}")
    new_build = old_build + 1
    pubspec.write_text(
        text.replace(m.group(0), f"version: {new_version}+{new_build}", 1),
        encoding="utf-8",
    )

    release_path = ROOT / "web_app/release.json"
    release = json.loads(release_path.read_text(encoding="utf-8"))
    old_release = dict(release)
    release.update({
        "version": new_version,
        "version_code": new_build,
        "released_at": released,
        "notes": notes,
        # Point at the tag of the version it announces. The asset is uploaded
        # before this file is pushed; tool/check_release_numbers.py --remote
        # fails if it is not there.
        "apk_url": f"https://github.com/elnagarsmart/SADA/releases/download/v{new_version}/sada-android.apk",
    })
    release_path.write_text(json.dumps(release, ensure_ascii=False, indent=2) + "\n",
                            encoding="utf-8")

    version_path = ROOT / "web_app/version.json"
    version_path.write_text(
        json.dumps({
            "app_name": "sada",
            "version": new_version,
            "build_number": str(new_build),
            "package_name": "sada",
        }, ensure_ascii=False, separators=(",", ":")),
        encoding="utf-8",
    )

    # The changelog keeps the previous release as history, with the notes it
    # shipped with, and leaves the current card to release.json.
    versions = ROOT / "web_app/versions.html"
    html = versions.read_text(encoding="utf-8")
    months = ["يناير", "فبراير", "مارس", "أبريل", "مايو", "يونيو",
              "يوليو", "أغسطس", "سبتمبر", "أكتوبر", "نوفمبر", "ديسمبر"]
    d = date.fromisoformat(old_release.get("released_at") or released)
    old_date = f"{d.day} {months[d.month - 1]} {d.year}"
    history = (
        f'<article class="card"><h3>{old_release["version"]}</h3>'
        f'<p class="small">{old_date}</p>'
        f'<p>{old_release.get("notes", "")}</p>'
        '<p class="small">إصدار قديم — للعلم فقط، مفيش تنزيل.</p></article>'
    )
    marker = '<article class="card current" id="current-card">'
    if marker not in html:
        sys.exit("versions.html has no current card to insert history before")
    if f'<h3>{old_release["version"]}</h3>' not in html:
        html = html.replace(marker, history + "\n" + marker, 1)
        versions.write_text(html, encoding="utf-8")

    print(f"{old_version}+{old_build} -> {new_version}+{new_build}; "
          f"{old_release['version']} moved into the changelog")


if __name__ == "__main__":
    main()
