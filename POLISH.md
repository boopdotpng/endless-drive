# Polish and optimization list
Work on this only after the current batch of agents has finished (user decision). Fix loading and driving blockers first.

## Blockers, in progress
- dubai and tokyo: must compile against the changed real_city.gd. Collision must stay ahead of the car at low frame rates.

## Driving and traffic
- Charlotte: cars overlap at lanes 3693/3694 (scene about 210, -170), stub lanes a few metres long. Buses clip waiting cars on tight turns (seen in Miami).
- Traffic audit still to run: valley, keys, blue_ridge, tokyo (tests/traffic_worlds.tscn).
- Valley: autopilot resets at ventura, encino_hills and pass (up to 14 m off line on tight bends: slow down more, no slides there); 33 steps over 2 cm (worst 0.72 m, Sepulveda/I-405 ramp near -212, -2456); 9 blocked samples at ramps; Sepulveda tunnel missing.
- Manhattan: 9 holes, 46 steps over 2 cm (worst 0.38 m, ramp merges near FDR and Harlem River), 8 blocked rays; 42 railway columns close to a lane line; barrier stubs in ramp junctions.
- Tokyo: expressway has 29 steps (worst 0.24 m) and one gap; streets 910 step samples (worst 3 m), 149 wall hits, 18 gaps, mostly where streets meet trenches or raised roads; deck 2 m too low near (1538, 684); check that big traffic vehicles keep left. Details in handoff/tokyo.md.

## Look
- Unlit roads at night are close to black (all worlds). Windows and shopfronts look flat past about 50 m.
- Manhattan: mirrored neon and shop lettering, lumpy street trees, dark lanes between lamps.
- DistantCity: still to add to pch, miami, valley, charlotte (own map coordinates, water_y near sea, floor=false on own terrain). Merge with many().
- DistantCity carpet ground looks like farmland by day; check a long real drive towards a city.
- Dubai: One Za'abeel and Address Sky View missing; Frame, Atlantis and Ain Dubai positions are estimates; check Burj Al Arab's island against the shoreline; wheel does not turn.
- Tokyo: Hamarikyu needs ground and water; Tokyu Kabukicho Tower missing; kanji needs a proper NeonText style (tk_mesh.gd uses private functions).
- Compare spatial + TAA with MetalFX temporal in motion. Try reflection probes.
- PCH: no roadside buildings (use src/roadside placer), no creeks under bridges, blotchy surf in coves, tree cards swap at 260 m, hills very dark at night.
- Film mode: menu look picker (film_mode.LOOKS), letterbox and date-stamp toggles, all saved; real street-light tint; per-car headlight beam positions; amber lights look slightly green at night.
- Highway and city: tunnels too bright by day (sky ambient reaches inside; needs an interior ambient setting).
- STYLE DECIDED BY USER: stylized and cinematic, a painted memory of 1986; not realism. Order: shared grade and haze from film mode in the
  normal look; one material set; one detail standard; contact shadows and precomputed bounce; trees and ground cover; building depth;
  street lights that light the road. Judge all worlds side by side at fixed angles and times.
- Cars: tt and p1 are the loosest likenesses; flat grilles close up; spokes may strobe. Menu: underglow, wheel style, presets, road-sound volume, radio picker.
- Signs: prices read "89 9"; far small lettering fills in. Adopt RoadsidePlacer in pch, blue_ridge, valley hills, vegas desert.
- NYC: World Financial Center towers are generic; the Century is missing; no moving elevated train; GWB 33k and Brooklyn 26k triangles near.
- Camera: raise the windscreen lining in body_builder.gd for a real interior shot; no depth of field yet; one soft frame per cut.
- Road signs: about 15 posts in Manhattan, 23 in Vegas, 61 in Dubai stand too close to the road; no Arabic street names; re-bake after any city rebuild (tools/mapdata/controls/build.py), Tokyo above all.
- Houses: trees solid at mid distance with no far version; hotels need name signs (plan has a sign anchor); hero houses' far versions unchecked; slopes unchecked; no courtyards; no collision from the kit, world owners must add it.
- Miami: bridge parapets hide the skyline and bridge concrete is near black at dusk (real_city material, all cities); largest road step 0.19 m near map (853, -1775); trains stand still; view causeways and beach by day.
- Vegas: wheel and coaster do not move; check the half-scale iron tower's 45 degree turn against a photo; watch for a white glare with a black centre (invalid pixel).
- Vegas: 6 holes, 42 steps over 2 cm and 1 blocked ray, mostly downtown ramps; resorts take 5-15 s to appear after a jump; heavy rain does not hide far lights; add vegas to atmosphere CITY_GLOW and allow clearer air per mode.
- Keys: four-lane stretches are two lanes (route pipeline needs lane count per station); bare lawns; check moonlit water.
- Blue Ridge: thin out roadside signs in this mode; nights very dark; pier viaducts unseen up close.
- Charlotte: North Caldwell bridge dips 1.7 m at (1127, -279); 20-35 % grades at some overpass ends; trains pass through some buildings; big lots lack parking lines.
- Dubai: 1 hole, 8 steps (worst 0.45 m) near Trade Centre; lamps on painted medians; fountain not visible from the lake start.

## Test
- PS5 trigger resistance on the real controller (native/, src/car/triggers.gd).
- Watch mode in miami, dubai, tokyo, vegas, valley, keys, and with the real song sign.
- Song sign end to end with real song changes (only tested with made-up songs).
- By ear (user): mix levels, tire tone, radio. Radio dropouts when uncached on a busy machine.
- Highway: a full drive towards a distant city; hands-on driving at speed.
- Film mode: watch grain, tape wobble and dust in motion; try tokyo, manhattan, dubai, vegas, keys, valley, charlotte, city; Beauty preset with volumetric fog.
- PCH: drive the full 143 km; watch terrain for popping in motion.
- Origin shift with materials and film mode. Music reaction with real playback. Rain under bridges. Real DualSense rumble.
- Autopilot at real signals; traffic on the left in Tokyo.

## Speed (target 8.3 ms at 3456x2234; needs the real screen, ask the user first)
- Atmosphere alone on a simple street: Performance 3.4-3.8, Balanced 6.4-7.1, Beauty 13-13.8 ms GPU.
- Costliest: MetalFX temporal 3.5, SDFGI 1.7-2.8 (off), SSR 1.2-1.4. Valley light carpet 0.59. Sun shadows in dense worlds unknown.
- PCH before the last changes: 7.6-8.1 ms average, p95 8.6-12.5 (busy machine). Streaming spikes of 3-13 ms on the main thread.
- Film mode adds 1.1-1.4 ms (0.8 of it is the screen copy); Home Video was over its 1.2 budget.
- First start stalled 14-46 s in some highway/city runs, probably cold shader compilation: prewarm in main.gd.
- Highway/city at 250 km/h, default window, busy machine: avg 2.3-7.0 ms, p95 3-11, p99 9-14, spikes to 48.
- Traffic: 0.18-0.32 ms per physics tick for 105-125 cars. get_lanes peaks at 4-6 ms in charlotte, manhattan, dubai.
- Player car 51-71k triangles, 5 real lights, unmeasured on GPU.
- Roadside stop filling the view 0.6 ms; placer spikes up to 25 ms on the main thread.
- get_controls peaks: 3.4 ms manhattan, 12.6 ms city; lane scan spikes 20-40 ms. Camera director had 9.6 and 209 ms outliers under load.
- Houses: 1,341 mixed-detail buildings = 687k triangles, 57 draws in one batch; frame time unmeasured.
- Miami: about 6,400 separate mesh nodes, merge them first; 250-700 draws.
- Valley: 315-990 draws, 1.2-2.9 M triangles (over budget on residential streets), streaming steps 8-58 ms.
- Blue Ridge 1.1-3.5 M triangles, forest over budget. Dubai peak 1,371 draws.
- Turn --bench back on in tools/run.sh.

## Before sharing the game
- Data attribution screen: OpenStreetMap contributors (ODbL), NYC Open Data, elevation tile sources.
- Exported builds must include data/routes/* and the other data folders. Verify the Tilezen attribution text.

## Next features, after the batch (user requests)
- Journeys: drive from one world into the next with no menu or loading screen, e.g. PCH's end into Tokyo. Idea: the end of a route leads into
  a tunnel (or fog bank, or long bridge); the next world loads while inside; the car keeps its speed; light, weather and time ease across; come
  out in the next place. Needs: portals on every world, two worlds alive briefly (main.start_mode replaces one at once today), origin and lane
  handover, traffic cleared inside, one-way tunnel so Tokyo can drive on the left. Turning circles stay for those who want to go back.
- San Francisco, eventually: hills, both big bridges, cable cars, fog; natural neighbour of the PCH's north end.
- On quit: 3 ObjectDB instances leaked and 1 resource still in use (seen 25 Dec in a normal menu session; run with --verbose to name them).
