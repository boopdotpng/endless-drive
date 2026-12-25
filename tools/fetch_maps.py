#!/usr/bin/env python3
"""Download and verify Endless Drive map packs from GitHub Releases into data/ (zero external deps).

Examples:
    python3 tools/fetch_maps.py --list
    python3 tools/fetch_maps.py tokyo sf miami
    python3 tools/fetch_maps.py --region europe
    python3 tools/fetch_maps.py --all
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import sys
import urllib.error
import urllib.request
import zipfile

ROOT = Path(__file__).resolve().parent.parent
MANIFEST_PATH = ROOT / "data_manifest.json"


def godot_user_data_dir() -> Path:
    sys_name = platform.system()
    if sys_name == "Darwin":
        return Path.home() / "Library/Application Support/Godot/app_userdata/Endless Drive/data"
    if sys_name == "Windows":
        return Path(os.environ.get("APPDATA", Path.home())) / "Godot/app_userdata/Endless Drive/data"
    return Path.home() / ".local/share/godot/app_userdata/Endless Drive/data"


def is_installed(pack: dict, target_root: Path) -> bool:
    rel = pack["data_path"].removeprefix("data/")
    base = target_root / rel
    return (base / "tiles.bin").exists() or (base / "route.bin").exists()


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        while chunk := f.read(1024 * 1024):
            h.update(chunk)
    return h.hexdigest()


def download_file(url: str, dst: Path, expected_bytes: int) -> None:
    req = urllib.request.Request(url, headers={"User-Agent": "endless-drive-fetch-maps/1.0"})
    with urllib.request.urlopen(req, timeout=60) as resp, dst.open("wb") as out:
        total = int(resp.headers.get("Content-Length") or expected_bytes or 0)
        got = 0
        while chunk := resp.read(256 * 1024):
            out.write(chunk)
            got += len(chunk)
            if total > 0:
                pct = min(100.0, got * 100.0 / total)
                sys.stdout.write(f"\r    {got / 1048576:6.1f} / {total / 1048576:6.1f} MB ({pct:5.1f}%)")
            else:
                sys.stdout.write(f"\r    {got / 1048576:6.1f} MB")
            sys.stdout.flush()
    sys.stdout.write("\n")


def safe_extract(zip_path: Path, target_data_dir: Path) -> None:
    target_data_dir.mkdir(parents=True, exist_ok=True)
    target_resolved = target_data_dir.resolve()
    with zipfile.ZipFile(zip_path, "r") as zf:
        for member in zf.infolist():
            if member.is_dir():
                continue
            rel = member.filename.replace("\\", "/")
            if rel.startswith("/") or ".." in Path(rel).parts:
                raise ValueError(f"Unsafe path in archive: {member.filename}")
            if rel.startswith("data/"):
                rel = rel[5:]
            dst = (target_data_dir / rel).resolve()
            if not str(dst).startswith(str(target_resolved)):
                raise ValueError(f"Path escapes target dir: {member.filename}")
            dst.parent.mkdir(parents=True, exist_ok=True)
            with zf.open(member, "r") as src, dst.open("wb") as out:
                while chunk := src.read(1024 * 1024):
                    out.write(chunk)


def main() -> int:
    ap = argparse.ArgumentParser(description="Download Endless Drive map packs.")
    ap.add_argument("packs", nargs="*", help="Pack IDs to download (e.g. tokyo sf miami).")
    ap.add_argument("--list", action="store_true", help="List all available map packs and install status.")
    ap.add_argument("--all", action="store_true", help="Download all map packs.")
    ap.add_argument("--region", default="", help="Download all packs in a region (americas, europe, africa, middle_east, asia_pacific).")
    ap.add_argument("--user", action="store_true", help="Extract into Godot user://data/ instead of repo data/.")
    ap.add_argument("--base-url", default="", help="Override release base URL (or set ENDLESS_DRIVE_MAPS_URL).")
    ap.add_argument("--force", action="store_true", help="Re-download even if already installed.")
    args = ap.parse_args()

    if not MANIFEST_PATH.exists():
        print(f"Missing {MANIFEST_PATH}.", file=sys.stderr)
        return 1

    manifest = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
    packs: dict[str, dict] = manifest.get("packs", {})
    target_data = godot_user_data_dir() if args.user else (ROOT / "data")
    base_url = (args.base_url or os.environ.get("ENDLESS_DRIVE_MAPS_URL", "") or manifest.get("base_url", "")).rstrip("/")

    if args.list or (not args.all and not args.region and not args.packs):
        print(f"Map target: {target_data}")
        print(f"Release URL: {base_url}\n")
        total_mb = 0.0
        for pid, p in packs.items():
            inst = "installed" if is_installed(p, target_data) else "not installed"
            total_mb += float(p.get("size_mb", 0.0))
            print(f"  {pid:12s}  {p.get('region', ''):12s}  {p.get('size_mb', 0.0):6.1f} MB  [{inst:13s}]  {p.get('title', '')}")
        print(f"\nTotal across {len(packs)} packs: {total_mb / 1024.0:.2f} GB")
        print("Built-in procedural worlds (no download needed): highway (Night Highway), city (Neon Downtown)")
        return 0

    if args.all:
        wanted = list(packs.keys())
    elif args.region:
        wanted = [pid for pid, p in packs.items() if p.get("region") == args.region]
        if not wanted:
            regions = sorted({p.get("region", "") for p in packs.values()})
            print(f"No packs in region '{args.region}'. Regions: {', '.join(regions)}", file=sys.stderr)
            return 1
    else:
        wanted = args.packs
        bad = [pid for pid in wanted if pid not in packs]
        if bad:
            print(f"Unknown pack(s): {', '.join(bad)}. Run --list to see available packs.", file=sys.stderr)
            return 1

    if not base_url or "OWNER/" in base_url:
        print("Release base_url is not configured yet. Pass --base-url <url> or set base_url in data_manifest.json.", file=sys.stderr)
        return 1

    target_data.mkdir(parents=True, exist_ok=True)
    for pid in wanted:
        p = packs[pid]
        if is_installed(p, target_data) and not args.force:
            print(f"  [ok] {pid:12s} already installed ({p['title']})")
            continue
        url = f"{base_url}/{p['archive']}"
        tmp_zip = target_data / f".tmp_{pid}.zip"
        print(f"  [dl] {pid:12s} {p['title']} ({p.get('size_mb', 0.0):.1f} MB) <- {url}")
        try:
            download_file(url, tmp_zip, int(p.get("archive_bytes", 0)))
            expected_sha = str(p.get("sha256", "")).lower()
            if expected_sha:
                actual_sha = sha256_file(tmp_zip).lower()
                if actual_sha != expected_sha:
                    raise ValueError(f"SHA-256 mismatch: expected {expected_sha[:12]}, got {actual_sha[:12]}")
            print(f"    extracting to {target_data}...")
            safe_extract(tmp_zip, target_data)
            print(f"  [ok] {pid:12s} installed")
        except (urllib.error.URLError, ValueError, OSError, zipfile.BadZipFile) as exc:
            print(f"  [err] {pid}: {exc}", file=sys.stderr)
            return 1
        finally:
            if tmp_zip.exists():
                tmp_zip.unlink()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
