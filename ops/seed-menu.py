#!/usr/bin/env python3
"""Load the demo menu (data/menu.yaml) into the Canteen menu API.

Usage: ops/seed-menu.py <base-url> [menu.yaml]
Exit codes: 0 ok, 1 a request failed, 2 bad usage.
"""

import json
import pathlib
import sys
import urllib.request

import yaml


def main() -> int:
    if len(sys.argv) not in (2, 3) or sys.argv[1] in ("-h", "--help"):
        print(__doc__, file=sys.stderr)
        return 2
    url = sys.argv[1].rstrip("/") + "/api/items"
    if not url.startswith(("http://", "https://")):
        print("base-url must start with http:// or https://", file=sys.stderr)
        return 2
    path = pathlib.Path(sys.argv[2] if len(sys.argv) == 3 else pathlib.Path(__file__).parent.parent / "data/menu.yaml")
    items = yaml.safe_load(path.read_text(encoding="utf-8"))
    for item in items:
        req = urllib.request.Request(  # noqa: S310 - scheme checked above
            url, data=json.dumps(item).encode(), headers={"content-type": "application/json"}, method="POST"
        )
        with urllib.request.urlopen(req, timeout=10) as r:  # noqa: S310
            body = json.load(r)
            print(f"{r.status} #{body['id']} {body['title']} ({body['category']}, {body['price']} ₸)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
