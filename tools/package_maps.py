#!/usr/bin/env python3
"""Package Endless Drive's baked map packs into GitHub Release .zip archives and update data_manifest.json.

Examples:
    # Fast metadata-only update (writes data_manifest.json with exact sizes, no 1.9 GB zip output):
    python3 tools/package_maps.py --dry-run --repo YOUR_USER/endless-drive --tag maps-v1

    # Build all distributable .zip archives into dist/maps/ with SHA-256 checksums:
    python3 tools/package_maps.py --repo YOUR_USER/endless-drive --tag maps-v1

    # Build only specific packs:
    python3 tools/package_maps.py --repo YOUR_USER/endless-drive tokyo sf miami
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import sys
import zipfile

ROOT = Path(__file__).resolve().parent.parent
DATA_DIR = ROOT / "data"
MANIFEST_PATH = ROOT / "data_manifest.json"
DEFAULT_OUT = ROOT / "dist" / "maps"

# Pack definitions: pack_id -> (relative folder under data/, region, display title, modes covered)
PACKS: dict[str, tuple[str, str, str, list[str]]] = {
    "sf": ("sf", "americas", "San Francisco", ["sf"]),
    "manhattan": ("manhattan", "americas", "Manhattan", ["manhattan"]),
    "miami": ("miami", "americas", "Miami & South Beach", ["miami", "miami_city"]),
    "vegas": ("vegas", "americas", "Las Vegas", ["vegas"]),
    "valley": ("valley", "americas", "The Valley", ["valley"]),
    "charlotte": ("charlotte", "americas", "Uptown Charlotte", ["charlotte"]),
    "pch": ("routes/pch", "americas", "Pacific Coast Highway", ["pch"]),
    "keys": ("routes/keys", "americas", "Overseas Highway (Florida Keys)", ["keys"]),
    "blue_ridge": ("routes/blue_ridge", "americas", "Blue Ridge Parkway", ["blue_ridge"]),
    "rio": ("rio", "americas", "Rio de Janeiro", ["rio"]),
    "london": ("london", "europe", "London", ["london"]),
    "paris": ("paris", "europe", "Paris", ["paris"]),
    "riviera": ("riviera", "europe", "French Riviera", ["riviera"]),
    "alps": ("alps", "europe", "Swiss Alps (Furka Pass)", ["alps"]),
    "cape_town": ("cape_town", "africa", "Cape Town", ["cape_town"]),
    "dubai": ("dubai", "middle_east", "Dubai", ["dubai"]),
    "tokyo": ("tokyo", "asia_pacific", "Tokyo", ["tokyo"]),
    "hong_kong": ("hong_kong", "asia_pacific", "Hong Kong", ["hong_kong"]),
    "sydney": ("sydney", "asia_pacific", "Sydney", ["sydney"]),
}

# Extensions that are already compressed (zstd/png/jpg) -> store without double-compression.
STORED_EXTS = {".bin", ".dat", ".png", ".jpg", ".jpeg", ".webp", ".zst"}


def iter_pack_files(rel_dir: str) -> list[Path]:
    base = DATA_DIR / rel_dir
    if not base.exists():
        return []
    files: list[Path] = []
    for p in sorted(base.rglob("*")):
        if not p.is_file():
            continue
        if p.name in {".DS_Store"} or p.name.endswith(".new") or p.name.endswith(".tmp"):
            continue
        files.append(p)
    return files


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        while chunk := f.read(1024 * 1024):
            h.update(chunk)
    return h.hexdigest()


def _disp(path: Path) -> str:
    try:
        return str(path.relative_to(ROOT))
    except ValueError:
        return str(path)


def build_zip(pack_id: str, rel_dir: str, out_dir: Path) -> tuple[Path, int, str]:
    files = iter_pack_files(rel_dir)
    if not files:
        raise FileNotFoundError(f"No files found in data/{rel_dir}")
    out_dir.mkdir(parents=True, exist_ok=True)
    archive_path = out_dir / f"{pack_id}.zip"
    tmp_path = out_dir / f".{pack_id}.zip.tmp"
    with zipfile.ZipFile(tmp_path, "w", allowZip64=True) as zf:
        for p in files:
            arcname = p.relative_to(ROOT).as_posix()  # "data/<rel_dir>/..."
            comp = zipfile.ZIP_STORED if p.suffix.lower() in STORED_EXTS else zipfile.ZIP_DEFLATED
            zf.write(p, arcname=arcname, compress_type=comp, compresslevel=6 if comp == zipfile.ZIP_DEFLATED else None)
    os.replace(tmp_path, archive_path)
    return archive_path, archive_path.stat().st_size, sha256_file(archive_path)


def main() -> int:
    ap = argparse.ArgumentParser(description="Package Endless Drive map packs for GitHub Releases.")
    ap.add_argument("packs", nargs="*", help="Specific pack IDs to package (default: all).")
    ap.add_argument("--repo", default="", help="GitHub repo slug (e.g. anuraag/endless-drive).")
    ap.add_argument("--tag", default="maps-v1", help="GitHub Release tag (default: maps-v1).")
    ap.add_argument("--out", type=Path, default=DEFAULT_OUT, help="Output directory for .zip files.")
    ap.add_argument("--dry-run", action="store_true", help="Compute raw sizes and write data_manifest.json without creating .zip files.")
    args = ap.parse_args()

    selected = args.packs if args.packs else list(PACKS.keys())
    unknown = [p for p in selected if p not in PACKS]
    if unknown:
        print(f"Unknown pack(s): {', '.join(unknown)}\nAvailable: {', '.join(PACKS.keys())}", file=sys.stderr)
        return 1

    existing_manifest: dict = {}
    if MANIFEST_PATH.exists():
        try:
            existing_manifest = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
        except Exception:
            existing_manifest = {}

    if args.repo:
        base_url = f"https://github.com/{args.repo.strip('/')}/releases/download/{args.tag}"
    else:
        base_url = existing_manifest.get("base_url", f"https://github.com/OWNER/endless-drive/releases/download/{args.tag}")

    manifest_packs: dict = dict(existing_manifest.get("packs", {}))
    total_bytes = 0
    built_archives: list[Path] = []

    for pack_id in selected:
        rel_dir, region, title, modes = PACKS[pack_id]
        files = iter_pack_files(rel_dir)
        if not files:
            print(f"  [skip] {pack_id:12s}  data/{rel_dir} missing")
            continue
        raw_bytes = sum(p.stat().st_size for p in files)
        prev = manifest_packs.get(pack_id, {})
        if args.dry_run:
            arch_bytes = prev.get("archive_bytes", raw_bytes)
            sha = prev.get("sha256", "")
            print(f"  [scan] {pack_id:12s}  {len(files):3d} files  {raw_bytes / 1048576:6.1f} MB  (data/{rel_dir})")
        else:
            arch_path, arch_bytes, sha = build_zip(pack_id, rel_dir, args.out)
            built_archives.append(arch_path)
            print(f"  [pack] {pack_id:12s}  {arch_bytes / 1048576:6.1f} MB  sha256={sha[:12]}...  -> {_disp(arch_path)}")
        total_bytes += arch_bytes
        manifest_packs[pack_id] = {
            "title": title,
            "region": region,
            "modes": modes,
            "data_path": f"data/{rel_dir}",
            "archive": f"{pack_id}.zip",
            "archive_bytes": arch_bytes,
            "raw_bytes": raw_bytes,
            "size_mb": round(arch_bytes / 1048576.0, 1),
            "sha256": sha,
        }

    manifest = {
        "schema": 1,
        "tag": args.tag,
        "base_url": base_url,
        "notes": "Procedural worlds (highway, city) and road signs (data/controls) ship in Git. Real-world cities & routes are hosted on GitHub Releases.",
        "packs": {k: manifest_packs[k] for k in PACKS if k in manifest_packs},
    }
    MANIFEST_PATH.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print(f"\nWrote {MANIFEST_PATH.relative_to(ROOT)} ({len(manifest['packs'])} packs, {total_bytes / 1073741824:.2f} GB total).")
    if built_archives:
        print("\nNext step — upload all map packs to GitHub Releases:")
        print(f"  gh release create {args.tag} {_disp(args.out)}/*.zip --title \"Endless Drive Map Packs ({args.tag})\" --notes \"Downloadable city & scenic route packs for Endless Drive.\"")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
