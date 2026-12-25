# San Francisco landmarks (src/landmarks/sf/, tests/landmarks_sf*)
Owner brief: SfLandmarks, SfHouses (sloped row houses), cable car + streetcar. The world agent (src/worlds/sf/) integrates.

## Done
- sf_landmarks.gd: registry of 36 entries. lat/lon/heading/height mostly measured from tools/mapdata/raw/sf/buildings.json;
  a few are from memory (see Known issues).
- golden_gate.gd: complete, checked from Conzelman, deck, water, dusk, night, fog. L0 97k tris whole (16 sections), L1 10k, L2 3.4k.
- bay_bridge.gd: towers, cables with rippling lights, centre anchorage, tunnel. L0 60k (20 sections), L1 14k, L2 4k. Seen from the
  upper deck and the water only; lower deck and tunnel never looked at.
- downtown.gd (Transamerica, 555 California, Salesforce, Embarcadero 1-4, Ferry Building) and hills.gd (Coit, Sutro, Grace,
  Peter and Paul, Fairmont, Mark Hopkins): modelled, seen on day and night sheets, not yet in place or in fog.
- sf_mesh.gd (builder), sf_styles.gd (wall styles), shaders/ (body, glow, points, wires, lattice, pools).
## Not done: these ids build as PLAIN BLOCKS of the right size (safe to place now)
- Every other entry. civic.gd, coast.gd, streets.gd are 2-line stubs. A landmark appears as soon as its
  file has `static func <f>(m: M)` with the name in the entry's `f`.
- SfHouses (sf_houses.gd) with the seven Painted Ladies: in progress. Cable cars, streetcar: not started.

## API
- ENTRIES, entry(id), xform(e, ground_y, lat0, lon0), suppressed(e, point, lat0, lon0), lod_near(e), lod_mid(e)
- Worker: prepare(id, opts). Main thread: make_node(id, prepared), which sets visibility ranges and splits bridges into sections.
- Or build(id, lod, opts) for arrays and mesh(id, lod, arrays). opts: drop (m of fall under a footprint), section, road (tests).
- road_profile(lat0, lon0): "south_to_north", "north_to_south", "upper", "lower" centre lines; decks lie 0.25 m under them.
- set_haze(density, top): call when fog changes, lamp sprites ignore engine fog. Default origin 37.7946, -122.3999.
- Front = -Z, heading = bearing of -Z. sea = true entries want ground_y = sea level.

## Next steps
1. sf_houses.gd: plan/emit like HouseKit, writing into HouseBatch so it shares the house shaders; ground_at, shared walls, 3 LODs.
2. civic.gd, coast.gd, streets.gd, then sf_transit.gd (cable car, streetcar).
3. Sheets at noon, golden hour, dusk, night, fog; test street of 20 houses at 20 % and 31 %.
Test: `tools/run.sh cpu res://tests/landmarks_sf.tscn -- --stats`; pictures: `tools/run.sh gpu res://tests/landmarks_sf.tscn --
--jobs=FILE`, one line per picture, e.g. `frame=golden_gate ids=golden_gate sea cam=4.7,79.5,-560 look=0,108,-640 time=21.5 out=/abs.jpg`

## Known issues and data notes
- OSM gives all four Bay Bridge towers 160 m; W2 and W6 are modelled at 144.5 from memory, unverified.
- Road heights on both bridges are my estimates (Golden Gate 79 m mid-span, 75 at towers); blend the shore ends to the terrain.
- No OSM geometry for City Hall, Fort Point, Sutro Tower outlines (parts only for City Hall and Sutro). Fort Point, Fairmont,
  ballpark, gate, sea lion pier and North Beach corner positions are estimates; check before relying on them.
- The hill needs a hole for the tunnel: 24 m wide, 15 m under the upper road to 9 m above it.
- Golden Gate road is still dark between lamp pools at night. No frame cost measured (speed tests are off).
