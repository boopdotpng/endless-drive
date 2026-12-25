# Endless Drive

An open-road, stylized endless driving game built in **Godot 4.8** (Forward+ / Metal).

No scores, no timers, no unlocks, no engine noise — just 12 classic and modern cars, 22 worlds across all six continents, reactive night/weather lighting, cockpit mirrors, animated convertible tops, reckless autopilot cinema mode, and your own music.

## Quick Start

### macOS App (Recommended — No Godot Needed)

1. Download **`EndlessDrive-macOS.zip`** from the **[v1.0.0 Release](https://github.com/boopdotpng/endless-drive/releases/tag/v1.0.0)** (universal Apple Silicon + Intel `-O3` release build).
2. Unzip and launch **`Endless Drive.app`** (if macOS Gatekeeper warns on an ad-hoc signed app, right-click → **Open** or run `xattr -dr com.apple.quarantine "Endless Drive.app"`).
3. Drive **Night Highway** and **Neon Downtown** immediately, or download any of the 19 real-world cities/routes directly inside the **World Atlas**.

### From Source (Godot 4.8+)

1. Install **[Godot 4.8+](https://godotengine.org/download/)**
2. Clone this repository:
   ```bash
   git clone https://github.com/boopdotpng/endless-drive.git
   cd endless-drive
   ```
3. Launch immediately:
   ```bash
   # macOS
   /Applications/Godot.app/Contents/MacOS/Godot --path .
   ```

## Download Real-World Cities & Scenic Routes

The 19 real-world map packs (San Francisco, Tokyo, Manhattan, London, Paris, Miami & South Beach, Dubai, Hong Kong, Rio de Janeiro, Cape Town, Sydney, Las Vegas, French Riviera, Swiss Alps, Pacific Coast Highway, Overseas Highway, Blue Ridge Parkway, The Valley, and Uptown Charlotte — 1.93 GB total) are hosted on **GitHub Releases** (`maps-v1`).

**In-game (recommended):**
1. Open **Choose a Place** (World Atlas) from the Main Menu.
2. Click any city pin and hit **Download** — or click **Download All Maps** at the bottom-right (also available under **Mood & Settings → Maps**).
3. Maps stream, verify SHA-256, and extract automatically into Godot's user data folder with no restart needed.

<details>
<summary>Optional CLI downloader (Python 3, zero external dependencies)</summary>

```bash
# See all 19 packs and their sizes
python3 tools/fetch_maps.py --list

# Download specific drives or a region
python3 tools/fetch_maps.py tokyo sf miami
python3 tools/fetch_maps.py --region europe

# Download every real-world map pack
python3 tools/fetch_maps.py --all
```

</details>

## Controls

| Action | DualSense / Gamepad | Keyboard |
|---|---|---|
| Drive / Brake | `R2` / `L2` | `W` / `S` or `↑` / `↓` |
| Steer & Mid-Air Pitch/Roll | `Left Stick` | `A` / `D` or `←` / `→` |
| Handbrake (drift) | `Cross` (`A`) | `Space` |
| Change Camera / Cockpit | `R1` | `C` |
| Look Around / Look Back | `Right Stick` / `R3` | `V` (look back) |
| High Beams | `L3` | `H` |
| Convertible Roof | `D-pad Up` | `U` |
| Turn Signals | `D-pad Left` / `Right` | `[` / `]` |
| Music Controls (Spotify) | `L1 + D-pad` | `B` / `N` / `M` |
| Autopilot (Watch) | `Square` (`X`) | `T` |
| Film Mode | `D-pad Down` | `F` |
| 15 s Instant Replay | `L1 + Circle` | `Backspace` |
| Local / World Map | `Touchpad` | `P` |
| Seamless Journey | `Create` / `Share` | `J` |
| Rolling Reset to Road | `Triangle` (`Y`) | `R` |
| Menu / Pause | `Options` | `Esc` |

## Architecture & Development

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for the codebase overview and [docs/GITHUB_RELEASE.md](docs/GITHUB_RELEASE.md) for packaging and release instructions.
