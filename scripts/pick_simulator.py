#!/usr/bin/env python3
"""Print the UDID of an available iPhone simulator on the newest installed iOS runtime.
Usage: xcrun simctl list devices available -j | python3 -I scripts/pick_simulator.py
"""
import json
import re
import sys


def runtime_version(key):
    m = re.search(r"iOS-(\d+)-(\d+)(?:-(\d+))?$", key)
    return tuple(int(x or 0) for x in m.groups()) if m else None


def main():
    data = json.load(sys.stdin)
    best = None
    for runtime, devices in data.get("devices", {}).items():
        ver = runtime_version(runtime)
        if ver is None:
            continue
        for d in devices:
            if d.get("isAvailable") and d.get("name", "").startswith("iPhone"):
                rank = (ver, d["name"] == "iPhone 17", d["name"])
                if best is None or rank > best[0]:
                    best = (rank, d["udid"], d["name"], runtime)
    if not best:
        sys.exit("no available iPhone simulator found")
    print(f"picked {best[2]} on {best[3]}", file=sys.stderr)
    print(best[1])


if __name__ == "__main__":
    main()
