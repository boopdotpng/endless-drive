# San Francisco (mode "sf"): handoff
Owner files: src/worlds/sf/, tools/mapdata/sf/, tools/mapdata/city_sf.py, data/sf/, tests/sf*. main.gd, menu and drive_world.gd already list "sf".

## Works
- Road network, lidar terrain (4 m grid) and street profiles for the whole city: level shelves at crossings, rounded crests and sags, grades
  capped near 33 % (steepest solved: 14th Ave and Jones St 0.34). About 70 s for the heights stage.
- Lane graph without dead ends (990 chains, 95 km stay as streets with no lanes); tunnels, crosswalks, cable car and streetcar rails.
- src/worlds/sf/sf.gd compiles, loads and draws ground, roads and house walls with shared materials.
- Lombard's hairpins are in the data (2.5 m half width, 2 m samples). Not looked at yet.

## State of the data: ONLY A 700 m PATCH IS BAKED (around Hyde / Lombard / Filbert)
data/sf was made with SF_ONLY=1500,-3200,700. Smoke on it: ROUGH, 4 resets, 48 % airborne. Probable cause: the car leaves the patch. Unconfirmed.
Full bake, not tried yet, time and size unknown (estimate 5 min, 200-300 MB):
    env -u SF_ONLY tools/.venv/bin/python tools/mapdata/sf/build.py geo
From scratch: `build.py bld net heights geo`. The cache is /tmp/endless-drive-sf and is lost on reboot.

## Next steps
1. Full bake; then `tests/smoke_all.sh sf`. If still airborne, look for holes (tests/manhattan.tscn -- --data=res://data/sf).
2. Shaders to write in src/worlds/sf/shaders/: house, ground, part (instanced parts). sf.gd picks up house and ground when the files exist.
   Inputs are documented by tiles.py: house UV2 = (floor(height*10) + width/64, style, +10 on fronts, -1 on roofs); ground UV2 = (kind, metres to kerb).
3. Meshes for baked instances that are not drawn yet: mm_bay, box, round, cornice, gable, hood, hut, stoop, sedan, hatch, van, pine, palm, and "wire" rows.
   Override _multi in sf.gd. Custom = rgb + (style + seed); cars: rgb + 2 + front wheel angle (turned to the kerb).
4. Jump test with the real car at 60 and 100 km/h on Filbert, Jones, 22nd; steps over 2 cm; tests/city_fast.tscn.
5. Traffic lights: add "sf" to CITIES and STYLE in tools/mapdata/controls/build.py, raw/sf/controls.json exists. Run after the full bake.
6. Fog (one variable, calm default), running cable cars with bells (rail lines: /tmp/endless-drive-sf/rails.pkl), 1986 signs, screenshots.
7. Bridges use the shared suspension kit. When src/landmarks/sf exists: SF_EXTERNAL=golden_gate,bay_west, replaced.json = list of OSM ids to leave out.

## Known problems
- Geo spends about 145 s in one process before the tiles start; cache that part before iterating.
- Two crossings lack headroom by 6-7 m: Alemany over I-280 near (1809, 4178) and the ramp near (2090, 4040).
- Ground is off the road profile by up to 2.7 m in a few places (p99 6 cm). Not located.
- Bay Bridge ends at the Yerba Buena exits: the eastern span is cut from the lanes and nothing is drawn or closed there.
- Freeways turn round in loops at the map edge; other streets just end there without a barrier.
- 24,897 of 167,234 buildings have no height in OSM and are estimated.
- Nothing has been checked by eye: no screenshots yet.
Attribution: OpenStreetMap contributors (ODbL); Terrain Tiles on AWS (Mapzen; USGS 3DEP, NOAA).
