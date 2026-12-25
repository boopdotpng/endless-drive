# Journeys: hand-off (written 25 Dec, work in progress)
Goal: drive from one world into the next with no menu, loading screen or stop. OFF BY DEFAULT (Mood page: "Next place").

## Design (src/journey/)
- journey.gd: state machine SEEK, APPROACH, INSIDE, LANDED, LEAVING. Also order, hours, wetness, mist (over env, like film_world.gd).
- road_ahead.gd: worker code that picks straight lane pieces for the mouth and for the arrival.
- passage.gd / passage_kit.gd / passage.gdshader: a DriveWorld (own_space = true) that grows ahead of the car. Negative lane ids.
  Scenes: tunnel, bridge, forest, desert, rain. The tube lights itself in the shader.
- stage.gd: _ready of the next world on a thread; it streams round a stand-in Car; the old world is freed about 1 ms a frame.
- Passages lie at y = 3000. The passage bends to the new road's heading, so nothing is rotated, only shifted.
- RouteWorlds need the viewport in _ready, so theirs stays on the main thread; only their files are read early.

## Wiring
- main.gd: SYSTEMS entry, abort() in start_mode, recentre() in _shift, input next_place (J, Create/Share button).
- drive_world.gd: own_space, get_arrival() (override for a better entrance). menu.gd: rows "Next place" and "Order" on Mood.
- Coordinator's changes nearby: main.reset_car uses src/car/recovery.gd; menu.gd has 4 pages and a "put" key for draggable sliders;
  L1 + D-pad is music, D-pad left/right/up alone are free.

## Try it
tools/run.sh cpu res://tests/journey.tscn -- --mode=lot --route=pch,tokyo --log     (add --kmh=60 or 150)
tools/run.sh gpu -- --mode=pch --watch --journey=now --to=tokyo --journeylog --shot=/abs/x.png --at=30

## Status
See the end of this file.
- With journeys off: controller test OK, smoke pch and tokyo OK. Other worlds not smoked since the wiring.
- First run pch>tokyo: mouth placed, car enters, old world released. Then stage.gd dismantle() errored; fix under way.
- Not seen on screen yet. Route-end gates (PCH, Keys, Blue Ridge, Vegas) are not started.
