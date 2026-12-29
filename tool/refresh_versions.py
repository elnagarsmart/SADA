#!/usr/bin/env python3
"""Write every published release into web_app/versions.json.

The versions page used to ask GitHub for the list in the browser, and a busy
day of requests is enough for GitHub to answer with a rate-limit error: the
page then showed almost nothing while looking fine. The list is written here
instead, from the same source, so the page has it on the same host.
"""
import json
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "web_app/versions.json"
API = "https://api.github.com/repos/elnagarsmart/SADA/releases?per_page=100"


def main() -> None:
    releases = []
    url = API
    while url and len(releases) < 500:
        req = urllib.request.Request(url, headers={"Accept": "application/vnd.github+json", "User-Agent": "sada-site"})
        with urllib.request.urlopen(req, timeout=30) as response:
            page = json.loads(response.read())
        if not isinstance(page, list):
            break
        releases.extend(page)
        # The API paginates with a Link header; stop when there is no next page.
        link = response.headers.get("Link", "")
        url = None
        for part in link.split(","):
            if 'rel="next"' in part:
                url = part.split("<", 1)[1].split(">", 1)[0]
    kept = []
    for rel in releases:
        if rel.get("draft"):
            continue
        kept.append({
            "version": (rel.get("tag_name") or "").lstrip("v"),
            "tag_name": rel.get("tag_name"),
            "published_at": rel.get("published_at"),
            "body": rel.get("body") or "",
            "prerelease": bool(rel.get("prerelease")),
            "assets": [
                {"name": a.get("name"), "browser_download_url": a.get("browser_download_url"), "size": a.get("size")}
                for a in rel.get("assets", [])
            ],
        })
    OUT.write_text(json.dumps(kept, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"versions.json: {len(kept)} releases")


if __name__ == "__main__":
    main()
