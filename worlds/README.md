# Open worlds

One engine (`open_world.gd`), one baked data file per world, one Python file that makes it. No code per world.
Contract: `docs/OPEN_WORLD.md`. Worked example: `build/desert.py`. Second example with streets, sea, lake, lamps, trees: `build/selftest.py` (not shipped).

## Make a world
1. Write `build/<id>.py` (steps below). The id must be in `registry.gd`.
2. `worlds/build/build.sh <id>` (steps `gen bake import`, or only some). Generating takes about 15 to 30 s and 800 MB. **Read every WARNING it prints.**
3. Test, then look (all Godot runs go through `tools/heavy.sh`):
```
HEAVY_MAX=170 tools/heavy.sh godot --headless --fixed-fps 120 -s res://tests/open_world_test.gd -- id=<id>          # v=1 lists every bad sample
HEAVY_MAX=120 tools/heavy.sh godot --resolution 1600x720 -s res://tests/open_world_test.gd -- id=<id> parts=budget
HEAVY_MAX=150 tools/heavy.sh godot --resolution 1600x720 -s res://tests/open_world_shots.gd -- id=<id> q=2 time=1 out=/some/dir [only=0,arch,aerial] [at=x/z/yaw/height/pitch] [brk=1]
HEAVY_MAX=170 tools/heavy.sh godot --headless --fixed-fps 120 -s res://tests/open_world_bus_test.gd -- id=<id> part=1/3 [back=1]   # the bus drives the main route
```
The exit code counts: a crash prints no FAIL line. `brk=1` lists draws and triangles per material.
4. Add `worlds/<id>/preview.jpg` (640 x 360) for the menu.

Work in your own file. If the library lacks something, add a function; do not change what existing ones do without re-running the desert and selftest.

## Order of the steps (it matters)
```python
from ow import *
w = World("myid", seed=1)                       # suns=[(x, z, elevation)] * 5 to move the sun
w.node("A", x, z); w.road("A", "B", "street", [(x, z), ...], name="Main Street")
def base(x, z): ...                             # ground height before roads, works on arrays
w.exit("east", "B", (1400, 585), 104.5, to="country", to_exit="west")   # road to another world, see below
w.solve_roads(base)                             # -> w.H height, w.D / w.E metres to road centre / edge (E < 0 on asphalt), w.Dall includes bridges and tunnels
w.H = ...                                       # shape the land with N x N arrays on w.X, w.Z
w.bridges(area=mask)                            # where the ground now lies far below a road
w.cliffs(S, top)                                # rock walls
w.carve()                                       # presses roads in. Do NOT change w.H after this
w.paint_ground(...); w.surface[:] = ...         # colours, texture masks, physics surface
w.occluder(...); w.light()                      # bake sun and occlusion
w.kind(...); w.scatter / along / put; w.ground_cover(...)
w.structures(); w.rails(); w.arch(...)
w.place(...); w.place_on(...); w.backdrop(...)
w.write([route nodes], spawn=60.)
```
Coordinates: x east, z south, metres, map -1536 .. 1536. Grids are 1024 x 1024, one vertex each 3 m: nothing finer than about 6 m belongs in the height field.

## Roads
| class | half width | sides | speed / use | surface |
|---|---|---|---|---|
| highway | 5.6 | gravel shoulder | yellow dashes, edge lines, banked | asphalt |
| avenue | 7.0 | 3.6 m pavement, 12 cm kerb | 2 lanes each way, double yellow | asphalt |
| street | 4.5 | 3.0 m pavement, kerb | white dashes, zebras and stop lines | asphalt |
| country | 3.6 | shoulder | white dashes, edge lines | asphalt |
| dirt | 3.2 | soft edge | wheel tracks | gravel |

`w.road_class("lane", hw=2.6, look=2, ...)` makes a new one from `street` (look 0 asphalt, 1 dirt, 2 cobble: cobble currently looks like asphalt). At most 8 classes in all.
Per-road keywords: any class field, `name`, `tunnel=[(from, to)]`, `bridge=[(from, to)]` in metres along the road, `ys=[(0..1, height)]` for a fixed profile.
- Junctions form by themselves where roads share a node: any number of arms, any angle over 35 degrees, on slopes up to 6.5 %. They are exact planes, so there is no step.
  Two arms within 38 degrees of straight are made collinear. Keep nodes 60 m apart or more, 100 m on wide roads.
- Roads that cross without a node are NOT joined. One road over another needs a bridge and at least 6 m of height, which `ys` can force; the desert does not use this, so look closely.
- A tunnel must be straight: give it several mid points on one line. It climbs evenly. Up to 8 per world, about 6.6 m high.
- `w.edge("A", "B")` gives the solved road: `.L` length, `.cut0/.cut1` junction ends, `.p`, `.s`, `.y`.

## Land
- `cliffs(S, top, lean, talus, talus_w, col, rows, rough, ledge, min_len, seed)`: walls along S = 0 (signed metres, + inside). `top` = height grid of the high ground. Stack two for ledges. Keep S under `Dall - 20` or so for room beside roads. Walls are solid.
  `blocks=dict(w, beds, out, crown=(lo, hi), root, sink)` breaks a wall into stacked blocks, as in the desert: `w` width of a block in metres, `beds` layers one above the other, `out` how far blocks stand out,
  `crown` lowest and highest uneven top edge in metres, `root` extra depth of the foot below ground, `sink` how far the distant copy is lowered so it stays behind the near one. It costs more data than plain walls.
  Look comes from `info["strata"]` (six colours), `strata_h` and `tint_rock`.
- `sea(level)`, `lake(level, outline)`: give the outline a little outside the shore, the ground hides the rest. Depth colours and foam come from w.H. A car in water deeper than 0.9 m counts as out of the world. `shader="<name>"` uses `shaders/<name>.gdshader` instead of `water`: it also gets the map uniforms (`macro_tex light_map ...`) and `sun_sel lamps`.
- Fields: `fbm noise ridged smoothstep blur2 samp polyline_dist poly_sdf spline` in `owutil.py`.
- The world edge must close itself: cliffs, hills or sea in the last 150 m.
- `backdrop(height, color)`: ring from the edge to 11 km. Match it to your edge height, or the seam shows from above.

## Looks
- `paint_ground(base_rgb, rock_rgb, rock_at, verge, dirt)` fills `w.color`, `w.rock`, `w.gravel`; then edit `w.color w.rock w.gravel w.sand w.cover` directly (0..1).
- `info["base_layers"]` two layers mixed everywhere, `info["layers"]` for rock, gravel, sand. Layers: 0 grass 1 forest floor 2 rock 3 gravel 4 sand 5 stone wall 6 concrete. They are neutral detail; colour comes from `w.color`. Snow: white colour over layer 4.
- `info["tod"] = {"4": {"amb": .5}}` overrides any field of `OpenWorld.TOD` for one time (0 clear, 1 golden, 2 dusk, 3 overcast, 4 night). Colours as [r, g, b]. By day `amb` has no effect in the Compatibility renderer; use `fill: [r, g, b, share]` to lift the shade.
- Dust, as in the desert: `info["dust"] = True` makes the engine use the `*_dust` shaders where they exist and draw a low layer that follows the ground under the camera. The terrain, road, cliff and backdrop shaders of the world must draw it too (`#define DUST`, see `shaders/desert_*`).
  Its fields go into `info["tod"]`, per time, all optional: `dust: [density per metre at the ground, height of the layer in m, density at any height, height of the hazy band in the sky in degrees]`,
  `dust_col` / `dust_sun` its colour away from / towards the sun as [r, g, b], `halo` glow round the sun 0..1, `rays` strength of the light shafts on High (0 = none, one extra draw).
  `info["dust_floor"] = y` (optional) keeps the layer at one height instead of under the camera: mist that fills a valley, as in the hills. Kit meshes (`mat="keep"`) then use the `*_dust` version of their shader where the kit has one (kit_nature: veg, impostor, village; kit_hills: hill).
- Night: moon is the only real light. `lamp_pools(points, radius, color, power)` bakes light on the ground; vertex alpha < 1 on `prop` meshes glows. The default power is modest, a city wants more.
- `w.surface` takes `SURF[...]`: gravel, grass, sand (max 3 besides roads). Use GRAVEL within 9 m of roads.

## Exits: roads to other worlds
`w.exit(id, node, portal, heading, to=, to_exit=, mids=(), y=None, col=, verge=)`, one line before `solve_roads`, adds a road from an existing node into a tunnel. Nothing else in the world moves: existing roads, routes, spawn and the seeds of everything scattered stay as they were.
1. Choose a junction node near the edge and a place where the ground rises at once by 15 m or more. `portal` = (x, z) of the mouth, `heading` = compass degrees into the hill (0 north, 90 east), roughly towards the edge. The last 60 m of road are straight by themselves. Best is a dead straight road (heading = bearing from node to portal): it is driven at 200 km/h.
   Before a rock wall, put the mouth about 10 m in front of its foot: the generator heaps earth over the tunnel up to the wall.
2. `mids` bends the road, `y` sets the floor height (default: from the ground in front). The road climbs in one smooth curve and makes its own cutting or bank. `col` is the portal's colour, `verge` the bare earth beside the road.
3. Read the log line: grade under 8.5 %, "natural ground above its floor" should pass 10 within about 24 m behind the portal, "far land" must stay above 8 m. The tunnel itself may leave the map.
4. The other world needs the exit named in `to_exit`, leading back to this one. A target that is not in `WorldRegistry.available()` is safe: the mouth is closed by a barrier and the signs are crossed out.
5. `open_world_test.gd ... parts=exits` checks road, room for the bus, sight lines, the twin in the other world and the drive at 40 and 200 km/h. `open_world_shots.gd ... exit=-60,-15,40,530,530r,40r` takes the pictures.

The tunnel is `link_tunnel.gd` + `shaders/link_tunnel.gdshader`: built when the world loads, the same for all worlds, no data. 870 m long; the swap line is at 530 m, the mouth is out of sight from 270 m on, and the far end is closed. The line is point-symmetric about the swap line, so the car's place in one tunnel has exactly one twin in the other.
**Its light must not depend on the world.** `_dim()` in `open_world.gd` fades sun, sky and ambient light to fixed values between 280 and 380 m. Its shape is repeated in `link_path()` in `build/owutil.py`; the test compares the two.

For the game: `exits()`, `exit_by_id(id)`, `exit_distance(p)`, `nearest_exit(p)` and `OpenWorld.carry(from, into, transform)`, described at `exits()` in `open_world.gd`. `world/world.gd` has the first four too and returns no exits.

## Things
`kind(name, lods, mat, ranges, tex, tex_n, collider, shadow, colors, params, density)` declares, `put / scatter / along` place.
- `lods`: `MB` meshes you build, or paths like `"res://world/gen/veg.res:broad_0"` (spruce pine broad 0/1, shrub_0..3, grass_0/1, rock0_0/1, rock1_0/1), or `"impostor"` as the last tree level.
- `mat`: `prop` (vertex colours x optional texture), `rock`, `leaf` (tex `veg` for trees, `ground_veg` for shrubs with `ucell=.25`, `cols=[atlas columns]`), `keep` = the mesh's own materials, for the city kit.
  `ground_veg` columns, shrubs 0-3 / grass 0-3: shrub 2 and grass 1 fill the whole card and look like boxes, avoid them.
- `ranges`: per tier, the far limit of each level. 0 = never. This is your main budget knob.
- `keep` meshes with one surface whose shader has `lod_lo lod_hi lod_last` uniforms (kit_nature) blend between levels like the others. Without them (kit_city) levels overlap by up to one 64 m cell: prefer one level, or far limits past 150 m. `put(custom=k/256)` sets the city kit's seed. The engine sets `lamps` on them, not `sky_top / sky_hor`.
- `collider`: box, cyl or sphere in mesh space. Only the 3 x 3 cells (192 m) round the car are solid.
- `along(name, edges, classes, step, off, side, bend, ...)`: rows beside roads, skipping junctions, bridges and other roads. `bend=95` = only outside tight bends. `wires(rows)` hangs cables on it.
- `ground_cover(...)`: instances round the camera wherever `w.cover` is high, free in data, 10 to 13 draws each: two at most, none on Low.
- `static(mat, near, at, far)` for one-off meshes (`struct` or `prop`), `solid(mb)` for their collision. Two levels swap per 384 m tile.
- Ready meshes in `owprops.py`: `telephone_pole delineator warning_sign(bend|cross|none) chevron saguaro pebbles`.
- `structures()` builds bridges with piers, parapets and approach rails, and tunnels with portals. `guard_rail(edge, from, to, side)`, `rails(drop)` where the ground falls away, `arch(edge, at, span, height)`.

- `kit_hills/`: shops, tin-roof houses, bus shelter, tea stall, clock tower, parapet, tea rows and more for the hill town. Rebuild with `kit_hills/build/build.sh`; signs and textures come from `kit_hills/build/atlas.py`. All names on them are invented.

- `kit_forest/`: log cabins, ranger lodge, lookout tower, saw shed, log piles, boards, tents, camp things, timber bridge pieces, logs and stumps for the forest. Rebuild with `kit_forest/build/build.sh`.

## Rivers, fords and jumps (all optional, first used by `forest.py`)
- `owshape.py`: `River` (points with level, half width, depth) and its water strip, `belt` (roads through bends with a given radius), `tps` (smooth ground through chosen heights).
- `edge.shape` = `[("ford", s, height, half, ramp), ("bump", s, height, half)]` changes a road's profile after smoothing. The wet part of a ford becomes surface 6 in the data: a body named "Ford" with meta `surface` 2 (gravel) and meta `water` true.
- `w.streams` = `[dict(p=centre line on the water, w=half widths)]` lets the engine know the falling water. `OpenWorld.water_height(p)` (-INF = none) and `water_depth(p)` (metres above p, 0 when dry or on a bridge) cover lakes, sea and streams.
- `w.water_scale` = metres of depth at white in `water.png` (16; 4 for shallow water). `structures(skip=(edge names))` leaves bridges to a kit. `w.net.even = True` widens the wide corners of uneven forks.
- Adding an exit to a finished world: set `w.fixed_places = True` so that `place_on` does not move, and `exit(r=)` for a smaller corner. The exit road must be nearly straight (radius over 400 m): the test drives it at 200 km/h.
- Trees cost whole 64 m cells per level. A dense forest keeps the full mesh for the first row beside the road (`spruce_row`) and starts the rest at the light mesh.

## Extensions
- `w.ext.append({"script": "res://worlds/<id>/x.gd", "data": {...}})` for what the engine cannot draw. The script extends Node3D and must have all of
  `setup(world, data)` (may await `world.get_tree()` signals only if `is_inside_tree()`: a world can be built before it is in the tree), `apply_tod(i)`, `apply_quality(tier)`, `update(camera_pos, jump)` every frame, `focus_at(p)` every physics step: return early when nothing changed. Its draws count in the budget.
- `info["shaders"] = {"terrain": "snow_terrain", "road": ..., "cliff": ..., "backdrop": ...}`: own shaders in `shaders/`, all optional. Terrain, road and cliff need `<name>_0/_1/_2.gdshader`; terrain also `<name>_hole_0/_1/_2`, always, even without a tunnel. Backdrop is one file. Keep the uniforms.
- `info["offroad_min"]`: mean metres per place the blind off-road test car must cover (default 50, never under 10). Lower it only where walls stop the car; the test line then says so.
- `info["wet"]` (about 0..1): lamp pools mirror in the road at night, Medium and High.

## Limits
| | Low | Medium | High |
|---|---|---|---|
| triangles / draws (car not included) | 120k / 90 | 250k / 140 | 450k / 200 |

8 MB per world as packed in the APK, textures included. **The desert is at the limit.** `w.coarse = (250., 4)` before `write` stores the ground more than 250 m from any road in 4 cm steps instead of 1 cm, which saved it 50 kB. In its `world.res`, cliffs and roads 2.2, heights 1.5, 79 000 instances 0.9, road collision 0.8.
Instances cost 11 bytes each before packing. 420 terrain patches per quadrant, height steps 1 cm, height span 655 m.

## In the game
`WorldRegistry.available()`, `WorldRegistry.create(id)`, add to the tree, `await world.build()`. Call `focus_at(p)` just before teleporting a car.
**Never call `focus_at` thousands of times without a physics step**: Jolt runs out of collision tree nodes and aborts Godot (seen at about 4700 calls). One or two per step is what play needs.
