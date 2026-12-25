# Publishing Endless Drive on GitHub

Endless Drive separates **source code + small assets (~85 MB)** in Git from **baked real-world map packs (~1.9 GB)** hosted on **GitHub Releases** (free, up to 2 GB per asset, no Git LFS quotas).

Procedural worlds (**Night Highway** and **Neon Downtown**) plus shared road-sign tables (`data/controls/`, 6.4 MB) ship directly in the repository, so any fresh clone launches and plays immediately with zero downloads. Real-world cities and scenic routes can be installed either:

- **Via CLI:** `python3 tools/fetch_maps.py --all` (or `tokyo sf miami`, `--region europe`, `--list`)
- **In-game:** pick any uninstalled city on the **World Atlas** and click **Download** — it streams, verifies SHA-256, and extracts into Godot's `user://data/` without restarting.

---

## Step 1 — Package & Upload Map Packs to GitHub Releases

Replace `YOUR_USER/endless-drive` with your GitHub repository slug:

```bash
# 1. Build all 19 map pack .zip files into dist/maps/ and write SHA-256 checksums into data_manifest.json
python3 tools/package_maps.py --repo YOUR_USER/endless-drive --tag maps-v1

# 2. Commit the updated data_manifest.json (with real base_url & SHA-256 hashes)
git add data_manifest.json
git commit -m "Update data_manifest.json for maps-v1 release"

# 3. Create the GitHub Release and upload all map packs (~1.9 GB total, largest file ~560 MB)
gh release create maps-v1 dist/maps/*.zip \
  --title "Endless Drive Map Packs (maps-v1)" \
  --notes "Downloadable real-world cities and scenic routes for Endless Drive."
```

---

## Step 2 — Push Only the Code Repo (~85 MB) to GitHub

Because earlier local commits tracked `data/` (including 100+ MB `tiles.bin` files that GitHub rejects), create a clean release branch or strip `data/` (except tiny `data/controls/`) from history before pushing:

```bash
# Keep your local data/ folder untouched on disk!
# 1. Tell Git to ignore baked map packs (keep tiny 6.4 MB data/controls/ in Git)
cat >> .gitignore <<'EOF'
data/*
!data/controls/
EOF

# 2. Option A (cleanest, single-step orphan publish branch — preserves your local main history untouched):
git checkout --orphan github-main
git rm -rf --cached data/
git add data/controls/ .gitignore
git commit -m "Endless Drive — open-source code release (maps via GitHub Releases)"
git remote add origin https://github.com/YOUR_USER/endless-drive.git
git push -u origin github-main:main

# 2. Option B (keep full commit history, stripping only large map binaries with git-filter-repo):
# brew install git-filter-repo
# git filter-repo --path data/ --path-glob 'data/controls/*' --invert-paths ...
```

*(Option A takes 5 seconds, leaves your local `main` branch and all `data/` files 100% untouched on your Mac, and gives GitHub a crisp ~85 MB repository!)*

---

## Step 3 — (Optional) Ship a Standalone Playable App

Export a macOS `.app` (or Windows `.exe`) from Godot **excluding `data/*`** (keep `data/controls/*` and `data_manifest.json`). The exported game automatically resolves maps from:

1. `res://data/` (bundled)
2. `user://data/` (in-game downloads or `python3 tools/fetch_maps.py --user`)
3. `<app_folder>/data/` (drop-in folder right beside `EndlessDrive.app`)

Upload `EndlessDrive-macOS.dmg` to a GitHub Release so players without Godot installed can download the small app and grab whichever cities they want in-game.
