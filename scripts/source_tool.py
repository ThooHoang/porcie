#!/usr/bin/env python3
"""SideStore / AltStore source (apps.json) helper. Standard library only.

Format: https://faq.altstore.io/developers/make-a-source

  validate  apps.json [--require-version]          check required keys and types
  update    apps.json --ipa Porcie.ipa --version 1.0.0 [--build 7] \
            --url https://.../Porcie.ipa [--date YYYY-MM-DD] [--notes "..."]
            add/replace a version entry using facts read from the IPA itself
            (bundle id, version, build, privacy usage descriptions, file size).
            Supply --build to also check an expected build number.
"""
import argparse
import datetime as dt
import json
import os
import plistlib
import re
import sys
import zipfile

HEX = re.compile(r"^#?[0-9A-Fa-f]{6}$")
DATE = re.compile(r"^\d{4}-\d{1,2}-\d{1,2}(T.*)?$")
CATEGORIES = {"developer", "entertainment", "games", "lifestyle", "other", "photo-video", "social", "utilities"}


def _err(errors, msg):
    errors.append(msg)


def validate(source, require_version=False):
    """Return a list of problems (empty = valid)."""
    e = []
    if not isinstance(source, dict):
        return ["source must be a JSON object"]
    for key in ("name", "identifier"):
        if not isinstance(source.get(key), str) or not source[key].strip():
            _err(e, f"source.{key} must be a non-empty string")
    for key in ("subtitle", "description", "iconURL", "website"):
        if key in source and not isinstance(source[key], str):
            _err(e, f"source.{key} must be a string")
    if "tintColor" in source and not HEX.match(str(source["tintColor"])):
        _err(e, "source.tintColor must be hex like #1E7B34")
    if not isinstance(source.get("news", []), list):
        _err(e, "source.news must be a list")
    apps = source.get("apps")
    if not isinstance(apps, list) or not apps:
        _err(e, "source.apps must be a non-empty list")
        return e
    seen = set()
    for i, app in enumerate(apps):
        p = f"apps[{i}]"
        for key in ("name", "bundleIdentifier", "developerName", "localizedDescription", "iconURL"):
            if not isinstance(app.get(key), str) or not app[key].strip():
                _err(e, f"{p}.{key} must be a non-empty string")
        bid = app.get("bundleIdentifier")
        if bid in seen:
            _err(e, f"{p}.bundleIdentifier duplicated")
        seen.add(bid)
        if "tintColor" in app and not HEX.match(str(app["tintColor"])):
            _err(e, f"{p}.tintColor must be hex")
        if "category" in app and app["category"] not in CATEGORIES:
            _err(e, f"{p}.category must be one of {sorted(CATEGORIES)}")
        perms = app.get("appPermissions")
        if not isinstance(perms, dict):
            _err(e, f"{p}.appPermissions must be an object")
        else:
            if not isinstance(perms.get("entitlements"), list):
                _err(e, f"{p}.appPermissions.entitlements must be a list")
            privacy = perms.get("privacy")
            if not isinstance(privacy, dict) or not all(isinstance(v, str) for v in privacy.values()):
                _err(e, f"{p}.appPermissions.privacy must be an object of strings")
        versions = app.get("versions")
        if not isinstance(versions, list):
            _err(e, f"{p}.versions must be a list")
            continue
        if require_version and not versions:
            _err(e, f"{p}.versions must contain at least one version")
        for j, v in enumerate(versions):
            q = f"{p}.versions[{j}]"
            for key in ("version", "date", "downloadURL"):
                if not isinstance(v.get(key), str) or not v[key].strip():
                    _err(e, f"{q}.{key} must be a non-empty string")
            if "buildVersion" in v and not isinstance(v["buildVersion"], str):
                _err(e, f"{q}.buildVersion must be a string")
            if isinstance(v.get("date"), str) and not DATE.match(v["date"]):
                _err(e, f"{q}.date must be ISO 8601")
            if isinstance(v.get("downloadURL"), str) and not v["downloadURL"].startswith("https://"):
                _err(e, f"{q}.downloadURL must be https")
            if not isinstance(v.get("size"), int) or isinstance(v.get("size"), bool) or v["size"] <= 0:
                _err(e, f"{q}.size must be a positive integer (bytes)")
            if "minOSVersion" in v and not isinstance(v["minOSVersion"], str):
                _err(e, f"{q}.minOSVersion must be a string")
    return e


def read_ipa_info(ipa_path):
    with zipfile.ZipFile(ipa_path) as z:
        names = [n for n in z.namelist() if re.match(r"^Payload/[^/]+\.app/Info\.plist$", n)]
        if len(names) != 1:
            raise SystemExit(f"expected exactly one Payload/*.app/Info.plist in {ipa_path}, found {names}")
        info = plistlib.loads(z.read(names[0]))
        has_extensions = any(re.match(r"^Payload/[^/]+\.app/PlugIns/", n) for n in z.namelist())
    return info, has_extensions


def update(source, ipa_path, version, build, url, date, notes):
    info, has_extensions = read_ipa_info(ipa_path)
    app = source["apps"][0]
    if info.get("CFBundleIdentifier") != app["bundleIdentifier"]:
        raise SystemExit(f"bundle id mismatch: IPA {info.get('CFBundleIdentifier')} vs source {app['bundleIdentifier']}")
    if info.get("CFBundleShortVersionString") != version:
        raise SystemExit(f"version mismatch: IPA {info.get('CFBundleShortVersionString')} vs {version}")
    ipa_build = info.get("CFBundleVersion")
    if not isinstance(ipa_build, str) or not ipa_build.strip():
        raise SystemExit("IPA CFBundleVersion must be a non-empty string")
    if build is not None and ipa_build != str(build):
        raise SystemExit(f"build mismatch: IPA {ipa_build} vs {build}")
    if has_extensions:
        raise SystemExit("IPA contains app extensions (PlugIns/); free Apple ID sideloading must stay extension-free")
    privacy = {k: v for k, v in sorted(info.items()) if k.startswith("NS") and k.endswith("UsageDescription")}
    app["appPermissions"] = {"entitlements": app.get("appPermissions", {}).get("entitlements", []), "privacy": privacy}
    entry = {
        "version": version,
        "buildVersion": ipa_build,
        "date": date,
        "localizedDescription": notes,
        "downloadURL": url,
        "size": os.path.getsize(ipa_path),
        "minOSVersion": str(info.get("MinimumOSVersion", "17.0")),
    }
    versions = app.get("versions", [])
    # A rerun for an existing version must not put it ahead of newer releases.
    index = next((i for i, v in enumerate(versions) if v.get("version") == version), 0)
    app["versions"] = [v for v in versions if v.get("version") != version]
    app["versions"].insert(index, entry)
    return source


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    v = sub.add_parser("validate")
    v.add_argument("source")
    v.add_argument("--require-version", action="store_true")
    u = sub.add_parser("update")
    u.add_argument("source")
    u.add_argument("--ipa", required=True)
    u.add_argument("--version", required=True)
    u.add_argument("--build", help="expected CFBundleVersion (optional)")
    u.add_argument("--url", required=True)
    u.add_argument("--date", default=dt.date.today().isoformat())
    u.add_argument("--notes", default="")
    u.add_argument("--out", help="write here instead of overwriting the source")
    a = ap.parse_args(argv)

    with open(a.source, encoding="utf-8") as f:
        source = json.load(f)

    if a.cmd == "validate":
        problems = validate(source, require_version=a.require_version)
        for p in problems:
            print(f"ERROR: {p}")
        if problems:
            return 1
        n = sum(len(app.get("versions", [])) for app in source["apps"])
        print(f"OK: {a.source} is a valid source ({len(source['apps'])} app(s), {n} version(s))")
        return 0

    source = update(source, a.ipa, a.version, a.build, a.url, a.date, a.notes)
    problems = validate(source, require_version=True)
    if problems:
        for p in problems:
            print(f"ERROR: {p}")
        return 1
    out = a.out or a.source
    with open(out, "w", encoding="utf-8") as f:
        json.dump(source, f, ensure_ascii=False, indent=2)
        f.write("\n")
    print(f"OK: wrote {out} with version {a.version}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
