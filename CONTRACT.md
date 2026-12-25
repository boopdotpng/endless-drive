# Endless Drive: module contract

Godot 4.8 stable, GDScript, Forward+, Metal on an M4 Pro. No score, points, unlocks, objectives or penalties.
Look: slightly realistic cyberpunk neon, wet roads, day/night. Target 120 fps (8.3 ms) at 3456x2234 output with MetalFX.

## Conventions
- Metres. Y up. North is -Z, east is +X. Drive on the right. Physics runs at 120 Hz.
- Layers: 1 static world, 2 player car, 3 (bitmask 4) traffic.
- Worlds extend `DriveWorld` (src/worlds/drive_world.gd). Read it, `lane.gd`, `game.gd` and `main.gd` first.
- Origin shifting: main recentres when the car is 3 km out. It moves direct Node3D children of the world.
  Anything else that caches a position must handle `Game.origin_shifted` or `shift_origin`. True map position
  is `scene + (Game.origin_x, Game.origin_z)`.
- Global shader uniforms: `wetness` (0..1), `night` (0..1). Declare them with `global uniform float wetness;`.
- Shared materials come from `CityMaterials` (src/core/materials.gd, owned by atmosphere). Static functions:
  `road()`, `facade()`, `sidewalk()`, `water()`, `terrain()`, `neon(color, energy)`. Each returns one cached Material.
  Facade mesh inputs: UV = metres (x along wall, y above ground), COLOR = rgb tint + a random seed per building,
  UV2 = (building height m, style 0..1; 0 old masonry, 1 glass tower). Roof faces use UV2.y = -1.
  Road mesh inputs: UV = (metres across from the centre, metres along), UV2 = (half width m, lanes total),
  COLOR.r = 1 for one-way, COLOR.g = 1 for no markings (intersections). The shader draws lane paint, wear and puddles.

## Performance rules
- Whole frame is 8.3 ms: aim for under 1500 draw calls and 2 M triangles in view. Merge by chunk; MultiMesh props.
- Build meshes on WorkerThreadPool with ArrayMesh; attach on the main thread, at most 2 ms per frame.
- Real lights are scarce: at most about 24 near the car, few with shadows. Use emission plus glow for the rest.
- Set visibility ranges. Collision only near the car.

## Working rules
- Only write inside the files your brief names. If shared code needs a change, report it; do not edit it.
- No git commits, no new downloads beyond your brief, no copyrighted assets, no real brand names on signs.
- Run Godot only through `tools/run.sh`. `gpu` runs take turns, so keep each to 15 s. Run independent checks in parallel.
- Python: `tools/.venv/bin/python` (numpy, pillow, shapely). Keep any script under about a minute.
- Verify with real runs: read your screenshots (day, dusk and night), check for script errors, and drive with --auto.

## Setting and light: about 1986, with a touch of modernity
- Night light is warm and uneven, with real darkness between pools: orange sodium street lamps (about 2000 K) on main roads,
  older blue-green mercury lamps on side streets, green-white fluorescent offices with some floors dark, warm tungsten homes,
  neon and backlit plastic signs, red aircraft beacons blinking slowly and out of step. Few LEDs.
- Modern touches are welcome as accents: the newer cars, some concrete-and-glass houses, the odd large screen.
- You should see a city long before you reach it: glow on the haze, then beacons, then towers, then windows. Use
  src/skyline/distant_city.gd (class_name DistantCity) for anything past your own loaded detail.
- Hero places are modelled by hand (individual procedural meshes with their own proportions and details); generators fill the rest.
- Roadside motels, diners and neon come from src/roadside/ and src/signs/. Houses come from src/houses/.
- tools/run.sh now runs five screenshots at once.
- Windowed Godot runs use the virtual display through tools/run.sh gpu: no focus stealing, no visible windows. Never launch
  Godot.app directly or with `open`. Real key presses cannot reach those windows; use Input.parse_input_event().
- The machine is shared: six headless tests at once, map builds get six workers. Prefer one broad run to many small ones.
- Speed tests are only for the look and performance agents (ENDLESS_DRIVE_BENCH=1); everyone else keeps sensible budgets.

## Update: shared look and new pieces
- STYLE.md is the art direction for every world. Read it before drawing anything.
- src/worlds/drive_world.gd: main.gd attaches traffic lights and signs (add_signs) to worlds listed in SIGNED.
- Input actions and pads: Cross handbrake, Square auto mode, Triangle reset, Circle back, L1 next song (hold: previous), R1 camera, R3 look back,
  D-pad left/right seek the song, up pause, down film mode, Options menu. Ignore gameplay input while Game.menu_open.
