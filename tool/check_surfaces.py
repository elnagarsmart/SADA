#!/usr/bin/env python3
"""Check that every surface the site offers serves the release it advertises.

Run after a release:  python3 tool/check_surfaces.py [--site URL]

Every surface is compared against release.json, which is the one file the app
and the pages read. A surface that serves anything else is a failed build:
1.0.35 was still downloadable from /downloads for days while release.json said
1.0.44, because a copy of the APK was committed into web_app and never replaced.

Exit code 0 only when every check passes.
"""
from __future__ import annotations

import argparse
import json
import re
import sys
import urllib.error
import urllib.request

UA = {"User-Agent": "sada-surface-check"}


def get(url: str, limit: int | None = None) -> tuple[int, bytes]:
    req = urllib.request.Request(url, headers=UA)
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            body = r.read(limit) if limit else r.read()
            return r.status, body
    except urllib.error.HTTPError as e:
        return e.code, b""


def head_size(url: str) -> int | None:
    """Size of the file behind a link, following redirects (GitHub -> S3)."""
    req = urllib.request.Request(url, headers=UA, method="HEAD")
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            length = r.headers.get("Content-Length")
            return int(length) if length else None
    except Exception:
        return None


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--site", default="https://sada-soot.vercel.app")
    args = ap.parse_args()
    site = args.site.rstrip("/")
    failures: list[str] = []
    checks: list[str] = []

    status, body = get(f"{site}/release.json")
    if status != 200:
        print(f"release.json answered {status}")
        return 1
    rel = json.loads(body)
    version = rel.get("version", "")
    checks.append(f"release.json says {version}")

    # The APK: the exact bytes release.json promises, from the version it names.
    apk_url = rel.get("apk_url", "")
    if not apk_url:
        failures.append("release.json has no apk_url")
    else:
        if f"/v{version}/" not in apk_url:
            failures.append(f"apk_url does not point at v{version}: {apk_url}")
        size = head_size(apk_url)
        if size is None:
            failures.append(f"apk_url does not answer: {apk_url}")
        elif rel.get("apk_bytes") and size != rel["apk_bytes"]:
            failures.append(f"apk is {size} bytes, release.json says {rel['apk_bytes']}")
        else:
            checks.append(f"APK answers {size} bytes")

    for key, url_key in (
        ("windows_setup_bytes", "windows_url"),
        ("windows_portable_bytes", "windows_portable_url"),
    ):
        url = rel.get(url_key, "")
        if not url:
            continue
        size = head_size(url)
        if size is None:
            failures.append(f"{url_key} does not answer: {url}")
        elif rel.get(key) and size != rel[key]:
            failures.append(f"{url_key} is {size} bytes, release.json says {rel[key]}")
        else:
            checks.append(f"{url_key} answers {size} bytes")

    # The web bundle carries the version it was built with.
    status, js = get(f"{site}/main.dart.js")
    if status != 200:
        failures.append(f"main.dart.js answered {status}")
    elif version.encode() not in js:
        failures.append(f"the web build does not mention {version}: the site is serving an older bundle")
    else:
        checks.append("the web bundle carries the advertised version")

    # No copy of the app may sit on the site itself: it would never be replaced.
    for name in ("sada-android.apk", "sada-windows-setup.exe", "sada-windows-portable.zip"):
        status, _ = get(f"{site}/downloads/{name}", limit=1)
        if status != 404:
            failures.append(f"/downloads/{name} still answers {status}: a stale copy is being offered")

    # The pages must read release.json / the releases list, not a typed-in version.
    for page in ("download", "versions"):
        status, html = get(f"{site}/{page}")
        if status != 200:
            failures.append(f"/{page} answered {status}")
            continue
        text = html.decode("utf-8", "replace")
        if re.search(r"downloads/sada-(android\.apk|windows-setup\.exe)", text):
            failures.append(f"/{page} still links to a file on the site instead of the release")
        if page == "versions" and "api.github.com/repos/elnagarsmart/SADA/releases" not in text:
            failures.append("/versions does not read the published releases list")
        if re.search(r"<h3>1\.0\.\d+</h3>", text):
            failures.append(f"/{page} has a hand-written version in the page source")
        checks.append(f"/{page} reads its links from the release")

    for line in checks:
        print(f"  ok  {line}")
    for line in failures:
        print(f"FAIL  {line}")
    if failures:
        print(f"\n{len(failures)} surface(s) out of step with {version}")
        return 1
    print(f"\nevery surface serves {version}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
