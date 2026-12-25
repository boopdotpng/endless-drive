# Look and performance: handoff (25 Dec 2026)
Goal: STYLE.md in every world, through shared code only. Do not edit src/worlds/*. Owned: src/core/materials.gd, src/atmosphere/, src/film/, tools/lookbook*.

## Live now
- `tools/lookbook.sh NAME [world or world:place ...]`: 4 hours x 2 views per world, one launch each. LB_ARGS="--hours=noon,night --views=chase" shortens it.
  Sheets: shots/lookbook/before.png (old look, city places) and after_step1.png (new look, but default spawns, so not the same views for 5 worlds).
- `src/atmosphere/look_pass.gd`: one compute pass before transparents, works on any material: contact shade, lamp pools, distance lifted to the
  horizon colour, vignette. It also fills the colour table (GRADE_SRC, film mode's stock in a light dose) the tonemapper uses.
- `src/atmosphere/light_field.gd`: collects lamps from StreamWorld, RealCity and RouteWorld lists by itself. Others: `LightField.add(id, map_points, colors)`.
- `src/atmosphere/atmosphere.gd`: PRINT (grade by hour), REGIONS (haze day/night, tint, ground bounce per mode), NIGHT_FILL (navy floor), sun never
  overhead, violet noon shadows. Godot SSAO is now off in Beauty (look_pass replaces it).
- `src/film/film_mode.gd`: writes `film_k`, so the normal grade fades out in film mode.
- Tested: all 13 worlds rendered at 4 hours without shader errors; film mode in pch and miami. NOT run yet: tests/smoke_all.sh.

## Cost (GPU ms, tests/atmosphere_scene.tscn at 3456x2036, Balanced) - measured BEFORE these changes
Noon street 4.8-5.0, night street 5.4. Glow 0.32-0.35, fog+grading 0.12-0.16, SSAO 0.4-0.7, SDFGI 2.2, SSR half 0.11, facades about 0.5, empty scene 2.8.
Upscalers, whole frame: bilinear+TAA 0.6 = 4.28; FSR1 4.88; MetalFX spatial 0.6 = 5.01, 0.67 = 5.64; MetalFX temporal 0.6 = 7.76.
The new pass is UNMEASURED (a "look pass" toggle exists in bench_toggles). The 4.5 ms target is not shown to be met. Fast and Beauty not measured.

## Also live: shared shaders
Facades: windows set back (parallax reveal), lintel shade, sills, cornice, ledge shadows, darker near the ground, warm/cool wash, awnings, 32 real
shop words (textures/words.res, tools/bake_words.py + .gd), right way round on every wall. Road: softer puddle edges, washes, gutter shade.
Sidewalk, terrain: calmer noise, washes, shaded kerbs. Checked in city, manhattan, tokyo, dubai, charlotte. Dubai and Tokyo patch these shaders by
exact strings (dubai/kit.gd, tokyo_kit.gd): keep those anchors.

## Next steps
1. Work in a copy (`cp -Rc` the project), check with the lookbook, then move files in with mv.
2. Measure: `ENDLESS_DRIVE_BENCH=1 tools/run.sh gpu res://tests/atmosphere_scene.tscn -- --bench=noon:street,night:street --era=manhattan`.
   Then try bilinear+TAA as the default upscaler (saves about 0.7 ms, softer picture; compare crops first).
3. Car: rim light at night (body reads black). Idea: a small light with light_cull_mask = CarVisual.CAR_LAYER, in sky or lamp colour.
4. Lamp light: `lamp_near` 0.4 avoids doubling the worlds' real lights near the car; tune on dark streets (charlotte:trade_street night).
5. Rerun `tools/lookbook.sh after` (same places as before.png), run tests/smoke_all.sh, report.

## What worlds should change
- dubai: `_air_step` writes env.fog_* every frame; drop it, use REGIONS. vegas: same in far.gd (fog_density).
- valley backdrop, blue_ridge, vegas far, src/skyline: read `atmosphere.haze_color` instead of `env.fog_light_color` (the engine decodes that as sRGB, so it is not the real haze).
- All others: list not made yet; needs the after sheet.
- /tmp/endless-drive-cpu5.lock has no owner recorded (since 11:15) and takes one test slot. I removed the same kind of stale bench lock.
