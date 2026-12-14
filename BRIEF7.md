# STRATA 2062 — city iteration 2 (brief for gpt-6.3-astra)

Read HANDOFF.md (including "Photographic limits") and look at every image in captures/ first. All earlier constraints apply (no downloads, `--demo --verify` exits 0 on 5 seeds, Balanced ≥ 50 FPS at 1280×720 on the M5 — currently ~92, Linux headless import + demo run pass, keep export preset names/paths, do not run git commands, no web target). Regenerate README screenshots from the native build (1080p High) when visuals change; keep the filenames README.md uses.

The last pass improved aliasing and density. Reviewer findings on the new 1080p captures — fix these first:

## 1. Residual aliasing and image defects
- Strong moiré on the large curved panelled structure at the right of captures/skyline.png (concentric interference bands), and on fine lattice/mesh surfaces (orbital ring band, fence-like panels). Fix at the shader level: fade the pattern to its mean with distance/derivative, never rely on post AA for sub-pixel periodic patterns. Audit every shader with a repeating pattern the same way.
- Road surface shows speckled specular noise in the headlight pool (skyline.png centre-left). Filter it (roughness from normal variance, mip-biased detail normals, clamp sparkle).
- Round lamp glows are blown-out white blobs that occlude signage (the "02 ORBIT" board in skyline.png is unreadable behind two lamps; undercity.png has strings of white dots). Give lamps a proper HDR falloff with a small core, coloured halo, and no clipping; never place lamps in front of signs from the driving line.
- Railings, lit strips and LOD transitions still shimmer/pop at speed (your own note). Finish the job: min-width expansion on every thin emissive, dithered LOD cross-fades everywhere.
- Rain streaks are sparse hard vertical lines; make rain a proper layered particle/streak system with depth, motion-blurred streaks, splashes and windscreen droplets in cockpit view.
- Temporal ghosting check: inspect rival cars and the player car edges in motion captures; fix trails if present.
- Run a full-race capture sweep (one frame every 250 m) at 1080p High, review all of them at 300%, and fix every frame that shows stair-stepping, shimmer, moiré, a blown-out region, or is mostly empty/black.

## 2. Close the "Photographic limits" you listed
- Facades: break the visible repetition of bays (per-tower variation in bay rhythm, materials, floor heights, lit-window patterns, signage, damage/grime), make interiors read as rooms at mid distance, and give distant glazing believable reflections of the sky and neighbouring neon.
- Sky and atmosphere: volumetric-looking layered clouds lit from below by the city, stars and a moon, light pollution glow, aerial perspective; the orbital ring and elevator should be geometry with real lighting, not a flat sky effect.
- Road reflections and exposure: tune toward night photography — deep blacks with detail, restrained bloom, crisp mirror-like puddles reflecting signs and tail lights, wet sheen streaks; per-stratum exposure so nothing is muddy or blown out.
- Holograms: real apparent volume (layered shells, internal particles, light cast onto nearby buildings and the road).
- Foliage: denser, softer tree canopies and hanging gardens with wind animation and translucency rather than blobby clusters.

## 3. More richness and life (continue)
- Street level: shopfronts, kiosks, market stalls, vending, parked and moving ground vehicles, pedestrians behind barriers, pipes, cables, vents, signage clutter in the undercity; plazas, fountains, sculpture and promenades in the sky city.
- Mid layer: more crossing bridges, transit tubes with visible pods moving inside, cargo lines, sky-lanes at several depths with varied craft types and correct head/tail light colours.
- Far layer: megastructure silhouettes, lit bridges, harbour/water with ships and reflections, distant storms, aircraft approach lines.
- Each stratum gets two new hero vistas designed for a screenshot: composed, layered, lit for contrast, with a clear subject.
- At least 5 more large drive-through/drive-by moments (e.g. through a waterfall curtain inside a garden tower, under a landing airship, along a harbour with a launching rocket barge, through a holographic concert crowd, across a kinetic bridge that assembles ahead of the car).
- Audio ambience to match every new element.

## Done means
The full-race 250 m capture sweep shows no aliasing, moiré, clipping or empty frames at 300% zoom; the listed photographic limits are visibly reduced; each stratum has two new hero vistas and the city is rich at street, mid and far layers; 5+ new drive-by moments; captures/ regenerated at 1080p and README.md updated with the best new frames; verify passes on 5 seeds; Balanced ≥ 50 FPS; HANDOFF.md updated with an honest remaining-gaps list.
