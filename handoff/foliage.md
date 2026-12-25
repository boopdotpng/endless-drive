# Plant kit (src/foliage/) handoff
Status: kit built and drawing well (near and mid meshes). Far cards NOT baked yet. NO world converted yet: all worlds still use their old plants.

## API (full notes at the top of src/foliage/plants.gd)
- `Plants.prepare()` main thread, once. `Plants.put(buf, x, y, z, scale, yaw, tall)`, then `Plants.place("plane", buf, opts)` on any thread
  returns a Node3D: set its position to the tile corner, add_child, queue_free later. Existing 16-float MultiMesh buffers work as they are.
- opts: view, shadow, solid, stride (16/12), scale, set. `Plants.scale_for(name, metres)`, `Plants.set_season(-1..2)`.
- `Plants.grass_material(dry, green, flower, share)` with `Plants.grass_mesh()`; set its "focus" (scene xz of car) each frame.
- `Plants.mesh(name, variant, detail)` for raw use. Species: the SPECIES table (39 entries).

## Files
- plant_build.gd shapes; plants.gd species, materials, placing; plant_tile.gd one tile; plant_trunks.gd solid trunks.
- shaders/: plant_mesh (near, mid), plant_card (far), plant_grass; *_aerial add Blue Ridge haze (set "aerial"). Not compiled in game yet.
- tools/leaves.py paints textures/leaves.png. tests/foliage_sheet.tscn contact sheet. tests/foliage_bake.tscn paints the far cards.

## Known bugs
- tests/foliage_bake.gd is too slow: hits the 75 s limit in tools/run.sh and writes nothing. Speed up _shrink (per-pixel GDScript) or save
  raw renders and shrink in Python. Until cards.png, cards_n.png and cards.json exist, trees vanish past about 100 m: do not convert worlds before.
- plant_card, plant_grass and *_aerial shaders are written but untested.

## Trunk collision
- Written, NOT tested: PlantTrunks signs up tiles by itself, capsule pool on layer 1 within 40 m plus look-ahead, skips trunks in lanes,
  follows origin shifts, soft plants have r 0. No headless car-into-tree test yet. Works in a world only once it uses Plants.place().

## Next steps
1. Fix the bake, run it, `tools/run.sh import`, view sheets at 12, 18.3, 19.2 and 23 h (--dist=150 shows the cards).
2. Convert, one at a time, then tests/smoke_all.sh for it: route+pch (route_world.gd _plant_work/_plants_done, route_materials grass; also
   RouteFlora.grass users keys, blue_ridge), charlotte (extras.gd _oaks, garden_tree), real_city (_multi "tree"; subclasses set kit.tree and
   kit.tree_far: dubai, charlotte, tokyo) + manhattan, miami (dressing.gd "palm"), valley (dress.gd _tile, kit.REACH kinds), vegas (props.gd,
   dress.gd _build), houses (house_batch.gd make_nodes, HouseProps.TREES), keys (keys_flora.gd), dubai (kit._palm, fairy lights: uniform "fairy"),
   blue_ridge (kit/mountain_forest.gd, set "aerial"; keep tests/blue_ridge_trees and _trees() placing), highway and city (no plants at all today).
3. Headless test: car aimed at a tree stops, in several worlds. 4. Bench: ENDLESS_DRIVE_BENCH=1 tools/run.sh gpu ... --bench (nothing measured yet).
Before pictures: shots/foliage/before/.
