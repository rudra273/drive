# Drive Odyssey: open worlds (design contract)

Five new free-roam worlds next to the existing coast circuit. The player can leave the road anywhere, and roads form a
network with real junctions: at every crossing the car can go left, right or straight on.

| id | Name | Character | Default time |
|---|---|---|---|
| `coast` | Coast circuit | existing `world/`, unchanged, closed loop | Clear Day |
| `desert` | Desert Canyon | red rock walls, mesas, arches, long straights, dirt tracks, dry lake bed | Golden Hour |
| `city` | Night City | street grid + avenues + ring highway, buildings, street lamps, lit windows, park, riverfront | Night |
| `snow` | Snow Mountains | snow pines, frozen lake, switchback pass, village huts, lower grip off road | Overcast/Clear |
| `island` | Tropical Island | palms, beaches, lagoon, volcano road, bridges, small harbour | Clear Day |
| `country` | Green Countryside | rolling fields, hedges, stone walls, farm lanes, village with a square, woods | Golden Hour |

## Rules
All rules in ARCHITECTURE.md apply. Most important: Godot and Blender ONLY through `HEAVY_MAX=n tools/heavy.sh`, which runs **one
heavy job at a time** for all agents. No downloads. No git commands that change anything. No spawning agents. No phone access.
Python generators: at most one running per agent, numpy, under 1.5 GB RAM, under 60 s each.

## Files
- `worlds/open_world.gd` `class_name OpenWorld`: the engine, same for all worlds. No world-specific `if id ==` code.
- `worlds/registry.gd`: ordered list `{id, name, blurb, scene/data path, default_time}`, including `coast`.
- `worlds/shaders/`: own shaders (may include files from `world/shaders/`, never edit those).
- `worlds/build/`: shared Python generator library (road graph, junction meshes, terrain carving, scatter, bake).
- `worlds/build/<id>.py`: one world's layout and scatter rules. `worlds/build/build.sh <id>` rebuilds one world.
- `worlds/<id>/`: baked data. `worlds/shared/`: textures and meshes used by several worlds.
- `worlds/kit_city/`: building and street-furniture kit.

## Interface: everything the game uses on `World` must work on `OpenWorld`
`build()`, signals `built`, `progress(p)`, `spawn_transform()`, `track_length`, `centerline`, `track_position(p, hint)`, `respawn_transform(s)`,
`set_time_of_day(i)`, `time_names()`, `set_quality(tier)`, `is_dark()`, `minimap_points()`, `is_out_of_world(p)`, `terrain_height(p)`, `in_tunnel(p)`,
members `sun`, `env`. Time-of-day table fields that effects read from `World.TOD` must be readable from the instance.
These use the world's **main route**: one closed loop through the network, used for Time Trial.

New on OpenWorld:
- `is_open() -> bool` true.
- `nearest_road(p: Vector3) -> Dictionary` `{pos, dir, width, dist, edge}` over the whole network, cheap (spatial grid).
- `road_transform(p: Vector3, facing: Vector3) -> Transform3D` safe reset pose on the closest road, in the lane, facing as given.
- `map_lines() -> Array[PackedVector2Array]` all roads, for the map; `map_bounds() -> Rect2`.
- `places() -> Array[Dictionary]` `{name, transform}`: 4 to 8 landmarks, for quick travel.

## World data
- 3072 x 3072 m, origin in the centre. The edge is closed naturally (sea, cliffs, mountains), never by an invisible wall in open view.
- Road graph: nodes and edges. Edge = smooth centreline, half width, class (highway, avenue, street, country, dirt), bank. Node with 3 or more edges =
  junction with a filled, flat, correctly marked surface, rounded corners, no gap, step, or z-fighting. Slopes at most 14 %.
- 12 to 20 km of road per world; the city about 20 km of streets.
- Terrain collision **everywhere**, matching the visible ground within about 10 cm where the car drives; smooth when leaving or joining any road.
- Solid things (buildings, trunks, rocks, walls) collide. Shapes near the car only, if needed for speed.
- Surfaces use the existing `surface` meta. Snow uses GRASS (3), dirt tracks GRAVEL (2), sand SAND (4). Do not change `vehicle/`.
- Visibility cannot rely on distance along one track. Use a chunk grid (128 m), distance LOD, merged far meshes and impostors, and occlusion
  only where it is safe from any drivable position.

## Budgets per world
| | Low | Medium | High |
|---|---|---|---|
| Visible triangles | 120k | 250k | 450k |
| Draw calls | 90 | 140 | 200 |
| Real-time shadows | none | 55 m | 85 m |

Load under 6 s on the test phone. Unique data at most **8 MB** as packed in the app; shared textures at most 6 MB in total. Download to one phone under 200 MB (raised from 150 on 2026-12-26).
Night lighting: at most the sun/moon as a real light plus the car's own. Street lamps are baked light pools on the ground and emissive textures.

## Quality bar
Real photo textures where we have them, natural shapes, no visible tiling, no floating or buried objects, no pop-in the player notices.
Look at the pictures from driver height and from above, compare with a commercial racing game, and iterate. Report honestly what is not good yet.

## Later additions
Exits and tunnels between worlds, water, and light with haze per time of day are described in `worlds/README.md`; how the game uses them in `ARCHITECTURE.md`.
