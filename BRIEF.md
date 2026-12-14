# STRATA 2062 — AAA pass (brief for gpt-6.3-astra)

Read HANDOFF.md and every .gd/.gdshader first. Godot 4.8 Forward+, Metal, Apple M5, fully procedural (no authored textures), Blender available (`tools/car.py` builds `car.glb`). You own this directory. Use cheap subagents for HUD/audio/gameplay; do city models, shaders, lighting and the car yourself. Keep HANDOFF.md current as you go so another agent can resume.

Goal: it must look and feel like a AAA futuristic racer. Every ~10 seconds of driving should reveal something that makes the player say "wow". Current state (reviewed from captures): pleasant but generic — daytime boxy glass towers, noisy pixelated road grain, no landmark set-pieces, thin sine-wave audio, no music, no reward loop, car reads as a 2020s supercar with a boxy tail.

Hard constraints
- `godot --path . -- --demo --verify` must still finish the race and exit 0; `--capture` must still write frames. Look at your captures and iterate until they are genuinely impressive — do not stop at "it runs".
- Balanced tier ≥ 50 FPS at 1280×720 on the M5; keep the 3 quality tiers and auto-scaling. Use MultiMesh, visibility ranges, shader animation (not per-node scripts) for anything numerous.
- No shader compile errors, no script errors in the log.
- No downloads. Music and SFX are generated procedurally (in-engine synthesis, or rendered offline to .wav/.ogg by a script in tools/).

## 1. Pending asks (do these first, they were already requested)
- Audio: replace the sine engine with a layered EV/futuristic powertrain — 2–3 detuned motor-whine oscillators pitch-mapped to speed, inverter harmonic, filtered-noise wind + road layers rising with speed, boost surge, drift scrub, impact thumps, doppler whoosh when passing rivals/gantries/trains, low-pass + reverb inside tunnels, countdown beeps, finish stinger. Separate buses (Engine/SFX/Music) with a limiter.
- Music: an original futuristic synthwave/techno score, generated. Intensity layers that react to race state (grid → racing → boost/final sector → results). Loop cleanly. M toggles music.
- Global illumination / photorealism scaled to hardware (see 3).
- Distinct city tiers as the road climbs; varied terrain; the road must pass *through* clearly futuristic structures.

## 2. City — go insane on futurism (2062–2075, extrapolated from real proposals)
Three visually distinct strata with their own palette, fog and density, and a dramatic transition between each:
- Lower: wet neon undercity canyon — stacked highways, megablocks, steam, holographic signage, dense layered air-traffic light streams above and below the road.
- Mid: transit/industry tier — maglev pacing you on a parallel guideway then diverging, fusion-plant torus with pulsing plasma, carbon-capture fan wall of huge rotors with mist, vertical-farm towers of magenta-glowing slabs, vertiports with eVTOLs lifting on light columns.
- Upper: above-the-clouds sky city — kilometre towers with spiralling light bands, skybridge lattices, garden terraces, cloud deck below, orbital ring arc and space-elevator tether with crawling climber lights in the sky.

Set-pieces (build as many as performance allows, spaced along the 5.2 km so there is always one in view):
1. Space-elevator tether, horizon to zenith, climber lights.
2. Building-sized translucent holographic figure/creature that turns to track the car; holographic whale/koi swimming between towers across the road.
3. Track threading through a skyscraper atrium, floors strobing past.
4. Orbital ring across the sky with moving lights; launch-loop/mass-driver firing a streak skyward at intervals.
5. Mirrored kilometre-long wall megastructure reflecting the scene.
6. Boost-gate ring tunnels that light sequentially ahead of the car.
7. Transparent/glass road section over a bottomless stacked-city canyon.
8. Drone swarm forming arrows/logos then scattering as you pass.
9. Kinetic facade that ripples in a wave following the car (instanced panels driven by car position uniform).
10. Weather-dome edge: drive through a shimmering curtain from rain into clear air.
Also: replace uniform box towers with varied silhouettes (tapered, twisted, bridged pairs, cantilevers, arcology pyramids, crowns/spires), animated holographic billboards, flying traffic, near-field roadside rhythm (pylons, gantries, lights strobing over the car body) for sense of speed.
Time of day: move to blue-hour/night with a burning horizon so emissives carry the scene; consider a brief lighting shift per stratum.

## 3. Photorealism of the driving experience
Researched against Godot 4.4–4.8 release notes and docs (verify property names against the 4.8 class reference before relying on them; profile on the M5 — no published Apple GPU costs exist).
- Tonemap: `tonemap_mode` AgX with `tonemap_agx_white` / `tonemap_agx_contrast` (~1.25) tuned; dark albedos, HDR emissives well above 1; glow Screen blend (4.6+ blends before tonemapping), wide levels, `glow_hdr_threshold` ~1.0, procedural lens-dirt `glow_map`; colour grade via a code-generated `adjustment_color_correction` LUT (teal shadows / warm highlights).
- GI: HDDAGI has not shipped and hardware ray tracing is not usable on Metal — do not chase them. SDFGI ignores dynamic emissives and gets costlier with fast camera motion: drop it as the Ultra headline (optional, ≤4 cascades, only if it measurably helps). LightmapGI is editor-only. Use instead: box-projected ReflectionProbes (update Once, overlapping, placed per block/along the track; raise `reflection_atlas/reflection_count`) as ambient + reflection source, SSAO with 4.8 multi-bounce occlusion, 4.8 screen-space contact shadows on the directional light, SSIL on Ultra (lower `ssil_normal_rejection` for emissive scenes). Try VoxelGI on a hero set-piece only if runtime baking works.
- Reflections: 4.6 SSR rewrite — half-res on Balanced (~32 steps), full-res on Ultra (~64); opaque surfaces only, probes as fallback.
- Road: remove the blocky grain. Wet asphalt — puddle mask from two world-XZ noise octaves driving roughness toward ~0.05, darker wet albedo, fine normal detail, elongated neon reflections; keep hash-noise domains cell-local so they don't break at large coordinates.
- Fog: volumetric fog on Balanced/Ultra with per-light `light_volumetric_fog_energy` on hero lights, FogVolumes for steam/cloud deck, depth fog with `fog_aerial_perspective` for distance; lower temporal reprojection if it ghosts at speed.
- Upscaling/AA: MetalFX (`scaling_3d/mode` 3 spatial on Performance, 4 temporal on Balanced/Ultra) plus SMAA; thicken or distance-fade thin emissive lines so they don't shimmer.
- Car paint: 4.7 energy-conserving clearcoat (`CLEARCOAT` 1.0, `CLEARCOAT_ROUGHNESS` ~0.02, metallic ~0.8) + procedural Voronoi flake + fresnel pearlescent shift.
- Facades: interior-mapping (ray-box per fragment) fake rooms with per-cell hash emission instead of flat lit windows; fresnel + scanline hologram shaders.
- New 4.7/4.8 nodes: `Trail3D` for light trails, `AreaLight3D` for 1–2 hero signs on Ultra only (expensive).
- Lights: stay under the 512 clustered-element limit; use `distance_fade_*` on positional lights; emissive + SSIL/probes rather than real lights for most neon.
- Performance: chunk MultiMeshes by city block (culling is all-or-nothing per MultiMesh), visibility ranges, scripted `BoxOccluder3D` per large tower; pre-warm every material/feature combination behind the load/grid intro to avoid pipeline-compile stutter.
- Motion blur is not built in (PR still open): write a speed-masked radial blur or your own CompositorEffect — no addon downloads.
- Camera: spring-damped chase lag, FOV ramp ~62→88 with speed, pull back and drop under boost, look-into-corner yaw, speed-scaled noise shake, impact kicks. Add a cockpit/bonnet view (C toggles) with AR-windscreen HUD.
- Post: speed-masked radial blur, chromatic aberration + vignette ramping only under boost, lens dirt/flare on bright lights, rain streaks on lens in the wet stratum. DoF only on the grid intro and results.
- Particles: tyre spray on wet road, sparks on barrier scrapes, heat haze behind the car, plasma trails, speed lines.
- Grid intro flyover camera and a slow-mo finish.

## 4. Car — a 2062 hypercar (logical continuation of today's trend)
Trend line: Rimac Nevera / Yangwang U9 (quad motor, 1200 V, active jumping suspension) → McMurtry Spéirling fan suction → Lotus Evija see-through venturi tunnels → BMW i Vision Dee e-ink skin → steer-by-wire, airless tyres.
Spec to express in looks *and* handling:
- 4 in-wheel motors, 3.2 MW, 4.5 MW supercapacitor overboost; 950 kg; 0–100 in ~1 s; top speed ~640 km/h (raise max speed, acceleration and track/AI pacing accordingly; keep it controllable — widen FOV/camera rather than making it twitchy).
- Fan suction + venturi tunnels + plasma flow control: visible fans/glowing skirts, violet plasma edge glow at speed, far higher cornering grip; an electro-adhesion section where the track banks to vertical/wall or loops.
- Morphing body: scale flaps that ripple under braking, long-tail extending at high speed, active ride that leans into corners and can hop; four-wheel steer; airless mesh tyres with glowing spokes.
- E-ink/electroluminescent skin that shifts with speed/boost/damage; full-width light signatures that project onto the road and leave light trails; full glass canopy.
Rebuild `tools/car.py` → `car.glb` with a far sleeker, lower, more sculpted form (no boxy tail), then `godot --headless --import`. Rivals get distinct liveries/light signatures.

## 5. Reward loop (researched; tuning values are starting points — playtest and adjust)
Priority order. The first block carries the loop; build it before anything else in this section.

Retry loop (Trackmania model)
- Instant restart: one button (R), < 0.5 s, no confirmation, countdown ≤ 1.5 s on retries.
- Personal-best ghost car on track every retry (10 Hz transforms saved to user://, per seed); if no PB, ghost the fastest rival.
- ~10 checkpoints (~500 m): flash delta vs PB, green/red, to 0.01 s.
- Medals per seed from a reference time T (headless top-AI/demo run): Author T, Gold 1.07T, Silver 1.2T, Bronze 1.5T — tighten if too loose.
- Results screen in ≤ 3 s, skippable: time count-up, medal stamp, then exactly one next-goal line with the margin ("Gold is 0.42 s away"). Restart is the default button.

Boost economy (Burnout / Mario Kart / Ridge Racer model) — replace passive regen as the main source
- Boost usable immediately; fed by risk: near miss (< 1.5 m to rival/barrier) +8%, drift +10%/s, slipstream +12%/s, airtime +10%/s; barrier hit −25%. Keep only a slow passive trickle.
- Three-tier drift mini-turbo: charge 0.9 / 1.9 / 3.0 s with a spark/plasma colour change and distinct sound per tier; release gives 0.6 / 1.7 / 2.6 s at +15% speed; charges faster when steering into the turn.
- Extendable bar: start with 1 segment, a clean overtake or 3-skill combo adds one (max 3), a crash removes one.
- Burnout chain: drain a full segment without lifting and, if refilled by risk meanwhile, chain ×2, ×3 with rising audio pitch.
- Slipstream: 1 s within ~12 m behind a rival in a ±15° cone → visible streaks, then a 1.5 s +10% slingshot.
- Rocket start: throttle within 0.15 s of GO = 1.5 s boost, within 0.35 s = 0.7 s, early = 0.5 s stall.
- Boost/recharge strips laid on the ideal racing line through set-pieces (in-road inductive charging fiction).

Skill chain (Forza Horizon model)
- Named skills (Drift, Near Miss, Slipstream, Air, Clean Sector, Overtake) plus combos (drift + near miss = "Lucky Escape", draft then pass = "Slingshot"). Chain window 3 s; multiplier = distinct skill types, cap ×5; a crash voids the chain. Scale-punch HUD popups, stingers rising in pitch, score banked into the results screen.

AI (Pure / Drivatar model, no speed rubber-banding)
- Each rival has a target gap to the player: 1 held at ±0 m, 2 starting +60 m drifting to 0 by 80% distance, 2 at −40 m. Correct proportionally via grip/line/torque (cap ±8%), never implausible top speed; fade the correction to zero over the last 20% so the finish is honest.
- One named nemesis: after 2 contacts that rival defends/lunges harder at you, flagged on the HUD with a gap readout.
- After 2 straight wins by > 3 s, offer "Raise rival level? +10% credits" (6 levels; never auto-raise).

Session and meta (keep small; cut from the bottom if short on time)
- Stars: 1–3 for 3rd/2nd/1st plus a 4th for one bonus objective per seed (no barrier hits, or a top-speed target).
- Credits: 100 base, +50 per star, +100 for a new PB, × rival-level bonus. Heat streak: each consecutive podium adds +0.5× (cap 3×); bank from the results screen; finishing 4th or worse pays 1× and resets.
- Daily seed = hash of local date, unlimited attempts, best kept. N still rolls a random seed.
- 8 deterministic cosmetic unlocks (liveries, light-trail colours) priced 500–8,000 credits; first affordable after race 1; pre-fill the first progress bar ~20%. No random boxes, no expiry.
- One JSON save in user:// (credits, rival level, unlocks, per-seed PB/medal/stars/ghost).

Feel
- Input-to-feedback < 100 ms; FOV +10–15° under boost eased over 0.2 s; 0.1 s shake on boost fire; controller rumble on kerbs/boost/impacts; slow-mo photo finish.

## Done means
All of section 1, the three strata plus at least 7 set-pieces, the wet road/post/camera pass, the rebuilt car with upgraded performance, and the reward loop are in; the verify run passes; captures from each stratum look AAA; HANDOFF.md documents controls, structure, performance numbers and anything left undone.
