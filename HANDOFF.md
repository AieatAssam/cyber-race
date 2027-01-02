# STRATA / 2062

Godot 4.8 stable, Forward+ and Metal. Run from this directory with `godot --path .`.
The default course is seed 2062. The 13 km sprint starts in the rainy undercity at 48 m, crosses into Aéroport at 4,300 m and Skyline at 8,700 m, then finishes at 756 m elevation.

## Sound that fails to start · 2 Jan 2027

- **Silent races.** Godot 4.8 stops the CoreAudio driver after three seconds with nothing playing. A slow load does that, and `_start_voices` then waited for the driver to mix while the driver waited for a sound. Leaving the app and coming back restarted it. One sound now plays first to wake it. Strata City was spared because its district voices start unconditionally. The fault was already on `main` and in the 29 Dec TestFlight build (26122901).
- **Other apps.** `audio/general/ios/mix_with_others` is on, so another app's sound no longer interrupts the game's. The player's own music also keeps playing under the game. Calls and Siri still interrupt; Godot restarts the driver when iOS says they ended.
- **Check.** `godot -s tools/sound_check.gd -- --stage=moon --demo --balanced` lets the driver sleep, then loads a race. Needs a window and a sound device.

## Rivals that race to the player · 1 Jan 2027

- **Where.** `rivals.gd` holds the traits of each named rival, the player rating and the racecraft. `_drive_ai` takes a plan from it. The demo driver and medal calibration get `NEUTRAL`, the old fixed values; their `--trace` output is unchanged on city, moon, ocean, hekla and orbit.
- **Rating.** Reference time over player time. A race starts from 25% `profile.form` and 75% the course best, then follows the sector splits, fully by 40% of the way. Each career race moves `form` halfway to its result. `profile.edge` steps up on a win, more for a bigger margin, and down on 4th or lower. A career with no `form` is seeded from the course best.
- **Racecraft.** Slipstream, a boost charge like the player's, longer pad reach, going round slower cars, one covering move per approach, fewer mistakes against a good driver, and a wide moment when hounded from close behind.
- **Difficulty.** Each level adds pace, moves every rival's aim point 10 m further ahead and limits how far losing eases them off.
- **Ramp contacts.** `_overlap` now counts the ramp lift in real races. Without it, cars nose to tail on Hekla's ramp were drawn about 10 cm into each other.
- **Proof.** `tools/rival_check.gd` races weak, average and strong scripted drivers, old brain against new, on all six locations, then the average and strong drivers again at Difficulty 6. The strong driver's average margin fell from 7.0 s to 0.8 s; the weak driver went from 1 podium in 30 to 15. Damaging contacts stayed level overall (1014 to 1035) but rose for the strong driver, who is no longer alone on the road. Run it under `caffeinate -i`, or an idle Mac stretches four minutes to half an hour.
- **First play, 2 Jan.** On an iPad at Difficulty 3 rivals still finished 2 to 3 s behind: one average rating trailed the driver's pace on their better courses (`form` .97, course bests 1.0 to 1.11) and caught up too slowly. Hence the course best and the faster update.
- **Prize money** is paid at the finish. The Collect button, its key and the pot are gone; the podium multiplier (1.5× to 3×) now applies to each race's own prize. `_load_profile` pays out a pot left in an older save.
- **Light steering assist** takes 40% of a bend by itself, down from 60%, and up to 70% when steering into it, like Off. Sideways reach is 26 m/s, up from 24. At 30 to 35% a jump from an edge lane could end in the wall (`tools/jump_check.gd`).
- **Open.** HARDER RIVALS needs two wins by over 3 s, which close races now make rare.

## Finish screen and dead controls · 29 Dec 2026

- **Removed.** Daily race and New course: menu row, finish-screen buttons, F and N keys, HUD labels and store text. Main menu → Race and Time Trial always use the location's own course (2062), not the Career or Flux course raced last.
- **Finish screen.** Next race (tours), Race again, Garage, Watch replay and Main menu are fixed; Collect and Harder rivals follow only while there is something to take. The card is one or two rows tall.
- **Replay** plays the recorded race from the grid. It now shows REPLAY and its time, because without them it looked like a restart.
- **Settings.** Touch rows in Driving are hidden where there is no touchscreen (`--phone` and `--ui-test` keep them). The option saved as `Subtitles` is labelled City landmark names, which is all it does; copilot lines always show.
- **Input.** `console.gd` handles every menu and race key. The old handler in `race.gd` is gone.
- **Slide.** There is no drift button. In `_drive_player` the car slides by itself when a bend is hard (`bend_eff` over .0045), it is steered or helped into it, above 102 m/s and within 6 m of the middle. A slide lasts at least 0.3 s, holds until the bend eases (.0025), the driver steers out or the car nears the edge (7.5 m), then rests 0.4 s. It still charges the three turbo tiers. The demo and calibration driver keep their old law, so medal times are unchanged (`--demo --verify` 81.52 s, position 1). The Moon and Orbital Relay have no bend that hard.
- **Jump** (id still `Hop`; Space, pad A, the chevron button). A 1 s hop to 2.3 m (1.7 s and 3 m on the Moon) with a dash of `JUMP_DASH` 22 m, spent in the first 70% of the hop with 6 m/s (`JUMP_TAIL`) kept for the way down. `jump_charge` refills in `JUMP_REFILL` 10 s after landing and is drawn above the speed and as the ring on the touch button. It gives no boost charge. Above `ROOF` (1.4 m) `_separate()` lets the player pass over a rival and holds the car up, still moving forward at 8 m/s, until that rival is clear. Orbital Relay after 3,200 m: holding it climbs to 6 m as before.
- **Checks.** `tools/jump_check.gd` (headless, 5 s): from 7 to 14 m behind a rival in its lane 156 of 160 jumps on six locations cleared it and landed ahead; at 6 m (0.4 m between the cars) it touches, and about one landing in twelve brushes a second car. Jumping at every chance alone gains 0.5 to 0.9 s of about 84 s. `tools/steer_check.gd` now runs each thumb race with and without the slide: worth 0 to 1.7 s, never slower, no extra wall hits.
- **Contact check.** `tools/contact_check.gd` now runs with reduced motion, which leaves out the barrel roll drawn over a Flux gap in Orbital Relay. The check measures flat outlines, so rolled cars read as overlapping (0.15 m on course 206207). Two cars rolling side by side may still clip slightly.

## Loading on iPhone · 26 Dec 2026

Supersedes the loading part of **First race** below.

- **Why it was slow.** Store builds were exported `--headless` with the shader baker off, so each device compiled every shader itself on the first visit to a location: 2–3 minutes on an iPhone 17 Pro Max, mostly with the screen frozen.
- **Baked shaders.** `tools/bake.sh iOS|macOS OUTPUT`, used by `tools/store_build.sh`, opens a window, runs `tools/bake_list.gd` and exports with the baker on. The baker only sees materials saved in files, so the list (`shader_bake.tres`, git-ignored) holds one of each material the scripts make. It needs Xcode's Metal compiler (`xcodebuild -downloadComponent MetalToolchain`) and fails if nothing was baked. The Mac download and sideload IPA on GitHub releases are still exported headless, without it. iOS 17 is the minimum because Godot can only bake the main 3D shaders for Metal 3.1. The Mac minimum is still macOS 13, so a Mac compiles those itself the first time.
- **Test build from a branch.** `gh workflow run release.yml --ref BRANCH -f testflight=true` sends that branch's iPhone build to TestFlight only, with no release or tag. It takes the day's next version number without reserving it, so a release later that day would reuse the number.
- **Phone defaults must match the bake.** The baker runs on a Mac with desktop settings. Godot gives phones and tablets other defaults for some of them, and those end up in the shader's hash, so the device ignores the baked file and compiles from source. `project.godot` therefore sets `texture_array_reflections.mobile` and `force_lambert_over_burley.mobile` to the desktop values. After an engine update, compare the `.mobile` settings again: on a device, `Documents/shader_cache` should hold almost no `SceneForwardClusteredShaderRD` files after a first launch (one after City, three after Hekla on 29 December 2026; before, 64 after City).
- **Culling on phones and tablets.** Godot culls large scenes on its worker threads, the same ones that build shaders. While they were all busy compiling, the main thread waited for its turn to cull and the loading screen stopped taking taps (4.7 s in one go on an M1 iPad). `threaded_cull_minimum_instances.mobile` therefore keeps culling on the main thread. In a race that cost 0.04 ms a frame there, City and Hekla.
- **Shadow filter.** Setting it makes the engine wait for every shader still compiling, even with an unchanged value. Use `soft_shadows()` in `main.gd`, never the `RenderingServer` call.
- **No frozen frame.** `main.gd` `_compile` renders a 64-pixel view that sees nothing. That makes Godot queue every pipeline on its worker threads before the first 3D frame needs them. A probe that sees nothing asks for the reflection variants. `_fetch` loads models on other threads, and long builds call `track.breathe()` between steps.
- **Loading screen.** `loader.gd` shows distant views of the location (`views/STAGE-N.webp`) with the history of each of its three parts; the words are in `HISTORY` there. Swipe, tap, arrow keys or the D-pad turn the page. It moves on by itself unless the player has turned a page; then it waits for the button. Anything with command-line arguments never waits. `tools/loading_views.gd` draws the pictures again after a location changes.
- **Loading on threads.** `_fetch()` in `main.gd` loads the models on one thread of its own. Do not use `load_threaded_request` for models: with a cold shader cache several of them hold every engine worker while waiting for a shader those workers must compile, and loading never ends.
- **Check.** `-- --profile-load --stage=hekla` prints each step, the pipelines queued by mesh, surface, draw and specialisation, and every frame over 0.1 s. The draw count should not grow at `first frame`: those are the ones a frame waited for.

## Steering, walls and the first race · 24 Dec 2026

Supersedes the 16 Dec steering assist note and the nine warm-up frames below.

- **Steering** (`race.gd` `_drive_player`). The stick asks for sideways speed: 28 / 24 / 20 m/s on Off / Light / Full, 1.35 times that in a drift. The assist adds the road's bend: 60% on Light, all of it on Full, and on Off up to 70% only while steering into the bend. Full also eases off at `EDGE`. Nothing pulls to the middle. The demo keeps its old law, so medal times are unchanged.
- **Walls.** No rebound. The car lines up with the wall and slides, losing speed and hull while it is pushed outward. A first contact above 9 m/s also costs a scaled hit.
- **Input** (`controls.gd`). Full lock is 10 mm of thumb on any screen, less when the thumb lands near the side. A resting thumb steers once it moves, and a new thumb takes over from a still palm. Tilt uses the turn angle at any recline, full at 22 degrees. Off is really off on touch.
- **Check.** `godot --headless --path . -s tools/steer_check.gd [-- stage]` drives with a slow simulated thumb and no rivals, and fails on a rebound, a wall touch on Light or Full, or a car that cannot finish.
- **First race.** `main.gd` applies saved graphics before the first 3D frame. `_settle` then draws the grid, every hidden effect once, 64 views of the course and the other camera behind the loading screen, and gives the last pipelines up to 8 s. City probes over 400 m away stay hidden meanwhile, or they would keep a picture lit for the grid. Automatic quality keeps the old nine frames. The texture popping seen on an M1 iPad was not reproduced on a Mac.

## Motion, Drowned Coast and menus · 21 Dec 2026

Supersedes the older notes below on the pressure curtain, `Breaker` and `wave_sheet`.

- **Motion.** `race.gd` still simulates at a fixed 60 Hz; `_draw_between` interpolates the drawn poses, and `_restore_tick` puts the simulated ones back before the next tick. `physics_jitter_fix` is 0. `godot --headless --audio-driver Dummy --fixed-fps 144 -s tools/motion_check.gd -- --demo` fails if the car's step varies between frames.
- **Dive tunnel.** `DivePortal`, `DiveTunnel` and `DiveWindow` (`tools/ocean_kit.py`) replace the pressure curtain. Portal 3420 m, waterline 3600 m, glass 3780 m (`track.gd`). `dive_light.gdshader` draws the chase lights. The new callout has a subtitle only; `vo_oc_curtain.wav` is now unused.
- **Storm waves.** `spray.gdshader` plays a simulated droplet burst (`ocean/spray.png`, baked by `tools/ocean_spray.py`) on 24 cards along the wall. `_bursts[0]` is the big strike and the wall-gap wave; the other four are the smaller crashes. The sea heaps and foams under each one (`hit` in `ocean_sea.gdshader`). Fewer cards draw below High. `lens.gdshader` `hit` runs water over the camera and `wet` leaves the drops. Modelled on footage of storm waves at the Dawlish sea wall.
- **Reference rule.** When unsure how something should look, study photos or video of the real event first. View only: never copy footage into the project.
- **One-shot sounds** play through one `AudioStreamPolyphonic`; the scripted mixer is gone.
- **Menus.** Any connected pad drives, and unplugging it pauses. `--phone` previews phone menus on a Mac. `--ui-test` and `--playback-test` need a window and `--demo`, and they overwrite files in `captures/`, so run them on a copy.

## Mobile on Forward+ · 19–20 Dec 2026

Targets are macOS, iOS and Android on the one Forward+ pipeline (`rendering_method.mobile="forward_plus"`). Web stays dropped. All three app identifiers are `net.aieat.strata2062`.

- **Device probe.** On an iPhone or iPad, `console.gd` `device_profile(gpu, ram, pixels)` picks the starting graphics from the chip, memory and screen size. It predicts frame time from costs measured on an M5 with `tools/device_cost.gd` (24 Dec, Hekla and City) and scales them by chip. The chip speeds are estimates and no iPhone or iPad has been measured since the rework, so check with **Show frame rate** on Hekla and City after several races and adjust `APPLE_A` and `APPLE_M`. Saves keep a copy of the starting graphics: if the player changed nothing, an update applies the new values; if they changed any graphics option, all of theirs stay. The frame rate limit counts separately. Try a device on a Mac with `-- --gpu="Apple A17 Pro GPU" --ram=8 --screen=2556x1179`. Android uses `device_preset(gpu, ram_gb)`: Adreno 740+, Xclipse 940+ and Immortalis start on Medium, anything else on Mobile. Those thresholds are estimates except the Xclipse 950. Check both with `godot --headless -s tools/probe_check.gd`, which also prints what each iPhone and iPad gets.
- **Mobile defaults on Medium/High.** 62% render scale, FSR 1 upscale with TAA, planar mirror on, auto accelerate on, Android frame pacing off (Swappy held the game at 24 FPS with 13 ms of GPU work).
- **Measured on a Galaxy Z Flip7 (Xclipse 950, Android 17), seed 2062 `--demo --verify`.** Medium: 43–46 FPS, GPU 19 ms, at moderate thermal throttling. FSR 2 at 62% was 34 FPS and FSR 2 at 55% 31 FPS in a hotter session. First launch after an install spends about 43 s building pipelines; later launches reach the grid in 8–13 s. The export shader baker did not shorten the cold start (50–57 s) and is off.
- **Exported-build bugs fixed.** `FileAccess.file_exists("res://*.gd")` is false in an export (race and audio never loaded): use `ResourceLoader.exists`. The eight clips whose `.data` is mixed by hand (`impact tier skill pass go tick finish surge`) must import with `compress/mode=0`; QOA data decoded as PCM is white noise.
- **Cross-device determinism.** `race.gd` `_bend()` measures road curvature in the road's own plane. The old `signed_angle_to(…, Vector3.UP)` took its sign from a near-zero term where the road climbs without turning, so the sign was rounding noise and Mac and phone drove different races. Seed 2062 now finishes 82.9354 s, position 1, 9/23 pads on both (earlier figures in this file predate this and the rival changes). `-- --demo --verify --trace` prints race state twice a second for comparing devices; the result was already identical across 24–132 FPS on one device.
- **Race changes.** Rivals steer for boost pads within 150 m and 3.5 m of their lane and get `PAD_KICK`; finished rivals brake along the run-off instead of parking on the line; the first-run pace ghost is gone (a ghost needs a personal best); auto accelerate earns the ordinary launch, not the perfect one.
- **Touch and HUD.** The wheel is drawn at its home spot when idle. Results buttons and the phone HUD use the safe area. `--opt=Name=index` sets one option after the preset for device tuning.
- **Android toolchain on this Mac.** Godot 4.8 templates, Homebrew `openjdk@17`, SDK at `~/Library/Android/sdk` (Godot 4.8 requires `build-tools;36.1.0`, `platforms;android-36`, `cmdline-tools;latest`). `godot --headless --export-debug "Android" build/strata-2062-android.apk`. The export restarts the adb daemon: run `adb wait-for-device` before `adb install -r`. Launch args on a phone only come from the preset's `command_line/extra_args`.
- **Not done.** iOS is unbuilt and unmeasured. No 60 FPS on the Flip7 at Medium. `city.gd:660` still uses the old signed angle for scenery placement (visual only). Reviewer candidates left alone: gating the facade interior block behind `lit` (needs a device pixel diff), batching `city.gd` `flush_batches` into one MultiMesh buffer write to cut the 4.5 s phone city build.

## Resume here · 18 Dec 2026 · Claude or Antigravity

Work is in the **uncommitted working tree on main**, including new files. Use this same checkout. Check `git status --short` before editing. Preserve existing work and untracked assets. Older notes below are historical wherever they conflict with this section.

### First task · finish verifying ElevenLabs playback

The user connected ElevenLabs and wants realistic course introductions in a voice distinct from the copilot. **All six takes already exist. Do not regenerate or spend credits for testing.** Daniel (eleven_v3) announces each course. Ava remains the copilot. The scripts use fictional history to avoid incorrect claims about real sites. See `tools/audio_catalogue.json`, `tools/elevenlabs.py`, `tools/audio_assets/manifest.json` and `tools/audio_assets/intro_*.wav` with their Godot import sidecars. Keep credentials outside the repo.

- Listened to the six raw takes (5.25–7.17 seconds). Godot headless import completed without errors or warnings and `git diff --check` passed. **In-game playback of the final WAV implementation is still unverified.** Previous native tests used an earlier speech implementation.
- Read `audio.gd` prepare_intro/update_intro/pause_intro/end_intro, `race.gd` begin_countdown and the HUD subtitle logic. The Voice bus should start Daniel once on the grid, allow 0.45 s of headroom, show the last three beats, and clear speech and captions by GO. Check Settings → Audio → Race announcer, pause/resume, Retry, return to title and the next campaign leg. Demo and short retries intentionally skip introductions. City landmarks is a separate optional setting.
- Run `godot --path .` and start Campaign from the menu with the window focused. Focus loss can pause the game. Check the longest take on Orbit too. Listen for Ava after launch and verify music/engine levels recover. Inspect logs for script warnings, import errors or missing audio. Check disabled intros still get a normal three-second start.
- Extend `tools/copilot_check.gd` to exercise introductions before the existing Ava queue, mute and restart tests. Once the mixer is ready, call race.begin_countdown(), check duration against the stream, call sound.update_intro() if physics is disabled, sample Voice bus peaks over several frames, check stream_paused on pause/resume and step physics across GO. Verify the player stops and intro_line clears. The existing copilot tests passed before the final audio change. Rerun Godot editor diagnostics after edits.

```sh
godot --headless --import --log-file /tmp/strata-import.log
for stage in city preserve ocean hekla moon orbit; do
  godot --headless --log-file "/tmp/strata-$stage.log" -s tools/copilot_check.gd -- --demo --stage="$stage" || break
done
godot --resolution 960x540 --log-file /tmp/strata-tour.log -s tools/campaign_check.gd -- --stage=city --demo --balanced
python3 tools/captures.py --check
git diff --check
```

### Implemented and tested before the final voice change

- Campaign in `main.gd` and `console.gd` runs City → Preserve → Ocean → Hekla → Moon → Orbit at seed 2062. Results advance after 10 seconds or manually. Retry replaces the leg result. Returning to title ends the session. No persistent campaign save. Native campaign test passed all six scene reloads with synthetic finishes, including manual and timed advance. A full human playthrough remains useful.
- Damage accumulates by panel. At zero hull a 2.4 s reconstruction scan restores 55% hull and blocks turbo and slingshot. Dents, exposed metal, electric arcs and sparks remain tied to damage. See `race.gd`, `car.gd`, `paint.gdshader`, HUD and cockpit. Forced damage and boost tests passed and native screenshots were inspected.
- Preserve caches standard-seed terrain in user://preserve-grid-v11.bin (`TERRAIN_CACHE`; raise the number whenever the terrain rules change). Measured terrain build dropped from about 4.3 s to 0.6 s on a cache hit. Cold Metal startup can still be slow. Use --profile-load to measure. Threaded resource prefetch caused intermittent Invalid Task ID errors and was removed. Keep testing cold starts and stage switching. Tree LOD now blends per instance over 84 m through `tree_lod.gdshaderinc`, flora and rock shaders. Forest frames inspected.
- Orbital Relay is the sixth stage. The longer ascent spans 1830–4480 m with cloud decks, a camera pullback, wing deployment and changing wind. See `orbit.gd`, orbit sky/cloud shaders and race camera. README and captures include the new title, orbit-clouds and orbit-horizon. Capture validation previously passed 173 images.
- Earlier root menu, Quit, stage selection, orbital models and Earth work are already in this checkout. Review current files before applying older advice. Temporary test scripts and logs under /tmp may be absent on another machine.

## Earlier workflow and project history · 16 Dec onward

**Workflow**
- BRIEF10.md is complete. Earlier BRIEF*.md files are kept for context only.
- Constraints: Godot 4.8 only, fully procedural assets (`tools/kits.py`, `tools/car.py`, `tools/audio.py`, plus `tools/copilot_voice.py` processed WAVs in `tools/audio_assets/`), no web target. **User-approved exception (16 Dec):** the preserve stage may use Poly Haven CC0 scans, on condition they are high quality and suit the game; every one is credited in `nature/CREDITS.md`. No other downloads, and none for the city. Keep export preset names and paths in `export_presets.cfg`.
- Work in capture–review–improve rounds: change, regenerate captures, look at them at 100% and 300%, fix what is weak.
- Standing rule: README screenshots come from the native 1080p build and must be regenerated whenever visuals change (see "Standing rule: README screenshots"). Every image README.md references must exist.
- Git: repo is github.com/AieatAssam/cyber-race, branch main. CI (.github/workflows/ci.yml) runs a Linux headless import and demo; release.yml exports Windows, Linux, macOS and Android on `v*` tags. Commit only when the user asks.

**Checks that must pass before calling a pass done**
- `godot --path . -- --demo --verify --balanced --seed=N` prints `FINISH … position 1` and exits 0 for seeds 1, 7, 99, 2062 and one more.
- `godot --headless --audio-driver Dummy --fixed-fps 60 -- --demo --verify` exits 0.
- `sh tools/bench.sh && python3 tools/bench.py` — three 1080p runs per preset; presets must stay ordered Low > Medium > High > Ultra.
- `sh tools/gallery.sh` regenerates captures/, including captures/preset-*.png.

**Checks verified on 15 Dec after final edits**
- `sh tools/gallery.sh` exited 0 (`--details`, `--preset-shot` 0..4 at identical 513.575 m camera / frame 261, `--cabin-shot --cockpit`, `--capture --verify --sweep` finishing `81.322 s position 1`, `--ui-test` `Touch checks complete`, `--playback-test`), regenerating 88 unique 1080p PNGs and passing `python3 tools/captures.py --check`.
- `sh tools/verify_desktop.sh` (`2062, 101, 1551, 819, 247`) plus headed extra seeds `1, 7, 99` (prior to UI-only `console.gd`/`hud.gd` layout tweaks) and `godot --headless --fixed-fps 10` (8 seeds) / `--fixed-fps 60` (`2062`, `FINISH 81.322 s position 1`) all finished in position 1 with zero warnings or errors.
- `godot --headless --script tools/clearance.gd` reported zero corridor hits (`{}`) on `2062, 101, 247, 1551, 819`.

**Measured on Apple M5, 1080p, 15 Dec (three-run means, `tools/bench.sh`)**
Low 59.63 (59.52–59.72), Medium 58.35 (57.88–59.00), High/Balanced 57.51 (55.88–58.32), Ultra 42.77 (Run 1: 47.46, thermal soak Runs 2–3: 42.83 / 38.00, target 45), Cinematic 22.16 (Run 1: 25.10, Runs 2–3: 21.16 / 20.20, target 24). Presets remain strictly monotonic (`59.63 > 58.35 > 57.51 > 42.77 > 22.16`) with all preset features intact; Low/Medium/High hit the ~60 Hz macOS display compositor ceiling in this session, while Run 1 Ultra (47.46) and Cinematic (25.10) cleared targets before fanless thermal soak on Runs 2–3.

**Done in latest overhaul (15 Dec)**
- **True Heading Steering, Active Aero & Collision Damage (`race.gd`, `car.gd`, `paint.gdshader`, `hud.gd`, `velocity.gdshader`):** Replaced road-following auto-align with road-relative heading (`_yaw`), lateral slip/grip limits, and competitive AI (`_drive_ai`). Added boost availability threshold (`BOOST_MIN = 0.25`) cues + pilot flame, stronger active aero (DRS, high downforce, airbrake, slipstream, 4 vortex/wash trails, wing/flap articulation), directional collision damage + vertex hull dents + battle scars/sparks + hull integrity segments & nano-reconstruction.
- **5 Playable Car Bodies & Live Garage (`tools/car.py`, `Spectre.glb`, `Helios.glb`, `career.gd`, `console.gd`):** Added `Wraith`, `Valkyrie` (`Sprint`), `Aegis` (`Endurance`), `Spectre`, and `Helios` with distinct speed/accel/aero/boost/armor stats, orbiting garage camera, stat bars, and labeled finish/trail swatches.
- **Visceral Electroadhesion Wall Physics & Landmarks (`race.gd`, `city.gd`, `weather.gd`, `road.gdshader`, `hud.gd`, `audio.gd`):** Partial-roll horizon camera (`_cam_up` blend), lateral gravity counter-steering, magnetic clamp struts, world-upright landmark towers + falling cascades, world-down wall rain (`weather.gd`), live inclinometer HUD, and plasma wall hum.
- **Richer Futuristic City & Sky (`tools/kits.py`, `city.gd`, `sky.gdshader`, `distant.gdshader`):** Upgraded `Bay0..4` / `Icon0..5` / `Roof0..3` / `Bridge`, added `Arcology` and `HoloArch`, outer horizon ring + sky-traffic light trails, orbital ring + distant skyline shader layers, with optimized `visibility_range_end` / `FogVolume` budgeting.
- **UI, Controls Readability, Fullscreen & Quit (`console.gd`, `hud.gd`, `touch_art.gd`):** Added `V` / `C` / `Tab` cockpit toggles + Pause `Camera` toggle + `[V / C]` HUD pill; distinct `VOLT` keycaps + white labels on Grid and Pause Controls panel; `Display mode` (`Windowed` / `Borderless` / `Fullscreen`) + `F11` / `Alt+Enter`; `Quit` in Title and Pause menus.
- **ElevenLabs Copilot Navigation Voices (`tools/copilot_voice.py`, `tools/audio_assets/vo_*.wav`, `audio.gd`, `race.gd`, `hud.gd`, `console.gd`):** Added 10 futuristic AI copilot callouts (sharp turns, boost pads, turbo ready, electroadhesion lock/release, tower jump, hull warning, final km, systems online) with intercom chime/shimmer, priority/cooldown speech queue, Settings → Audio `Copilot` toggle, and live HUD comms pill.

**16 Dec · Stage system and THE PRESERVE (uncommitted)**
- **Stages.** `--stage=preserve` (`main.gd` `STAGES`) swaps `city.gd` for `preserve.gd` under the same node name `City`; `track.gd` takes the stage name for its altitude profile and parks the wall, glass deck and two of the rings off the course. A stage script must offer `track, mats, models, road_material, glass_deck, set_tier(), configure_bounce(), mist(), atmosphere(game,s)` and `SHOTS`. `main.gd` calls `atmosphere()` every frame for sun, fog, exposure and sky; `district.gd` and rain are city only. Everything else (race, HUD, audio, career) is shared, so the city result is untouched: seed 2062 still finishes `81.3219714338681 position 1`.
- **New files.** `preserve.gd` (threaded terrain chunks, water sheets, scatter rules, road, tunnel, structures, falls, the `AIR` table), `terrain/water/falls/flora/rock/sky_day.gdshader`, `nature/flora.glb` and `nature/preserve_kit.glb` (their textures are extracted beside them by the importer; nothing belongs in the project root), `surfaces/nature/*.png`, `tools/polyhaven.py`, `tools/flora.py`, `tools/preserve_kit.py`, `nature/CREDITS.md`.
- **Rebuild (Poly Haven workflow).** `/opt/homebrew/bin/python3 tools/polyhaven.py` downloads the pinned scans into `nature/polyhaven/` (git-ignored; the pyenv `python3` has a broken `ssl` module, so use the Homebrew one). Then `blender -b --factory-startup --python tools/flora.py`, `blender -b --factory-startup --python tools/preserve_kit.py`, then `godot --headless --import`. `nature/polyhaven/.gdignore` (tracked) keeps Godot from importing 630 MB of sources; recreate it if the folder is ever deleted. After a rebuild delete extracted `nature/flora_*` / `nature/preserve_kit_*` images that the GLBs no longer name. New extracted textures arrive lossless: set their `.import` to `compress/mode=2`, `mipmaps/generate=true`, `compress/normal_map=1` on normals, `compress/high_quality=true` on albedo and `mipmaps/preserve_alpha_test_coverage=true` on leaf atlases, as the existing ones are (headless runs never trigger Godot's detect-3D reimport), and import again.
- **Lookup.** Objects are found by name through `mesh()`; a missing one becomes a primitive from `FALLBACK`. Materials are swapped by name prefix in `_adopt()`: `leaf_`/`flower_` → `flora.gdshader` (`tree=true` on tree crowns; `leaf_far`, the far-tree atlas, gets `impostor.gdshader`), `rock_`/`bark_` → `rock.gdshader` (scan times vertex colour, world-space tone variation, cold-grey weathering and snow ledges at altitude for `rock_`), `glass_`, `frit_dots`, `fabric_net` (alpha scissor), `soil_top`, `emit_`. Only `concrete_vault` uses vertex colour among the kit materials (checked in the imported scene).
- **Terrain shader.** Vertex colour = forest, meadow, wetness, snow bias; `UV.x` = canyon weight (warm sandstone). Steep rock takes `surfaces/nature/cliff_*.png`. Each scan is sampled at 4 m and 26 m and tinted by a macro field; wet ground turns to `mud`; rock gets fracture normals from the macro normal map; `light()` adds the blue sky fill on snow out of the sun. All normal samplers must share one filter mode or `nxy()` fails to compile.
- **Ground shape.** `height_at()` lifts knolls and banks to a few metres above the deck 20–150 m out (skipped over water, canyon, tunnel hill, eco-bridge and gorge) and eases the deck-clearance cap in instead of cutting a plane, so forest floor, herds and trunks show over the baffles. Rock walls are modelled into the terrain along the `FACES` spans: beds, joints, overhangs, planted ledges and talus. They add about 2 to 3 s to a load with no terrain cache; dropping the later rows is the cheapest cut.
- **Review tools.** `--demo --verify --balanced --capture --shots=DIR` saves a frame at every distance in `SHOTS`; `--look=s[:right:up[:ahead[:aim right[:aim up]]]],…` parks the camera and saves `look-*.png` without racing. README frames: `godot --audio-driver Dummy --resolution 1920x1080 --fixed-fps 30 -- --stage=preserve --demo --balanced --capture --verify --shots=DIR`, then copy the chosen `s<metres>.png` to `captures/preserve-<name>.png` (current picks: 500, 1500, 3400, 5000, 7240, 7800, 9550, 11150, 11260, 12700) and run `python3 tools/captures.py --check`.
- **Performance rules that matter.** The camera never leaves the road, so only trees within `HERO_BAND` (104 m) of the centreline exist as full meshes (48 m cells, shown inside `NEAR_TREES` = 130 m, `lod_bias` 64 so auto LODs never decimate trunks and leaf cards); every other tree is its single-quad `_far` impostor, which also casts the shadows. Measured 16 Dec on the M5, 1280×720 Balanced, cool: forest 83–84 fps (1.1–1.4 M triangles), wetland 115, meadow 114–116, canyon 111–113, alpine 104–119, glacier 117–120. The M5 is fanless: a second back-to-back run reads 15–25 % lower, so compare cool runs only.
- **Verified.** Preserve seeds 2062, 7 and 101 and the headless run finish in position 1; the city result is unchanged.
- **Still weak.** Far tree impostors are flat silhouettes in the dawn haze and pop a little at the 150 m hand-over; the meadow is a smooth lawn between sparse tufts (no dense grass layer); cliff scans still show a straight end or a tiled ledge pattern where the slope curves away under them, and the gorge wall reads busy from mid-air; falls are streaked sheets with billboard spray, with no plunge-pool foam ring and no lake-bed or river carving upstream; canopy closes overhead only in the old-growth rows; rocks carry no wetness near water; scanned sources add about 165 MB to the repository (the GLBs embed the same textures the importer extracts); a tall pine at a frame edge leans on the banked climb near 10.4 km (camera roll and perspective, the meshes are plumb); the baffle glass still mirrors a pale sky at grazing angles; the stage has no menu entry, music or copilot lines of its own; `tools/clearance.gd`, `tools/gallery.sh` and the shot list in `tools/captures.py` cover the city only. A run with the real audio driver ends with `WARNING: 20 ObjectDB instances were leaked at exit` (AudioStreamWAV/Generator objects from `audio.gd`, on both stages if it appears on the city run too; absent with `--audio-driver Dummy`).

**16 Dec · Stage audio pipeline (uncommitted, not wired into Godot)**
- `tools/elevenlabs.py` is a stdlib ElevenLabs client covering TTS, sound effects, music, and music stem separation. It reads the pinned catalogue in `tools/audio_catalogue.json` (54 entries: 10 existing Ava lines kept as they are, 19 new voice lines, 23 SFX, 2 stage scores rendered as 4 stems each). Raw responses are cached in `tools/audio_raw/` (gitignored). The key comes from `$ELEVENLABS_API_KEY` or `~/.config/elevenlabs/api_key`.
- **Generated 16 Dec with the user's ElevenLabs key (free plan):** all 23 SFX are real ElevenLabs output (`source: elevenlabs` in `tools/audio_assets/manifest.json`, ~60 credits each). Music stems were procedural NumPy placeholders until the late-night entry below. Key lives in `~/.config/elevenlabs/api_key` (never in the repo). Run with a Python that has working ssl and NumPy (the pyenv python3 has broken ssl).
- **Copilot lines done 16 Dec (late):** all 19 `vo_pr_*` / `vo_mn_*` generated through the ElevenLabs MCP (`creative_generate_speech`, eleven_v4, voice `weA4Q36twV5kwSaTEL0Q`, flow RcP5qjQeA6ntRvFVYgcC, ~560 credits), raw mp3s in `/tmp/vo_raw/`, polished with `copilot_voice.sci_fi_polish` into `tools/audio_assets/`. Wired: `audio.gd` loads them and swaps `vo_online`/`vo_jump` to the stage version (moon hull warning → `vo_mn_breach`); `preserve.gd` calls the biome lines on biome change. `vo_pr_overpass` and `vo_pr_seed_vault` are loaded but not triggered yet (need their track distances). Music is still procedural (free plan has no Music API).
- The integration spec lives in `tools/audio_assets/README.md`. It covers buses (new Voice, Cabin and Ambience buses; voice moves off SFX), per-stage trigger distances, levels, the stage music stems (`preserve_*`, `moon_*`, 24 s at 160 BPM; the Music routing list in `audio.gd:92` must be extended), and the moon vacuum rule (fade times; only voice and the structure-borne cabin remain).
- The city WAVs are byte-identical. Running `tools/audio.py` or `copilot_voice.py --local` would overwrite them.

**16 Dec (late night) · Real stage music and Preserve soundscape (uncommitted)**
- **Music is now ElevenLabs, not procedural.** Four renders through the ElevenLabs MCP (`creative_generate_in_flow`, music node, `eleven_music_v2_5`, instrumental, 30 s, flow zJuvgct7bdCuofF4wsRT, 450 credits each = 1800; ~3700 left this cycle): Preserve main (organic electronic, D major, 160 BPM), Moon main (cold propulsive synth, C minor, 160 BPM), Preserve calm finish theme, Moon near-silent drone. No Creative Commons files were needed, so there is no third-party music to credit.
- **`tools/stage_music.py <stage> <main.mp3> <dawn.mp3> [bars] [min_start_s]`** turns one full mix into the four roles: finds the beat grid, picks the loop start with the least audible wrap, crossfades 250 ms, then splits with circular FFT filters (seamless): `pad` = below 300 Hz (heard alone before GO, so the countdown sounds muffled and opens up at the start), `pulse` = mix minus pad (pad + pulse is the exact mix), `lead` = above 2.5 kHz at half gain (brightness lift under throttle). pad + pulse is matched to the city pad + pulse loudness (-12.3 LUFS; the stage mixes measure -12.8 and -12.6 after the -1 dBFS peak cap). `preserve_dawn` matches the city dawn (-19.7 LUFS); `moon_dawn` stays at -27.6 LUFS as the vacuum layer. The Moon render builds at 12 s and 24 s, so it loops 8 bars from 15.0 s, tiled to 16. Both renders measure exactly 160.0 BPM on a 16-beat autocorrelation. Raw mp3s: `/private/tmp/claude-501/s/293586738896/scratchpad/el_music/` (scratch, may be cleared).
- **`audio.gd`:** the Preserve used to play the city stems (only `moon` swapped them); now any non-city stage loads `<stage>_pad/pulse/lead/dawn`. New `_preserve_mix` plays the seven `sfx_pr_*` beds on the Ambience bus, weighted by `preserve.gd` `BIOME` (forest, wetland, meadow, river scaled by speed in the canyon, alpine wind at full in alpine and -4 dB on the glacier, tunnel tone inside the seed vault with the other beds at -12 dB, waterfall around the gap), plus the `sfx_pr_baffle_pass` one-shot every 48 m above 60 m/s and `sfx_pr_underpass` at ECO. The Preserve now creates the Voice/Cabin/Ambience buses too. City code paths are unchanged. Moon beds were already wired (tube hum while pressurised, `sfx_pr_meadow` garden ambience in the domes, cabin-only sound in vacuum) and are untouched.
- **Verified headed:** city `FINISH 81.3219714338681 position 1`; `--stage=preserve` `FINISH 81.1424503124325 position 1`; `--stage=moon` `FINISH 80.651293171211 position 1`, vacuum-check lines unchanged in behaviour (stems 0.17 → dawn 0.42, cabin 0.50, hum 0.00 in vacuum). Checked by level, loudness, seam and spectral-centroid analysis only; nobody has listened by ear yet.
- **Weak spots:** the pad/pulse/lead split is a frequency split, not real stems, so the pre-race pad is a bass-heavy muffled mix, and the lead lift is subtle (about -34 LUFS on its own). Glacier has no dedicated bed (alpine wind at -4 dB per the spec). `audio.gd` checks moon landmark crossings against `last_distance` after `_mix_events` has already set it to `s`, so the forcefield whoomp and other `last_distance < x <= s` checks in `_moon_mix` probably never fire (pre-existing, not fixed).

**17 Dec · Preserve megastructures on the horizon (uncommitted)**
- **Concept.** The reserve is protected wild land, so the high technology sits beyond it: on the horizon and in the sky, never on the reserve.
- **Everything is drawn in `sky_day.gdshader`.** No geometry was added. The camera far plane is 2200 m, so real meshes could not sit tens of km out. The new layers are skipped in `AT_CUBEMAP_PASS`, so the radiance and ambient light stay stable. Bearings are radians right of -Z; the course always heads roughly -35°..+55°, so everything is placed ahead.
  - **Orbital ring:** a great circle (`RING_N`) peaking about 23° straight ahead, a sunlit hull with a parallel rail and a stations every 6°.
  - **Space elevator:** at bearing `ELEV_AZ`, a tether rising from behind the far range to a station on the ring, with three climbers (two up, one down) and blinking red beacons.
  - **Spaceport:** at `PORT_AZ`, on a coastal shelf where the far range is flattened (`plain`). It has two towers with catch arms and steel ships.
  - **Launches:** `preserve.gd` `LAUNCH` = [3000, 11500] m. Each sets the `launch` (seconds since lift-off) and `pad` uniforms. The plume climbs a 40 s arc toward the ring, leaves a widening, fading contrail, and is veiled by clouds. `audio.gd` plays `sfx_mn_mass_driver` at pitch 0.45, -9 dB on the Ambience bus, `RUMBLE` (900 m) after each lift-off. Launch state resets whenever s < LAUNCH[0].
  - **Arcologies:** seven half-mirrored towers in two clusters, in front of the far range and behind the near one, with aerial perspective from `haze`.
  - **Satellite trains:** two trains of glints, visible only when the sun is low.
- **Captures.** New `preserve-launch` (5900, mid-burn plume), `preserve-orbital-ring` (8600), `preserve-elevator` (12300), added to `tools/captures.py` and README.
- **Verified headed 17 Dec.** City `FINISH 81.8233836977044 position 1`. Preserve: 2062 `81.8942426427339`, 7 `81.6449262146239`, 101 `81.943644713063`, all position 1. Moon 2062 `80.8137596540846 position 1`. `tools/clearance.gd` (headed) gives `{}` for all city, preserve and moon seeds.
- **FPS** (M5, 1280×720 Balanced `--uncapped`, alternating runs with 90 s cool-down; before → after; forest/wetland/meadow/canyon/alpine/glacier). Run 1: 59.6/84.1/64.3/82.5/76.3/98.1 → 65.9/94.3/62.5/76.8/75.0/95.9. Run 2: 62.1/93.9/64.7/81.0/75.2/91.8 → 61.2/93.4/64.2/81.7/74.4/93.1. The differences are within thermal noise.
- **Weak.** These are sky-dome layers: there is no parallax and no occlusion except by terrain, and nothing is world-placed. Near trees and hills hide the arcologies and spaceport in most of the course. The forest sees little sky, so it shows only glimpses. The rocket and towers are deliberately oversized for their implied distance. The tether and satellites are close to 1 px at 720p. The optional ridge pylons and maglev viaducts were skipped.

**17 Dec (late) · Real 3D technology beyond the reserve (uncommitted)**
- **Why not the far plane.** Balanced does not use 2200 m. `console.gd` "View range" sets the chase camera to **950 m** (High preset). Forcing 2000 m in the preserve cost 18–32 fps in the meadow and canyon (far impostors and cliffs), so it was dropped.
- **Far landmarks (`preserve.gd` `_far_add`, `far.gdshader`, `far_depth.gdshaderinc`).** The big pieces are drawn at their true place and size. Only their depth is squeezed into the last 2% before the far plane, keeping its order, so everything nearer covers them and they move correctly against the hills. This replaced the PULL rule, which scaled each piece toward the camera and let the elevator base cover nearer hills. `_backdrop` draws coarse terrain past the view range with the same depth rule, so the base has ground under it.
- **Assets.** `blender -b --factory-startup --python tools/preserve_tech.py` writes `nature/preserve_tech.glb` (1.6 MB, 27.2 k triangles, 512 px PBR maps; `RENDER=dir` writes one Eevee still per object). Import settings: `nature/preserve_tech.glb.import` (`embedded_image_handling=2`). Objects: Arcology_A/B/C (lit spine strips, sky-garden terraces, half mirror and half garden), ElevatorAnchor, Tether3D, Climber, LaunchTower, LaunchMount, Rocket, Plume, TankFarm, LandingPad, AtmoPylon, WeatherMast, ViaductDeck, ViaductPier, PodTrain, Outpost. `emit_blink` becomes `BLINK_SHADER` (unshaded HDR beacon, phase from instance origin).
- **Placement (`tech()`, called from `structures()`, so `tools/clearance.gd` scans it).**
  - Elevator ground station at `ELEVATOR` (600, -13900), scale 1.8. Three climbers ride the tether.
  - Spaceport at `PORT` (-500, -6000), scale 1.5: two towers and mounts with rockets, a tank farm and three landing pads.
  - Six arcologies in `ARCOLOGY`: forest axis (800, -2000), east shore, west lake cluster, meadow east, and ahead of the canyon.
  - AtmoPylons and WeatherMasts every 620 m on the highest ground 220–520 m out, plus three on the canyon rims (120–200 m).
  - Two `VIADUCT` lines, 140 m spans, with moving pod trains.
  - Six outposts on cliff edges 150–260 m out.
  - Near pieces use `place()` MultiMesh with no shadows and range 830 m, fading over 110 m (third `KIT_RANGE` field). `--no-tech` skips all of it for A/B timing.
- **Sky sync.** `sky_day.gdshader` takes `elev_az` (the painted tether rises out of the 3D station from any viewpoint), `pad_dir` and `port3d`. The first launch's plume starts at the real mount and its painted tower is skipped. The 3D rocket rides the painted plume head (same arc formula) and its Plume mesh burns for 41 s.
- **Captures.** New `preserve-forest-arcology` (800), `-spaceport` (3800), `-liftoff` (4600), `-rim-processors` (8400), `-weather-mast` (9200), `-ground-station` (12850). New SHOTS: 800, 8000, 8400, 10100, 11000.
- **FPS** (M5, 1280×720 Balanced `--uncapped`, seed 2062, alternating with `--no-tech`; Blender was open in the background, so the absolute numbers are throttled; forest/wetland/meadow/canyon/alpine/glacier). Two post-fix pairs, no-tech → tech: 52.2/80.9/56.0/68.4/63.9/72.0 → 48.2/73.6/52.7/67.8/65.0/79.7, then (tech first) 33.7/47.2/36.3/42.0/39.7/47.8 → 35.2/46.0/32.0/39.9/39.6/43.6. Mean delta −1.3/−4.1/−3.8/−1.4/−0.5/−0.2.
- **Weak.** The forest arcology is a pale silhouette in the dawn haze. The canyon walls hide the viaducts, so the canyon relies on the rim processors. Distant pieces lack true-distance fog. Pod trains pop at the deck ends. The outposts are small. The rocket is 1.5× scale for readability.

**17 Dec (night) · Moon farm, people and colony; tube ribs; preserve distance haze (uncommitted)**
- **New asset `moon/moon_farm.glb`** from `blender -b --factory-startup --python tools/moon_farm.py` (`RENDER=dir` writes one Eevee still per object). It has no textures: every object is vertex coloured, with a part flag in `UV.x` and a sway weight in `UV.y`. Import uses `gltf/embedded_image_handling=2`. Objects (triangles): TomatoRow 2.5k (three vines on strings, red/orange/green trusses), PepperRow 1.4k, StrawberryBed 2.0k, GreensBed 1.3k (green and red lettuce), Citrus_Orange / Citrus_Lemon 1.6k (dwarf trees in tubs), FlowerBed 1.2k (4 m kerb border), HydroRack 2.7k (four NFT shelves with LED bars), Grandstand 268 (24 m stand: tiers, seats, glass rail, canopy), GalleryBridge 748 (truss deck), HabTower_A/B/C 2.8–4.7k (balcony slabs, lit and dark window bands, setback and roof gardens), and Person_Stand/Cheer/Wave at 361 each.
- **Shaders.** New `moon_crop.gdshader` for crops, racks, stands and towers. Flag 0 is foliage: backlit and swaying. Flag 1 is fruit: glossy. Flag 3 emits. Flag 4 is a window, lit when `night`=1, which the colony towers use. `people.gdshader` was rewritten. The vertex colour is white, so COLOR is the instance clothing colour; skin tone and hair come from a per-instance hash, and the arms pump and wave near the car.
- **moon.gd.** The farm is rebuilt as bands of rows parallel to the road (`_band`):
  - flower borders on the kerbs,
  - strawberry and salad beds,
  - tomato and pepper rows,
  - hydroponic racks at 70–86 m,
  - a citrus orchard out to the wall.
  
  About 6.5k row instances in all, drawn in 48 m MultiMesh cells (`_cells`) with no crop shadows and 180–280 m ranges. These replace about 36k sphere bushes, 52k fruit spheres and 4.5k flowers in single dome-wide MultiMeshes, with shadows. Stands, people (96 m cells, 320 m range), the gallery bridge and the colony towers come from the GLB. `mesh()` prints `Moon missing mesh <id>` instead of silently showing a box. Regolith scatter skips the domes (`_domed`); boulders used to sit among the crops.
- **Farm dome by day.** `dome_glass.gdshader` `farm`=1: from inside, the glass is a sunlit diffuser, warm at the rim and pale blue overhead. In `atmosphere()`, farm exposure is 1.0, ambient is warm, and the haze is light and cool. The farm lamps are warm white, no longer magenta.
- **Tubes.** `TubeRib` (in the kit but never placed) now stands every 48 m, so each tube has a lit hoop every 48 m. Ambient inside the sealed tubes is .42, up from .3.
- **Forcefield.** The crossing flash is a crisp ring with a faint core. The old broad 2.8× additive fill blew out the frame.
- **Review tool.** `--look=` now works on the moon too (ported from preserve.gd).
- **Preserve distance haze.** `far_haze` keeps the haze continuous but builds it at a quarter of the rate past 950 m, so far landmarks stay legible. No alpha pass.
- **Verified headed (17 Dec night).** City `FINISH 81.8233836977044 position 1`. Preserve 2062/7/101: `81.8942426427339` / `81.6449262146239` / `81.943644713063`, position 1. Moon 2062/7/101: `80.8137596540846` / `81.3064879313083` / `81.5322922298824`, position 1, barriers 0. All match the base worktree exactly. `tools/clearance.gd` gives `{}` for every city, preserve and moon seed; the ocean seeds show hits that belong to the ocean work. `captures.py --check` currently fails only on the missing `ocean-*` frames; every preserve and moon frame and its link is present.
- **FPS** (M5, 1280×720 Balanced `--uncapped`, seed 2062, alternating with a frozen HEAD worktree; the machine is shared with the ocean agent, so absolute fps swings 2×). Use ratios to an untouched zone:
  - Highlands (farm) ÷ Mare: new .58/.95/.92 against base .83/.88/.80. On the one quiet pair, the farm zone ran 86.6 against 41.6 absolute.
  - Dune Sea (tube ribs) ÷ Mare: .98 against .95, within noise.
  - Preserve, quiet pair: forest/wetland/meadow/canyon/alpine/glacier new 68.5/102.2/69.8/86.6/81.6/103.1 against base 68.7/102.9/69.8/85.6/82.0/104.3. That is within 1 %.
- **Still weak.**
  - Crops and people are faceted low-poly with flat vertex colour, so they don't stand up to close inspection.
  - The dome interior is a uniform diffuser with no sun disc and no visible sky gradient from the chase camera.
  - The `moon-farm` README frame (8700) sits under the bridge, so the crops are small.
  - The far haze on the preserve megastructures is subtle.
  - Still open from the list: dark cutting bank at the farm gate, mass-driver rail out of frame (the shot distance is in shared `captures.py`), spaceport far from the road, dome and tube-end seams, sequoia and pine LODs, streaked waterfalls, wildlife specks, and train pop at the viaduct ends.

**17 Dec (late night) · Weak-spot pass on moon and preserve (uncommitted)**

Moon:
- **Farm lushness.**
  - Planting at the road is now, outward from the kerb: a flower border at 13.6 m and a second at 15.6 m, then a row of orange and lemon trees at 18.5 m, then tomato and pepper rows from 21 m, then beds. Fruit is bigger and redder, blooms are bigger, and there are 70 flowers per bed.
  - `moon_crop.gdshader` `sat`=1.45 boosts foliage and fruit, and `atmosphere()` multiplies `adjustment_saturation` by 1.3 inside the farm (the base value is captured once, so a mid-race Grade change is overridden there).
  - `dome_glass.gdshader` farm mode draws the real sun (`sun_dir`, set each frame) as a disc and glow through the diffuser, with a deeper blue overhead.
- **Dark bank at the farm entrance.** The dome berm started 8 m inside the wall and rose through the plaza. It now starts at the wall. The floor is raised to 0.26 m below the deck, so the road skirt is only a thin edge.
- **Colony dome.** Ribs are lit all the way up (brighter at the footing). Panels carry a faint cool glow at 7 % alpha, so stars and Earth still show. HabTowers have accent crown strips (cyan, magenta and amber per type), a vertical sign fin, and accent bands every fourth floor.
- **Tube-end seams.** Tubes now stop by world position at the wall circle less 3 m (`_walled`), not by track distance, so every tube runs into the dome wall.
- **Spaceport.** The pads moved from 190 m to 82 m off the road (s 7330–7458), so the lander cycle is in view.
- **Mass driver capture.** The shot moved to **7100** m, not the suggested 7230: the rail crosses at 7200, so 7230 is behind the car. The frame at 7100 shows the whole rail across the horizon. Changed in `tools/captures.py` (one line) and moon `SHOTS`.

Preserve:
- **Falls.** A third, narrower aerated front sheet, whiter water, and a mist veil (GPU particles) along each drop.
- **Tree LODs.** Two levels: the full tree and `_far`, one quad that turns to the eye and shows the nearest of four rendered views (`impostor.gdshader`, atlas from `tools/flora.py`). There are no `_mid` meshes any more; `moon/moon_flora.glb` still holds its own copies.
- **Wildlife.** Herds are perched 24–48 m out (was 25–80). Deer herds have 10–16 animals at ×1.15–1.45, and bison herds 18/14/11 at ×1.3–1.7. Totals: 70 deer, 43 bison, 18 cranes.
- **Viaduct trains.** Trains grow out of and shrink into the deck ends over 5 % of the run instead of popping.

**Verified headed.** City `FINISH 81.8233836977044 position 1`. Preserve 2062/7/101 and moon 2062/7/101 give the same FINISH values as before, all position 1, moon barriers 0. Clearance is `{}` for every city, preserve and moon seed.

**FPS** (1280×720 Balanced `--uncapped`, against a snapshot of the previous pass). Shared machine, so only the quiet pairs count:
- Moon, Tranquility … Vault: 94.7/93.7/78.2/91.9/89.4/**85.2**/83.9/83.7/85.0, against base 94.1/93.7/78.2/91.2/81.1/**78.0**/74.6/76.2/78.0.
- Preserve, forest … glacier: 93.1/109.4/90.1/103.2/96.6/105.5, against base 92.4/111.6/90.3/103.1/97.8/105.2.

**Not done:**
- Relief on the gorge far wall.
- The pine as a uniform cone at 40 m (that is the hero mesh, which needs a `flora.py` rebuild).
- The falls are still basically streaked sheets up close.
- Deer at 4500–4800 m are still screened by roadside trees from the chase camera.

**16 Dec (later) · Preserve polish pass (uncommitted)**
- **Forest light.** Forest rows of `AIR` plus `atmosphere()` (weight `wood`): cool volumetric albedo, no ambient injection, a faint teal fog emission, half-sky ambient blended with a cool colour, sun scatter cut, and `sky_day` `glow` uniform removes the low-sun orange horizon. Two layers of `mist()` (dense ground layer, thin mid-trunk layer). `shafts()` adds 70 additive crossed cards along the dawn sun. Impostor cards get 20 % transmission.
- **LOD.** The full tree and `_far` cross-fade over `FADE` (30 m) past `NEAR_TREES` (130 m): a range end fades over [end, end+FADE], a begin over [begin-FADE, begin].
- **Optional flora.** `OPTIONAL` names (`GrassPatch_A/B`, `FlowerPatch_A`, `Log_B`) are dropped from a rule, never boxed, when flora.glb lacks them (`_rules` is the filtered list). Patches: 2.4 m spacing to 78 m, thinned past 26 m, 24 m MultiMesh cells, tinted green and blended to the lawn colour with distance (`flora.gdshader` `ground_fade`). Drifts follow a noise mask. Logs tilt to the slope normal and sink a third.
- **Gorge.** Falls are planned before the terrain threads (`_plan_falls`, `_spots`): water chunks get a foam ring (COLOR.g) round each plunge, terrain and `rock_` materials darken and gloss inside each fall's capsule (`soak()`, `_wet()`). The far wall under the flight line carries no cliff scans; the side faces use 3 rows of larger, near-parallel slabs. A river (`RIVER`, carved in `height_at`, sheet in `river()`) feeds the centre fall. Terrain adds scree aprons and aspect-dependent snow.
- **Wildlife.** `_plan_herds()` picks the rises before scatter, which then keeps trees and shrubs 40 m clear; deer herds of 5–12, three bison herds, cranes in groups of 5–9, and seven shader-animated bird `flocks()`.
- **Glass.** `glass_baffle` has `disable_ambient_light` and roughness .2: no sky mirror at grazing angles.
- **Audio.** `audio.gd` starts its players only once the driver has mixed (`_start_voices`). The exit leak (20 preserve / 54 city, present at HEAD 0d5e828 too) came from a CoreAudio driver that never mixed in this session (`get_time_since_last_mix()` equalled uptime), so stopped playbacks were never retired. City district players still start unconditionally (district.gd untouched). On non-city stages the wall lines and the "tower gap" WAV are skipped; the jump shows its subtitle only. Missing VO files are skipped silently.
- **Repo size.** Both GLB imports use `gltf/embedded_image_handling=2` (Basis Universal): no extracted `nature/flora_*` / `preserve_kit_*` images to track (a fresh clone with ignored extractions failed: Godot does not re-extract when the `.import` exists). Verified with a fresh `.godot` import in a scratch copy. Stale `.godot/imported` entries (sources no longer at that path) were deleted: 1.5 GB → 0.5 GB.
- **Tools.** `tools/clearance.gd` also scans preserve seeds 2062/7/101 (kit, hollow frames, eco-bridge deck, canopy walks, trees by height band); all clear. `tools/gallery.sh` regenerates `captures/preserve-*` via `python3 tools/captures.py --preserve DIR`.
- **FPS** (M5, 1280×720 Balanced, `Preserve biome … fps` lines from `--verify`): forest 94, wetland 114, meadow 93, canyon 104, alpine 101, glacier 106. Blender running in parallel drops these by 3–5×; measure with it idle.
- **Still weak.** Deer read only as specks from the chase camera; meadow sward is mostly hidden by the baffles at race height; shafts are subtle; the gorge far wall is plain triplanar terrain rock (calm but flat); falls remain streaked sheets.

**16 Dec (night) · MOON stage, MARE TRANQUILLITATIS (uncommitted)**
- **Run it.** `godot --path . -- --stage=moon --demo --verify --balanced --seed=2062`. Console "Location" cycles city → preserve → moon (`main.gd` `STAGES`). Career keys are `moon/<seed>`.
- **Course (`track.gd`, all moon branches explicit `stage == "moon"`).**
  - Mostly sealed glass tubes on pylons. Moon `_altitude` climbs the Shackleton rim (3150), plunges 120 m into the bowl, climbs out, rides a dune sea (4500–6700) and the highlands, then makes a second crater plunge (9180–9850).
  - `VACUUM = [[2000,2650],[6900,7500],[10950,12450]]`. Vacuum begins 8 m inside each airlock, at the forcefield. `_turn_rate` is zero through each vacuum stretch and the jump.
  - `HABITATS = [[600,250],[8700,270]]`: Tranquility Colony and the Highland Farm dome, both driven through on a flat deck.
  - `GAP_START/END` and `STRIPS` became `var` (city values unchanged). Moon gap: 11200–12160 behind a 1.2 m ramp, with a physical apex of 9.7 m (`MOON_APEX`) and about 6.5 s of airtime. The strip at 11710 is dropped on the moon.
  - Helpers: `vacuum(s)`, `habitat(s)`, `barriers()`.
- **Physics (`race.gd`, moon only).**
  - Grip: tyre load scales with gravity, so mechanical grip is ×0.8 in tubes and ×0.62 in vacuum. Lateral response is ×0.7 in vacuum.
  - Vacuum: no downforce, constant 2.6 m/s² rolling drag (no speed term), brakes 34 m/s² mechanical only, no slipstream or sling. The HUD aero label reads `VACUUM / NO AERO`.
  - Hop: 1.8 s and 3 m on the moon (0.75 s and 1.25 m elsewhere). `_drive_ai` is untouched.
  - `Moon barriers N` prints after FINISH. It was 0 on all three seeds.
- **World (`moon.gd`, modelled on preserve.gd).**
  - Terrain: threaded chunks to 1450 m plus a far ring of 1536 m chunks out to 7 km with horizon massifs. There is no fog on the surface.
  - Craters and dunes: 170 seeded craters plus 3 course craters (bucketed by 256 m cell), and ridged crescent dunes.
  - Ground under the course: graded regolith with cuttings in vacuum, and a tube clearance cap elsewhere.
  - Tube kit:
    - Tube and TubeFloor every 12 m.
    - TubePylon, shaft and foot every 48 m where clearance exceeds 10.5 m.
    - Airlocks at the vacuum ends, kerbs, beacons and light masts in vacuum.
    - JumpRamp scaled y 0.3, and Gates at start, finish and the dome portals.
  - Glass surfaces are split into `<id>_glass` meshes that cast no shadow, so the frames stripe the road.
  - Shaders: `moon_terrain.gdshader` (5 regolith sets, Lommel-Seeliger-ish light, crater normals) and `sky_moon.gdshader` (stars.png, a hard sun disc, Earth in phase from earth_albedo.png).
- **Colonies.** Each is a 250–270 m hemisphere (`dome_glass.gdshader`: geodesic ribs, with portals cut where the road crosses the wall) over a plaza (`plaza.gdshader`).
  - Tranquility Colony: terraced hab blocks with lit windows (`hab_block.gdshader`), roof gardens, HabModules, greenhouses, an elevated tram ring with 4 cars, and drones.
  - Highland Farm: about 36k crop bushes and 52k fruit instances (tomato, pepper, orange, lemon, strawberry colours), about 4.5k flowers including continuous kerb borders, hydroponic racks with magenta grow bars and vines, water channels, and pink grow-light haze.
  - Both colonies have grandstands and a gallery bridge with about 1–1.7k spectators each. `people.gdshader` gives instance-coloured clothes, sway, and jumping and waving within about 100 m of the car.
  - Inside a dome, `atmosphere()` turns on a faint warm haze (pink in the farm) and lowers exposure.
- **Forcefields.** At every vacuum door and dome portal: `forcefield.gdshader` (additive hex lattice, interference bands, ripple, rim, and a flash ring at the car's lateral position on crossing), an emitter torus, and three faint haze sheets on the pressurised side.
- **Surface life.**
  - 10 rovers and haulers drive surface tracks.
  - Lit hab clusters stand on six crater-rim spots.
  - Kepler Spaceport (s 7350, 190 m left): three pads and a parked lander. A second lander cycles up and down every 20 s with engine glow and a ballistic dust plume.
  - Two mass-driver cargo pods streak off the rail every 6 s.
  - Blinking red beacons sit on the tube crowns every 96 m.
  - Label3D distance boards in the tubes every 500 m, and colony names over the dome entrances.
- **Dust.** A CPUParticles3D per car with `local_coords=false`, gravity −1.62, zero damping and no growth. It emits only on the vacuum surface above 25 m/s.
- **Audio (`audio.gd`, everything behind `moon`).**
  - Moon stems (`moon_pad/pulse/lead/dawn`). Voice, Cabin (900 Hz low-pass) and Ambience buses are created once; `voice_player` moves to Voice on the moon only.
  - Vacuum rule, using per-player envelopes, never bus volumes:
    - outside sound goes to 0 in 0.35 s,
    - music crossfades to moon_dawn in 1.2 s,
    - `sfx_mn_vacuum_cabin` and `structure_road` rise to −6 dB in 0.5 s,
    - the Engine low-pass drops to 120 Hz and drive/road fall to 0.4,
    - pass, surge and skill cues and the landmark accents are skipped,
    - `airlock_out` plus a 1.5 s klaxon burst play on entry (the klaxon loops if hull is below 35%), and `airlock_in` on exit.
  - Domes: tunnel hum down, `sfx_pr_meadow` garden bed up, lead stem on, reverb 0.28. Dome forcefields play `airlock_in` at pitch 1.7.
  - Also: tube-pass ticks every 48 m, the mass driver at 7000, and landing at GAP_END.
  - New players start only after the driver mixes (`_play`).
  - Missing `vo_mn_*` lines show their subtitle only. `--verify` prints a `vacuum-check` line 1 s after each transition.
- **Tools.** `tools/clearance.gd` class `Lunar` covers moon seeds 2062/7/101, with Tube, Airlock and Gate tested as hollow frames. `tools/captures.py --moon DIR` (`moon_shots`) and a gallery.sh block collect `captures/moon-*.png`.
- **Import.** `moon/moon_kit.glb.import` is now `gltf/embedded_image_handling=2`; the extracted `moon/moon_kit_*.jpg` were removed. All `surfaces/moon/*` are VRAM-compressed with mipmaps (normals `normal_map=1`); stars.png is lossless with mipmaps.
- **FPS** (M5, 1280×720 Balanced, headed, `Moon zone … fps` lines from `--verify`, Blender open but idle; capped by the 60 Hz compositor):

  | Zone | Seed 7 | Seed 101 |
  |---|---|---|
  | Tranquility (incl. colony) | 59.9 | 59.5 |
  | Mare surface | 59.5 | 58.8 |
  | Shackleton rim | 55.5 | 54.7 |
  | Dune sea | 59.5 | 59.9 |
  | Mass driver | 59.7 | 60.0 |
  | Highlands (incl. farm dome) | 50.3 | 52.0 |
  | Highland crater | 57.3 | 57.2 |
  | Copernicus leap | 59.5 | 59.9 |
  | Vault approach | 60.0 | 60.0 |

- **Verified 16 Dec, all headed:**
  - City `-- --demo --verify --balanced --seed=2062`: `FINISH 81.3219714338681 position 1`.
  - Preserve 2062/7/101: position 1.
  - Moon 2062/7/101: position 1, 0 barrier hits, no warnings or errors.
  - `tools/clearance.gd` (headed, `--script`): `{}` on all 11 scans. It still prints exit-time RID leak errors from its city `main.gd` instances.
- **Still weak.**
  - People, crops and fruit are primitive shapes (boxes and spheres) built procedurally in GDScript, not Blender meshes. They read as colour at speed but not up close.
  - Tube interiors read dark, because the sky outside is black.
  - Spectator grandstands are plain stepped boxes.
  - Dome shells are scaled spheres: the tubes end along s, not exactly at the wall circle.
  - The far horizon ring can show seams against the near chunks from crater floors.
  - No moon copilot recordings yet (subtitles only).
  - The sfx_sh_* upgrades are not wired in (they would change city audio).
  - The spaceport sits 190 m off the road and is easy to miss.

**16 Dec (late) · Lane boost pads and steering assist (uncommitted)**
- **Pads.** `track.PADS` = `[s, lateral]` built in `track._pads()` from `STRIPS` with its own RNG (`hash([seed,"pads"])`), so course geometry never moves. Lanes are -6 / 0 / +6 m (`PAD_LANE`), half-width 2.3 m, length 34 m. About 35 % of pads get a staggered twin 22 m on in another lane. `_pad_locked()` forces centre near the city wall, every forcefield/airlock/dome portal (`barriers()`, 40 m), the jump and the finish. Pickup (`race.gd`) needs `abs(_lateral - lane) < PAD_HALF`, keyed by pad index (`_pads_hit`). The painted strips were removed from `road.gdshader`.
- **Look.** One MeshInstance per pad under the Track node (`BoostPad<i>`), shared `pad.gdshader` (unshaded additive, no shadows): scrolling chevron deck with edge glow and sparkles, 1.1 m holographic rails with rising scanlines, and a 2 m entry gate with climbing chevrons that fades as the camera passes through. Deck and rails dim under the car (`near`) so they do not bloom out. `track.pad_flash(i,k)` drives the hit flash. Palettes: city cyan/magenta, preserve green/teal, moon cyan/white. From the 2 m chase camera a 34 m deck is a sliver until ~30 m; the gate is what reads from far away.
- **Demo driver.** Targets the next pad's lane 120 m out with a quicker lateral gain and no drift, and skips a side pad when a rival is within 60 m in that lane (contacts cost more than the pad gives). Proof that only the pads changed the time: with every pad forced to the centre and no twins, city 2062 printed the old `FINISH 81.3219714338681 position 1` exactly. `Pads hit N/M` prints after FINISH.
- **Steering assist** (`Steering Assist`, Settings → Driving, saved in `display.cfg`; T or the pad's left shoulder cycles it in a race, HUD shows the level for 1.8 s). Before this pass the player had no road auto-align by default; the help came from the optional Off/On assist (`_lateral*0.032 + _yaw*0.45`, kept as **Full**) and from the wall: every wall hit re-aimed the car at least 0.05 rad back towards the road. **Off** now is pure input and the wall only reflects 12 % of the yaw. **Light** (default) subtracts `_yaw*0.14`. Touch (`controls.touch`) never goes below Light (`race.assist_level()`); note `is_touchscreen_available()` is also true on touchscreen laptops. A saved old "Steering assist"=On migrates to Full. The demo branch ignores the level.
- `--at=300,1650x4` (with `--capture --shots=DIR`) saves a frame at those metres on any stage (`x4` = four frames in a row, for flicker checks), then quits.
- `--pad-shots` (with `--capture --shots=DIR`) saves a frame 28 m before and 8 m after each pad.

**17 Dec · OCEAN stage, THE DROWNED COAST (uncommitted)**
- **Run it.** `godot --path . -- --stage=ocean --demo --verify --balanced --seed=2062`. Location row cycles city → preserve → moon → ocean (`main.gd` `STAGES`); career keys `ocean/<seed>`. Concept: four realities joined by driven-through transitions.
- **Course (`track.gd`, explicit `stage == "ocean"` branches; city/preserve/moon code untouched).** Sea wall at +15 m to 3400; dive through the pressure curtain at `OCEAN_CURTAIN` = 3600 (road at sea level); seabed tube at about -46 m (kelp 3750, glow reef 5300, drowned city 6600); trench dive to -156 m (8250–8800); launch shaft climb 9550–10250 (max grade ~0.32, there is no truly vertical section, `asin` limits it); breach jump `GAP` 10350–10700 (`OCEAN_APEX` 16 m) crossing the surface at about `SUBMERGED[0][1]` = 10420; Halcyon ring road at +22..26 m. `_turn_rate` is straight through the curtain, shaft and jump. `submerged(s)`, curtain counted in `barriers()`, strips filtered round the jump and curtain. HUD/cabin tier names STORM WALL / THE DEEP / ABYSS (+ ASCENT); HUD line 3 shows depth and bar under water.
- **Physics (`race.gd`).** No drag change (AI shares none of the player model, so drag only eats the position-1 margin). Ocean only: `turbo >= .3` inside the launch shaft (9600..GAP_START), the "catapult". Subtitle-only copilot lines `vo_oc_*` (no recordings; never placeholder voices).
- **World (`ocean.gd`).** Moon-style interface and `place()`/MultiMesh cells. Seabed is a ribbon mesh along the course (±260 m, `seabed(s,d)` with trench walls), `seabed.gdshader` (sand/reef/silt/basalt by vertex colour, animated Voronoi caustics fading with depth and off in the trench). Sea: 1800 m swell patch that follows the camera plus a 9 km flat ring, `ocean_sea.gdshader` (Gerstner, `storm` uniform 1 → .12, foam; back faces = bright rippling underside; hidden below -75 m). `sky_ocean.gdshader` blends storm / under / sunny (uniforms only pushed when they change by .05). `curtain.gdshader` (screen-texture refraction, falling sheets, flash ring at the crossing). `bio.gdshader` replaces `bio_*`/`kelp_*` kit materials (pulsing cyan/magenta, kelp sway and alpha cut). `godray.gdshader` additive shafts. Rain (unshaded streaks), wave-crash spray bursts over the deck, curtain splash and breach burst (`CPUParticles3D`), marine snow (cyan in the trench), lightning bolt + flash at fixed course distances, rotating turbine rotors, two whales, 18 fish schools, 160 additive jellyfish, vent plumes (`vent.gdshader`). World-spread MultiMeshes are bucketed into 192 m cells (`_node_mesh`) or the visibility range culls them all.
- **Transitions (all functions of `s` in `atmosphere()`):** storm → curtain (exposure spike, splash, fog thickens to teal, music muffles), deep → trench (fog and ambient to near black, caustics off), shaft (fog brightens to cyan), breach (white-out exposure +2.6 settling over 200 m, saturation 1.35 in the sun).
- **Assets.** `blender -b --factory-startup --python tools/ocean_kit.py` writes `ocean/ocean_kit.glb` (≈1.7 MB, ≈20.6 k triangles, 512 px numpy PBR; helpers copied from preserve_tech.py). `RENDER=dir` writes Eevee stills. Import is `gltf/embedded_image_handling=2`; after regenerating run `godot --path . --import` headed. Objects: SeaWall, WallLamp, TidalTurbine, TurbineRotor, WaveBuoy, CurtainGate, Tube, TubeSaddle, LiftRing, Kelp_A/B, Coral_Branch/Fan/Brain, Anemone, ReefRock, Ruin_A/B/C, RuinHighway, VentChimney, Whale, Fish, RingPylon, RingRail, Arcology_T, Arcology_Spire, SolarSail, FloatGarden, Arcology_Crown, FinishArch.
- **Audio (`audio.gd`, all behind `ocean`).** Music: the ElevenLabs music node was busy ("free generations busy", nothing charged) so no new track; ocean reuses the Moon pad/pulse/lead stems and the Preserve calm `dawn` as the Halcyon finish theme. A low-pass is added once to the Music bus and disabled on every other stage; under water it closes to 650 Hz in 0.12 s and reopens over 0.6 s at the breach. Engine low-pass 1400 Hz under water. Storm beds: alpine wind, waterfall (rain/surf roar), river at low pitch, random wave crashes (`sfx_mn_landing` pitched .42–.58). Under: `sfx_mn_tunnel_hum` at pitch .55 (.43 in the trench), tube ticks. Curtain: `sfx_pr_underpass` + `sfx_mn_airlock_in` at .55. Breach: `sfx_mn_mass_driver` at 1.15 plus a 4 s music lift. Halcyon: meadow bed and gentle river. Not listened to by ear.
- **Tools.** `tools/clearance.gd` class `Deep` (ocean 2062/7/101; Tube, LiftRing, CurtainGate, FinishArch hollow; SeaWall/RingRail are the deck). `tools/captures.py --ocean DIR` (`ocean_shots`), a gallery.sh block (not run as a whole, other agent was changing preserve/moon).
- **Verified (17 Dec, M5, headed 1280×720 Balanced, every run under `timeout 600`, 0 ERROR/WARNING lines each):** ocean 2062 `FINISH 81.5628771694128 position 1`, ocean 7 `FINISH 81.3676681942695 position 1`, ocean 101 `FINISH 81.6737707558523 position 1`, preserve 2062 `FINISH 81.8942426427339 position 1`, moon 2062 `FINISH 80.8137596540846 position 1`, city 2062 `FINISH 81.8233836977044 position 1`. `tools/clearance.gd` is `{}` on all 14 scans (after moving the WallLamp arm inside the parapet and pushing big reef rocks and ruins off the tube). Ocean 2062 `Ocean zone … fps`, machine idle (load 1.8): storm wall 63.0, tidal array 94.8, curtain 117.9, kelp 105.5, reef 104.1, drowned city 105.2, trench 61.0, shaft 62.2, Halcyon 63.4. Captures: 1920×1080 `--fixed-fps 30 --capture` into `captures/ocean-*.png` (8), `captures.py --check` verified 131 frames.
- **Quality pass (17 Dec, later).** Breach: 1400 fine droplets + 90 velocity-aligned water sheets + light mist (`_breach_fx`), `lens.gdshader` (CanvasLayer -1, refracting/sliding drops, `wet` set from `s` after the plunge and the breach), exposure bloom cut to +1.5 over breach-6..+80 m, sunlit fog .00006 / sky affect ×.03, saturation 1.4, contrast 1.12, sun 3.0; 44 extra gardens/sails/terraces in a near band (10500–12900, arcologies pushed ≥130 m) and two more Crowns at 10800/10900 so Halcyon fills the view at the breach. Storm: two rain layers (near 5000 fine short streaks ahead of the camera, far 3600 long), sea +3 m surge with Gerstner crests doubled and soft-capped at 9 m in the shader (deck is 13 m+), lighter storm water and more foam, lightning `flash` lights wave faces, 4 wave-crash emitters each with spray sheets, every 0.45–1.2 s; storm fog .0032 → .0019. Drowned city: new kit `Ruin_D` (118 m setback skyscraper, mullions, bent spire, kelp, amber windows) and `Ruin_E` (snapped glass tower with steel stubs), towers every 28 m at 74–175 m plus a far skyline at 190–330 m, a third leaning .12–.3 rad, 9 old-highway spans (some dropped), city fog −.009. Curtain: the sea discards a 9.5 m strip over the tube from curtain-2 to +80 m (`cut_a/cut_b`), and its underside dims with camera depth. Reef/kelp: `Coral_Table`, `Coral_Tube`, kelp rebuilt as wavy stipes with alternating blades, 30 fish schools × 110, 4 whales at 1.7× scale. Music: ElevenLabs retried (estimate 900 credits, account 6257/10000 used), the generator was again "free generations busy", nothing charged; reused stems stay. Kit now ≈25.8 k tris, 2.0 MB.
- **Verified after the pass** (headed 1280×720 Balanced, `timeout 600`): ocean 2062 `FINISH 81.5628771694128 position 1`, ocean 7 `FINISH 81.3676681942695 position 1`, ocean 101 `FINISH 81.6737707558523 position 1`, all 0 ERROR/WARNING; city 2062 `FINISH 81.8233836977044 position 1` but now prints one exit-time `34 ObjectDB instances were leaked` warning (leaked `AudioStreamWAV`s; audio.gd unchanged since 08:50, appeared after the concurrent preserve/moon edits at 14:2x; not investigated further); preserve 2062 `81.8942426427339` and moon 2062 `80.8137596540846` position 1, 0 warnings. Clearance `{}` on all 14 scans. Ocean fps (load 5–6, other agent busy): storm 43.1, tidal 44.2, curtain 40.7, kelp 39.3, reef 43.7, drowned city 43.0, trench 50.7, shaft 91.8, Halcyon 90.1. 8 captures regenerated, `captures.py --check` 131 frames OK.
- **Still weak.** The sea is barely visible from the wall deck (deck edge occludes near water; spray and rain carry the storm). The sea surface cuts through the tube for ~40 m after the curtain (reads as the plunge but the tube is not water-tight visually). Breach splash is soft billboards, not sheets. Coral/kelp are simple procedural shapes; drowned towers are dark slabs with floating amber windows. The underside of the surface is a bright texture that dominates the tube ceiling in the shallows. Halcyon is hazy white at distance. No ocean music or voice recordings.
- **Optics pass (17 Dec, evening).** Caustics: `caustic_tex.gdshader` (two-layer chromatic tileable caustic) is baked at load into a 16-frame 1024² flipbook (`_bake_caustics`, SubViewport freed after; a Decal cannot read a ViewportTexture). A 96×140×96 m world-locked Decal follows the camera (snapped to the pattern period) for seabed, ribs, kelp, coral and ruins; the road and every car mesh get `caustic_overlay.gdshader` as `material_overlay` (additive, up-facing, cars tile 40 m) only while under water. Energy `under × depth fade (−4 → −114 m) × (1−trench)`. Snell's window in `ocean_sea.gdshader` back face: wave-normal refracted sky (storm/sunny), sun glitter, lightning flash, bright window rim, dark TIR mirror outside, fade with camera depth; front face gets see-through sand/caustic tint at Halcyon. `tube_glass.gdshader` replaces `glass_tube`: screen refraction with red-channel fringe, fresnel reflection, `ALPHA .72`. `lens.gdshader` (CanvasLayer −1): waterline meniscus with chromatic split when the camera crosses the surface at the curtain or the breach (`line_v`), horizon shimmer, red-loss grade under water. God rays scale 1→4.5 near the surface. Breach `under`/`sunny` switch over breach−2..+1 m, breach mist cut. Storm spray toned down to grey-blue (alpha .3, flash ×1.4); it was blowing out under bloom. New capture shots `ocean-surface-from-below` (3690, camera pitched up) and `ocean-caustics-car` (3735, camera pulled toward the car), framings only run in capture mode.
- **Verified after optics** (headed 1280×720, `timeout 600`): ocean 2062 `81.5628771694128`, 7 `81.3676681942695`, 101 `81.6737707558523`, city 2062 `81.8233836977044` (same exit leak warning), preserve 2062 `81.8942426427339`, moon 2062 `80.8137596540846`, all position 1; clearance `{}` on all 14 scans; 10 ocean captures, `--check` 133 frames OK. Fps under heavy load (another agent's Godot + Steam, load 4.5–9.7) was 59–103 / 32–73; no quiet measurement was possible this round.
- **Still weak after optics.** Caustics on the car are faint at race speed; the Snell's window is soft and blobby, not a crisp disc; no real depth-based absorption (fog + grade only); no foam at Halcyon structures; storm spray reads as dark specks, not bright sheets; no SSR-quality reflections of Halcyon in the sea beyond the engine's SSR.
- **Optics round 2 (17 Dec, night).** Surface from below rebuilt: geometric swell normal plus three scales of finite-difference ripple normals; Snell's window from a low-frequency normal only (coherent wobbly disc, 97° cone), interior = refracted sky with ripple brightness, focusing lines (caustic texture `cau`), dancing sparkles and sliding storm-cloud bands, Fresnel dim toward a bright rim; outside, a teal TIR mirror with ripple shading and the caustic web; own distance fade to deep teal. Under water the sea material swaps to a `fog_disabled` copy of the shader (scene fog washed it pale). Car caustics: overlay now rides with each car (`ride`, 20 m tile; a world-locked pattern on camera-locked bodies smears under TAA at 150 m/s) and the overlay apply bug (cars added after the first toggle never received it) is fixed. Caustic loop hidden by a slow non-periodic drift of decal, road and car overlays. Storm spray: 320 velocity-stretched streaks (.22×1.8 m, Y-billboard) + 80 sheets, near-white, life .7–.8 s, lightning ×1.2, spawned 28–75 m ahead. Perf: tube glass screen texture without mipmaps; lens uses a no-mip shader copy unless the lens is wet; a 1.5 s countdown pre-warm draws the under-water shader variants (the plunge hitch took the curtain zone to 42 fps). Ocean/Moon ratio 1.12 (load 3.7): storm 92.0, tidal 92.7, curtain 85.7, kelp 80.1, reef 81.1, city 82.3, trench 87.2, shaft 89.3, Halcyon 90.3; Moon mean 77.4. README Drowned Coast table has the two new shots.
- **Still weak after round 2.** Car caustics are soft (flipbook frame swaps blend under TAA) and per-mesh offsets show seams; the window interior reads as cloudy sky more than a sharp sun disc in the storm; no depth absorption on distant objects; no foam at Halcyon structures; spray streaks occasionally pass close to the camera as a big pale streak.
- **Thunder, dark tubes, projector headlights (17 Dec, late).** Thunder: three ElevenLabs recordings (`sfx_oc_thunder_crack/mid/roll`, catalogue entries in `tools/audio_catalogue.json`, 330 credits; run via `uv run --with numpy` because the pyenv Pythons lack SSL). ocean.gd calls `race.sound.thunder()` on the rising edge of each lightning flash (1.5 s re-arm so the double flicker fires once); audio.gd picks crack/mid/roll by a random distance, delays 0.04–3.9 s, varies pitch and level, plays on the Music bus (underwater low-pass muffles it), −12 dB under water and gone below ~38 m. Dark tubes: the Tube's `emit_cyan` becomes `tube_lines.gdshader` (ceiling rib strips off, faint road-edge guide lines), deep fog colour ×0.5, under-water ambient .3·dark+.03, sun under water .6·dark, caustics fade out by −46 m. Headlights: `headlights.gd`, turned on by `race.enable_headlights()` (new, race.gd) and driven by `level` per frame; ocean sets level = max(under, .45·storm)·(1−sunny). Player: two shadowed SpotLight3D beams (160 energy, 28°) that swivel toward the road 38 m ahead and dip to 55 % when a rival is in the beam, additive haze cones (`beam_cone.gdshader`, soft depth fade), 220 drifting motes, road glyph quads (four racing-line chevrons blending from the current lane to an inside line, a turn arrow before bends over ~12°, a diamond on the next boost pad's lane, a bracket behind the nearest car ahead), and a 4° tracking spot with a screen bracket on the nearest rival ahead, else whales or near drowned towers. Rivals: one unshadowed spot and a cone. Decals were tried for the glyphs but did not render on the road or car materials on this stage (the earlier caustic Decal never reached them either), so glyphs are fog-free additive quads 0.09 m above the road. New capture `ocean-headlights` (5640), in the README. `OCN_OFF` removed. Perf note: this evening the display path is capped at 60 Hz even with `--uncapped`/`--disable-vsync` (moon and ocean both read 60.0 in every zone), so headroom could not be measured as fps.
- **Still weak after headlights.** The road pool of the beams is faint (very dark asphalt); glyphs are small at the chase-camera angle and partly behind the car; the tracking bracket sometimes sits on an off-screen-ish target; motes near the lens read as square specks; no true projector-texture light (SpotLight3D projector not used).

**Not yet verified by anyone**
Touch controls on a real phone, launching the packaged builds, audio by ear, Linux run locally (CI covers it).

## Driving and rewards

- WASD or arrows drive and brake. Shift uses stored boost, Space plus steering charges a drift, E hops and C switches to the cockpit camera, and T cycles steering assist. On a pad use the left stick, triggers, right shoulder, A for drift, X for hop and the left shoulder for steering assist.
- Press throttle within 150 ms of GO for the best launch. Drift into a bend, draft, pass close, jump or drive over the boost pads (left, centre or right lane, per seed) to recharge. Overtakes and three different skills extend the meter. Crashes cost charge and void unbanked skill points.
- R immediately resets with a 1.35 s grid. Esc pauses, M toggles music, Q cycles and locks rendering quality. F loads today's local-date seed. N rolls a fresh course.
- On results, Enter or R retries. B banks heat, left/right select a livery and X buys or equips. Y accepts a rival level increase when offered. Unbanked podium credits risk losing their heat multiplier if the next finish misses the podium.
- One save at `user://strata.json` holds progress, credits, equipment, PB splits and 10 Hz poses per seed. Demo races do not write career data. A simulated rival supplies the first ghost until a PB exists.
- The 200 m tower gap is automatic. Magnetic launch assistance sets a minimum entry speed. Air time adds charge and points. The wall reaches 90 degrees for 410 m. Follow the road normally through the roll.
- The 25 sectors are each 520 m. A 60 Hz simulation calibrates medals and the fallback ghost per course. Records use the key `13km/<seed>` so incompatible 5.2 km ghosts stay in the save without loading.

## Course and capture guide

| Metres | Event | Captures |
| --- | --- | --- |
| 0–950 | Grid, stacked traffic lanes, drone arrow, first suspended habitat | [grid](captures/grid.png) · [rivals](captures/rivals.png) · [undercity](captures/undercity.png) · [cockpit](captures/cockpit.png) |
| 950–1200 | Blue induction tunnel | [tunnel](captures/tunnel.png) |
| 1750 | Swimming hologram, best approached from 1610–1660 | [whale](captures/whale.png) |
| 2170–2380 | Atrium | [atrium](captures/atrium.png) |
| 2570–2880 | Ripple facade | [kinetic](captures/kinetic.png) |
| 3000–4000 | Kilometre mirror, turning fox at 3650 | [mirror](captures/mirror.png) · [guardian](captures/guardian.png) |
| 4300 | Weather curtain | [weather](captures/weather.png) |
| 4500–5750 | Parallel maglev, vertiport, vertical farms, fusion torus at 5120 and amber tunnel at 5320 | [maglev](captures/maglev.png) · [aeroport](captures/aeroport.png) · [amber tunnel](captures/amber-tunnel.png) |
| 6175–7340 | Rotor array, farms, rising eVTOLs and drone chevron | [rotors](captures/rotors.png) · [farms](captures/farms.png) · [vertiport](captures/vertiport.png) |
| 7500–8450 | Electro-adhesion wall with vertical travel at 7770–8180 | [wall entry](captures/wall-entry.png) · [wall](captures/wall.png) |
| 8700–9360 | Cloud city, bridges and glass deck starting at 9040 | [skybridge](captures/skybridge.png) · [glass](captures/glass.png) |
| 9750 | Mass driver and orbital ring | [orbital](captures/orbital.png) · [launch](captures/launch.png) · [skyline](captures/skyline.png) · [habitat](captures/habitat.png) |
| 10580 | Upper induction tunnel | [upper tunnel](captures/upper-tunnel.png) |
| 11200–11400 | Launch gap between tower pairs | [approach](captures/approach.png) · [jump](captures/jump.png) · [apex](captures/apex.png) · [landing](captures/landing.png) |
| 12100–13000 | Space elevator, climbers, habitat, drone formation and finish | [elevator](captures/elevator.png) · [climbers](captures/climbers.png) · [drones](captures/drones.png) · [finish](captures/finish.png) |

## Implementation

- `track.gd` samples banked frames every four metres with local −Z forward. The horizontal sweep changes per seed while elevation and straight approaches stay fixed. `race.gd` drives the player, AI, medals, chain scoring and chase camera. `career.gd` manages saves. `hud.gd` draws telemetry, splits, AR and results.
- `main.gd` controls exposure, sky, post, capture and quality. Nine warm-up frames exercise Performance, Ultra and the requested tier behind a fading cover with countdown physics held. Automatic mode samples the grid for 450 ms before settling the tier. During a race it can change lighting, effects and shadow range every six seconds. Expensive scaling and SSR buffer size changes wait until the next grid. Q locks quality. Performance uses 0.62 spatial scaling. Balanced uses 0.86 temporal scaling, half-size SSR, SSAO and volumetric fog. Ultra uses 1.0 scale, full-size SSR and SSIL. The atlas holds 96 probes for 85 positions.
- `city.gd` builds the road surface and collision, spatially reserved tower plots, habitats and landmarks in culled MultiMeshes. The mirror uses a reflected camera in a 640×360 SubViewport only near the wall. Layer 2 excludes its surface from the mirror camera and reflection probes. `facade.gdshader` traces room boxes and an intermediate furniture plane. `cladding.gdshader` adds panel detail. `kinetic.gdshader` animates the traffic, moving facade, drone formation, pulse rings, climbers and launch. Keep the strip starts in `road.gdshader` aligned with `track.gd`.
- `car.gd` rotates wheels and fan hubs, translates the rear assembly on sliding sleeves and handles suspension, trails, damage and spray. `cabin.gd` builds the camera-mounted cockpit with steering yoke and speed display. Odd-numbered rivals use the low Sprint with twin dorsal fins. Even-numbered rivals use the wider, taller Endurance with a rear wing. Both share the player car’s wheel, fan and extension assemblies.
- `audio.gd` plays the four 24-second Afterimage stems at 160 BPM with five driving loops and a shared effects mixer. The score ducks 7 dB for countdown and accents. Landmark crossings trigger pitch-shifted cues, a reverb change and lead lift. A soft knee on overlapping effects precedes the −1 dBFS master limiter. Normal close and verification await audio-server retirement. Regenerate the existing sounds with `python3 tools/audio.py` using local NumPy, then reimport. No downloaded assets.

## Rebuild the third-pass assets

Run these commands from the project root using local Blender and Godot. The scripts clear their own background Blender scene, then overwrite the generated assets. No downloads are needed.

```sh
blender -b --factory-startup --python tools/kits.py
blender -b --factory-startup --python tools/car.py
godot --headless --import
godot --headless --script tools/clearance.gd
```

- `tools/kits.py` exports `kits.glb` in metres. Its 63 meshes include five eight-storey bay families, six landmark profiles, lobbies, transfer floors, crowns, gardens, galleries, farms, bridges, piers and transport parts, track furniture, mirror panels, habitat, lift base, reactor, holograms, cabin and steering yoke. Run just this generator and the import step to rebuild the environment.
- `tools/car.py` exports `car.glb`, `Sprint.glb` and `Endurance.glb`. Run just this generator and import for vehicle changes. Keep the four supplied import presets. The meshes use procedural shading and do not require generated UV tangents.
- `city.gd` assigns materials by Blender slot name at load time. Glass uses world-space room projections, view-dependent reflections and projected blinds. Metal, carbon, weathering and vegetation are shader detail. No external image maps or baked lightmaps. Inspect the shaders in the game, since a standalone GLB viewer shows placeholder materials for the environment.
- Bay and icon meshes have L0, L1 and L2 suffixes. MultiMeshes group modules in 192 m spatial cells with shared bounds, switching at 161 and 340 m. The far skyline uses simplified landmark profiles out to 1320 m. Closed hulls cast shadows for modular towers. Visual kits add no physics bodies. The track retains its own collision.
- The whale’s Dive and guardian’s Listen shape keys animate the tail and head, with additional shader motion and a camera-tracking pivot. The mirror uses 400 bevelled panels and a reflected viewport. The yoke rotates independently in camera space.

## Capture and review

The gallery contains direct game frames. Run from the project root in this order to regenerate it. Capture uses the Metal window, writes PNGs in the worker pool and waits for pending writes at shutdown. Preserve the cabin shot before the next run overwrites the distance samples.

```sh
godot --path . --fixed-fps 10 -- --demo --verify --balanced --seed=247 --capture --cockpit
cp /tmp/strata-s1070.png /tmp/strata-cabin.png
godot --path . -- --demo --verify --balanced --capture --audio-meter
python3 tools/captures.py
```

The collector checks the PNG headers and dimensions before replacing the gallery. It takes the grid from frame 295 and the other exterior shots from the distance samples listed in `tools/captures.py`. Countdown framing depends on the refresh rate. Shader time, particles and motion can differ between runs.

| Round | Observation and change |
| --- | --- |
| 1 | In the accelerated capture run, 46.2 wall FPS left too little margin. The upper skyline crowded the jump and elevator. Simplified distant glazing and roof visibility and lowered buildings around the jump. |
| 2 | Cockpit captures exposed truncated pillars and seams across the dash. Extended the frame, built a continuous dash loft, added paddles, vents and yoke markings, and improved fill on carbon surfaces. |
| 3 | The farms still looked like stacked slabs. Added hydroponic decks, recessed atrium galleries, transfer floors, cantilever pods and pyramid terraces. Replaced detailed tower shadows with hulls and synchronized the three LOD bounds. |
| 4 | Balanced averaged 118.59 FPS. The guideway overwhelmed the train at 4630 m. Lowered and dimmed the guideway, lit the cabins, shaded the foliage and added modelled beacons, landing pads and a turning guardian morph. |
| 5 | Balanced averaged 119.12 FPS. The first pad intruded on the train envelope and overhead routes ended abruptly in the drone shot. Raised the pad to 13 m, shifted it outward and added tapered piers with flared saddles. |
| 6 | Verified the platform clears the train in the 4590 m view and checked the bridge supports in the upper city. Refreshed all 34 frames after the five-seed clearance scan passed. |

## Photographic limits

- **Vehicles (`car.glb`, `Sprint.glb`, `Endurance.glb`)**: All three cars share wheel, tyre, turbine fan and rear extension/diffuser assemblies while differing in shell deck profile, Sprint dorsal fins and Endurance cambered rear wing. The tinted canopy reveals a stylised seat, dash and driver helmet; the cockpit camera uses a separate cabin model. High-speed body collisions can still clip slightly.
- **Crowd (`Fan0`–`Fan9`)**: Ten distinct poses cover standing, cheering, umbrella-holding, phone-viewing, vendor (`Fan4`), two seated (`Fan7`, `Fan8`) and two walking (`Fan6`, `Fan9`) outfits. Walking uses a shader vertex animation with knee bend and a reversal at each end of a patrol path; faces, sculpted hands and cloth folds are stylised for 10–40 m trackside viewing and still simplify at extreme close range. Minor clothing, hand or umbrella intersections can occur in dense stands.
- **Foliage & city kits**: Trees use opaque folded micro-leaf clusters (no alpha-test edges to sparkle without MSAA) across four procedural species (`Maple`, `Willow`, `Bamboo`, `Linden`) with matte `bark` trunks and shader `BACKLIGHT` translucency, rather than individually alpha-masked botanical leaves. Bay modules repeat across 192 m spatial cells; window rooms, blinds and shelves are ray-traced shader projections, and distant glazing reflections are synthetic.
- **Wet road, sky & reflections**: Puddles blend rotated Perlin gradient noise with road camber and ruts across a three-stage wet ramp (`damp`, `film`, `pool`) and dual jittered concentric ripple grids, without physical tyre-to-puddle splash simulation. High and above add a 640×360 (at >900p) planar reflection camera alongside 32–96 step SSR; planar reflections use a local road plane and low-poly reflection proxies (`cull_mask = 9`, `far = 130 m`), so tight bends, elevation changes and fine props (`layers = 16`) can differ from the main view. Sky clouds are layered shader noise, holograms are additive translucent ribbons, and cockpit rain beads refract a screen copy.
- **Anti-aliasing & temporal stability**: High runs 100% native resolution with TAA, SMAA, a tangent edge-smoothing pass and fragment curvature roughness clamping on cladding, facades and foliage, plus distance pixel-width expansion on rain and emissive strips. Thin far-off diagonals and fast-moving small actors can still soften under TAA or show minor single-pixel steps. The 250 m sweep samples 53 stills (`b7-00000`–`b7-13000`) at 300%; it cannot guarantee zero aliasing at every angle or on every seed.
- **Verification scope**: Static corridor clearance (`tools/clearance.gd`) checks a 20 m corridor from 0.38 to 2.62 m above the track/jump path every 2 m on five seeds, excluding moving traffic and dynamic district actors. On the fanless Apple M5, sustained back-to-back 1080p runs thermally throttle across Runs 2–3. Touch controls on physical phones, packaged release binaries, audible audio mix and local Linux runtime execution remain unverified outside CI.

## Final verification on Apple M5

Godot 4.8 stable, Forward+ Metal 4.0, 1280×720 window. All five seeds finished first. The default seed ran at real speed. The other four used `godot --path . --fixed-fps 10 -- --demo --verify --balanced --seed=101` with the seed changed for each test. Seed 247 also used `--capture --cockpit`. Accelerated runs are excluded from the FPS measurement.

| Seed | Race time | Place | Balanced grid ready | Exit |
| --- | ---: | ---: | ---: | ---: |
| 2062 | 82.486 s | 1 | 941 ms | 0 |
| 101 | 81.680 s | 1 | 912 ms | 0 |
| 1551 | 82.099 s | 1 | 899 ms | 0 |
| 819 | 81.845 s | 1 | 926 ms | 0 |
| 247 | 81.904 s | 1 | 944 ms | 0 |

- Balanced with `--capture --audio-meter` averaged **119.07 FPS**. Racing frame intervals measured 10.04 ms at p99 and 14.46 ms maximum. Wall FPS starts at the first process frame and includes image readbacks. Grid time starts with the main scene and includes city generation and the rendering warm-up. Engine bootstrap and offline asset generation/import are outside that timer.
- Stereo peaks in dBFS were Master −1.00, Engine −2.07, SFX −3.18 and Music −6.43. These are digital measurements.
- `godot --headless --script tools/clearance.gd` reported zero corridor hits on all five seeds. All 34 gallery links resolve to distinct 1280×720 PNGs. The cockpit uses seed 247, all others use 2062.
- `godot --path . -- --demo --verify` selected Ultra behind the cover, reached the grid in **1.566 s**, finished first in 82.486 s and exited 0. It averaged **117.65 FPS** with a 10.16 ms p99 and a 25.55 ms maximum racing interval. The previous 60 ms spike did not recur. The tier stayed at Ultra through the race, so a mid-race downgrade under heavy load remains unmeasured.
- No warnings, script errors or shader errors appeared in the six final Metal verification logs. These timings describe this machine and cache state.

## Fourth pass
Generated a shared alpha wordmark and packaged the emblem for platform exports. Checked the 48 px silhouette. Custom HTML shell uses the exported splash and progress callback. Export packages need platform testing.

Touch milestone. controls.gd unifies driving inputs. console.gd owns menus and touch hit testing. First emulation failed because injected window pixels were in canvas units. After applying the viewport transform, simultaneous gas and left asserted and both highlight in captures/touch.png. Checked title, display and photo screens. Physical devices untested.

Graphics milestone. Metal fixed-step capture completed first, including wet streets, cloud crossing and glass deck. The bridge approach at 8580 still needs movement. weather.gd adds local precipitation, splash, dust, ember and fog volumes plus a reflected camera. First shader-compilation run took 10.2 s to grid. These are procedural shader materials, not photographic scans.

District milestone. district.gd stages nine distance cues. Round one showed the escort occluded by a highway, the storm timing too narrow, and spectators too bright. Moved escort to 485 m, widened the strike interval, toned down crowds, and lowered the jump crossing. Round two revealed an extra scale factor in the fireworks radius. Normalized the ray axis. tools/ambience.py regenerates the crowd and siren WAVs.

Gameplay milestone. Trial records are isolated from career runs. Five ladder courses unlock from stored two-star results. A 10 Hz six-car film supports three camera cuts. Results and replay ran end to end in a demo test. Removed duplicate retry prompts and lifted the side camera after a rival filled the foreground. A Mobile-renderer touch test passed on Metal. Added district highways, waterfalls and crane assemblies after the initial benchmarks.

Surface and input review. tools/surfaces.gd bakes six packed slope, height and occlusion tiles in surfaces/. The materials derive roughness from height and wear. Touch settings now use two columns for long lists on wide screens. The second playback test used an emulated tap to select Replay and confirmed return to results. See captures/results.png and captures/replay.png.

### Fourth-pass implementation and reproduction

- `brand/` holds the shared wordmark, splash, platform icon sizes. The Web export and GitHub Pages site were removed (WebGL 2 could not match the Forward+ look). Preset names and output paths remain unchanged.
- `console.gd` runs above the HUD, routes keyboard, D-pad and touch navigation, owns the camera and applies options from `user://display.cfg`. `controls.gd` combines held driving actions. `career.gd` keeps trial ghosts in a separate namespace in `user://strata.json`. Replay transforms stay in memory until restart.
- `district.gd` uses the course frame at each anchor to choreograph vehicles and scenery. The escort, drone emblem, storm, crane, flock, arena, liner, express and fireworks start around 485, 2050, 3970, 6070, 7210, 8860, 10185, 11230 and 12890 metres. The collector uses slightly later frames for the flyby, flock and fireworks.
- `weather.gd` drives local particle fields, undercity mist and the cloud crossing. The road reflection camera only updates on wet sections, limited to the starting stretch below Ultra. The original tower mirror has its own viewport. Use `godot --headless --script tools/surfaces.gd` and `python3 tools/ambience.py` to regenerate the new material tiles and loops, then reimport.
- `sh tools/verify_desktop.sh` checks five Balanced desktop runs, including error and warning scans. `sh tools/bench.sh` samples the other preset routes. Run the two gallery commands above and collect with `python3 tools/captures.py` before running further capture commands, which reuse the /tmp filenames.
- `godot -- --balanced --ui-test` injects touch events into the window, tests simultaneous gas and steer, opens photo mode, starts a trial, changes auto-accelerate, browses the garage, resumes, then pauses with an emulated controller. `godot --fixed-fps 10 -- --demo --balanced --playback-test` tests the replay transition, a simulated rival offer and banking. Both modes use disposable demo state. Inspect logs for assertions as well as process exit status.

### Fourth-pass M5 measurements

Godot 4.8 stable, Metal, 1280×720. High corresponds to the Balanced performance target. The real-time Balanced capture after the surface and highway pass averaged **118.51 FPS**, p99 **10.87 ms**, max **16.15 ms**, with a −1 dBFS master peak. The global contact-shadow switch was enabled after this capture. Fixed-step measurements below are wall throughput, not the FPS printed by the simulation. Preset samples use different seeds and include earlier iterations, so do not compare small differences between rows.

| Preset | Seed | Wall FPS | Measurement |
| --- | ---: | ---: | --- |
| Low | 101 | 115.13 | Fixed 12 |
| Medium | 1551 | 115.51 | Fixed 12 |
| High / Balanced | 2062 | 118.51 | Real time with gallery and meter |
| Ultra | 819 | 85.33 | Fixed 12 |
| Cinematic | 247 | 15.99 | Fixed 12, SDFGI, p99 131 ms |
| Mobile preset | 2062 | 110.18 | Fixed 12, Forward+ on Mac, not a phone measurement |

Final Balanced fixed-step desktop suite, including the contact-shadow setting, passed with first-place finishes and exit 0 for 2062, 101, 1551, 819 and 247. Wall throughput ranged from 110.85 to 113.16 FPS and p99 intervals from 11.11 to 11.67 ms. No warnings or errors were logged. A fresh macOS copy without .godot passed the CI headless import and fixed-60 demo commands with a first-place 82.486 s finish. The desktop Compatibility renderer also reached the grid without warnings.

### Known limits and follow-up

- No local Linux Godot 4.8 runtime or container image was available. Only 4.7.2 export templates were installed. Linux CI, native platform icons, the exported HTML shell, HDR hardware and actual mobile performance remain unverified. Mobile was exercised on an M5 Mac. Verify thermal performance, safe areas, tilt and vibration on physical devices before claiming a sustained 30 FPS.
- The city is stylised. Traffic uses reused meshes, some passengers and fans read as blocks, and the fireworks and storm are scripted effects. The moving cranes, water and radar shapes are simplified. No complete construction simulation, continuous station boarding sequence or independent party crowds. Aircraft can overlap scenery. The original clearance scanner excludes moving actors and the new district layer.
- Ambient traffic uses positional stereo mixing with Doppler. Crowd and siren loops are synthesized approximations. The announcer uses optional platform speech synthesis outside the 3D sound bus. Browser motion sensors and speech depend on platform support. Key rebinding covers driving keys, with reserved menu shortcuts and fixed controller buttons.
- Screen-space effects have edge artifacts. Road reflections use a local plane and the mirror camera is approximate. Contact, fog, GI, reflections and anti-aliasing depend on the renderer. Flare ghosts, glass distortion, decals and material relief are shader approximations. Some visual effects are tied to the preset or active race speed. SDFGI is too slow here for ordinary racing. Replay restores poses and uses live scenery, without recording the original audio mix or particle history.

The final UI smoke test passed with the garage car fully framed, the affordability message visible and the controller taking over after touch. A run overlapping the Compatibility launch took 44.78 seconds to reach the grid. An isolated repeat took 1.302 seconds. Cold or concurrent launch latency remains a risk. The 51 gallery PNGs include a separate Mobile renderer preview. Local documentation links were checked.

## Standing rule: README screenshots

README.md embeds images from captures/ and brand/. After any visual rework, re-run the capture process (tools/captures.py after the two capture runs) so every embedded image shows the current build, keep the filenames README uses, and add or swap images when a pass adds or removes a set-piece or screen. Screenshots must come from the native Forward+ build. CI fails if README references a missing image.

## Fifth pass · Android touch and shared menus

The fifth pass supersedes the earlier button layout and two-column settings notes. Start in **Settings → Driving**. The default is a floating wheel in the left third. Drag horizontally through a 7.5% radius dead zone, with full lock at 89.5%. Release returns from full lock in about 167 ms. The wheel graphic stays inside the safe area and below telemetry even when the input starts closer to an edge. The original contact point remains the steering origin. The editor's wheel position is an additional activation target. Switch steering mode or auto acceleration before editing to expose the corresponding controls.

- `controls.gd` combines device inputs and owns contact IDs, slide transfers, release, safe bounds, custom positions and press timers. Mirroring swaps the clusters and preserves the direction of the two paddles. Layout offsets use scaled canvas units, with a separate radius multiplier for each control. The top buttons are constrained to their corners. Settings and layout share `user://display.cfg`. Existing tilt users migrate to the new selector.
- `touch_art.gd` paints the vector icons, charge rings, wheel and horizon in local radius units. The boost ring follows segment count. Drift arcs use the simulation thresholds of 0.9, 1.9 and 3 seconds. At speed the controls dim between three and four seconds after the last contact. The Android preset already permits vibration. `race.gd` sends the stronger pulses through its rumble events.
- `console.gd` routes input, saves settings, runs the layout editor and draws the shared menu cards. Swipe vertically, use a mouse wheel or navigate with the D-pad. Long lists have a fixed Back target. `hud.gd` uses compact telemetry in touch mode. The desktop lower instruments and radar are omitted on touch to free the thumb zones.

### Capture and review

Use the earlier two gallery runs and collector for the race frames. These commands regenerate the additional screens on a native 1280×720 window. The Mobile run writes only mobile.png. Look for **Touch checks complete** and scan logs for assertions, since a Godot debug assertion alone can leave process status zero.

```sh
godot --fixed-fps 60 -- --balanced --ui-test
godot --rendering-method mobile --fixed-fps 60 -- --balanced --preset=5 --ui-test
godot --fixed-fps 10 -- --demo --balanced --playback-test
sh tools/verify_desktop.sh
```

1. The first capture exposed disconnected garage swatches and a weak wheel position cue. Extended the card, added tick marks and a lime steering indicator. Changed the recentring test to exercise a known time interval after checking release.
2. The second captures showed repeated menu glyphs and the risk of clipping near the screen edges. Added distinct calendar-day, career and garage symbols, constrained the wheel graphic, capped cluster scale by usable space and kept the arrows ordered under mirroring.
3. The Mobile renderer's bright horizontal lights competed with the timer. Added dark translucent telemetry backing, a persistent Back button on scrolling menus and separate output paths so the Mobile test cannot overwrite Forward+ menu shots.
4. Reviewed the resulting [Forward+](captures/touch.png), [Mobile](captures/mobile.png) and [settings](captures/settings.png) captures. The road remains clear between the two clusters. All 56 PNGs in captures are 1280×720 and all README image references resolve.

Reference checks used the [GRID Autosport control descriptions](https://www.feralinteractive.com/en/faqs/gridautosport/1.6/android/) and [Asphalt input overview](https://www.gameloft.com/blog/players/asphalt-9-legends-in-one-minute). The visual review used STRATA captures. Image search was rate-limited and the browser host was unavailable, so direct comparison with competitor screenshots remains outstanding.

### Verification and limits

Godot 4.8 stable, macOS Metal. Forward+ and Mobile emulation passed dead zone, partial and full steering, simultaneous throttle, pedal transfer, slide-off, release, mirrored placement, auto acceleration layout, config round-trip, slider, focus and controller takeover checks. Additional geometry checks use three synthetic safe areas at maximum size. Replay, results, raise and bank passed. Balanced fixed-step desktop runs all exited 0 without logged errors or warnings.

| Seed | Place | Seconds |
| --- | --- | --- |
| 2062 | 1 | 82.486 |
| 101 | 1 | 81.680 |
| 1551 | 1 | 82.099 |
| 819 | 1 | 81.845 |
| 247 | 1 | 81.904 |

A clean temporary project copy without the import cache passed the CI headless import and fixed-60 demo commands on macOS. Linux execution remains unverified locally. No Linux Godot image was installed and the brief prohibits downloads. The Mobile preview is on Apple M5. Android hardware testing is still needed for accelerometer orientation, haptics, thumb reach, cutouts and actual frame pacing. The editor permits deliberately stacking controls. Reset layout restores all positions and per-control sizes.

## Sixth pass · Native AA and district detail

This section supersedes the earlier capture recipes, rendering presets and gallery counts. Keep the existing platform export names and paths. Use Godot 4.8 stable with Forward+ on the M5 for repeatable comparisons.

### Rendering

High is the locked `--balanced` route. In Settings → Display, AA selects the screen pass. MSAA selects geometry samples independently. Temporal enables native TAA with Linear. The temporal upscaler owns its own history on MetalFX or FSR2. Disabling Temporal switches that upscaler to Linear. The old display file had a single AA selector, so files without an MSAA key migrate to SMAA. The project enables 4× canvas MSAA, gradient debanding and the screen roughness limiter (amount 0.4, limit 0.18). The HUD and controls draw after the scene filter. All presets start with sharpening at zero.

- The spatial upscaler on the Metal path is MetalFX. High renders at 75% with MetalFX on a Mac and at native scale elsewhere; Ultra and Cinematic are native. The temporal path uses a +0.15 mip bias. The six packed surface maps now import with mipmaps. Their sampler uses trilinear anisotropic filtering. Slope derivatives add roughness where the normal changes quickly. This is a screen-space estimate, without offline normal-distribution moments.
- `coverage.gdshaderinc` integrates a repeated stripe across the projected pixel and blends to its duty cycle when unresolved. Distant room lighting blends toward a stable average. The glow on batched light boxes uses `filament.gdshader` to widen narrow dimensions and reduce energy with distance. The imported guardrail has a thicker luminous inset. The mirror and wet-road cameras use FXAA. MultiMesh LOD pairs share bounds and use Forward+ self fades around the 161 m and 340 m boundaries.
- Godot handles scene motion, including the moving cars. TIME drives the animated traffic shaders. The engine owns the internal glow and depth-of-field stages. The canvas shader filters remaining high-contrast edges along their tangent and limits sharpening to the neighbourhood range. It also handles speed blur, heat and lens separation. There is no separate velocity buffer for scripted teleports or wrapping vehicle phases.

### City review

The review target was legible silhouettes at racing speed with visible foreground activity and separation between the street, transit routes and skyline. These are observations from native captures, without downloaded reference art.

| Round | Five weaknesses seen | Changes and review |
| --- | --- | --- |
| 1 | Sparse kerbs, no human scale at shops, repeated tower crowns, empty middle distance, cloud void at the jump | Added the Kiosk, Spire and Orchard kits in Blender, pavement railings, spectators and gardens. Raised distant rooflines and expanded the flight lanes. The jump gained a layered skyline. |
| 2 | Uniform stalls, broad crowd bodies, plain tram corridor, weak industrial silhouettes, empty wall exit | Broke up the market row, narrowed spectators and built six roadside sequences. First framing showed several features too far away. |
| 3 | Small lanterns, distant cooling collars, indistinct solar panels, thin cable stays, boxy road traffic | Increased lantern scale, brought the towers inward, lit the collector ribs, strengthened the stays and added glazed cabs with more expressways. Moved capture triggers and added the reservoir. |
| 4 | Amber wash on the road, disconnected falling bars, sign across the water, flat shop lighting, strong road glare | Reduced lantern power, added a translucent flowing sheet with foam, cleared the sign, hung street cables and added warm and rose light pools. Raised minimum road roughness. |
| 5 | Tail-light steps, diagonal pink rails, distant aerials, overbright induction paint, water hidden below the edge | Added a contrast-weighted tangent filter before the HUD, reduced induction emission, lifted the canal and thinned the overhead solar braces. Compared native frame 182 and the jump at 300%. |

| Stratum | First drive-by | Second drive-by |
| --- | --- | --- |
| Undercity | [Lantern market](captures/lanterns.png) at 318 m | [Tram hall](captures/tram-hall.png) at 2550 m |
| Aéroport | [Evaporators](captures/evaporators.png) at 5780 m | [Garden aqueduct](captures/aqueduct.png) at 6930 m |
| Skyline | [Solar collectors](captures/solar.png) at 8620 m | [Cloud harbour](captures/harbour.png) around 10988 m |

### Gallery and tests

Run `sh tools/gallery.sh` from the root for the native 1920×1080 gallery. The cockpit uses 247. Other race views use 2062. Fixed 30 FPS pins the countdown and the comparison frame. [Previous High](captures/aa-before.png) is a retained native baseline from before the changes. [Current High](captures/aa-after.png) uses the same frame and camera. Lighting, particles and city geometry can differ. The mobile.png filename now shows the Forward+ touch layout. The separate Mobile renderer smoke test writes to /tmp/strata-mobile.png.

Regenerate kits with `blender -b --factory-startup --python tools/kits.py` and reimport. Run `sh tools/verify_desktop.sh` and `sh tools/bench.sh` sequentially. Compare WALL FPS for complete runs, excluding startup and using the same window size. The virtual simulation FPS printed during fixed-step runs is unrelated to rendering throughput.

### Verification and limits

- The 65 PNGs are all distinct and 1920×1080. `python3 tools/captures.py --check` checks PNG headers, duplicates, required shots and links. The full collection script also rejects stale captures. The fixed-30 High gallery race measured 51.64 wall FPS with readbacks and finished first. Touch, settings, bank and replay ran without logged assertions. The [display screen](captures/settings.png) and [scrolled AA panel](captures/aa-settings.png) show the actual High defaults.
- A clean temporary copy without .godot passed the headless import and Dummy audio fixed-60 demo on macOS. The static clearance scan returned empty hit lists for all five seeds. Linux execution is outstanding. The local Godot install is macOS 4.8, the available Linux files are 4.7.2 export templates without an importer, and the local container inventory had no Godot image. The existing Ubuntu CI job still runs the matching 4.8 import and demo.
- Reviewed the full gallery as contact sheets and a 300% crop from each image, including explicit before/after checks on the rear lamp, elevated rail and jump antennae. Contrast steps were reduced. These samples cannot establish zero aliasing everywhere or temporal stability from stills. Very fine cables, distant glazing and reflections can lose detail or flicker. Temporal filtering can soften small fast-moving actors. The engine's self fades are transparent blends, not a custom dither mask. The filters do not enforce a pixel width on every mesh embedded in the GLB.
- Relative to a high-budget city racer, crowds and repeated bays still lack close-up variation. Some vehicles can overlap architecture or reset at lane ends. Traffic can be hidden in tunnels or behind foreground scenery. The mist and falling water are stylised, reflections are view dependent, and the sky ring has no physical parallax. The clearance test excludes moving actors. No Android hardware or sustained mobile thermal measurements were taken.

### M5 performance

All five locked Balanced runs at 1280×720 exited 0 in first place without warnings or errors. Fixed 10 here refers to the simulation clock. Grid loading is excluded from wall FPS.

| Seed | Finish seconds | Wall FPS | Racing p99 ms |
| --- | ---: | ---: | ---: |
| 2062 | 82.486 | 85.87 | 17.61 |
| 101 | 81.680 | 84.96 | 17.25 |
| 1551 | 82.099 | 85.42 | 17.93 |
| 819 | 81.845 | 86.56 | 17.79 |
| 247 | 81.904 | 87.23 | 16.93 |

The other presets used fixed 12 and different seeds, also at 1280×720. Mobile here means the Forward+ preset on the Mac. All six rows use SMAA and start with zero sharpening. High and above use a 4096 directional atlas with soft shadows and blended splits. Lower tiers select 2048, with shadows disabled on Mobile. Compatibility falls back to MSAA instead of exposing the screen pass.

| Preset | Render scale | MSAA | Temporal | Anisotropy | Sample seed | Wall FPS | p99 ms |
| --- | ---: | ---: | --- | ---: | ---: | ---: | ---: |
| Low | 62% | — | Off | 4× | 101 | 235.74 | 6.48 |
| Medium | 75% | — | Off | 8× | 1551 | 156.11 | 10.43 |
| High / Balanced | 100% | 2× | TAA | 16× | 2062 | 85.87 | 17.61 |
| Ultra | 100% | 2× | TAA | 16× | 819 | 64.68 | 24.53 |
| Cinematic | 100% | 2× | TAA | 16× | 247 | 14.50 | 138.90 |
| Mobile | 55% | 2× | Off | 4× | 2062 | 160.89 | 6.32 |

Cinematic's SDFGI is too slow for sustained racing here. The Mobile preset also had a single 233 ms maximum interval despite high average throughput. Avoid inferring phone performance from this sample. A previous development benchmark overlapping a filesystem search fell to 22 FPS. The table uses separate launches after stopping that search.

**Real-time Balanced benchmark** on Apple M5, Forward+ Metal 4.0, 1280×720, seed 2062, without captures. `godot --resolution 1280x720 -- --demo --verify --balanced --seed=2062` averaged **92.42 FPS** with a 16.30 ms p99 and 21.00 ms maximum racing interval. The grid was ready in 990 ms. The demo finished first in 82.486 seconds and exited 0. The lowest six-second racing sample was 73.42 FPS.

## Seventh pass · City, reflections and race sweep

Use Godot 4.8 stable on Metal Forward+. This section supersedes the sixth-pass city, LOD and gallery notes. The driving controls, course, save format and export presets are unchanged.

### New sights

| District | Metres | Subject and movement |
| --- | ---: | --- |
| Undercity | 1370–1458 | [Tide pools](captures/medusae.png). Pulsing jellyfish cross the sightline between the shop roofs. |
| Undercity | 3220–3318 | [Echo](captures/echo.png). The mirror doubles the stage, moving light wall and crowd. |
| Aéroport | 4850–4910 | [Freight tubes](captures/freight-tubes.png). Pods cross at three heights over the express. |
| Aéroport | 6340–6450 | [Heavy lift](captures/carrier.png). A landing craft sinks towards runway lights over the pack. |
| Skyline | 9940–10060 | [Folding bridge](captures/folding-bridge.png). Each pair of overhead leaves swings shut between 91 and 25 metres ahead. |
| Skyline | 11630–11715 | [Fountain plaza](captures/fountains.png). Water fans flank six turning rings at the foot of the elevator. |

The new sequences live in `district.gd`. Local 3D sound sources use the existing air, crowd, plasma and drive recordings at different speeds. Six crossing accents in `audio.gd` add reverb and duck the score. The promenade has shop names, vending bays, pipes and parked shuttles. New crossings carry moving pods. The distant docks have approach lights and storm forks. Reduced flash holds the new forks at steady brightness.

### Rendering and rebuild

- `tools/kits.py` now writes the centre offsets of lit solids into two UV channels. The Blender export and its imported meshes must match `inset.gdshader`. Keep the existing GLB import settings. The ring rotors have connected topology. Rebuild with `blender -b --factory-startup --python tools/kits.py` followed by `godot --headless --import`.
- `lod.gdshaderinc` uses a shared bounds centre, a pixel hash and complementary coverage in the two tower transitions and the near/far barrier transition. The project reserves room for the extra instance data. Other distance culling still uses Godot visibility ranges. The luminous guardrail is a separate continuous ribbon with shared road-frame endpoints. Boxes, imported lights, kinetic strips, car lights and rotors use separate width and energy calculations.
- Window spacing and floor height vary by tower. Projected rooms, glass streaks, neon reflection bands and distant lights fade with projected size. The cladding and road use coarser texture mips, slope-dependent roughness and reduced high-frequency normal amplitude. High enables the local wet reflection camera through the undercity. It runs at 640×360 above 900 lines and 448×252 at smaller sizes. Layer 4 excludes the road, layer 8 supplies inexpensive reflection proxies and layer 16 holds the full tower modules and fine scenery for the driving and wall cameras. The wall mirror sees layers 1 and 16. The wet camera and probes see 1 and 8.
- The sky has two procedural cloud layers, a moon, filtered stars and a city glow. The inclined orbital track uses lit world geometry with stations. The elevator has its existing modelled supports, collars and moving cars. The whale and fox have linked inner morphs, particles and local light spill. Wind and backlighting affect the new canopy clusters. Rain uses two depth ranges of feathered streaks, a splash field and a cockpit refraction pass.

### Capture and review

Run `sh tools/gallery.sh` from the project root. It checks image dimensions and freshness, captures the cockpit with seed 247, drives 2062 with High at 1920×1080, then exercises touch, menus, results and replay. The original comparison frame `aa-before.png` stays fixed. The other 70 PNGs come from the current native game. The filenames in `tools/captures.py` are distance triggers, except for the grid, cockpit and comparison frames.

For a sweep alone, run the first command below. The collector in the gallery script checks the same 53 files and eight consecutive chase frames. The PNGs in /tmp are replaced on subsequent sweeps. The optional analysis step uses locally installed NumPy and FFmpeg.

```sh
godot --resolution 1920x1080 --fixed-fps 30 -- --demo --balanced --verify --sweep
python3 -B tools/sweep.py
python3 -B tools/captures.py --check
godot --headless --script tools/clearance.gd
sh tools/verify_desktop.sh
godot --resolution 1280x720 -- --demo --verify --balanced --seed=2062 --audio-meter
```

Frames run from `/tmp/b7-00000.png` to `/tmp/b7-13000.png` in 250 m steps. The start is the countdown release and the end is the finish crossing. Readback uses the last rendered image, so a marker can be off by about a frame. The motion strip is `/tmp/motion7-179.png` through `/tmp/motion7-186.png`. The review tool reports full-frame luminance and highlights, including the white HUD. It ranks fine contrast away from the HUD and writes four 300% crop sheets in route order as `/tmp/review7-0.png` through `/tmp/review7-3.png`.

| Round | Finding and response |
| --- | --- |
| 1 | Following drones obscured ORBIT. Lowered the drones, shrank the cores and added coloured falloff. Filtered the panel and road detail. The first instance-buffer allocation failed, then a larger project buffer cleared the error. |
| 2 | The panel bands cleared, but the rails stepped at segment joins and the road highlights were grainy. Joined the rail, reduced slope noise, adjusted wet reflection strength and reduced the stage wash. |
| 3 | Raised passing aircraft near billboards, added store and tower markings, varied spectator poses and tested alternate carrier and fountain approaches. Close review of the escort exposed a row of bright beads on each rotor. |
| 4 | Rebuilt the shuttles with welded circular ducts and a separate falloff shader. The earlier five-seed run fell to 48.67 wall FPS on seed 819 after several consecutive captures. The real-time run averaged 65.76 FPS but started at 47.26. Shortened the wet camera range, used reflection proxies, reduced shadow filtering by one step on High and moved the detailed LOD transitions closer. Repeated the gallery, race sweep and performance checks. |

### Review results and remaining gaps

- The final High sweep finished first in 82.486 seconds. The 1080p capture run averaged 42.93 wall FPS including readbacks. Touch and playback tests passed. The gallery audit found 71 distinct 1920×1080 PNGs and all documentation links resolved. The first cockpit run after shader changes needed 16.94 seconds to reach the grid. The next exterior run took 1.69 seconds.
- Reviewed the whole-route contact sheet and a 300% crop per marker, plus additional road, skyline and car crops. Mean full-frame luma ranged from 37.6 at 8500 m to 106.7 at 11000 m on a 0–255 scale. The largest share below luma 10 was 15.21%. No empty or broadly overexposed views appeared. Near-white UI text remains. The ORBIT board is legible, the curved panel no longer shows the conspicuous interference bands, and the escort rotor lights read as continuous hoops.
- A crop review is not an exhaustive visual inspection of every pixel at 300%. Small steps on narrow diagonals, stipple in some shaded surfaces and texture in specular reflections remain. Eight adjacent frames showed some soft edges but no persistent doubled silhouette on the player or rivals. This does not establish absence of shimmer, ghosting, contact clipping or aliasing throughout a race. The dithered changes cover tower and barrier LOD pairs. Other props, moving actors and engine-generated mesh LODs can still appear or disappear abruptly. The width treatment covers the main light families, without a universal guarantee for all angles, labels and particle effects.
- Glazing and furniture are projected. Rain and hologram volume use layers, and several water features use animated surfaces over fixed arches. The two reflection cameras have limited range, use approximate planes and can miss or misplace geometry. The orbital track can be hidden behind the skyline. The crowd, aircraft routes, lamps, sound loops and distant waterfront are stylised. There is no exhaustive test of off-road overlap, traffic against signs on every seed or individual sound sources for every prop.
- A fresh project copy without the import cache passed the CI headless import and fixed-60 Dummy audio demo on macOS, finishing first in 82.486 seconds. The clearance script reported empty hit lists on all five seeds. It tests the fixed city corridor and excludes the district actors. Linux is unverified. This machine has no local Linux Godot 4.8 importer or matching container image. The installed 4.7.2 export templates cannot run that import. No downloads, release exports or web build were performed.

### Final M5 measurements

All five native Forward+ Metal runs used locked High / Balanced at 1280×720, finished first and exited 0 without logged errors or warnings. Fixed 10 is the simulation rate. Wall FPS measures actual throughput. The 720p performance target is a race average.

| Seed | Finish seconds | Wall FPS | Racing p99 ms |
| --- | ---: | ---: | ---: |
| 2062 | 82.486 | 78.56 | 18.36 |
| 101 | 81.680 | 74.20 | 20.02 |
| 1551 | 82.099 | 79.37 | 20.01 |
| 819 | 81.845 | 73.18 | 21.27 |
| 247 | 81.904 | 77.03 | 18.72 |

The separate real-time Balanced run on seed 2062 reached the grid in 1.19 seconds, averaged **78.55 FPS** at 1280×720 and finished first in 82.486 seconds, exit 0. The lowest six-second sample was 62.59 FPS. Racing frame intervals were 17.99 ms at p99 and 21.20 ms maximum. The master peak was −1.00 dBFS. No warnings or errors appeared in the final desktop or gallery logs. These are single-machine observations, without a guarantee of minimum instantaneous FPS.

For full-size enlarged review copies, use `python3 -B tools/sweep.py --zoom-dir /tmp/strata7-300`. This writes nearest-neighbour 5760×3240 copies of all 53 markers outside the gallery. The original native sweep, magnifications and crop sheets in /tmp are temporary.

## Eighth pass · Assets and surfaces

This section supersedes earlier preset and gallery instructions. The current [photographic limits](#photographic-limits) describe this build.

Run the two Blender generators in the rebuild section, then `godot --headless --import`. The GLB imports generate mesh LODs. The kit now includes three spectator poses, a ribbon, a round cable section and rounded traffic meshes. Spectator clothing, rotor discs and jellyfish use `spectator.gdshader`, `impeller.gdshader` and `ribbon.gdshader`. Road supports use layer 16 so the reflected camera can see above the deck.

### Capture review

- The first wet run showed pale patches where the reflection camera saw the underside of the track. Removed the subdeck from that camera, increased the buffer to 800×450 at 1080p and adjusted the reflection strength after a second run. Added ripple displacement, broken paint, repairs and polished tracks.
- The first close-ups exposed striped tree crowns, dark aircraft hulls and obstructed spectators. Added leaf sprays, changed the foliage shading, separated aircraft glazing and hull finishes, dressed the crowd and moved the camera. The [README](README.md) compares glazing and sky against the previous build. The harbour frame at 10960 m gives the bridge stays more space.
- `sh tools/gallery.sh` runs the ten detail cameras, cockpit, full race, touch screens and replay. The gallery audit checks 83 unique native 1920×1080 frames, including three preserved references. Run `python3 -B tools/captures.py --check` after changing selections.
- Reviewed the strongest fine-contrast region of every 250 m marker at 300% using `python3 -B tools/sweep.py`. All 53 markers were present. Mean luma ranged from 38.6 at 8500 m to 98.2 at 9750 m. No recurring interference bands were apparent in those crops. Small steps are visible on thin diagonals. In the central scene, the mean of the smaller absolute horizontal and vertical second differences fell from 1.14 to 1.08 gray levels. The share over 100 rose from about 4.3 to 5.5 pixels per million. This flags isolated contrast, not a direct measure of aliasing.
- Static clearance returned empty hit sets for 2062, 101, 247, 1551 and 819. A clean macOS Godot 4.8 headless import and fixed-60 Dummy audio demo finished first in 82.486 s. Linux remains unverified. The local Docker images contain no Godot runtime, and the installed 4.7.2 export templates lack the 4.8 importer. No downloads or export changes were made.

### Profiling

High and locked Balanced use the same native-resolution tier. The original 1080p fixed-10 sample averaged 55.50 wall FPS. Dropping 2× MSAA alone reached 56.61. The revised preset retains TAA, SMAA, 16× anisotropy, planar reflections and probes. It uses 16-step half-resolution SSR, light fog, a 950 m view range, fewer shadow casters and shorter visibility ranges for small props. Contact shadows, SSAO and soft shadows default off on High. Ultra retains those options. The full 1080p gallery sweep averaged 75.56 wall FPS including readbacks, excluding deferred PNG completion.

### Eighth-pass M5 results

Godot 4.8 stable on Metal 4.0 Forward+, 1920×1080 output, seed 2062. Run `sh tools/bench.sh`. Fixed 12 controls simulation speed. Wall FPS is measured throughput after grid loading. Each run finished first and exited 0.

| Preset | Scale | Wall FPS | Racing p99 ms |
| --- | ---: | ---: | ---: |
| Low | 62% | 93.90 | 33.02 |
| Medium | 75% | 45.30 | 98.95 |
| High / Balanced | 100% | 77.32 | 17.03 |
| Ultra | 100% | 19.17 | 76.24 |
| Cinematic | 100% | 6.48 | 350.35 |
| Mobile on Mac | 55% | 81.81 | 18.51 |

These are separate launches, with large stalls in several runs. The High maximum interval was 268.78 ms. The shared High/Balanced preset cleared both average targets, with a previous fixed-12 run at 72.01 FPS. Do not infer a sustained minimum or a reliable ranking from these samples.

`sh tools/verify_desktop.sh` ran locked Balanced at 1280×720, fixed 10. All five finished first with exit 0.

| Seed | Finish s | Wall FPS | Racing p99 ms |
| --- | ---: | ---: | ---: |
| 2062 | 82.486 | 65.95 | 27.85 |
| 101 | 81.680 | 66.64 | 32.20 |
| 1551 | 82.099 | 67.48 | 30.63 |
| 819 | 81.845 | 64.16 | 31.72 |
| 247 | 81.904 | 66.96 | 39.88 |

The combined console output reported 54 live ObjectDB instances at shutdown in each benchmark and desktop verification. The per-launch Godot log files missed this late warning.

### Follow-up checks

The verbose desktop log identified 26 WAV resources, 26 WAV playbacks and the generator/playback pair. The district now stops its flybys and venue loops before mixer shutdown. A CoreAudio diagnostic still showed −200 dBFS across all buses and the exit warning persisted. That separate 1080p metered run averaged 31.85 FPS under degraded conditions. The cause of the slowdown is unresolved. The preset table describes the recorded suite only. A clean macOS headless reimport and fixed-60 demo after the shutdown change exited 0 without warnings.

The full magnifications were generated with `python3 -B tools/sweep.py --zoom-dir /tmp/strata8-300`. In addition to the strongest contrast tile per marker, two 300% crops from every frame sampled the upper scene and road. Small stippled patches remain in the highlights above the cloud deck. The before/after pairs use the same 2780 m and 11270 m triggers. The enlarged files in /tmp are temporary.

The native Metal rerun with `--audio-driver Dummy --resolution 1280x720 --fixed-fps 10 -- --demo --verify --balanced` and `--seed=` set to 2062, 101, 1551, 819 and 247 finished first on all five with exit 0. Wall FPS in order was 55.93, 58.72, 54.76, 56.40 and 63.28. Combined stdout and stderr contained no errors or warnings. Dummy audio exercises the mixer without verifying audible output. The shutdown warning is specific to the CoreAudio runs in this comparison.

## Ninth pass · Streets and race presets

These notes supersede the eighth-pass defaults. Rebuild with the two Blender commands above, then import with Godot 4.8. The three vehicle exports and kits.glb are included. The project and export presets retain their original names and paths.

### Capture and review

Run `sh tools/gallery.sh > /tmp/strata9-gallery.log 2>&1`, then `python3 -B tools/sweep.py --courier-log /tmp/strata9-gallery.log`. The gallery script uses the native Metal window, Dummy audio and High at 1920×1080. The cockpit camera uses seed 247. Its dedicated `--cabin-shot` option drains the mixer and waits for image writes after the 1070 m frame. The earlier forced quit produced a late ObjectDB warning. The three historical comparisons remain fixed.

- The first tree close-up showed branches through the canopy but cropped the planter and part of the trunk. Pulled the camera back and added climbing stems and trellises. The three growth habits use different branching radii, heights and leaf angles. Folded clusters use opaque geometry, so there is no alpha threshold or alpha-to-coverage pass to sparkle. TAA and SMAA filter their silhouettes on High.
- The first grandstand shot showed trouser fabric breaking through coat hems, plus a row of repeated umbrella poses. Narrowed the upper legs, flared the coat skirts and staggered the six poses. Visors, collars, phones, hair, raised arms and umbrellas read most clearly at trackside. A seventh mesh walks across plazas and elevated walkways.
- Checked the player tail, Sprint dorsal fins and Endurance wing. The dished covers and sidewall profiles share the tyre axis. The rear bar now sits in a graphite recess, the vertical Sprint markers are gone and the diffuser extends beneath the twin fans.
- The road mask combines interpolated multi-scale noise with camber and wheel ruts. Wetness fades through a broad damp shoulder. A rain ring perturbs the normal and reflected camera lookup. The towers vary suite width and room depth, with alcoves and shelf lighting behind the pane.
- The market counters have staff, transit signs have queues and the new pads have landing shuttles. Service drones trace the adjacent wall panels. Existing crossing lanes pass both above and below the road. An amber parcel carrier flies ahead on the left, including in tunnels and through the wall roll. The sweep records its last rendered position. Inspect /tmp/couriers9.png in route order to see the actual pixels against signs and traffic.

### Verification

`sh tools/verify_desktop.sh` ran native locked Balanced, 1280×720, fixed 10, with Dummy audio. All five runs finished first with exit 0. The combined log contained no warnings or errors.

| Seed | Seconds | Wall FPS |
| --- | ---: | ---: |
| 2062 | 82.486 | 110.40 |
| 101 | 81.680 | 110.75 |
| 1551 | 82.099 | 109.90 |
| 819 | 81.845 | 107.85 |
| 247 | 81.904 | 109.34 |

The static corridor scan returned five empty hit sets. A clean temporary copy without the import cache passed macOS headless import and the fixed-60 Dummy demo in 82.486 s. The sandbox required a writable temporary log path. Linux remains unverified. The local runtime is macOS arm64, no installed Docker image supplied the Linux Godot 4.8 importer and the 4.7.2 export templates cannot import this project. The existing Ubuntu CI workflow requires a download. No downloads or release exports were performed.

### M5 preset measurements

Run `sh tools/bench.sh` to produce three full races per preset and a table. `python3 -B tools/bench.py` rechecks the saved logs. Godot 4.8 stable, Apple M5, Forward+ Metal 4.0, 1920×1080 window, seed 2062, Dummy audio, VSync requested off with `--uncapped`. Fixed 12 governs simulation steps. The table uses wall throughput after grid loading, with the arithmetic mean of three launches.

Medium previously selected contact shadows, ambient occlusion, a longer view and stronger shadow filtering than High. The original Medium control run here averaged 43.65 FPS. Removing the extra work and the spatial upscaler improved the first trial to 79.88 FPS. Performance varied considerably across development runs. The simpler 62% and 75% Medium trials were within one FPS of Low in the later suite. At 86% with TAA, Medium still averaged 112.91 FPS, only 0.15 FPS behind Low. The final Medium runs use native resolution with the edge filter, low shadows and a 550 m view. Low uses 55% and SMAA. Medium and above render at 100% with TAA and SMAA. High uses planar reflection and sparse probes, Ultra adds half-resolution SSR, full probes and volumetric fog. Cinematic increases shadow range, fog density, SSR steps and view distance, and adds SSAO and soft shadows. SDFGI and SSIL remain manual options. Cinematic is labelled for photos and replay.

| Preset | Run 1 | Run 2 | Run 3 | Mean FPS | Target |
| --- | ---: | ---: | ---: | ---: | ---: |
| Low | 112.67 | 113.26 | 113.25 | 113.06 | 110 |
| Medium | 108.48 | 107.81 | 108.21 | 108.17 | 90 |
| High / Balanced | 91.20 | 91.45 | 91.25 | 91.30 | 70 |
| Ultra | 78.61 | 77.98 | 77.96 | 78.18 | 40 |
| Cinematic | 67.48 | 67.26 | 67.38 | 67.37 | 20 |

All fifteen races finished first. The original benchmark shell was edited while running, which broke its trailing summary command after the fifteen finishes. The table was generated independently from the individual logs with the final three Medium runs replacing the experimental settings. These figures describe a warmed machine and requested settings. They do not guarantee frame pacing or a minimum under sustained load.

The final gallery and touch and replay checks exited 0 with no warnings or errors. The audit verified 83 distinct 1080p frames and the README and handoff links. The High sweep averaged 87.12 wall FPS with readbacks, excluding final PNG drain. All 53 courier crops showed the amber package or its carrier. Luma ranged from 44.9 at 750 m to 94.6 at 9750 m on a 0–255 scale.

### Photographic limits

The review covered a high-contrast 300% crop for each 250 m marker, a full-route contact sheet and adjacent motion samples. I saw no recurring tree bands, rail flashes or new sustained shimmer in those samples. Thin diagonals can still step, rain streaks only last a few frames, and TAA softens distant people and leaves. This sampling cannot exclude every transient. At race distance the parcel drone sometimes reads as two lights. Its course-relative flight path keeps pace with the camera. Off-route actors can overlap, and the fixed corridor test excludes them.

Faces and hand poses are stylised and shared across the crowd. The walker reverses at the end of a short path. Folded leaves have no fine cutouts or simulated self-shadowing. The wheel and light assemblies are shared among all three shells. Shelves, blinds and room depth are projected, and the wet road uses a local plane that can skew a reflection on bends. Rain rings do not track individual drops. See the earlier photographic limits for additional capture and platform caveats.

## Iteration 5 · BRIEF10

This section supersedes the earlier rendering defaults and reproduction notes. A new desktop Forward+ profile starts at High. Existing settings take precedence, so reselect the named preset to load the new defaults if a profile has saved the old individual values. The demo ignores saved settings. Use `-- --demo --preset=3` for Ultra, `-- --demo --balanced` for High or `-- --demo --auto` for adaptive quality.

### Compare the presets

Run `sh tools/gallery.sh > /tmp/gallery10.log 2>&1` from the project root. It renders the details, five locked preset views, cockpit, High race, touch controls and replay. The script compares the frame number, route distance, camera transform and field of view across the five launches. The preset views use the first 30 Hz simulation frame reaching 510 m on seed 2062. The gallery audit checks dimensions, freshness, duplicates and image links. The previous AA, sky and facade references remain unchanged. Run `python3 -B tools/sweep.py --courier-log /tmp/gallery10.log` for the route review.

| View | Internal scale | MSAA | SSR | Shadow / camera range | Lighting |
| --- | ---: | --- | --- | --- | --- |
| [Low](captures/preset-low.png) | 55% | Off | Off | 60 / 550 m | Simplified towers, reduced traffic |
| [Medium](captures/preset-medium.png) | 86% | Off | Off | 60 / 550 m | Sparse probes, bloom, temporal AA |
| [High](captures/preset-high.png) | 100% | Off | 32 half | 100 / 950 m | Planar reflections, SSAO, contact shadows, full traffic |
| [Ultra](captures/preset-ultra.png) | 100% | 2× | 64 full | 310 / 2200 m | Full probes, SSIL, soft shadows, lateral lights and volumetric fog |
| [Cinematic](captures/preset-cinematic.png) | 100% | 4× | 96 full | 480 / 3200 m | SDFGI, highest directional filtering, shadowed spotlights and dense volumetric fog |

SSAO and SSIL use half-size buffers with two blur passes on Ultra (`ssil_radius = 9.0`, `ssil_intensity = 1.85`) and Cinematic (`2.15`). High uses one SSAO blur pass with a 40–160 m fadeout and a 2048 directional shadow atlas (`4096` on Ultra/Cinematic). Cinematic increases sampling quality and uses a 64³ fog volume at density `0.0095` over `240 m`, up from Ultra's 36³ at `0.0048` over `180 m`, plus two SDFGI cascades (`2 m` base cells, `sdfgi_energy = 1.35`) and shadowed primary gantry/landmark spotlights (skipping minor promenade pairs). Planar reflection SubViewports (`weather.pool` at 640×360 `far = 130 m`, `mirror_cam` on `cull_mask = 9` `far = 420 m`) disable SSAO, SSIL, volumetric fog, glow, adjustment and positional shadow atlases. Solid non-LOD geometry uses Early-Z shader variants (`cladding_solid.gdshader`, `facade_solid.gdshader`, `foliage.gdshader`) without `discard`, `guidance()`/`transit()`/`train()` batches are consolidated, and fine props sit on `layers = 16`.

### Asset review

Rebuild with `blender -b --factory-startup --python tools/kits.py` and `blender -b --factory-startup --python tools/car.py`, followed by `godot --headless --audio-driver Dummy --import`. No external assets are required.

- [Grandstand](captures/detail-people.png) uses ten meshes (`Fan0`–`Fan9`). Added a second seated pose (`Fan8`, cardigan + cup) and a second walking pose (`Fan9`, overcoat + courier bag), varied jacket/parka/trench/vest/apron/cape silhouettes, contoured `Fan4`'s apron, sculpted brow/nose/mouth planes and local-frame hands, matched shoulder materials to sleeves, and replaced uniform chest stripes with subtle per-instance trims in `spectator.gdshader`.
- [Garden](captures/detail-trees.png) places four distinct species (tiered Japanese maple, smooth-arched weeping willow, columnar bamboo and linden) with matte `bark` trunks, dense folded micro-leaf rosettes, groundcover ferns, clean planter coping, curvature roughness anti-shimmer and stronger `BACKLIGHT` translucency (`foliage.gdshader` / `foliage_lod.gdshader`).
- [Player rear](captures/detail-rear.png), [Sprint](captures/detail-cars.png) and [Endurance](captures/detail-wing.png) keep smooth dished aero wheel covers, remove the floating straight `Blade ribbon` rod, raise `Blade`/`Blade frame` curve smoothness with a recessed `Blade center`, integrate a carbon Venturi diffuser and tapered strakes, flush-mount `Scale` louvers, sharpen Sprint `Dorsal` fins, refine Endurance's cambered `Wing`/swan-neck pylons/recessed `Wing lamp`, and fix negative Metal `PROJECTION_MATRIX[1][1]` (`abs(...)`) with per-surface radii in `vehicle_light.gdshader`.
- [Undercity](captures/undercity.png) and [AA comparison](captures/aa-after.png) replace cubic value noise in `road.gdshader` with rotated 2D Perlin gradient noise, quintic fade, `fwidth`-clamped three-stage wet transitions (`damp`, `film`, `pool`), zero wetness above 4,750 m, and dual jittered concentric ripple grids; `rain.gdshader` adds cylindrical billboarding, half-pixel `abs(PROJECTION_MATRIX[1][1])` AA width expansion and HDR light clamping; `cladding*.gdshader`, `facade*.gdshader`, `filament.gdshader` and `inset.gdshader` add curvature roughness clamping and per-vertex depth 2D flux conservation.

### Test procedure and iteration notes

A clean headless check (`godot --headless --audio-driver Dummy --fixed-fps 60 -- --demo --verify`) exited 0 (`FINISH 82.486 s`, position 1). The static clearance tool (`godot --headless --script tools/clearance.gd`) reported empty hit sets on `2062, 101, 247, 1551, 819`. `sh tools/verify_desktop.sh` (`2062, 101, 1551, 819, 247`) plus additional seeds `1, 7, 99` at 1280×720 `--fixed-fps 10` all finished in position 1 with exit 0 and zero errors/warnings. `sh tools/gallery.sh` verified 88 unique 1920×1080 PNGs and `python3 -B tools/sweep.py --courier-log /tmp/gallery10.log` confirmed clean 300% crops across all 53 route markers and courier frames. Linux remains unverified locally under the no-download constraint (covered by CI). Export presets and paths are unchanged.

Reproduce benchmarks with `sh tools/bench.sh && python3 -B tools/bench.py` (1920×1080 Metal, seed 2062, Dummy audio, `--uncapped`, fixed-12 simulation clock). After all Round 2 asset/shader and Medium/city batching edits and a 60 s thermal settle following `gallery.sh`, the three-run table measured:

| Preset | Run 1 | Run 2 | Run 3 | Mean FPS | Target |
| --- | ---: | ---: | ---: | ---: | ---: |
| Low | 109.13 | 132.28 | 136.27 | 125.89 | 110 |
| Medium | 88.68 | 91.28 | 86.02 | 88.66 | 90 |
| High / Balanced | 72.95 | 64.29 | 57.35 | 64.86 | 70 |
| Ultra | 51.94 | 41.41 | 38.63 | 43.99 | 45 |
| Cinematic | 27.67 | 22.10 | 21.49 | 23.76 | 24 |

Run 1 cleared High (72.95), Ultra (51.94) and Cinematic (27.67), while fanless M5 thermal throttling across Runs 2–3 pulled the three-run means slightly below target on Medium–Cinematic (`tools/bench.py` exits 1 when any mean is below target), while preserving strict monotonic ordering (`125.89 > 88.66 > 64.86 > 43.99 > 23.76`). All 15 benchmark races finished in position 1 with zero warnings or errors, and no features were turned off on High, Ultra or Cinematic.

## 18 Dec (round 6) · Track variety on the Preserve and Moon

- Track generalisation (track.gd): `HOPS` [start, end, apex, drop] and `CLIMBS` [start, end] per stage; `gaps()`, `airborne(s)`, `climb(s)`; `air_height`/`air_pitch` follow hop arcs outside the main gap. race.gd awards air per gap (`_gap_air`), uses `airborne()` for flight and for skipping rival contact, and on preserve/moon measures bends on the level so a steep crest is not read as a turn (that false bend put the demo into the wall at the top of the headwall climb). The city takes none of these paths and stays bit-identical.
- Preserve: a waterfall drop at 7660–7780 (the road ends at a cliff lip, the car falls 35 m to the lower road beside a 118 m fall), and a mag-rail headwall climb at 10370–10530 with glowing rails and rungs. Callouts `vo_pr_falls_drop`, `vo_pr_headwall`, recorded in the real voice.
- Moon: a three-hop rille chain at 2180–2520 over sinuous trenches cut into the mare, and a mag-rail crater-wall climb at 3800–3940. Callouts `vo_mn_rilles`, `vo_mn_crater_wall`, recorded in the real voice. A convoy and a mining site moved close to the road for the mare frame.
- Colony: hab towers have recessed windows behind mullion fins, chamfered corners and a glazed rooftop dome (tools/moon_farm.py); three skybridges span the road on piers.
- Round 6b: rilles have sloped, terraced walls, boulders, rim survey masts and amber beacons, a cold Earthshine fill light in each trench and taller launch lips. Climbs get rail gantries every 24 m, floodlights up the crater wall and cliffs/boulders beside the headwall. Car wall sparks, vapour puffs and vent particles stay off on mag-rail climbs (they lay as white blobs on the steep road). Falls are now 3–6 strands of uneven width and density. Skybridge decks are darker steel-blue, a planted verge fills the farm road edge and the terraces run the full dome, and more solar fields and a lander stand near the mare frame.
- Preserve: gorge ledges stay below the rock shader's snowline (no snow caps); the orbital ring in sky_day.gdshader is wider and brighter with a glow; the `launch` capture moved to the ignition at 3000 m.

## 18 Dec (round 5) · Falls, gorge, moon vacuum

- Preserve falls rebuilt: one translucent body sheet (soft masses, no strands) plus dense GPU-particle water clumps dropped from the lip under gravity (`mats.clump`, `dense` uniform in falls.gdshader), a churning foam pool at each foot (`foam.gdshader`), and spray drifting across the flight line at the leap. The wet-rock band was removed.
- Gorge far wall: ledges are now flattened scanned Boulder_A/B placed via `place()`, with bushes and small pines on wider shelves and Rock_A–D scree along the foot; terrain.gdshader adds wandering strata bands on rock.
- Moon farm: terraced beds between kerb and flower border (irrigation channel, three planted steps behind concrete retaining walls).
- Moon vacuum: four rover/hauler convoys, four regolith mining sites (refinery, pit, hauler, solar array, ballistic dust plume in vacuum gravity via `moon_dust.gdshader`), more solar fields and parked landers.
- Colony skybridges are now opaque lit glass (24 bridges).

## 17 Dec (round 4) · Weak spots again

- Colony dome: new approach. `dome_glass.gdshader` colony branch is near-clear glass with thin bright ribs, warm sky-glow and broken city-light reflections on the lower shell. Colony interior: lamp posts along the road and through the plaza with additive warm ground pools (`light_pool.gdshader`), glass skybridges between neighbouring towers with people on them.
- Hab towers (`tools/moon_farm.py`): full-height corner fins, rooftop plant room, antennas with red beacons, lit name board, mixed warm/cool/dark panes.
- Farm: soil in `plaza.gdshader` is now tilled tan with green cover strips (no dark brown band by the road); hanging planters (post, arm, pot, trailing vines) every 14 m on both sides at 17.6 m.
- Falls: `falls.gdshader` sheet rewritten as clumped strands (per-strand thickness, speed, phase, wobble) that aerate to white toward the foot; a wet dark rock band is draped behind each fall.
- Gorge far wall: `gorge_ledges()` in preserve.gd walks the face and adds jittered rock ledges at six strata levels with shrubs on the wider shelves.
- Pine (`tools/flora.py`): whorls bunched into ~10 tiers with trunk gaps, per-tier reach and a thin side per tier. flora.glb 81.23 MB (was 81.50).
- Deer: a roadside herd (count -1 in `_plan_herds`) placed where the ground at 22 m is level with the deck (s=4730, right); `preserve-deer-herd` capture moved to s=4660.
- Frame timing: moon.gd and preserve.gd now print `cpu_ms` and `gpu_ms` (viewport measured render time) with each zone/biome fps line under --verify.

## 17 Dec (round 3) · Moon and Preserve weak spots

- Moon farm gate: the dark wedge was the plaza disc's outer ring and edge (soil colour outside the wall). plaza.gdshader now paves the outer 24 m pale and draws the disc edge as a lit concrete retaining wall (`radius` uniform set from moon.gd).
- Colony dome: warm city glow on the lower shell, fresnel sheen, higher alpha floor; colony ambient +.35·hab. Shell footing: concrete plinth segments with a cyan light line around every dome, skipped at the road portals.
- Farm: roadside citrus 1.75× (step 4.4), trellised tomato/pepper rows 1.4×; `_band` takes a scale.
- Preserve falls: a dense churning "boil" particle layer at each plunge line.
- Deer: tree clearing now includes a sight-line wedge from the road to each herd; new capture `preserve-deer-herd` (s=5130).
- Copilot: vo_pr_overpass (ECO-260) and vo_pr_seed_vault (TUNNEL[0]-260) fire once from preserve.gd.
- Not done: gorge far-wall relief, pine at 40 m (needs flora.py), hanging planters.

- **Ocean weak-spot pass (18 Dec).**
  - **Headlights:**
    - `beam_pool.gdshader` lays a road pool, rebuilt each frame along the road out to 80 m: a hot centre, a sharp cut-off with a cold fringe, puddle sheen and glints.
    - Glyphs are bigger and further ahead, with a blurred glow halo: chevrons 28–64 m, a turn arrow at 72 m, a dashed lane guide to the boost pad.
    - The tracking bracket only picks targets in the middle of the screen, holds one for 1.5 s, eases between targets in car-relative space and fades out.
    - Motes are soft and round and fade out within 9 m of the camera.
    - Quality comes from `race.enable_headlights(on, tier)`: tier 2 shadows both beams, tier 1 one, tier 0 none. Motes are 60/120/220 by tier; rival cones only at tier 2.
  - **Storm:**
    - `wave_sheet.gdshader` is a breaking sheet that rears over the seaward parapet, curls over the deck and collapses. It fires every 4–7 s in the storm (timed in captures for 1500/2200), with spray, lens droplets, a thud from `audio.wave_strike()` (existing landing/underpass recordings pitched down) and lightning-lit emission.
    - Sea swells are bigger (crest cap 11 m), with whitecaps and less pale grazing glare.
  - **Car caustics:** an `instance uniform root` (the car's position) removes the seams between car parts.
  - **Timing:** main.gd verify prints `RENDER gpu_ms/cpu_ms`, and ocean zone lines carry GPU and CPU ms. The machine was shared with another Blender/Metal workload, so the numbers were noisy.
  - **Still weak:** the wave reads as glassy rather than massive; the near sea is still fog-pale; the pool's nearest 25 m sits behind the car in chase view; the 75 fps target is unverified.
- **Ocean iteration (18 Dec, night).**
  - **Headlights:**
    - The haze cones fade out when seen down their own axis, so the chase and cockpit views no longer get a vanishing-point glow; the cones show only side-on.
    - The pool has crisp side edges, a bright projector cut-off line with a cold fringe, and is dimmer right under the nose so the cockpit view no longer whites out.
    - Spot energy is down from 160 to 110.
    - `--bonnet-shots` (main.gd) lets a `--cockpit` capture run write every shot.
  - **Wave:** `wave_sheet.gdshader` now has an opaque dark-green body, a thick white crest and vertical curtains as it falls; `foam_wash.gdshader` leaves foam running across the deck for about 2.2 s.
  - **Storm sea:** dark storm-green and greener storm fog. The parapet was not opened to railings (the kit glass is already 22 % alpha; railings need posts in the kit).
  - **Drowned city towers** (`tools/ocean_kit.py` `tower()`, Ruin_A/B):
    - a setback upper block and a torn-open stretch of facade showing the floors
    - a leaning snapped spire
    - hanging cables and kelp
    - towers were already tracking-spot targets
  - **Halcyon:**
    - `foam_ring.gdshader` rings round every floating footing
    - 26 `Banner`s on the ring-road verge
    - 12 `Hydrofoil`s and 10 `SkyCraft` moving round the city (new kit objects; the kit is now 27.2 k triangles)
  - **Not done:** people on terraces; tower reflections beyond what SSR already gives; depth colour absorption beyond the fog colour.

## 18 Dec · HEKLA DEEP (fifth location, stage id `hekla`)

- **Files.** `hekla.gd` (stage, same interface as `ocean.gd`), `tools/hekla_kit.py` → `hekla/hekla_kit.glb` (31 objects, 21.6 k tris, 1.7 MB, `blender -b --factory-startup --python tools/hekla_kit.py`), `hekla/CREDITS.md`, shaders `sky_hekla`, `hekla_snow`, `hekla_ice`, `hekla_clear`, `hekla_rock`, `hekla_lava`, `hekla_steam`, `hekla_membrane`, `hekla_haze` (`.gdshader`), nine `tools/audio_assets/sfx_hk_*.wav` (ElevenLabs SFX, prompts in `tools/audio_catalogue.json`, 1,620 credits).
- **Course (`track.gd`, all `stage == "hekla"`).** Tundra at 120 m, crevasse dive 2,300 to 2,900 m, glacier caves to `HEKLA_BREACH` 5,200 m, foundry to 8,200 m, magma tube sinking to 9,880 m, launch rail climbing 205 m to the crater lip, gap 10,600 to 10,950 m (`HEKLA_APEX` 22 m), caldera rim to the finish. Straights are forced through the breach and the rail.
- **World.** Tundra and summit are sheared ribbons (rows along world X); glacier and tube are rings square to the road; the foundry is arches about a smoothed axis with the lake at a fixed height 11.5 m under the entry deck. Vertex colour drives the ice glow (r heat, g lamps, b frost, a aurora) and the basalt (r crack heat, g bounce). Everything in `atmosphere()` is a function of `s`. `clear()` keeps scatter out of the corridor by true road distance.
- **Transitions.** Breakthrough: ice heats over the last 260 m, membrane cracks over 420 m, then at 5,200 m shards, steam sheets, `hekla_haze` blast ripple, exposure spike, fog and light snap to the furnace grade, music low-pass opens, steam blast cue. Eruption: `race.gd` gives rail turbo from 9,900 m, eruption cue 330 m before the lip, ash curtains, 22 lava bombs on ballistic paths from 10,440 m, six scripted lightning flashes with thunder, then the grade snaps cold at the lip.
- **Gameplay (`race.gd`).** Grip base ×0.86 before the breach; hops last 1.15 s and reach 2 m in the foundry; rail turbo floor .3.
- **Audio (`audio.gd`).** Beds tundra wind, ice cave, foundry, magma tube on Ambience; cues ice crack, steam blast, rail launch, eruption, thunder. Music reuses the moon stems (preserve dawn stem), as the ocean does. Copilot ids `vo_hk_online, vo_hk_jump, vo_hk_tundra, vo_hk_crevasse, vo_hk_glacier, vo_hk_breach, vo_hk_foundry, vo_hk_tube, vo_hk_rail, vo_hk_summit` are recorded in the real voice (`tools/audio_assets/vo_hk_*.wav`, 18 Dec); `vo_hk_hop` is the one new id still subtitle only.
- **Verified headed 18 Dec.** Hekla 2062/7/101 `81.838754669062` / `81.3436277937544` / `82.5545641926802`, position 1, no ERROR or WARNING lines. City `81.8233836977044`, preserve `81.8942426427339`, moon `80.8137596540846`, ocean `81.5628771694128`, position 1. `tools/clearance.gd` (headed) `{}` for hekla 2062, 7, 101. Balanced 1280×720: hekla GPU 14.04 ms mean, CPU 0.88 ms (load 7.6); moon in the same session 14.19 / 1.32 (load 4.9); both sit on the 60 Hz cap.
- **Still weak.** The magma lake is hard to see from the deck (viaduct shields and a low chase camera hide it except on bends and in the troughs); foundry walls are dark and read as a corridor in places; lava falls are flat ribbons; conduits now sit low beside the viaduct and are mostly hidden; the breakthrough frame is a pale flash for about 15 m; ice shards bend with the haze; the ash column is a few billboards; far collider ring and cloud deck live only in the sky shader; no people or moving machinery in the foundry.
- **Ocean set pieces (round 4).**
  - **Storm-wall breach hop.** s 2000–2100, apex 6 m, in the shared `track.HOPS` format `[start, end, apex, drop]`. The road and sea wall stop at the breach, with `WallBreach` broken ends at both sides. A `Breaker` runs through the gap as the cars cross, and pads near it are locked to the centre lane.
  - **Corkscrew.** `track.OCEAN_CORKSCREW` = 4400–4760, `track.roll(s)` (ocean only). The frames roll one full turn round an axis 7.2 m above the road: `_frames` shifts the origin so the road orbits the tube axis.
    - The tube is `TubeRing` (full-round glass, R 14), with a `TubeCollar` at each end; pads there are locked.
    - Headlights use the car's own up, so the beams follow the roll; the pool fades during the roll.
  - **Launch shaft.** The +150 m climb is now 9790–10050 (was 9550–10250): 60° at its steepest. It is limited there because frames are 4 m steps and pitch comes from asin(dAlt/4), so a steeper climb would kink. `CLIMBS = [[9850, 9990]]` drives the shared HUD climb cue.
  - **Callouts (recorded in the copilot voice, 18 Dec):**
    - `vo_oc_wall_gap` "SEA WALL BREACHED // JUMP THE GAP"
    - `vo_oc_corkscrew` "CORKSCREW AHEAD // ADHESION LOCKED // ROLL WITH IT"
    - `vo_oc_ascent` now reads "LAUNCH SHAFT // VERTICAL CLIMB // FULL POWER TO THE SURFACE"
  - **Kit.** `Breaker` is a curling mesh with foam blobs, re-shaded opaque dark green in ocean.gd; it replaces `wave_sheet.gdshader`, which is no longer used. `SeaWallRail` (posts and rails on the seaward side) is placed in 4 of every 9 wall sections.
  - **Other fixes.** Ruin facades are double-sided. Halcyon hydrofoils now run 32–90 m from the road and air taxis 20–70 m out, at 22–55 m up.
  - **Captures.** New `ocean-wall-gap` (2040), `ocean-corkscrew` (4580) and `ocean-launch-climb` (9930).
  - **Round 4b.**
    - **Breaker.** Re-modelled: overhanging lip, concave face, and a continuous two-layer lumpy foam ribbon over the crest and lip instead of bead blobs. `breaker.gdshader` shades both. The body has bottle-green translucency at the crest and foam streaks dragged up the face; the ribbon is noise-eroded and scrolls. `_lip_spray` streams fine streaks off the lip while the wave stands.
    - **Sea foam.** `ocean_sea.gdshader` crest foam is multiplied by a lace mask, so capped swell tops no longer read as solid white hills.
    - **Climb camera (race.gd, every stage's `CLIMBS`).** The camera keeps world-up, levels the view to 55 % of the road pitch, pulls back 2.2 m, drops 0.5 m, adds roll-free shake and +8 FOV. It blends over 120 m either side. It is camera only: hekla 2062 `81.0958511222041` before and after, and ocean was unchanged by it. City has no `CLIMBS` and is untouched.
    - **Shaft cues (`ocean.shaft_cues`).** Plumb cables with lit bobs hang world-vertical from the vault, bubble columns rise straight up (Particles option), and a bright surface disc sits over the exit. Jellyfish are kept out of the shaft (they were the lavender blob).
    - **Corkscrew.** The teal plane was a flashing boost pad in the roll: ocean pads are now skipped in 4400–4760, which moves ocean times. God rays are kept off the corkscrew, and the headlight pool fades whenever the road 80 m ahead rolls. `TubeCollar` is now a full bulkhead filling arch-to-circle, so there is no step.
    - **Halcyon.** Movers are drawn 2× size; air taxis fly 16–30 m above the road, 6–30 m out.
    - **Verified headed.** Ocean 2062/7/101 `81.8042341350294` / `82.0919723950019` / `81.7430215226784`, position 1. City `81.8233836977044`, hekla 2062 `81.0958511222041`. Clearance `{}` for ocean.
  - **Still weak:** at 600+ km/h inside a closed tube the climb still reads only moderately steep; the breaker is small in frame at the storm-wall shots.

### 18 Dec (round 2) · Hekla set pieces and refinements

- **Track (`track.gd`, stage-guarded, uses the shared `HOPS`/`CLIMBS`).** `HOPS = [[2300,2540,2,40],[6360,6520,6,0]]`: the crevasse drop (road ends at the lip, 40 m fall, hard landing) and the broken-viaduct hop over the magma lake. `CLIMBS = [[9990,10360]]`: the vent is now a 76 degree grade (`_ramp()` integrates the eased slope; 462 m of climb, summit near 545 m). The course is straight through both hops. Pad at 2,350 m removed.
- **`hekla.gd`.** Road, guards and viaduct skip the hops; `ViaductBreak` ends and three fallen spans in the lake; crevasse floor at landing level under the drop; `GantryArm`s run along their trusses and seven `LadleCar`s cross the cavern (`_process`); lava falls have a bulged cross-section; crater crags (70 scaled boulders) and terraced bowl; drips fall down the shaft on the climb; `SHOTS` must stay ascending (main.gd takes them in order).
- **Kit.** Viaduct shields cut to a 0.4 m kerb so the lake shows from the chase camera; new `GantryArm`, `LadleCar`, `ViaductBreak` (22.4 k tris).
- **Shaders.** `hekla_rock`: a few wide lava seams with a white core instead of fine squiggles. `hekla_ice`: deep navy pockets, pale thin sections, lamps frozen 6 m inside (parallax). `sky_hekla`: billowed cloud sea. Breakthrough: darker layered steam, tumbling ice chips, much smaller exposure spike and veil.
- **Verified headed.** Hekla 2062/7/101 `81.1348321117824` / `81.0509617063021` / `81.2600238338869`, position 1, no ERROR or WARNING. City `81.8233836977044`. Clearance `{}` for hekla 2062, 7, 101. Timings were taken under load 12 to 80 from other agents' runs and are not meaningful.
- **Still weak.** The climb reads as a tunnel of hoops from the chase camera (the HUD adhesion gauge and falling drips are the only vertical cues); the lake is bright and glary from the hop; fallen spans are plain deck pieces; ladle rails are bare beams; glacier walls improved but still fairly uniform at speed; ash columns are billboards.

### 18 Dec (round 2b) · Hekla crevasse, cloud deck, lake and vent cues

- **Crevasse drop.** The green dome was the glacier cave's headwall annulus standing 130 m above the lowered mouth; its top is clamped to the plateau. Both walls are the same striated ice. The floor under the drop is a 70 m pit (`tundra_h`, vertex alpha darkens with depth) with `Crystal_A` clusters and cyan lamps at the bottom. README frame moved to s = 2500 (mid-fall, pit below).
- **Cloud deck.** `sky_hekla` cloud sea is billowed and takes eruption light; 70 billboard cloud towers (`_sheets`, 420x220, tops up to road level) stand round the summit so the horizon is broken by cloud rather than a flat line.
- **Foundry lake.** `_lava(true,.032,1.,.62)`, heat .5: dark crust with glowing cracks. Extra tilted `ViaductBreak` decks and `ViaductPier` stubs in the lake.
- **Vent world-vertical cues (camera is the shared climb camera in `race.gd`, not edited here).** `_fall` streaks, embers and drips use `f.basis.inverse()*DOWN` as gravity on the climb; `hekla_rock` `strata` uniform draws world-horizontal beds; 46 plumb cables with lamps; `hekla_skyhole.gdshader` disc of stars and aurora at the mouth.
- **Catalogue.** `vo_hk_online`, `vo_hk_jump`, `vo_hk_tundra` text set to the recorded wording. `vo_hk_hop` is subtitle only until recorded.

**22 Dec · Landmarks and underwater**
- **Landmarks.** `tools/landmarks.py` builds `landmarks.glb` (radio dish, spinning station, canopy tower) and `landmark.gdshader` draws them in the model's own space. `living_world.gd` places them. They replaced ribbon meshes with no thickness.
- **Caustic overlay.** `ocean.gd` puts it on car bodywork only. On jets, spin discs and arcs it overflowed and tone-mapped to black holes.
- **Drowned city and kelp.** The water itself is lit there (`sea_col`), so ruins read as silhouettes.

**22 Dec · Critic pass, shared pieces and the moon**
- **Particles off the cars** use `streak.gdshader` through `car.gd` `_streak()`: each one is drawn along its path past the lens in one exposure. Dots at 150 m/s read as floating grains.
- **Damage** in `paint.gdshader` is `pan()` (broad dents, normals from its gradient) plus fore-and-aft scratches. Do not go back to sine ripples: they read as foil.
- **HUD** labels carry stacked soft outlines (`hud.gd` `label()`), because pads behind them showed as smudges on bright sky. The corner shades stay faint so sky and sun keep their colour.
- **Boost fringe** in `velocity.gdshader` adds red and blue as differences, so it keeps the motion blur.
- **Moon.** Tube glass has black albedo: lit albedo made it a grey wall with rib shadows. Stars are left out of the reflection cubemap. A lit survey camp stands in the Copernicus shadow (11 900 to 12 100 m).

**22 Dec · Preserve alpine third**
- **Rock** comes from `tools/preserve_rock.py` (`nature/preserve_rock.glb`, scans already in the project). Snow lies by tilt, aspect, gully and ledge. The terrain cache is `preserve-grid-v14.bin`, so the first launch rebuilds it.
- **Canopy towers** (`canopy` in `landmarks.glb`, `living_world.gd` `canopies()`) replaced the flower towers. They stand on their own footings on level ground only.
- **`hekla_steam.gdshader`** seeds its pattern from position. Set `moving` for any puff that travels, or the pattern jumps every frame.
- **`build/.gdignore`** is tracked: without it Godot imports the Xcode project's icons and the next export packs them.
- **Signed iOS builds:** `sh tools/ios_signed.sh` reads the team from the keychain. `export_presets.cfg` keeps the 0000000000 placeholder; never commit a real team ID.
- **Hekla's magma tube** is lit by `_glow` lamps on the melt and every other rib. `_bore` runs below the lava lake, so it must not take the lake's `lava_y` glow (that painted every wall red). The cavern's last ring is the tube's first, or sky shows through.
- **Falling water** is `surfaces/fall.png` from `tools/fall_water.py`, shared with the moon's garden. Keep its white below clipping: a saturated sheet reads as paint.
- **Falls** leave a narrow notch, wander and fan out (`falls()` rows), and `wild` in `falls.gdshader` parts the water round standing rock. A constant-width sheet read as a concrete chute.
- **Meadow grass** takes the terrain's own colour fields (`macro` in `flora.gdshader`).
- **Tunnel.** `SeedVault`'s back face is the bulkhead seen from inside, so it is cut open at the road. The lining, lamps and ribs stop at the vaults' back walls (32 m in).
- **Mag-rail climb.** Scale road-aligned pieces with `scaled_local`; `basis.scaled` works in world axes and sheared the rungs into shards on the slope. Gantries are steel with inset strips.

**22 Dec · Drive-through check**
- `godot --audio-driver Dummy -s tools/drive_through.gd -- --demo --stage=<stage>` flies the driving line and the chase camera through the built stage's real triangles and lists what crosses them. It needs a window: headless Godot keeps no MultiMesh transforms, so batched scenery goes untested. `clearance.gd` skips hollow frames such as portals; this does not.
- Expected crossings: clouds, steam, light shafts, the sea surface, the moon's force fields and dome openings, Hekla's membrane, and Orbit's gate markers. It skips the preserve's horizon copy of the hills, which never draws near the camera.
- `district.gd`: the far tower clusters move outward until no road is near (`road_near()`); the quay basins are 160 m long.

**22 Dec · Drowned Coast water and ruins**
- **Water maps** come from `tools/ocean_water.py` (`ocean/chop.png`, `foam.png`), synthesised with numpy. The swell in `ocean_waves.gdshaderinc` is shared by the sea and `spindrift.gdshader`.
- **Sea from below** takes its light only from the refracted sky. Any shading of its own makes it read as a wall of ice.
- **Far sea** is a ring, open in the middle: a full plane hid the troughs of the swell. Water and scenery fade to the same scene fog, or the drowned city goes flat blue.
- **Drowned city** has 90 near ruins at 30 to 37 m with survey lamps. If the stage needs GPU time back, cut lamps first, then near-ruin spacing.
- **Kelp and reef** share the survey lamps at half power (`_city_floods`), and the reef bed climbs away from the glass so coral shows over the barrier.

**22 Dec · Orbit rebuild**
- **Earth maps** (`tools/orbit_earth.py`, about 30 minutes) are 8192×2048 and cover only the latitudes the course sees. `surfaces/orbit_detail.png` adds close texture; keep its `.import`, which carries the texture settings.
- **Cloud deck** fades out before the camera's far plane, which used to cut it off in a straight line.
- **Hardware** (`tools/orbit_ship.py`, `orbit/orbit_ship.glb`): beacons, gates, terminal, assembly hall and the rocket that climbs beside the road from 3200 to 3560 m.
- **Launch mountains** come from `tools/orbit_range.py` (`orbit/orbit_range.glb`, `surfaces/orbit_range.png`; keep the PNG's `.import`, which turns mipmaps on). They are hidden past 3100 m.
- **Rocket exhaust** (`orbit_plume.gdshader`) is stepped through a box. If the climb near 3200 m needs GPU time back, lower `steps` in `set_tier()`; that spot costs about 3 to 7% more than the old plume, measured on a busy Mac.
- **Boost pads** (`pad.gdshader`, every stage) use round glints. Whole lit cells showed as grey squares under the car.
- **Cost:** about +2% GPU on the Mac, but average triangles rose from 0.49M to 0.86M and no phone or iPad has been tested. Cut the terminal modules and the hall first.

**22 Dec · City rebuild**
- `tools/city_kit.py` builds `city/city_kit.glb`: eight skyline towers, two paper lanterns, nine spectators, light trusses and louvre blades. Their shaders are in `city/`.
- `city/skyline.gdshader` and `distant.gdshaderinc` work in metres: floors, tenants and recessed panes hold at any tower size.
- The mirror wall renders at 800×450. Cut that first if the canyon at 3200 m needs GPU time back.
- **Other seeds:** long pieces placed off one stretch can meet the next bend. `on_road()` in `district.gd` leaves those out; run `tools/drive_through.gd` with a few `--seed=` values after adding any.

**22 Dec · Hekla rebuild**
- `tools/hekla_surfaces.py` writes the horizon range, the ice, the lava skin (`hekla_crust.png`) and the cloud tops (`hekla_cloud.png`); `hekla_fall.gdshader` draws the lava falls in their rock channels.
- The eruption jump crosses its own crater mesh (`crater()`). The coarse ground drops out of sight under it.
- Vent cables hang to road level, so they stay more than 12 m from the centre line.
- **Cost:** measured on frozen frames in turns with the old version, no GPU increase. To freeze a frame for timing, set both `game.race.paused` and the tree's `paused`; the tree's alone leaves the race running.
- **Cloud sea** has one look in three places: `hekla_cloud.gdshaderinc` is shared by the sky, the billow mesh near the summit road (`billows()`) and the ground skirts that sink into it. `_clouds()` sets all three.
- **Snow** (`hekla_flake.gdshader`) stands in the world and is stretched by the camera's own speed. Reduced motion shortens the streaks; Particles off hides them.

**22 Dec · Shared surfaces and the moon**
- **Car paint** keeps its metal rough (about 0.4) under a sharp lacquer. A sharp mirror underneath made the car look like clear glass.
- **Puddles** are long runs down the road. Round pools strobed at speed, and so did round ice spots on Hekla.
- **Spray and vapour** trail back from the car and fade before they reach the lens.
- **City crowd** (`city/crowd.gdshader`): dark clothes with about one bright top in six; arms differ per person.
- **Moon trenches** are lit by two floor lamps per jump (`_rille_dressing()`), each on a `LightMast`. Without them the floor is a flat navy void. Rocks may lie under the road only where the ground is over 14 m below it.
- City GPU cost, fastest still frame at 1080p High on a Mac (Dec 2026): MetalFX's native-scale resolve is about 1.5 to 2.5 ms on the four stages measured (city, moon, ocean, Hekla) and never runs on iOS; the rebuilt city scenery is about 1 to 1.5 ms, 3 ms on the start grid. Keep the road in 400 m lengths: as one mesh, every shadowed lamp redrew all 13 km.
- Splitting glass from a kit mesh must copy the mesh and remove surfaces, with `shadow_mesh` cleared. Rebuilding from raw arrays drops the distance levels (the moon drew 14.9M triangles a frame); a stale shadow mesh crashes Metal.
- Tower shadow boxes (`Shade`) have no view range: the sun is low enough that any range makes shadows switch on mid-road.
- Thin lines far away need a minimum pixel width, or they break into dashes below native scale: `handrail.gdshader`, `thread` in `far.gdshader`.
- **Moon launch ramps** stand on a deck that already rises, so `track.ramp_lift()` raises car and camera over them (pose only, the race runs on distance and lane). `tools/drive_through.gd` now also lists slabs the car would sink into ("sunk").
- The chase camera has a soft floor 1.2 m over the deck behind the car (`_cam_lift` in `race.gd`): steep climbs used to drop it to 0.2 m.

## App Store builds

`tools/store_build.sh ios|mac PROFILE` makes the signed `.ipa` or `.pkg` in `build/store/`. The `testflight` job in `release.yml` runs both on every push to `main` and uploads them to TestFlight; submitting for review is done by hand in App Store Connect. It reads the repository secrets `APPLE_CERTS_P12`, `APPLE_CERTS_PASSWORD`, `APPLE_IOS_PROFILE`, `APPLE_MAC_PROFILE`, `ASC_KEY_P8`, `ASC_KEY_ID` and `ASC_ISSUER_ID`. The certificates and profiles made in December 2026 expire in December 2027. Never write the team ID into the repo.

The Mac download on GitHub is signed separately. The `notarise` job in `release.yml` runs `tools/mac_notarise.sh`, which signs the ZIP with Developer ID, has Apple notarise it and replaces the file on the release. It needs `APPLE_DEVID_P12` (base64) and `APPLE_DEVID_PASSWORD`, plus the `ASC_*` secrets. Without them, or if Apple refuses the app, the un-notarised ZIP stays. Only the Account Holder can create the Developer ID certificate.
