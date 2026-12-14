# STRATA 2062 — city iteration 3: asset and surface quality (brief for gpt-6.3-astra)

Read HANDOFF.md and look at every image in captures/ first. All earlier constraints apply (no downloads, `--demo --verify` exits 0 on 5 seeds, Balanced ≥ 50 FPS at 1280×720 on the M5 — currently ~80–95, Linux headless import + demo run pass, keep export preset names/paths, do not run git commands, no web target). Regenerate README screenshots from the native build (1080p High) when visuals change; keep the filenames README.md uses and swap in the best new frames.

The last pass fixed the moiré, lamp blobs and road speckle and added good new set-pieces (jellyfish, harbour bridge). But the "Photographic limits" section of HANDOFF.md is unchanged from the pass before — section 2 of BRIEF7 was largely not done. This pass is about the quality of individual assets and surfaces, which is now what holds the image back. Reviewer findings on the current 1080p captures:

## 1. Low-poly, faceted or blocky assets (rebuild in tools/*.py with Blender, smooth-shaded, bevelled, subdivided where needed, with LODs)
- Rival cars: in captures/harbour.png the yellow car is flat faceted polygons with a flat-colour body and a crude wheel; the blue one has stick-like wing struts. All car bodies need smooth continuous surfaces, proper panel gaps, glass canopies with interior, modelled wheels/tyres, light clusters, and the clearcoat-flake paint — at the same standard as the player car, which itself needs a detail pass on the rear (diffuser, fans, light bar) since it fills the centre of every frame.
- Trees and planting: blocky green cube clusters (harbour.png, undercity.png rooftops). Replace with proper canopies — branching structure, leaf cards or dense rounded foliage clumps with translucency, wind sway, soft self-shadowing; varied species; hanging gardens and climbers.
- People/crowds: coloured blocks along railings and in grandstands. Replace with low-poly but recognisably human figures (varied poses, clothing colours, simple idle/cheer animation via vertex shader), umbrellas in the rain district, groups rather than rows.
- Hologram jellyfish (captures/medusae.png): the bells are good; the tentacles are zig-zag polylines. Make them smooth flowing ribbons with undulating animation and falloff glow. Apply the same standard to every hologram.
- Flying craft and eVTOLs: check each type up close (undercity.png has rotor rings passing near the camera) — smooth hulls, visible cabins, navigation lights, rotor blur discs.
- Street furniture, railings, gantries, bridge cables: bevels and real cross-sections instead of flat strips; cables as thin cylinders with catenary sag, not flat bright bands.

## 2. Road and wet surfaces
- Puddles currently read as flat blotchy colour patches (medusae.png, undercity.png). They must look like water: sharp mirror reflections of signs, holograms, tail lights and the sky (SSR + probes + planar where it matters), darkened wet asphalt edges, ripples from rain, spray when driven through. Dry areas need visible aggregate texture, tyre-polished lanes, cracks, patched repairs, painted markings with wear and retroreflective glow in headlights.
- Rain is now thick diagonal white streaks over the whole frame — too heavy and too uniform. Make it subtle and depth-layered: fine, semi-transparent, lit only where it crosses light sources, denser in light cones, with splashes on the road and beads on the camera only in cockpit view. Intensity varies by district.

## 3. Facades, glass and sky (carried over from BRIEF7 section 2 — do it this time)
- Break visible bay repetition: per-tower variation in bay rhythm, floor heights, materials, lit-window patterns, curtains/blinds, signage, grime. Interiors should read as rooms at mid distance. Distant glazing reflects sky and neighbouring neon instead of a flat pattern.
- Sky: layered volumetric-looking clouds lit from below by the city, stars, moon, light-pollution glow, aerial perspective. Orbital ring and elevator as lit geometry.
- Exposure and grading tuned per stratum toward night photography: deep blacks with detail, restrained bloom, nothing flooded with one colour.
- Update the "Photographic limits" section of HANDOFF.md honestly at the end — it must reflect this pass.

## 4. Keep performance and stability
- FPS has dropped from ~120 to ~80–95 on Balanced over the last two passes. Profile, and recover headroom where it is cheap (instance counts off-screen, overdraw from translucent holograms/rain, shadow casters, shader cost) so Balanced stays ≥ 75 and High stays ≥ 60 at 1080p on the M5. Report per-preset FPS at 1080p.

## Done means
Every asset type listed in section 1 rebuilt and visible in new close-up captures (add captures/detail-*.png for cars, trees, people, craft, furniture); puddles and rain look like water; facade repetition and sky addressed with before/after captures; per-preset 1080p FPS reported and targets met; full-race 250 m sweep reviewed at 300% with no regressions in aliasing; captures/ and README.md refreshed; verify passes on 5 seeds; HANDOFF.md "Photographic limits" rewritten for the current state.
