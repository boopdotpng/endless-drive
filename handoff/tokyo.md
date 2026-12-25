# Tokyo: handoff (25 Dec, about 13:00)
State: starts and drives. `tests/smoke_all.sh tokyo` = OK, 0 resets. Nothing is half-edited; all baked data matches the scripts.

## Done
- Real map, 10 x 10 km, left-hand traffic. Night, 22:30, wet. Spawn on the expressway (route 2) facing Tokyo Tower.
- Expressway: 166 km of lanes, 48 ramp joints, tunnels, trenches, walls, piers, signs. Inner loop closes both ways (13.8 km), no dead ends.
- Streets: poles, cables, Japanese signs, vending machines, lanterns, crossings, trains on viaducts, hand-made landmarks.
- Places: tokyo_tower rainbow_bridge bay bridge_loop shibakoen junction ginza_expressway nihonbashi chiyoda_tunnel
  shibuya scramble kabukicho shinjuku roppongi ginza akihabara marunouchi

## Rebake (about 5 min; order matters)
    P=tools/.venv/bin/python; B=tools/mapdata/tokyo
    $P $B/heights.py                                         # only if building rules change
    $P $B/build.py net streets rail express geo              # run only the stages from the one you changed
    $P tools/mapdata/controls/build.py tokyo                 # always last: traffic lights
Cache: /tmp/endless-drive-tokyo (gone after a reboot: run everything). Landmark or city_mesh.py changes need `geo`.

## Check
    tests/smoke_all.sh tokyo
    tools/run.sh cpu res://tests/tokyo_road.tscn -- --set=x --part=0/3 --list=30        # also --set=street --step=3
    $P $B/check_loop.py                                      # loop closes, no dead ends
    $P $B/near.py 1736,929                                   # which roads and levels are at a map position
    tools/run.sh gpu -- --mode=tokyo --place=ginza --at=5 --shot=/abs/x.png

## Known bugs, in the order I would fix them
1. Expressway: 29 ray samples with a step over the test limit, worst 0.24 m; (1736,929) 0.17, (1375,-3577) 0.13, (1576,1318) 0.13,
   (1112,-3380) 0.11. Two merging decks are not level yet. Goal was 0.02 m. One gap at (4178,-2448). Levels: express.py fit_express.
2. Streets: 910 step samples, 149 wall hits, 18 gaps in 2,240 lane-km. Worst 3.0 m. Mostly where streets meet trenches or raised roads.
3. C1 near (1538,684) is about 2 m too low over a street: trucks clip. low headroom list: tokyo_road --set=street.
4. The rear scramble crossing at Shibuya is painted (one diagonal) but never looked at closely.

## Not done
- Screenshots in actual rain; a complete autopilot lap of the loop; a long traffic run. Frame cost unmeasured (speed tests are off).
- Left out on purpose: Central Circular tunnel and Ohashi junction, Shinjuku, Gaien, Nishi-Kanda, some Shibuya, Shiodome and
  Takaracho ramps (list: drop.json, left_out() in streets.py), 23 km of city underpasses, side streets outside the main districts.

## Watch out
- bake.py wraps functions of tools/mapdata/city_mesh.py by name. If that file changes, run `geo` and read the log.
- Terrain is estimated: height tags on buildings plus 81 hand-entered places (ground.py), hills.json fixes tunnels.
