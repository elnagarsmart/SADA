#!/usr/bin/env python3
"""Fail the build when a version number on the site disagrees with release.json.

The install page once said "آخر إصدار 1.0.24 · versionCode 25 · 58,580,107 بايت"
while the app was 1.0.35, because the numbers were typed into the HTML. Now the
pages read release.json at load time and this check keeps them honest:

  * pubspec.yaml, web_app/release.json and web_app/version.json agree.
  * No hand-written page types a version number of its own.
  * The changelog's current card is filled from release.json, not typed.
  * release.json's apk_url points at the tag of the version it announces.
  * With --remote, the file behind apk_url really exists and is the stated size.
"""
import argparse
import json
import re
import sys
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
VERSION_RE = re.compile(r"\b\d+\.\d+\.\d+\b")

problems = []


def fail(msg):
    problems.append(msg)


def pubspec_version():
    text = (ROOT / "pubspec.yaml").read_text(encoding="utf-8")
    m = re.search(r"^version:\s*([0-9.]+)\+([0-9]+)", text, re.M)
    if not m:
        sys.exit("pubspec.yaml has no version: X.Y.Z+N line")
    return m.group(1), int(m.group(2))


def visible_text(html):
    """HTML with comments and inline SVG removed: only what a person can read."""
    html = re.sub(r"<!--.*?-->", " ", html, flags=re.S)
    html = re.sub(r"<svg\b.*?</svg>", " ", html, flags=re.S)
    return html


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--remote", action="store_true",
                    help="also check that apk_url serves the stated bytes")
    args = ap.parse_args()

    version, build = pubspec_version()
    release = json.loads((ROOT / "web_app/release.json").read_text(encoding="utf-8"))
    vjson = json.loads((ROOT / "web_app/version.json").read_text(encoding="utf-8"))

    if release.get("version") != version:
        fail(f"release.json says {release.get('version')}, pubspec says {version}")
    if int(release.get("version_code") or 0) != build:
        fail(f"release.json version_code {release.get('version_code')} != pubspec build {build}")
    if vjson.get("version") != version:
        fail(f"version.json says {vjson.get('version')}, pubspec says {version}")
    if str(vjson.get("build_number")) != str(build):
        fail(f"version.json build_number {vjson.get('build_number')} != {build}")
    if int(release.get("apk_bytes") or 0) <= 0:
        fail("release.json has no apk_bytes, so the install page cannot show a size")
    if not release.get("notes"):
        fail("release.json has no notes, so the changelog's current card is empty")

    url = release.get("apk_url") or ""
    if f"/v{version}/" not in url:
        fail(f"release.json apk_url does not point at v{version}: {url}")

    # Pages that show a version must get it from release.json at load time.
    hand_typed = [
        "web_app/install/index.html",
        "web_app/download.html",
        "web_app/index.html",
        "web_app/privacy/index.html",
        "web_app/terms/index.html",
    ]
    for rel in hand_typed:
        path = ROOT / rel
        if not path.exists():
            continue
        found = VERSION_RE.findall(visible_text(path.read_text(encoding="utf-8")))
        if found:
            fail(f"{rel} types the version(s) {sorted(set(found))} by hand; "
                 "read release.json instead")

    # versions.html keeps the old versions as history, but the card for the
    # current release is filled from release.json.
    versions = ROOT / "web_app/versions.html"
    if versions.exists():
        html = versions.read_text(encoding="utf-8")
        m = re.search(r'<article[^>]*id="current-card".*?</article>', html, flags=re.S)
        if not m:
            fail("versions.html has no id=\"current-card\" block to fill from release.json")
        elif VERSION_RE.findall(visible_text(m.group(0))):
            fail("versions.html types the current version into its current card")

    if args.remote and url:
        try:
            req = urllib.request.Request(url, method="HEAD")
            with urllib.request.urlopen(req, timeout=30) as resp:
                length = int(resp.headers.get("Content-Length") or 0)
            want = int(release.get("apk_bytes") or 0)
            if length and want and length != want:
                fail(f"apk_url serves {length} bytes, release.json says {want}")
        except Exception as exc:  # noqa: BLE001 - any failure is a failing check
            fail(f"apk_url is not downloadable yet: {exc}")

    if problems:
        print("release numbers disagree:")
        for p in problems:
            print("  -", p)
        return 1
    print(f"release numbers agree: {version}+{build}, {release.get('apk_bytes')} bytes")
    return 0


if __name__ == "__main__":
    sys.exit(main())
