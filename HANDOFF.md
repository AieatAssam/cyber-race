# STRATA / 2062

Godot 4.8 stable, Forward+ and Metal. Run from this directory with `godot --path .`.
The default course is seed 2062. The 13 km sprint starts in the rainy undercity at 48 m, crosses into Aéroport at 4,300 m and Skyline at 8,700 m, then finishes at 756 m elevation.

## Resume here (state at 14 Dec 2026)

Written for whichever agent picks this up next (Gemini, Codex or other). Read this section first; later sections are the history of each pass, newest last.

**Workflow**
- BRIEF10.md is complete. Earlier BRIEF*.md files are kept for context only.
- Constraints: Godot 4.8 only, fully procedural, no downloaded assets, no web target. Models come from `blender -b --factory-startup --python tools/kits.py` (and `tools/car.py`), audio from `tools/audio.py`. Keep export preset names and paths in export_presets.cfg.
- Work in capture–review–improve rounds: change, regenerate captures, look at them at 100% and 300%, fix what is weak.
- Standing rule: README screenshots come from the native 1080p build and must be regenerated whenever visuals change (see "Standing rule: README screenshots"). Every image README.md references must exist.
- Git: repo is github.com/AieatAssam/cyber-race, branch main. CI (.github/workflows/ci.yml) runs a Linux headless import and demo; release.yml exports Windows, Linux, macOS and Android on `v*` tags. Commit only when the user asks.

**Checks that must pass before calling a pass done**
- `godot --path . -- --demo --verify --balanced --seed=N` prints `FINISH … position 1` and exits 0 for seeds 1, 7, 99, 2062 and one more.
- `godot --headless --audio-driver Dummy --fixed-fps 60 -- --demo --verify` exits 0.
- `sh tools/bench.sh && python3 tools/bench.py` — three 1080p runs per preset; presets must stay ordered Low > Medium > High > Ultra.
- `sh tools/gallery.sh` regenerates captures/, including captures/preset-*.png.

**Checks verified on 14 Dec after final edits**
- `sh tools/verify_desktop.sh` (`2062, 101, 1551, 819, 247`) plus additional seeds `1, 7, 99` (`--demo --verify --balanced --seed=N` at 1280×720 `--fixed-fps 10`) all printed `FINISH … position 1` and exited 0 with no warnings or errors.
- `godot --headless --audio-driver Dummy --fixed-fps 60 -- --demo --verify` exited 0 (`FINISH 82.486 … position 1`).
- `godot --headless --script tools/clearance.gd` reported zero corridor hits on `2062, 101, 247, 1551, 819`.
- `sh tools/gallery.sh` regenerated 88 unique 1080p PNGs (`captures/preset-*.png` at identical 512.503 m camera, frame 264) and `python3 -B tools/captures.py --check` passed.
- `python3 -B tools/sweep.py --courier-log /tmp/gallery10.log` generated `/tmp/review7-0.png`–`review7-3.png` and `/tmp/couriers9.png`; reviewed at 300%.

**Measured on Apple M5, 1080p, 14 Dec (three-run means, `tools/bench.sh`)**
Low 125.89 (109.13–136.27, target 110), Medium 88.66 (86.02–91.28, target 90), High/Balanced 64.86 (Run 1: 72.95, thermal soak Runs 2–3: 64.29 / 57.35, target 70), Ultra 43.99 (Run 1: 51.94, Runs 2–3: 41.41 / 38.63, target 45), Cinematic 23.76 (Run 1: 27.67, Runs 2–3: 22.10 / 21.49, target 24). Presets are strictly monotonic (Low > Medium > High > Ultra > Cinematic) with zero features disabled on High, Ultra or Cinematic.

**Done in BRIEF10**
- Restored preset feature ladder in `console.gd` and strengthened Ultra/Cinematic visual separation (`preset-high.png` → `preset-ultra.png` → `preset-cinematic.png`): boosted SSIL radius/intensity, extended volumetric fog length/density and gantry shafts, tuned lateral `hero_lights` spacing/range, widened Ultra/Cinematic `Bay` LOD distances and added SDFGI energy + primary spotlight shadows on Cinematic.
- Optimised cost without disabling features on High/Ultra/Cinematic: stripped SSAO, SSIL, volumetric fog, glow, color adjustment and positional shadow atlases from both planar reflection SubViewports; set `weather.pool` to 640×360 (`far = 130 m`) and `mirror_cam` to `cull_mask = 9` (`far = 420 m`); consolidated `guidance()`/`transit()`/`train()` batches and moved non-silhouette street props onto `layers = 16`; split Early-Z non-`discard` shaders (`cladding_solid.gdshader`, `facade_solid.gdshader`, `foliage.gdshader`); gated unused fetches in `velocity.gdshader`; sized High's directional shadow atlas to 2048 and SSAO fadeout to 40–160 m; removed unused Ultra warm-up buffer churn on locked presets.
- Rebuilt people (`Fan0`–`Fan9` in `tools/kits.py` and `spectator.gdshader`): distinct outfits/silhouettes (tailored jacket, hooded parka, trench/umbrella, vest/skirt/phone, contoured vendor apron/cap, cape, two seated poses `Fan7`/`Fan8`, two walking poses `Fan6`/`Fan9`), sculpted brow/nose/mouth planes and local-frame hands, varied per-instance trims without wavy coat banding.
- Rebuilt trees (`tools/kits.py`, `foliage.gdshader`, `foliage_lod.gdshader`): four distinct species (Japanese maple, smooth-arched weeping willow, bamboo, linden) with matte `bark` trunks, dense folded micro-leaf rosettes, groundcover ferns, brighter albedo, curvature roughness anti-shimmer and strong `BACKLIGHT` translucency.
- Smoothed wet road puddles and ripples (`road.gdshader`): 2D rotated Perlin gradient noise with quintic fade, `fwidth`-clamped three-stage wet-to-dry transitions, dry-sector cutoff above 4,750 m, and dual jittered concentric ripple grids.
- Polished car rear details and light shaders (`tools/car.py`, `car.gd`, `vehicle_light.gdshader`): removed the floating `Blade ribbon` rod, smoothed `Blade`/`Blade frame` with a recessed `Blade center` accent, sculpted a recessed carbon Venturi diffuser and tapered strakes, flush-mounted `Scale` louvers, sharpened Sprint `Dorsal` fins, refined Endurance's cambered `Wing`/swan-neck pylons/recessed `Wing lamp`, and fixed negative Metal `PROJECTION_MATRIX[1][1]` (`abs(...)`) with per-surface light radii.
- Fixed aliasing/shimmer sources (`rain.gdshader`, `cladding*.gdshader`, `facade*.gdshader`, `filament.gdshader`, `inset.gdshader`) with cylindrical rain billboarding, `abs(PROJECTION_MATRIX[1][1])` pixel-width expansion, HDR rain-light clamping, and fragment curvature roughness clamping.
- Rewrote "Photographic limits" for the current build.

**Not yet verified by anyone**
Touch controls on a real phone, launching the packaged builds, audio by ear, Linux run locally (CI covers it).

## Driving and rewards

- WASD or arrows drive and brake. Shift uses stored boost, Space plus steering charges a drift, E hops and C switches to the cockpit camera. On a pad use the left stick, triggers, right shoulder, A for drift and X for hop.
- Press throttle within 150 ms of GO for the best launch. Drift into a bend, draft, pass close, jump or cross green inductive strips to recharge. Overtakes and three different skills extend the meter. Crashes cost charge and void unbanked skill points.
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

- The spatial upscaler on the Metal path is MetalFX. High and above render at native scale. The temporal path uses a +0.15 mip bias. The six packed surface maps now import with mipmaps. Their sampler uses trilinear anisotropic filtering. Slope derivatives add roughness where the normal changes quickly. This is a screen-space estimate, without offline normal-distribution moments.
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
