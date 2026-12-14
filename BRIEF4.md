# STRATA 2062 — fourth pass (brief for gpt-6.3-astra)

Read HANDOFF.md, README.md and the earlier briefs (BRIEF.md–BRIEF3.md; their constraints still apply: no downloaded assets, `--demo --verify` exits 0 on 5 seeds, Balanced ≥ 50 FPS at 1280×720 on the M5 — currently ~120, so spend the budget) and look at captures/ first. If resuming after an interruption, read HANDOFF.md's progress notes and continue; update HANDOFF.md after every milestone.

The project is now a public git repo with CI (.github/workflows): a headless verify run, and exports for Windows, Linux, macOS, Android and Web (export_presets.cfg). Do not break those: keep preset names and export paths, keep `godot --headless --import` and the headless demo run working on Linux. Do not run git commands; the orchestrator commits.

Work in this order. Capture, self-critique and iterate on each visual item.

## 1. Logo and branding (do first, it is quick)
- Use your image generation to create a striking STRATA 2062 logo: a bold emblem + wordmark that fits the neon blue-hour look (stratified city layers / ascending road motif). Produce a square app icon (1024 px, works at 48 px), a wide wordmark with transparent background, and a boot splash image.
- Remove every Godot logo: set `application/config/icon`, `application/boot_splash/image` (+ background colour, no Godot splash), macOS/Windows/Android/Web icons in export_presets.cfg (Android adaptive icon foreground/background, web favicon and a branded HTML loading screen with progress bar instead of the default Godot one). Use the wordmark on the in-game title/grid intro, results screen and at the top of README.md.

## 2. Touch controls (Android and mobile web)
- Shown automatically when a touchscreen is the active input (hide again when a key/gamepad is used); never on desktop without touch.
- Layout for landscape phones, thumb-reachable, multi-touch: left side steering (left/right pads or a slide zone with analogue response), right side accelerate + brake, plus boost, drift and hop buttons; small pause, restart and camera buttons at the top. Option for auto-accelerate and for tilt steering (accelerometer) in the settings menu. Semi-transparent, in the HUD's visual language, with pressed states and haptic feedback (`Input.vibrate_handheld`).
- All menus (pause, results, shop, settings, rival-level prompt) must be fully usable by touch: big tap targets, no keyboard-only paths. Force landscape orientation on Android; handle notches/safe areas; scale the HUD for small screens.
- Mobile gets its own quality tier that holds 30+ FPS on a mid-range phone (Mobile renderer on Android): lower resolution scale, reduced instance counts and view distance, cheaper shaders.
- Implement input through one abstraction so keyboard, gamepad and touch feed the same actions.

## 3. Fidelity: the full AAA feature set, user-selectable
Add a proper graphics settings menu (reachable from pause and from the title screen, persisted in user://, usable by keyboard, gamepad and touch) with presets Low / Medium / High / Ultra / Cinematic plus individual options, and make each option real:
- Resolution scale and upscaler (MetalFX/FSR where available), anti-aliasing mode, V-sync, FPS cap, FOV, HDR output where supported.
- Shadows: quality, distance, soft shadows (PCSS) on the key light, contact shadows, shadowed hero lights near the road (gantry lights casting moving car shadows).
- Volumetrics: volumetric fog quality, per-light shafts from signs and searchlights, FogVolume steam vents, cloud deck you actually drive through, ground mist in the undercity, rain volumes.
- Surface detail: real normal/bump, roughness, AO and height maps on every near-road material — bake them procedurally (Blender bakes in tools/, or generated in-engine and cached) for asphalt, concrete, metal panels, carbon, glass smudges, facade cladding; parallax/height mapping on road and barriers; detail normals up close; decals for tyre marks, oil, road markings wear, puddles.
- Reflections: SSR quality, reflection-probe density, planar reflections for big puddles/mirror, screen-space refraction for glass and heat haze.
- GI/AO: SSAO, SSIL, optional SDFGI/VoxelGI on Ultra/Cinematic.
- Post: bloom, motion blur (your own implementation), depth of field (intro/photo), lens flares, film grain, chromatic aberration, colour-grade selection, auto-exposure.
- Particles and weather: rain with splashes and wind, lightning storms lighting the clouds, spray, sparks, embers, dust; wet/dry road transition.
- World: view distance, crowd/traffic density, city animation level.
- A photo mode (pause, free camera, DoF/exposure/FOV controls, hide HUD, save PNG).
Cinematic may drop below 60 FPS; the others must hold their targets. Show an FPS/frametime readout option.

## 4. A living city — things must be happening everywhere
The city currently reads as a static backdrop. Make it busy at every distance, driven cheaply (shader/MultiMesh/particle animation, a few scripted hero events triggered by race distance):
- Traffic: dense layered air-traffic lanes of varied vehicles with head/tail lights that bank through turns; ground traffic on parallel and crossing highways below and beside the track; maglevs arriving and departing stations; cargo haulers; emergency vehicles with flashing lights weaving past.
- Sky: eVTOLs lifting off and landing at vertiports as you pass; airships with animated ad screens; delivery-drone swarms threading between towers; news camera drones that pace and film the race; orbital launches rising on pillars of fire at intervals; space-elevator climbers; aircraft contrails.
- People and life: crowds on skybridges, terraces and grandstands (instanced, animated, cheering with audio as the pack passes), lit interiors with moving silhouettes, lifts sliding up tower faces, window lights switching on and off, rooftop parties with lasers, fireworks at the finish.
- Industry and motion: construction cranes and robot arms assembling a tower, cargo containers moving on gantries, rotating radar dishes and wind turbines, fusion-plant pulses, waterfalls and fountains from garden terraces, steam vents.
- Media: huge animated billboards and holographic adverts that cycle content, tickers showing the live race order, holograms that react to the car (turn, wave, shatter as you drive through), searchlights sweeping the sky.
- Timed hero events on the route (at least 8 new ones): e.g. a maglev that leaps across the gap beside you mid-jump, a drone light show forming the race logo, an airship passing close overhead, a launch going off as you crest a hill, a storm cell you drive through with lightning, a flock of holographic birds bursting from a tower, a stadium bowl the track cuts through with a roaring crowd, a collapsing/reassembling kinetic bridge.
- Audio for all of it: positional ambience (crowds, traffic hum, announcers, sirens, wind at altitude), doppler on passing craft.
- Even richer environments: more architectural variety and density, parks and water features, layered city levels visible below through gaps, distinct sub-districts within each stratum.

## 5. Gameplay options for a high-end experience
- Title/main menu with: Race, Time Trial (ghost only), Daily, Career ladder, Garage (liveries), Settings, Photo mode.
- Difficulty and assists (steering assist, auto-brake, racing line overlay), camera options, audio sliders, control remapping, accessibility (reduced motion/flash, colour-blind-safe HUD palette, subtitles for announcer lines).
- Replay of the finished race with cinematic cameras.

## Done means
Logo in place everywhere with no Godot branding; touch controls and touch-usable menus working (test with emulated touch); settings menu with every listed option functional; the city visibly alive in every capture; at least 8 new hero events; verify passes on 5 seeds on desktop; Linux headless import + demo run still pass; captures/ refreshed (include the settings menu, touch layout, photo mode and each new hero event); README.md updated (logo, features, controls incl. touch); HANDOFF.md updated with structure, performance per preset and honest remaining gaps.
