# Endless Drive — Shared Systems Architecture

Single-page maintainability map. Change a shared asset, shader, collider, or behavior in the **Source of Truth** file below and it updates everywhere automatically.

---

## Core Runtime & World Hierarchy

| System | Source of Truth | Purpose & Key Contract |
|---|---|---|
| **Game State & Main Loop** | `src/core/game.gd`, `src/core/main.gd` | Global singletons (`Game.car`, `Game.world`, `Game.time_of_day`, `Game.wetness`, `Game.rain`, `Game.origin_x/z`). Origin-shifts all direct `Node3D` children of the active world every 3 km and emits `Game.origin_shifted`. |
| **DriveWorld (Base)** | `src/worlds/drive_world.gd` | Base class for all 22 worlds. Defines `get_spawn()`, `get_arrival()`, `get_reset()`, `get_lanes()`, `get_controls()`, `is_ready_to_drive()`, `is_scene_ready()`, `shift_origin()`, and `add_signs()` (auto-attaches `RoadControls` for every mode in `SIGNED`). |
| **RealCity (Real OSM Cities)** | `src/worlds/real_city/real_city.gd`, `city_kit.gd`, `city_pack.gd`, `city_lanes.gd` | Unified streaming runtime for all baked cities (`manhattan`, `sf`, `tokyo`, `dubai`, `charlotte`, `vegas`, `london`, `paris`, `hong_kong`, `riviera`, `cape_town`, `rio`, `sydney`, `miami_city`). Streams `g`/`d`/`l`/`s`/`k`/`c` blobs on `WorkerThreadPool`, manages 24 pooled street lights, knockable streetlamp poles, and `add_model()` hero landmarks. |
| **RouteWorld (Scenic Routes)** | `src/worlds/route/route_world.gd`, `route_data.gd`, `route_road.gd`, `route_terrain.gd`, `route_bridge.gd`, `route_flora.gd`, `route_materials.gd` | Unified streaming runtime for real-elevation scenic drives (`pch`, `blue_ridge`, `keys`, `alps`). Subclasses set `folder` and override `plant_species` or roadside extras. |
| **LandmarkKit** | `src/landmarks/landmark_kit.gd` | Shared helpers for `RealCity` subclasses: `apply_defaults(time, wet)` (CLI-safe), `bridge_deck(deck, at, heading)` (bridge deck alignment), `slope_drop(...)` (9-point hillside skirt depth), and `validate_species(...)`. |

---

## Shared Visual, Prop & World-Building Kits

| System | Source of Truth | Change Here → Updates Everywhere |
|---|---|---|
| **CityMaterials** | `src/core/materials.gd` + `src/atmosphere/shaders/` | Cached shared PBR/custom shaders: `road()`, `facade()`, `sidewalk()`, `water()`, `terrain()`, `neon(color, energy)`, `billboard()`. All global uniforms (`wetness`, `night`, `world_origin`, `neon_era`) live here. |
| **Plants (Foliage Kit)** | `src/foliage/plants.gd`, `plant_build.gd`, `plant_tile.gd`, `plant_trunks.gd` | Single source of truth for all trees, palms, bushes, and grass (`Plants.SPECIES`). `Plants.place()` / `Plants.place_mixed()` automatically handles 3-tier dithered LOD, shadows, seasonal color (`set_season`), and solid near-car trunks. After shape edits, re-bake far cards via `tools/run.sh gpu res://tests/foliage_bake.tscn`. |
| **ParkedCars** | `src/props/parked_cars.gd` | Unified 6-model stylized 1986 parked-car kit (`buzz`, `sedan`, `hatch`, `wagon`, `kei_van`, `coupe`). Used by SF, Miami, Vegas, Valley, `HouseBatch` driveways, and `RoadsideKit` motels/diners. `add_colliders()` and `add_colliders_from_buffer()` attach tight layer-1 `StaticBody3D` `BoxShape3D` colliders matching each model's exact dimensions. |
| **HouseKit & HouseBatch** | `src/houses/house_kit.gd`, `house_batch.gd`, `house_props.gd`, `house_lot.gd` | Procedural residential neighborhoods (Valley, Charlotte, Miami, SF Painted Ladies). `HouseBatch.make_nodes(near, far, solid)` builds batched geometry, `Plants` yard trees, and solid layer-1 driveway parked-car colliders on LOD 0 (`solid and near <= 0.0`). |
| **RoadsideKit** | `src/roadside/roadside_kit.gd`, `roadside_mesh.gd`, `roadside_placer.gd` | Procedural motels, diners, gas stations, neon signs, and parking lots for highway/route worlds. Emits `ParkedCars` directly into `RoadsideMesh` and attaches matching layer-1 colliders via `ParkedCars.append_colliders()`. |
| **DistantCity (Horizons)** | `src/skyline/distant_city.gd`, `skyline_profiles.gd`, `skyline_kit.gd` | Renders far skylines, urban light carpets, airports, stadiums, and water mirror streaks in at most 4 draw calls. **Important rule:** `"carpet"` with `floor != false` generates a dark ground slab of **`1.5 × size`** (`±0.75 * size` from center at `y - 0.5`). Keep every carpet's `±0.75 * size` footprint strictly outside the city's drivable `g`-tile bounds (or set `"floor": false`). |

---

## Traffic, Road Controls, Journey & Living Systems

| System | Source of Truth | Purpose |
|---|---|---|
| **Traffic** | `src/traffic/traffic.gd`, `vehicle.gd`, `meshes.gd`, `types.gd`, `track.gd` | Lane-following ambient traffic (layer 3 / bitmask 4) consuming `DriveWorld.get_lanes()` and obeying `RoadControls`. |
| **RoadControls (Signals & Signs)** | `src/roadsigns/road_controls.gd`, `sign_kit.gd`, `signal_control.gd` | Real intersection traffic lights, stop lines, pedestrian heads, and highway signs loaded from `data/controls/<mode>.bin`. |
| **Journey (Seamless Transitions)** | `src/journey/journey.gd`, `passage.gd`, `road_ahead.gd`, `stage.gd` | Seamless tunnel/bridge/forest/desert/rain passages between worlds without loading screens, plus finite route-end portals (`ROUTE_ENDS`). |
| **LivingWorld** | `src/living/living_world.gd` | Distant sky aircraft corridors (`PLANE_CORRIDORS`), harbour ferries/boats with wakes, and daylight tunnel atmosphere adaptation. |
| **WorldMap & Menu** | `src/ui/world_map.gd`, `menu.gd`, `menu_view.gd` | 1986 editorial World Atlas map (`REAL_PINS`, `GLOBE_ROUTE`), local area minimap, and pause/destination menu. |
| **Atmosphere & Audio** | `src/atmosphere/atmosphere.gd`, `src/audio/radio.gd`, `car_audio.gd` | Sky/sun/fog/rain/wetness/light-field/tire-effects and procedural 1986 FM synth radio + engine/road audio. |

---

## Offline Map Baking Pipeline (`tools/mapdata/`)

| Tool | Source of Truth | Purpose |
|---|---|---|
| **Real Cities** | `tools/mapdata/build_city.py`, `city_lanes.py`, `city_mesh.py`, `city_props.py`, `city_bridges.py` | Bakes OSM + elevation data into `data/<city>/tiles.bin`, `lanes.bin`, `height.bin`, `signs.dat`, and `meta.json`. |
| **Left-Hand Drive Helper** | `tools/mapdata/city_lhd.py` | Single canonical LHD patch module (`enable_left_hand()`, `patch_lanes()`, `patch_props()`, `apply_palette()`) for left-hand-drive cities (`london`, `hong_kong`, `cape_town`, `sydney`, `tokyo`). |
| **Scenic Routes** | `tools/mapdata/build_route.py` | Bakes GPX/OSM corridors and DEM tiles into `data/<route>/` for `RouteWorld`. |
