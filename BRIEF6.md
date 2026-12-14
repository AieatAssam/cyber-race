# STRATA 2062 — anti-aliasing and city richness (brief for gpt-6.3-astra)

Read HANDOFF.md and look critically at every image in captures/ first. Earlier constraints apply (no downloads, `--demo --verify` exits 0 on 5 seeds, Linux headless import + demo run pass, Balanced ≥ 50 FPS at 1280×720 on the M5 — you have ~2x headroom, keep export preset names/paths, do not run git commands, no web target). README screenshots must be regenerated from the native build whenever visuals change (standing rule in HANDOFF.md).

## 1. Aliasing — fix properly (do first)
The owner's verdict: current screenshots show a lot of aliasing artifacts. Visible in captures: stair-stepped building edges and barrier rails, crawling/shimmering window grids and facade lines, jagged thin neon strips and lane markings, moiré on distant glazing and the orbital ring lattice, pixelated cloud/hologram edges, hard-edged shadows. The High preset currently ships with AA "Off". Treat this as a rendering-quality bug across the whole pipeline:
- Geometry edges: no preset may ship with AA off. Choose and tune per preset from MSAA 3D (2x/4x), TAA, FSR2/MetalFX temporal at native or upscaled, and SMAA/FXAA as a final pass; verify what actually works together in Godot 4.8 on Metal and pick the best-looking stable combination (temporal + SMAA on High and above, at least SMAA or MSAA 2x on Low). Fix temporal ghosting on fast-moving cars/HUD-adjacent elements if temporal AA is used (motion vectors for custom shaders/MultiMesh animation, exclude what must be excluded).
- Shader aliasing: every procedural pattern must be analytically antialiased — replace `step()` with `smoothstep` over `fwidth()` for window grids, mullions, lane paint, panel lines, hologram scanlines, billboard pixels, lattice patterns; fade high-frequency detail to its average colour with distance (manual mip) so distant facades become smooth instead of sparkling.
- Thin emissives: neon strips, rails, wires, light trails — give them a minimum on-screen width (expand in the vertex shader) and fade intensity instead of dropping pixels; soften with a slight glow falloff.
- Specular aliasing: enable and tune the roughness limiter / specular AA (`rendering/anti_aliasing/screen_space_roughness_limiter`), clamp minimum roughness on distant glass and wet road sparkle, use Toksvig-style roughness from normal variance on baked normal maps.
- Textures: mipmaps + anisotropic filtering (16x on High+) on all baked surface maps, sensible LOD bias with temporal upscalers, no nearest filtering anywhere except deliberate pixel-art signage.
- Shadows: soft filtering quality, correct bias/normal bias to remove acne and peter-panning, stable cascades (no edge crawl while moving), higher-resolution atlas on High+.
- LOD/visibility transitions: dithered or alpha-hashed cross-fade with TAA so kit LODs and visibility ranges do not pop.
- Post: resolve order so bloom, DoF, motion blur and chromatic aberration operate on antialiased input; no ringing from sharpening; dither/deband gradients in the sky and fog.
- UI: HUD, touch controls and menu shapes drawn antialiased at any resolution.
- Capture pipeline: capture at 1920×1080 on the High preset (keep a 1280×720 Balanced FPS benchmark separately); zoom into your own captures at 300% and inspect edges before accepting a round. Add an AA comparison capture (same frame, old vs new).
- Settings menu: expose AA mode, MSAA level, temporal on/off, sharpening and anisotropy with sane per-preset defaults.

## 2. City richness and quality — keep raising the bar
After aliasing is clean, iterate on the city itself. Self-critique each stratum's captures against top-tier AAA city racers and night-city film stills, list the five weakest things, fix them, re-capture; do at least four rounds. Directions:
- Density and layering: the frame should be full at near, mid and far distance in every capture — street-level detail beside the road, a mid layer of bridges/tubes/platforms/traffic lanes, and a deep skyline with atmospheric depth. No empty dark voids, no bare flat ground.
- Architectural quality: more kit variety and landmark buildings from tools/kits.py, finer facade articulation, believable scale cues (doors, railings, vehicles, people), far better sky-city and upper-stratum architecture, richer undercity (markets, pipes, signage clutter, steam, hanging cables, puddles, shopfront light spill).
- Life: dense air and ground traffic visible in every shot, crowds, animated signage, working cranes, departing craft — the fourth pass made a start; make it unmistakable everywhere, not just at set-pieces.
- Light and atmosphere: motivated light sources everywhere (shopfronts, signs, vehicle lights, searchlights), coloured light pooling on wet surfaces, volumetric shafts, layered haze separating depth planes, distinct colour script per sub-district, a few high-contrast hero vistas per stratum.
- Nature and water: parks, tree canopies, green terraces, waterfalls, canals/reservoirs with reflections.
- More wow drive-bys: add at least 6 new large set-pieces or hero events, each unmissable and close to the road.
- Fix weak frames: any capture that is mostly black, flooded with one colour, blown out, or where the subject is small or hidden.

## Done means
No visible stair-stepping, shimmer or moiré at 300% zoom in any 1080p High capture; AA options in settings with no preset shipping AA off; city visibly denser, livelier and more varied in every stratum with 6+ new set-pieces; captures/ fully regenerated at 1080p and README.md images/text updated; verify passes on 5 seeds; Balanced benchmark still ≥ 50 FPS; HANDOFF.md updated with the AA configuration per preset, performance per preset, and an honest list of what still falls short of AAA.
