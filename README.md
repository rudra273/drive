# Drive Odyssey

A realistic 3D driving simulator for Android, made with Godot 4.8. A rear-drive sports car, a touring coach and a motorcycle to choose from in the garage, a 7 km coastal mountain circuit and five open worlds to roam freely: desert canyon, night city, snow mountains, tropical island and green countryside. Works offline.

## Play
Install `builds/drive-odyssey.apk` on an Android phone (32- or 64-bit ARM). To install from this Mac: `adb install -r --user 0 builds/drive-odyssey.apk`.

- **Free Drive**: no clock. **Time Trial**: three sectors, saved best lap and a ghost.
- **Steering**: on-screen wheel, `<` `>` arrows, or tilting the phone, on the right or left side (Settings, Controls).
- **Look around**: drag on an empty part of the screen. The view returns behind the vehicle when you drive on. Pedals respond to how far up you press.
- **Automatic gears**: hold the brake while stopped to select reverse. Manual paddles are in Settings.
- ABS, traction control and stability control can be switched off for a harder drive.
- **On a computer**: WASD or arrows, Space handbrake, Q/E gears, C camera, R reset, Esc pause.

Graphics quality is chosen automatically (Low, Medium, High) and resolution adapts to hold the frame rate.

## Layout
`vehicle/` physics and the list of vehicles (`registry.gd`), `car/`, `bus/` and `bike/` models and paint, `world/` coast circuit, `worlds/` open worlds (see `worlds/README.md`), `game/` flow and cameras, `ui/` HUD and menus, `audio/` sounds, `tests/` checks. Interfaces are described in `docs/ARCHITECTURE.md`.

## Build and test
Godot and Blender live in `.tools/`; `tools/heavy.sh` runs them one at a time and waits when memory is low.

```sh
tools/phone_test.sh build          # export and install the debug APK
tools/phone_test.sh tour out 0     # drive 8 spots on Low (0), Medium (1) or High (2) and log frame rate
tools/heavy.sh godot --headless --fixed-fps 120 --script res://tests/vehicle_test.gd
tools/heavy.sh godot --headless --fixed-fps 120 --script res://tests/bike_test.gd
tools/heavy.sh godot --headless --fixed-fps 120 --script res://tests/coach_drive_test.gd
tools/heavy.sh godot --headless -s tests/world_test.gd
tools/heavy.sh godot --headless --fixed-fps 120 -s tests/open_world_test.gd -- id=city   # desert, city, snow, island, country
tools/heavy.sh godot --headless --fixed-fps 60 -s tests/game_lap.gd
tools/heavy.sh godot --headless -s tests/game_flow_test.gd
```

The APK is a debug build signed with the local debug key. A Play Store release needs your own signing key.

## Credits
- Car model based on "Car Concept" by Eric Chadwick, (c) 2024 Darmstadt Graphics Group GmbH, licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Based on a public domain model by Unity Fan. Modified: logos removed, geometry optimised, materials replaced.
- Textures, skies, rocks and plants: Poly Haven (CC0).
- Godot Engine (MIT).

## Release for Google Play

Run `tools/release.sh`. The first run creates your upload key (`~/.android/drive-odyssey-upload.keystore`) and asks for a password. It writes `builds/drive-odyssey.aab`. Raise `version/code` in both presets of `export_presets.cfg` before every new upload.

`android/build` is Godot's Android build project, changed to use tools already on this Mac: Gradle 8.14, Kotlin 2.2.20, NDK 28.2, documentfile 1.0.0 and the SDK's own aapt2.

Store text, pictures and the privacy policy are in `store/`. Remake the art with `tests/store_shots.gd`, `tests/store_art.gd` and `tools/make_art.py`.

## After cloning

These are not in the repository, because they are large or can be recreated:

- `.tools/`: Godot 4.8 at `.tools/godot/Godot.app` and Blender 5.3.1 at `.tools/blender/Blender.app`. Blender is only needed to rebuild the car or world.
- `android/build/libs/`: Godot's Android libraries, only needed for the Play Store bundle. Copy `libs/` from `android_source.zip` in Godot's 4.8 export templates. Do not replace the other files in `android/build`; they contain our changes. Update the `aapt2` path in `android/build/gradle.properties` for your computer.
- `assets_src/` and `world/build/raw/`: source models and textures, and files made from them. Only needed to rebuild the car or world.
- Signing keys. Never commit these.

Then import the project once: `tools/heavy.sh godot --headless --import`

## Licence

Copyright (C) 2026 rudra273

The game's own code, shaders, build scripts, sounds and track are free software under the [GNU General Public License v3.0](LICENSE). You may use, change and share them. If you distribute your version, you must share its source code under the same licence. There is no warranty.

These parts keep their own licences:

| Part | Licence |
|---|---|
| Car model in `car/` (`car_*.glb`), based on "Car Concept" | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), credit required (see Credits) |
| Poly Haven textures, skies, rocks and plants in `world/` | CC0 |
| Godot's Android build files in `android/build/` | MIT, and Apache 2.0 for the Gradle wrapper |
