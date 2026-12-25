# Endless Drive: handoff (25 Dec 2026)

To pick this up, tell a new Claude session: "Read HANDOFF.md and VISION.md, then STYLE.md, handoff/*.md and POLISH.md, and continue."

## What it is
A Godot 4.8 driving game with no score or goals: 12 cars, 14 worlds counting tokyo and the test lot, traffic, day and night, weather, 80s film mode,
self-driving with cinematic cameras, and a world that moves to the user's own Spotify music.

Run: `/Applications/Godot.app/Contents/MacOS/Godot --path ~/code/endless-drive`
Flags after `--`: --mode=NAME --place=NAME --car=ID --time=18.5 --film[=0..3] --watch --traffic=0..1 --view=0..3 --clean --shot=FILE --at=SECONDS

## Where to read
| File | What |
|---|---|
| VISION.md | What the game is for, in the user's words |
| CONTRACT.md | Conventions and rules for everyone who edits the code |
| STYLE.md | The art direction: a painted memory of 1986, stylized, not realistic (user decision) |
| POLISH.md | Every known leftover, by topic, and the speed numbers so far |
| handoff/*.md | Where each unfinished agent stopped (may be missing if it was cut off) |

## State
- Tokyo is finished for a first version (0 resets); bumps and gaps on side streets are listed in POLISH.md.
- Finished worlds: highway, city, pch, blue_ridge, keys, manhattan, charlotte, miami, vegas, valley, dubai, lot.
- ALL AGENTS WERE STOPPED ON PURPOSE on 25 Dec, about 13:00. Nothing runs in the background; no locks are held. Tests after the stop: 12 worlds
  drive with 0 resets, controller and low-wall tests pass, four worlds rendered without shader errors.
- Stopped mid-work, each with a note in handoff/ and its code in the tree (read the note, then start one new agent per item):
  | Item | Folder | Where it stood |
  |---|---|---|
  | San Francisco world | src/worlds/sf, tools/mapdata/sf | Loads, but NOT drivable: 5 resets, car thrown about (vertical jolt 46 m/s, airborne 56 %). The missing map was not the cause; next step is tracing the drive. Data 590 MB, too big. Hidden from the menu until assets/postcards/sf.jpg exists. |
  | SF landmarks and houses | src/landmarks/sf | Landmarks built, row houses just working (under 1,000 triangles); not yet reviewed in pictures |
  | Shared look | src/atmosphere, src/core/materials.gd | Active in the game and working; car reads dark at night; presets and the per-world list are open |
  | Plants, solid trunks | src/foliage | Kit exists; see the note for which worlds use it |
  | Journeys | src/journey | Off by default ("Next place" on the Mood page); a known bug was about to be fixed |
- Local git repository, first commit 25 Dec, taken while agents were still editing. No remote. Raw map downloads, caches and
  screenshots are ignored: tools/mapdata/fetch_osm.sh and the build scripts recreate the raw data. Some data files exceed 100 MB, so GitHub would need Git LFS.

## Next steps, in order
1. Run the checks below; fix whatever an interrupted agent left broken.
2. Finish San Francisco (real steep hills are the point; Manhattan's smoothing must not be used).
3. Finish the shared look and plants, then apply them to every world and judge side by side.
4. Finish journeys: tunnels or fog banks that carry you from one world to the next; also at the real ends of pch, blue_ridge and keys.
5. Performance pass: 120 fps at 3456x2234. The test display is 1080p at 60 Hz, so ask the user before testing on the real screen.
6. Final feel tuning with the user, then the rest of POLISH.md, the data attribution screen, and an export build.

## Checks (all headless, six at a time)
- `tests/smoke_all.sh [world...]`  every world loads and drives itself for 40 s
- `tests/handling_all.sh`          acceleration, braking, grip, drifts for 12 cars
- `tools/run.sh cpu res://tests/controller.tscn --quit-after 32000 -- --mode=lot --wet=0`   every button, menu, rumble, self-righting
- `tools/run.sh cpu res://tests/hop.tscn -- --car=ID`      low walls can be hopped, bridge edges cannot
- `tools/run.sh cpu res://tests/recover.tscn -- --mode=ID` reset returns to the road
- `tools/run.sh cpu res://tests/autopilot.tscn --quit-after 60000 -- --car=ID`
- `tests/trace.gd` + `tests/trace.py`  records motion through stick moves and scores it; `tests/feel.gd` prints cornering numbers
- `tests/city_fast.tscn`               150 km/h at 20 fps, ground always there

## Rules that matter
- Never open Godot windows directly in tests: use tools/run.sh (virtual display in ~/code/misc/godot-virtual-display, muted, no focus stealing).
- Never control the user's real player in tests: tests/fake_spot.py with SPOT_SOCK stands in for it.
- No engine sounds. Rumble only on crashes. No points, unlocks or penalties. Invented names on signs. Photosensitivity rules in CONTRACT.md.

## Waiting for the user
- Does the brake trigger push back on the real PS5 controller? (native/, src/car/triggers.gd; never tested on hardware)
- Is the wind quiet enough now? Are skid and road sounds pleasant? (nobody has listened)
- Handling after the 25 Dec changes: turns harder, no wobble. Too much, too little?
- Smoke without a source "in the NYC scene": fixed in city and miami with manholes; not found in manhattan, needs a screenshot.
- autopilot in the fastest car (p1) runs slightly wide.
