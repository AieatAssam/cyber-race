# STRATA 2062 — city iteration 5: honest high-end presets (brief for gpt-6.3-astra)

Read HANDOFF.md and BRIEF9.md first. All earlier constraints apply (no downloads, `--demo --verify` exits 0 on 5 seeds, keep export preset names/paths, no git commands at all, no web target, README screenshots regenerated from the native 1080p build with valid references).

The last pass met the FPS table by switching features off: in console.gd, GI, Contact shadows and SSIL are now 0 on every preset, SSAO and soft shadows only on Cinematic, MSAA off on Ultra, SSR cut by two steps, Upscaler forced to 0. Ultra and Cinematic are now barely different from High. That is not what was asked.

## 1. Presets must be a real quality ladder
- Low/Medium: cheap, as now. High (the default, "Balanced"): must look at least as good as before the last pass — compare against git-tracked captures from the previous pass and restore anything that visibly regressed (ambient occlusion, contact shadows, reflections).
- Ultra: everything High has plus SSAO, SSIL, contact shadows, soft shadows, full SSR, MSAA 2× or better, longer shadow and view range, full traffic. Target ≥ 45 FPS at 1080p on the M5.
- Cinematic (photo/replay): maximum everything, MSAA 4×, highest SSR and shadow quality, volumetric fog dense. Target ≥ 24 FPS.
- Hit targets by optimising cost (half-resolution effects, LODs, culling, instance budgets, shadow caster lists, cheaper shaders at distance, MetalFX/FSR upscaling where it helps) — not by turning the feature off. If a target truly cannot be met, keep the feature and report the real number.
- Add captures/preset-low.png, -medium, -high, -ultra, -cinematic from the same camera and frame so the ladder is visible; each step must be visibly richer.

## 2. Asset polish carried over
- People (captures/detail-people.png): much better, but all wear the same puffer coat with a wavy banded texture, and faces/hands are still doll-like. Vary outfits and silhouettes, remove the banding, add seated and walking poses.
- Trees (captures/detail-trees.png): leaf cards are good; leaves are large and flat-shaded. Smaller denser leaves, translucency, 3+ species, fuller canopy.
- Wet road (captures/undercity.png): the whole road is now a mirror. Bring back a mix — wet asphalt with rough reflections and distinct smooth-edged puddles.

## Done means
Preset captures show a visible ladder; High has no regression against the previous pass; Ultra and Cinematic have the listed features on, with honest three-run 1080p FPS reported; people, trees and road fixes visible in refreshed detail captures; verify passes on 5 seeds; captures/ and README.md refreshed; HANDOFF.md updated.
