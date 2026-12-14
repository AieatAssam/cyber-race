# STRATA 2062 — touch control redesign (brief for gpt-6.3-astra)

Read HANDOFF.md, controls.gd, console.gd, hud.gd and look at captures/touch.png and captures/mobile.png first. Earlier constraints apply (no downloads, `--demo --verify` exits 0, Linux headless import + demo run pass, keep export preset names/paths, do not run git commands; the web export was removed — Android is the touch target).

The owner's verdict on the current touch layout: "blocky nasty buttons". It is a grid of flat labelled rectangles (◀ ▶, BRAKE, GAS, HOP, DRIFT, BOOST, PAUSE/RESTART/CAMERA) that covers the scene and looks like a debug overlay. Replace it with touch controls that look and feel like a premium mobile racer (think Asphalt, GRID Autosport mobile, Real Racing) in STRATA's own neon HUD language.

## Design
- No rectangles and no text labels on driving controls. Circular / arc-shaped glass controls with thin luminous rims, soft inner glow, subtle blur-behind or dark translucent fill, and crisp vector icons drawn in code (`_draw`) or by shader — antialiased, resolution-independent.
- Steering (left thumb): default is a floating analogue control — touch anywhere in the left third, a steering arc/wheel appears under the thumb, horizontal drag gives proportional steering with a small dead zone, a visible indicator shows the current steer amount, releases recentre smoothly. Alternatives selectable in settings: fixed left/right arrow paddles (round, chevron icons), and tilt steering with on-screen horizon indicator and sensitivity slider.
- Right thumb cluster, ergonomically arranged on an arc around the thumb's resting point: a large accelerate pedal (shaped, not a box), a brake pedal beside/below it, and three smaller round action buttons fanned above — boost (lightning/flame icon, with the boost meter drawn as a radial ring around it, pulsing when a segment is full, colour shift on overboost), drift (drift icon, ring fills through the three mini-turbo charge tiers with their colours), hop (chevron-up icon). Auto-accelerate option makes the gas pedal disappear and enlarges the brake.
- Top corners: small round icon buttons for pause and camera only (restart moves into the pause menu). Nothing in the centre of the screen.
- Feedback: press animation (scale + glow + ripple), release ease-out, haptic tick on press and stronger pulse on boost/impact, disabled/empty states (boost ring dim when empty), controls fade to low opacity when untouched for a few seconds at speed and return instantly on touch.
- Layout: thumb-reachable on phones from 5.4" to tablets, respects safe areas/notches, scales with screen DPI, never overlaps the speed/boost HUD (move or restyle the HUD on mobile so it and the controls read as one design), left-handed mirror option, adjustable size and opacity sliders, and a "customise layout" screen where each control can be dragged and resized, saved to user://.
- Multi-touch correctness: each control tracks its own touch index; sliding off a button releases it, sliding between gas and brake transfers; no stuck inputs on focus loss.
- Touch-styled menus to match: pause, results, settings, garage and title use rounded cards, larger tap targets, swipe/scroll with inertia, sliders instead of cycle-on-tap where a value is continuous. Remove the boxy grid look from the settings and title menus on desktop too — same rounded, layered, glassy style with icons, so the whole UI is consistent.

## Verify
- Emulated-touch tests for steering proportionality, multi-touch, slide-off release, layout save/load, left-handed mirror.
- Capture, self-critique against screenshots of top mobile racers, iterate at least three rounds.

## Done means
New touch controls and restyled menus in place; captures/touch.png, captures/mobile.png, captures/settings.png, captures/title.png (and any other menu captures README.md embeds) regenerated from the native build, plus new captures of the steering alternatives and the customise-layout screen; README.md controls section and images updated; verify passes on 5 seeds; HANDOFF.md updated.
