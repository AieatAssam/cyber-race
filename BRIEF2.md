# STRATA 2062 — second pass (brief for gpt-6.3-astra)

Read HANDOFF.md, BRIEF.md (still the spec — its constraints all apply: no downloads, verify run exits 0, Balanced ≥ 50 FPS at 1280×720 on the M5, keep HANDOFF.md current) and look at captures/*.png before starting. The first pass landed the systems. It currently runs at ~115 FPS on Balanced, so you have more than half the frame budget to spend on visuals. Spend it.

Independent review of the first-pass captures: it reads as a stylised neon arcade racer, not photoreal AAA. Fix these, in priority order. Capture, look at your own frames critically, and iterate several rounds — compare against Forza Horizon / Gran Turismo 7 night screenshots in your head, not against the previous build.

## 1. Building and material realism (biggest gap)
- Towers are flat-shaded boxes with a simple lit-window grid. Give facades real depth: interior-mapped rooms (ray-box per fragment) with varied furnishings/light colours/blinds, mullions and spandrels with normal detail, balconies, setbacks, mechanical floors, rooftop plant, antenna farms, facade lighting washes, grime/rain streaks, and glass that actually reflects (probes + SSR) with fresnel.
- Vary silhouettes much more: tapered, twisted, bridged pairs, cantilevers, arcology pyramids, lattice crowns. No two neighbouring towers alike. Add mid-scale street furniture and structure near the road (gantries, pylons, signage, service pods, planted terraces) so there is detail at every distance.
- Road and barriers: finer asphalt micro-detail, lane paint with wear, expansion joints, drain grates, cat's-eyes, properly modelled barriers and kerbs rather than plain slabs; puddles that mirror the neon cleanly.
- Lighting: stronger light/dark contrast, visible volumetric shafts from hero lights, light pools on the road from gantries and signs, cars lit by passing lights (strobing), emissives that bloom without washing the frame white (the glass-deck capture is blown out — fix exposure there).
- Rival cars and the player car: check paint, glass and wheels read as real materials up close (one capture shows a rival as a flat lilac shape). Spinning fan blades, real cockpit interior for the C view, a proper stretch-free long-tail.
- Tone down the constant speed-line streaks and heavy chromatic aberration at cruise; reserve them for boost so the image stays clean and photographic the rest of the time.

## 2. Set-pieces must be huge and unmissable
- The hologram whale is a faint thin outline — make it building-sized, volumetric-looking, bright, animated (swimming, tail motion), crossing directly over the road, and add a second giant holographic figure that turns to watch the car.
- Build the omitted kilometre mirror wall megastructure.
- Space elevator and orbital ring must dominate the upper-stratum sky; add climber lights and periodic launch streaks.
- Add an electro-adhesion section: the track banks to vertical along a tower face (wall ride) and/or a loop or corkscrew, with the city seen sideways/upside-down.
- Add a big jump across a gap between towers with airtime scoring.
- Each set-piece gets its own lighting and audio moment (stinger, reverb change, music lift).
- Scale and place everything so one landmark is always large in frame; nothing should be a small shape in the distance.

## 3. Longer race
- Speed doubled, so the race dropped to 35 s. Extend the course to roughly 12–14 km (target a 75–100 s race) with more varied geometry: tighter and wider corners, steeper climbs and drops, the wall ride and jump above, tunnels, and clear breathing room between set-pieces. Rescale medals, checkpoints, AI pacing and stratum boundaries accordingly. Keep load time reasonable (chunk/stream city generation if needed).

## 4. Loose ends from the first pass
- Fix the 20 leaked audio ObjectDB instances at exit.
- Remove the cold-start and first-quality-switch hitch (pre-warm materials/pipelines behind the grid intro).
- Confirm the audio mix levels are sane (no clipping; music ducking under countdown and stingers).
- Fix scenery overlapping on procedural seeds; test at least 5 seeds with `--demo --verify`.

## Done means
Verify run passes on 5 seeds; Balanced ≥ 50 FPS; new captures from every stratum and every set-piece saved to captures/ (replace the old ones) and each one would pass as a screenshot from a modern AAA racer; HANDOFF.md updated with what changed, performance numbers and anything still not done.
