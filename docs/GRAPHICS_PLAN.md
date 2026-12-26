# Drive Odyssey 1.1: graphics upgrade plan (handoff)

**Status:** planned, not started. No game file has been changed for this work.
**Goal:** better shadows, cliffs, trees, tyre smoke and dust, and a stronger sense of speed.
**Out of scope:** new cars, new scenes, weather, an engine change.
**Owner's priority:** it must still run well on normal phones, not only high-end ones.

Causes marked **Confirmed** were read directly in the code. Causes marked **Likely** must be tested before you rely on them.

## 1. Start here

Read `docs/ARCHITECTURE.md` and `README.md`, then this file. Godot 4.8, GDScript, GL Compatibility renderer, Android.

Rules from the owner:
- Run Godot and Blender only through `tools/heavy.sh`. It runs one job at a time and waits when memory is low. Set `HEAVY_MAX=<seconds>` for every job.
- Ask before downloading anything. The plan below needs no downloads.
- Ask before publishing, committing or pushing. The project is not a git repository, so **copy `world/`, `game/`, `car/`, `ui/`, `tests/` and `project.godot` to a safe place outside the project before the first edit.**
- On the phone, touch only this game. Take a screenshot only when `dumpsys window` shows the game in front, because notifications can be captured.

Limits per graphics level:

| | Low | Medium | High |
|---|---|---|---|
| Visible triangles | 120k | 250k | 450k |
| Draw calls | 90 | 140 | 200 |
| Real-time shadows | none | 55 m | 85 m |

Do not use screen-texture reads, SSR, SSAO or volumetrics. Keep the download to one phone under 200 MB (raised from 150 on 2026-12-26).

### Renderer traps
- World shaders work in **display (sRGB) space**, not linear. See the note in `world/shaders/common.gdshaderinc`.
- A shadowed sun is drawn in a separate pass after tone mapping, so it looks brighter than an unshadowed sun. `NO_SHADOW_SUN = 1.9` in `world/world.gd` balances Low against the rest. Recheck all three levels if you change sun energy or shadows.
- `project.godot` sets `soft_shadow_filter_quality.mobile=1` but no desktop value. **The Mac may therefore show softer shadows than the phone.** Set the desktop value to match while testing.
- Overcast (time 3) has no real-time shadows on any level.

## 2. Step 0: record the "before" state

`tests/gfx_shots.gd` takes nine fixed views: 3 shadow, 2 cliff, 2 tree, 1 smoke, 1 dust. It was interrupted on its first run. Only the first view is known to work, so check the others and adjust framing if needed.

```sh
mkdir -p /tmp/gfx_before
HEAVY_MAX=70 tools/heavy.sh godot --resolution 1600x900 -s tests/gfx_shots.gd -- out=/tmp/gfx_before q=2
```

Repeat with `q=1` and `q=0`. Use `only=smoke,cliff` to take only some views. The script prints draw calls and triangles for each.

The smoke and dust views call `effects._puff()`. If you replace it, add `emit_wheel(at, velocity, slip, speed, surface)` to `game/effects.gd`; the script uses that when it exists.

Speed on the Galaxy S24 Ultra before this work (Clear Day, chase camera):

| Level | Result |
|---|---|
| High, coast to hairpins | 60 fps, 193–253k triangles |
| High, forest, tunnel and after | 54–60 fps, up to 388k triangles, resolution dropping to 92% |
| Medium | about 60 fps, 125–245k triangles |
| Low | about 60 fps, 66–113k triangles |

High has **no spare time in the forest**. Anything added there must be paid for by a saving.

## 3. The work, in order

### Step 1: tree transitions (small, do first)
Files: `world/shaders/tree.gdshader`, `world/shaders/impostor.gdshader`

**Problem:** trees turn into a see-through dotted pattern when they change detail level.

**Confirmed cause:** the two versions of a tree do not fill each other's gaps.
- The near and mid meshes share one shader, and both use `if (fade < ign(FRAGCOORD.xy)) discard;`. At the halfway point they keep the *same* pixels and drop the same pixels, leaving about half the tree empty.
- The impostor uses `ign(FRAGCOORD.yx)`, a different pattern, which also leaves holes.

**Fix:** the version fading out keeps its test. The version fading in uses the opposite pattern: `if (fade < 1.0 - ign(FRAGCOORD.xy)) discard;`.
- In `tree.gdshader`, pass a varying that says whether this instance is fading in (`fi`) or out.
- In `impostor.gdshader`, change `.yx` to `.xy` and invert it.
- Keep both fades on the same distance range (now 6 m).

**Then, if still visible:** match brightness between mesh and impostor. They calculate `v_ao`, `v_sun` and `tint` differently.

**Done when:** driving through the forest shows no dotted or see-through trees, and triangle counts are unchanged.

### Step 2: shadows
Files: `world/world.gd` (`_make_env`, `_apply_shadow`, `TIER`), `game/quality.gd` (`set_tier`), `project.godot`

**Problem:** the car's shadow has a stair-step edge at golden hour and sunset.

**Likely causes:** the low sun stretches each shadow pixel along the road; High splits one 2048 atlas into two ranges; Medium spreads one range over 55 m; phone filtering is at a low setting.

Try in this order, measuring each one on its own:
1. Set the same filter quality for desktop and mobile, then compare levels 1, 2 and 3 on the phone.
2. Give the car more shadow pixels: lower `directional_shadow_split_1` (now 0.22 of 85 m, about 19 m) towards 0.12, and set `directional_shadow_blend_splits = true` on High.
3. Shorten shadow distance at golden hour and sunset only. The baked tree shadows already take over beyond it, through `rt_shadow` in `baked_sun()`.
4. Retune `shadow_bias` (0.06) and `shadow_normal_bias` (1.2) for low sun. Watch for gaps under the tyres.
5. Only if needed, a 3072 atlas on High.

Low has no real-time shadow. Improve its look through the car's contact shadow (`car/shaders/contact.gdshader`, `car/tex_contact.png`), not by turning shadows on.

**Done when:** the car's shadow edge is smooth in `shadow_sunset` and `shadow_golden`, with no shimmer while driving and no light gap under the tyres.

### Step 3: cliffs
Files: `world/shaders/terrain.gdshaderinc`, `world/shaders/terrain_far.gdshader`; if needed `world/build/export_small.py` and `world/build/terrain.py`

**Problem:** the cliff right of the viaduct looks like smooth, blocky columns.

**Confirmed causes:**
- The far version of the terrain (`#define FAR`) uses only the low-detail colour map. It has no rock texture at all.
- The terrain is a height grid with 4 m cells, so a near-vertical face has very few points.
- Near rock picks one projection direction with a hard switch (`an.x > an.z`), which can show seams.

**Fix, cheapest first:**
1. **Far shader:** on steep slopes, add rock layers and cracks from `noise_tex`, using world height plus a side direction. Allow at most 2 extra texture reads. Darken cracks and vary the tone between layers.
2. **Near shader:** blend the two side projections over a narrow band instead of switching. Do this on High and Medium only.
3. **Rock meshes:** place more of the existing `mountainside` rocks along the coast cliff. They are placed in `world/build/export_small.py` . **Confirmed:** the "shore cliffs" loop at line 22 is an empty stub (`pass`), so no shore rocks are placed today; only the road cuttings have them. Pieces more than 99 m from the road are also dropped (`LIM`), and `TIER.cliff` hides them beyond 110 / 240 / 380 m. After filling it in, rebuild with `world/build/build_all.sh export_small bake import`. They break up the straight top edge, which a shader cannot do. Keep the total within the triangle limits.
4. **Last resort:** reshape the cliff in `terrain.py`. This means rebuilding terrain, maps, visibility data and collision with `world/build/build_all.sh`, then rerunning every world test.

**Done when:** `cliff_viaduct` looks like natural layered rock with a broken outline, and there is no visible pop between near and far terrain.

### Step 4: smoke, dust and sense of speed
Files: `game/effects.gd`, `game/camera_rig.gd`

**Confirmed state:** each puff is one flat-coloured 64×64 noise sprite. All puffs share that picture, and light is one fixed value (one for day, one for dusk). The pool holds 36 / 72 / 120 puffs.

1. **Shape:** make a 2×2 sheet of four different puffs (128 px each). Choose one per puff and blend slowly to a second while it ages.
2. **Light:** shade each puff from the sun side to the far side and tint it with the current sun and sky colours. Pass these from `World.TOD` whenever time of day changes, replacing `set_dark()`.
3. **Motion:** start small and dense, then expand and thin out. Add a light side wind and slower rise for dust.
4. **Surface:** gravel gives heavier dust plus a few small stones, grass gives light dust and bits of grass, and sand gives low, wide dust. Stones can use the spark pool with a dull colour.
5. **Trail at speed:** add a thin dust trail when wheels run on the road edge above about 80 km/h.
6. **Sense of speed:** field of view already goes from 46° to 63° and the camera already shakes slightly. Try 46° to 67° and a little more low-frequency movement. Keep it subtle, and add a Settings switch if shake increases, because some players get motion sick.

Keep it one draw call per effect with no memory allocation while driving. **Overlapping see-through puffs are the biggest speed risk on cheap phones**, so keep the Low pool at 36 and limit puff size close to the camera.

**Done when:** a slide produces believable smoke that is lit correctly at all four times of day, and a long slide costs no more than 2 fps on the phone.

### Step 5: only if there is time to spare
- Tree colour variety and slightly stronger back-lighting at golden hour.
- Rebalance contrast for each time of day. Do not change the car paint.

## 4. Checks after every step

```sh
HEAVY_MAX=70  tools/heavy.sh godot --headless -s tests/world_test.gd
HEAVY_MAX=70  tools/heavy.sh godot --headless -s tests/game_flow_test.gd
HEAVY_MAX=100 tools/heavy.sh godot --headless --fixed-fps 120 --script res://tests/vehicle_test.gd
tools/phone_test.sh build
tools/phone_test.sh tour /tmp/tour 2 0 0 8 6     # level 2 = High; also run 1 and 0
```

- Expected: `RESULT OK`, `PASS: 0 failed`, `RESULT: ALL PASS`.
- `--fixed-fps 120` is required for the vehicle test. Without it the test runs in real time and looks stuck.
- Tour options after the folder: quality, time of day (0–3), camera, spots, seconds per spot. Also test times 1 and 2, because low sun is the hardest case for shadows. Each tour takes over a minute.
- Phone speed changes with heat. Let the phone cool, and run before and after back to back.
- Run each step on **all three levels**. Low must not get slower.

## 5. Finished when
- The before and after pictures show a clear improvement in all nine views.
- High is at least as fast as in section 2; Medium and Low hold 60 fps on the S24 Ultra.
- All tests pass and a drive on the phone shows no errors.
- The game has run on at least one budget phone (never done so far).
- The 8 store pictures are retaken: `HEAVY_MAX=100 tools/heavy.sh godot --resolution 1920x1080 -s tests/store_shots.gd -- out=$PWD/store/screenshots`
- `version/name` is `1.1.0` and `version/code` is raised in **both** presets of `export_presets.cfg`, and `config/version` in `project.godot` matches.
- The owner has approved the result. The owner runs `tools/release.sh`, because it needs their signing password.

## 6. Prompt to give the next AI

> Work in `/Users/rudra/projects/game/drive`. Read `docs/GRAPHICS_PLAN.md` fully, then `docs/ARCHITECTURE.md`. Back up the folders it names, then do steps 0 to 4 in order. After each step, show me before and after pictures and the speed on all three graphics levels, and stop if speed gets worse. Run Godot and Blender only through `tools/heavy.sh`, one job at a time. Do not download anything, publish anything or change the car physics without asking me.
