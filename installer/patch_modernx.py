#!/usr/bin/env python3
"""
patch_modernx.py — Single-source-of-truth ModernX patcher for mpv-notty.
Reads installer/modernx_patches.json and applies all patches cleanly to modernx.lua.

Usage:
  python3 patch_modernx.py <path/to/modernx.lua> [--manifest <path>] [--platform linux|windows] [--strict]
"""
import argparse
import json
import sys
from pathlib import Path


def apply_patches(mx_path: Path, manifest_path: Path, platform: str = "all", strict: bool = False) -> int:
    text = mx_path.read_text(encoding="utf-8").replace("\r\n", "\n")
    patches = json.loads(manifest_path.read_text(encoding="utf-8"))

    applied = 0
    missed = []
    for p in patches:
        plats = p.get("platforms", ["all"])
        if platform != "all" and "all" not in plats and platform not in plats:
            continue
        pid = p["id"]
        old = p["old"].replace("\r\n", "\n")
        new = p["new"].replace("\r\n", "\n")
        if old in text:
            text = text.replace(old, new, 1)
            applied += 1
        elif new in text:
            # Already patched (idempotent re-run)
            applied += 1
        else:
            missed.append(pid)
            print(f"  Warning: ModernX patch anchor not found ({pid})", file=sys.stderr)

    mx_path.write_text(text, encoding="utf-8", newline="\n")
    if missed and strict:
        print(f"ERROR: {len(missed)} ModernX patch(es) failed: {', '.join(missed)}", file=sys.stderr)
        return 1
    return 0


def main() -> int:
    ap = argparse.ArgumentParser(description="Apply mpv-notty ModernX patches from modernx_patches.json")
    ap.add_argument("modernx", help="Path to modernx.lua to patch in place")
    ap.add_argument("--manifest", default=str(Path(__file__).resolve().with_name("modernx_patches.json")),
                    help="Path to modernx_patches.json")
    ap.add_argument("--platform", default="all", choices=["all", "linux", "windows"])
    ap.add_argument("--strict", action="store_true", help="Exit non-zero if any patch anchor misses")
    args = ap.parse_args()
    return apply_patches(Path(args.modernx), Path(args.manifest), args.platform, args.strict)


if __name__ == "__main__":
    sys.exit(main())
