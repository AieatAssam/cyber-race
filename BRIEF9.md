# STRATA 2062 — city iteration 4 (brief for gpt-6.3-astra)

Read HANDOFF.md and look at every image in captures/ first. All earlier constraints apply (no downloads, `--demo --verify` exits 0 on 5 seeds, Linux headless import + demo run pass, keep export preset names/paths, do not run git commands, no web target). Regenerate README screenshots from the native build (1080p High) when visuals change; keep README.md image references valid.

The last pass was a real step up: cars now have smooth bodies and paint (captures/detail-cars.png), puddles mirror the scene (captures/medusae.png), hologram tentacles flow. Reviewer findings on what is still weak:

## 1. Assets that are still not good enough
- Trees (captures/detail-trees.png): lumpy green blobs with stray spike triangles poking out and a wavy moiré-like texture. Rebuild: visible trunk and branching, canopy from many alpha-tested leaf cards or leaf clusters with normal variation, translucency/backlight, colour variation, wind sway, no stray spikes, no banded texture. Several species plus hanging planters and climbers. Check alpha-tested foliage under the AA settings (alpha-to-coverage / alpha antialiasing) so it does not shimmer.
- People (captures/detail-people.png): flat-shaded mitten-hand figures with dot eyes. Rebuild with better proportions, shaded clothing with folds/normal detail, hair, varied body shapes and outfits (coats, hoods, visors), 6+ poses, rim-lit by nearby neon. They are seen at speed from 10–40 m — optimise for that distance but they must not look like toys in the close-up.
- Car wheels and rear details (captures/detail-cars.png): the rim has a saw-tooth gear edge and the upright glowing rods on the rear look tacked on. Clean, purposeful design: aero wheel covers or fine spokes, tyre sidewalls with profile, integrated light bar, diffuser strakes. Check every rival variant.
- Puddle shapes: edges are hard, blocky noise blotches with visible stair-stepping. Use higher-frequency smooth masks following road camber and ruts, soft wet-to-dry transition, ripple rings from rain.
- Background buildings in close-up frames still show flat window grids (detail-cars.png right side). Continue per-tower variation and interior depth.

## 2. Preset performance is inconsistent
Reported 1080p averages: Low 93.9, Medium 45.3, High/Balanced 77.3, Ultra 19.2, Cinematic 6.5. Medium is slower than High, which is a bug — find and fix it. Presets must be monotonic: Low > Medium > High > Ultra. Targets on the M5 at 1080p: Low ≥ 110, Medium ≥ 90, High ≥ 70, Ultra ≥ 40. Cinematic is photo/replay only — label it as such in settings and keep it ≥ 20. Report the table again, measured three times each.

## 3. Aliasing re-check
New foliage, people, railings and rain are fresh sources of shimmer. Re-run the 250 m sweep on High, review at 300%, fix what shimmers, and write captures/aa-after.png from the current build.

## 4. One more layer of life
Now the assets hold up, use them: pedestrians walking on skybridges and plazas (not only standing), street vendors, queues at transit stops, maintenance drones working on facades, delivery craft landing on pads, traffic on cross-streets below and above. At least one such animated element visible in every 250 m sweep frame.

## Done means
New close-ups (captures/detail-trees.png, detail-people.png, detail-cars.png, detail-rear.png) show the rebuilt assets; puddle edges are smooth; preset table is monotonic and meets targets; sweep reviewed at 300% with no new shimmer; living-city elements in every sweep frame; captures/ and README.md refreshed; verify passes on 5 seeds; HANDOFF.md updated including an honest "Photographic limits" section.
