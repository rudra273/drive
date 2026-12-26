# Drive Odyssey: realism upgrade plan

**Status:** planned 2026-12-26, nothing built yet.
**Reference:** "twelve words" desert race reel, https://www.instagram.com/reel/DhVKMwOzeMP/
**Goal:** bring the warm, dusty, sunlit look of that reel to the game, starting with Desert Canyon.
**Engine:** stay on Godot. See section 6.
**Priority:** normal phones first. Low must not get slower.

`GRAPHICS_PLAN.md` still says "not started", but several of its steps are visible in the code (new smoke and dust, wider
speed view, far cliff shading). Use it for its renderer notes, not for its status.

How this was checked: by reading the code and looking at the store pictures. The game was not run for this comparison.

## 1. The twelve effects: reel against game

| # | Effect | In the game now | Gap |
|---|---|---|---|
| 1 | Procedural noise | Yes. Ground, rock, road and water all use `noise_tex` | Small |
| 2 | Normal mapping | Desert cliffs on Medium and High, ground on High only, road on High for the coast | Medium has flat ground |
| 3 | Roughness map | Car and road only. Desert ground and cliffs are fixed at fully matt | Small. Sand and rock are matt anyway |
| 4 | Ambient occlusion | Yes, baked into the worlds and the car | Small |
| 5 | Soft directional shadows | Medium 55 m, High 85 m, plus baked shadows | Stair-step edge in the coast sunset picture |
| 6 | Subsurface scattering | Leaves glow against the sun | No flags or cloth to use it on |
| 7 | Planar reflection | None. Water reflects the sky only | Large, but expensive |
| 8 | Water caustics | Yes, in the island lagoon | Desert has no water |
| 9 | Fresnel rim light | Yes, in the car paint highlights and water | Small |
| 10 | Volumetric fog | Thin, even distance fog. No dust layer or sun rays | **Large** |
| 11 | Emissive bloom | Glow on Medium and High | **No flames or nitro to glow** |
| 12 | Filmic tone mapping | AgX, a softer relative of ACES | Test only |

**Conclusion:** the game already has most of the twelve techniques. What makes the reel look better is mostly art direction:

1. **Light:** a low sun in front of the camera, warm haze and long shadows. The desert uses the shared light settings and has none of its own.
2. **Rock shapes:** broken, blocky cliffs with rubble. Ours are smooth walls with painted stripes and a straight top edge.
3. **Air:** dust hides the distance and gives depth. Our distance stays clear and flat.
4. **A dirty car:** rust, dust and dents. Ours is showroom clean.
5. **Action:** rivals, dust trails, a flag and nitro fire. We drive alone.

## 2. Rules for every phase

- Godot and Blender run only through `tools/heavy.sh`, one job at a time, with `HEAVY_MAX` set.
- No downloads without asking. Phases 0 to 5 need none.
- No commit, push or release without the owner's yes.
- No screen-space reflections, live ambient occlusion or true volumetric fog. Use the cheap versions below.
- World shaders work in display colour space. Read the note in `worlds/shaders/ow_common.gdshaderinc` first.
- Do not change `vehicle/` physics except in phase 5, where nitro needs it.

| Limit | Low | Medium | High |
|---|---|---|---|
| Visible triangles | 120k | 250k | 450k |
| Draw calls | 90 | 140 | 200 |
| Real-time shadows | none | 55 m | 85 m |

**App size: up to 200 MB download per phone** (owner's decision, 2026-12-26; the old 150 MB was for the first build).
The 1.0.0 bundle is 159 MB, but it holds code for two chip types. One 64-bit phone gets about **134 MB** by adding up the
compressed files, so about **66 MB is free**. Confirm the real number in Play Console.

| Planned use of the free space | Budget |
|---|---|
| Three new worlds (about 10 MB each, shared parts included) | 30 MB |
| Bus, bike and buggy (about 5 MB each, with sounds) | 15 MB |
| Realism work: rocks, dirt, dust, nitro | 10 MB |
| Kept free | about 11 MB |

These are planning limits, not measurements. The 8 MB data limit per world in `OPEN_WORLD.md` stays.
Size is not the only limit: memory, loading time and the drawing limits above do not grow with it.

## 3. The phases

Each phase ends with before and after pictures for approval. Stop there if the result is not clearly better.

### Phase 0: record the starting point (small)
1. Take fixed desert views with `tests/open_world_shots.gd` on all three levels, at Golden Hour and dusk: long straight, canyon road, arch, lake bed.
2. Add one view that matches the reel: chase camera, low sun ahead, cliffs on both sides.
3. Record phone speed with `tools/phone_test.sh tour`, world `desert`, on each level.

**Done when:** there are pictures and speed numbers to compare against.

### Phase 1: light, haze and shadows (medium, biggest gain for the cost)
Files: `worlds/build/desert.py`, `worlds/open_world.gd`, `worlds/shaders/sky.gdshader`

1. **Desert light of its own.** `open_world.gd` already accepts per-world light settings through `info["tod"]`, and snow, city, island and country use it. Add entries for desert times 1 and 2: warmer sun, orange fog, stronger sun scatter and warm fill in the shade.
2. **Lower sun.** Change the desert's `suns` for Golden Hour so shadows stretch across the road. Shadows are baked per sun position, so rebuild the desert after this.
3. **Dust in the air.** Add a low dust layer with height fog, denser near the ground. If the renderer's version costs too much or looks wrong, calculate it in the terrain, cliff and backdrop shaders.
4. **Sky that matches.** Blend the horizon into the fog colour so the far cliffs melt into the sky. Add a wide warm halo around the sun.
5. **Fake sun rays.** Two or three soft see-through cards near the sun. High only, and faded out when looking away.
6. **Shadow edge.** Find out whether the stair-step edge in the coast sunset comes from the real-time or the baked shadow, then fix that one. Options: blend the shadow ranges, lower the first split, shorten the distance at low sun.
7. **Tone mapping test.** Compare AgX and ACES in the same views. Keep AgX unless ACES is clearly better in all six worlds.

**Risk:** Low has no real-time shadow and uses a different sun strength (`NO_SHADOW_SUN`). Recheck all three levels.
**Done when:** the desert has clear near, middle and far depth, and speed is within 1 fps of phase 0.

### Phase 2: rock and ground (large)
Files: `worlds/build/desert.py`, `worlds/shaders/cliff.gdshaderinc`, `strata.gdshaderinc`, `terrain.gdshaderinc`

1. **Broken outline.** Raise the roughness, ledges and row count in the four `w.cliffs(...)` calls so walls split into columns and blocks with an uneven top.
2. **Rubble.** More large boulders at the foot of the cliffs, using the existing rock meshes. Pay for it with fewer distant shrubs.
3. **Less striping.** Weaken the painted layers, vary them along the wall, and add dark vertical cracks from the noise texture already loaded.
4. **Ground relief on Medium.** Turn on ground normal mapping close to the car, about 35 m. Keep it only if Medium holds 60 fps.
5. **Sand detail.** Wind ripples, tyre tracks beside the road and sand drifting over the asphalt edge.

**Risk:** cliffs are solid, so rebuilt walls need the full world test again.
**Done when:** the skyline is no longer a straight line and `tests/open_world_test.gd` passes for `desert`.

### Phase 3: a car that looks driven (medium)
Files: `car/shaders/paint.gdshaderinc`, `multi.gdshaderinc`, `wheel.gdshader`, `car/car_visual.gd`

1. **Dust build-up.** One `dirt` value from 0 to 1. It rises on sand and gravel, faster at speed, and covers the sills, rear and wheels first.
2. **Matt where dirty.** Dust lowers the shine as well as changing the colour. This is the reel's "roughness map" effect.
3. **Per-world dirt colour:** red in the desert, white in snow, brown elsewhere.
4. **Clean again** on restart, plus a setting to keep the car always clean.
5. **Light edge glow** when the sun is behind the car. Keep it subtle.

**Done when:** five minutes on dirt tracks visibly changes the car, with no measurable cost on Low.

### Phase 4: dust and speed (small to medium)
Files: `game/effects.gd`, `game/fx/puff.gdshader`

1. Longer, larger dust trails on dirt and sand, lit from behind by the low sun.
2. Thin sand blowing across the road, drawn in one call.
3. Small stones thrown from the tyres on High.

**Risk:** overlapping see-through dust is the main slowdown on cheap phones. Keep the Low pool size as it is.
**Done when:** a long dirt slide costs no more than 2 fps on the phone.

### Phase 5: nitro (medium)
Files: `vehicle/vehicle.gd`, `game/effects.gd`, `ui/touch_controls.gd`, `ui/hud.gd`, `audio/car_audio.gd`

1. A nitro button and a meter that refills with clean driving and slides.
2. Four exhaust flames with a bright core. Glow handles the rest on Medium and High; Low gets a painted halo.
3. Wider view, light shake and a sound while it burns. Respect the motion setting.
4. **Off in Time Trial**, or saved as separate records, so existing best laps stay fair.

**Done when:** `tests/vehicle_test.gd` still passes with nitro unused, and the button does not crowd the pedals.

### Phase 6: more vehicles, bus and bike (large)
Today there is one car, and the code assumes it: `car/car_visual.gd` loads fixed car models and `vehicle/vehicle.gd` loops over
exactly four wheels.

1. **Vehicle list and garage first.** A registry like `worlds/registry.gd`: name, models, `VehicleSpec`, sounds, camera and
   cockpit position. Move the current car into it with no change in how it drives.
2. **Bus.** Four wheel positions fit the current physics, with double rear tyres drawn as one wheel. Needs its own weight,
   high centre of gravity, slow steering, air brakes, diesel sound, a higher and longer camera, and a cockpit. Check
   tunnels, arches, tight junctions and reset positions for its size.
3. **Bike.** The hardest one: two wheels, leaning, balance help, wheelies, a rider model and falling off. It needs its own
   physics script beside `vehicle.gd`, not a changed car. Prototype the riding feel with a simple shape before making the model.
4. **Separate best laps** for each vehicle, so existing records stay fair.

**Order:** garage, bus, then bike.
**Done when:** the car's `tests/vehicle_test.gd` results are unchanged and each new vehicle has its own test.

### Phase 7: new worlds (large, one world at a time)
The six existing worlds keep their size. New places are added as separate worlds (owner's decision, 2026-12-26).

The open-world engine already supports this: each world is one Python file in `worlds/build/`, one line in
`worlds/registry.gd` and its baked data. New worlds use the same 3072 x 3072 m size, so no engine change is needed.

1. **Choose the places with the owner.** Suggestions that suit the new vehicles:
   - **Hill town and ghats:** hairpins, tea fields, bus stops. Good for the bus and the bike.
   - **Big port and industrial city:** docks, containers, wide roads. Good for the bus. *On hold for a later version (owner, 2026-12-27).*
   - **Forest and river trails:** dirt tracks, wooden bridges, shallow crossings. Good for the bike and buggy.
2. **Build one, finish it, then start the next.** Follow `worlds/README.md`.
3. **Use the phase 1 light and haze from the start**, so new worlds need no second pass.
4. **Plan for the bus:** wide junctions, enough height in tunnels and room to turn round.
5. **Share before adding:** reuse the current rocks, trees, buildings and textures where they fit.

**Done when:** each world passes `tests/open_world_test.gd`, meets the limits in section 2 and loads in under 6 s on the phone.

### Phase 8: desert racing (large, a separate decision)
This is new gameplay, not graphics, but it is much of why the reel feels exciting.

1. **Off-road buggy** added to the garage from phase 6, with a torn flag that glows against the sun. Made in Blender by script, like the current car.
2. **Three to five rivals** following the desert's main route with simple physics, sharing one mesh.
3. **Position display**, start countdown and results.

Agree the design first. Rivals add processor work as well as drawing, so test two on a mid-range phone before making more.

### Phase 9: water crossing (medium, optional)
1. A shallow pool on a dirt track, reusing the island's water shader, which already has caustics.
2. Reflections: start with the sky plus a painted cliff reflection.
3. Try a true mirror on High only: quarter size, cliffs and cars only, active only near the pool. Drop it if it costs more than 3 fps.

### Phase 10: realism for the other worlds, and release (medium)
1. Bring the light and haze approach to coast, country, island, snow and city, each with its own colours.
2. Run all tests on all levels. Test on at least one budget phone.
3. Retake the store pictures and raise the version code to at least 2. The owner runs `tools/release.sh`.

### Phase 11: connect the worlds (large, last)
Drive from one world to another without going back to the menu (owner's idea, 2026-12-26). The worlds stay separate files
and only one is fully loaded at a time, so a budget phone does not have to hold two.

1. **Exit roads.** Each world gets one or two roads leading out, with signs naming the next place. Phase 7 worlds should
   leave room for one from the start. Existing open worlds need a new road and a rebuild. The coast circuit is a closed
   loop on older code, so connect it last or leave it as a race track.
2. **Hidden loading.** The exit road enters a long tunnel, mountain pass, ferry or bridge in fog. The next world loads there.
   Start with a short fade in the tunnel, then try to remove the fade.
3. **Carry over** vehicle, speed, dirt, nitro and time of day.
4. **One travel map** showing all worlds and the roads between them. Menu selection stays for quick access.
5. **Journey mode:** a long trip across several worlds, such as a bus route or bike tour.

**Link map** (each arrow is one tunnel, exit ids in brackets):
desert (`east`) - (`west`) country (`north`) - (`south`) hills (`north`) - (`south`) snow (`east`) - (`west`) forest (`east`) - (`north`) city
(`south`) - (`north`) island. The coast stays a race track. A link to a world that is not built yet
shows as a closed road, so worlds can be added one at a time.

**Prototype first** with two worlds, desert and country, on a budget phone.
**Risk:** building a world while driving can cause stutter or run out of memory. If so, keep the short fade.
**Done when:** ten crossings in a row work with no crash, no growth in memory and no black screen on High.

## 4. Order and stopping points

| Release | Phases | What players notice |
|---|---|---|
| A | 0, 1, 2 | The desert looks far more realistic |
| B | 3, 4, 5 | The car gets dirty, throws dust and has nitro |
| C | 6 | Garage, bus and bike |
| D | 7 | New worlds, one per update |
| E | 8, 9 | Racing against rivals, water crossing |
| F | 11 | One connected journey through all worlds |

Phase 10 follows release A for the worlds, and its checks are repeated for every release.

## 5. Checks after every phase

```sh
HEAVY_MAX=170 tools/heavy.sh godot --headless --fixed-fps 120 -s res://tests/open_world_test.gd -- id=desert
HEAVY_MAX=120 tools/heavy.sh godot --resolution 1600x720 -s res://tests/open_world_test.gd -- id=desert parts=budget
HEAVY_MAX=70  tools/heavy.sh godot --headless -s tests/game_flow_test.gd
HEAVY_MAX=100 tools/heavy.sh godot --headless --fixed-fps 120 --script res://tests/vehicle_test.gd
tools/phone_test.sh build
tools/phone_test.sh tour /tmp/tour 2 1 0 8 6 desert   # also levels 1 and 0
```

Let the phone cool between runs. Compare before and after on the same day.

## 6. Do we need Unity?

**No.** The reel's caption credits Opus 5.6 and Blender, and its tags include Three.js, a browser library. Nothing in it mentions Unity.

- The gap is light, rock shapes, haze and action. Those are art and design work in any engine.
- Unity would mean rebuilding six worlds, the car physics, shaders, controls, menus and tests before any picture improved.
- Heavy effects such as true volumetric fog and mirror reflections are costly on phones in Unity as well.

**If Godot ever becomes the limit**, first test its own Mobile renderer. The game uses the Compatibility renderer, the choice
that supports the most phones. That switch is smaller than changing engine but still real work: our world shaders are
written for the way Compatibility handles colour, so they would all need rebalancing.

Think again about Unity only if the goal becomes high-end phones and consoles, or a hired team that already works in it.
