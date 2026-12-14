# STRATA / 2062

Godot 4.8 stable, Forward+ and Metal. Run from this directory with `godot --path .`.
The default course is seed 2062. The 13 km sprint starts in the rainy undercity at 48 m, crosses into Aéroport at 4,300 m and Skyline at 8,700 m, then finishes at 756 m elevation.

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

- The near façades catch light on recessed windows and trim, but the repeating bays, projected furniture, bright train windows and simplified distant glazing are still visible. Foliage uses clusters of shaped meshes. At racing speed, detailed railings, lit strips and LOD transitions can shimmer or pop.
- Against the night photography of GT7 and Forza Horizon, the sky, road reflections and exposure still look stylised. Cloud depth comes from displaced noise. The orbital arc is a sky effect. The holograms approximate depth with translucent surfaces, animated bands and view-dependent colour.
- Reflections use static probes, screen-space information and one half-resolution mirror camera. The mirror can show scenery between the virtual eye and wall. The cockpit moves with the camera, and the rival variants share chassis components. Contact poses can show cosmetic clipping.
- The clearance script samples the driving corridor every two metres, covering 20 m of width from 0.38 to 2.62 m above the surface or assisted flight path. It uses imported LOD0 bounds and separate support proxies for open gantries, masts and the reactor. It excludes moving traffic and does not test every pair of off-road props.
- Grid warm-up cannot guarantee the same frame times with cold driver caches or manual Q changes. Physics uses track-relative adhesion and an assisted jump. Physical controller rumble and input latency remain unmeasured.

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
