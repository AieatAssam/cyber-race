extends Node3D
## Camera-space monocoque cockpit, butterfly yoke with 7 live LED shift/boost pips,
## and a shared 1024x512 MSAA4X SubViewport driving 4 curved holographic screens + yoke mini-readout.

const HOLO_SHADER := preload("res://holo_screen.gdshader")

class HoloCanvas extends Control:
	const WHITE := Color("f3fbff")
	const ICE := Color("77f5ff")
	const VOLT := Color("dcff41")
	const RED := Color("ff615b")
	const MINT := Color("6affbe")
	const AMBER := Color("ffa143")
	const SOFT := Color("c6d7e5")
	const TURBO := [Color("77f5ff"), Color("4aafff"), Color("ffa143"), Color("f47aff")]

	var race
	var body := SystemFont.new()
	var display := SystemFont.new()
	var telemetry: Dictionary = {}

	func _ready() -> void:
		size = Vector2(1024, 512)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		for f in [body, display]:
			f.font_names = PackedStringArray(["Avenir Next", "Helvetica Neue", "Arial"])
			f.font_weight = 800 if f == display else 600
			f.font_italic = f == display

	func _txt(text: String, pos: Vector2, px: int, color: Color = WHITE, align: int = HORIZONTAL_ALIGNMENT_LEFT, heavy: bool = false) -> void:
		var f := display if heavy else body
		var p := pos
		if align != HORIZONTAL_ALIGNMENT_LEFT:
			var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
			p.x -= w * (0.5 if align == HORIZONTAL_ALIGNMENT_CENTER else 1.0)
		draw_string_outline(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 3, Color(0.01, 0.04, 0.08, 0.72 * color.a))
		draw_string(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)

	func _slash(x: float, y: float, w: float, h: float, c: Color) -> void:
		if w < 0.5:
			return
		var dx := h * 0.34
		draw_colored_polygon(PackedVector2Array([
			Vector2(x + dx, y),
			Vector2(x + dx + w, y),
			Vector2(x + w, y + h),
			Vector2(x, y + h)
		]), c)

	func _frame(rect: Rect2, accent: Color = ICE) -> void:
		draw_rect(rect, Color(0.015, 0.11, 0.19, 0.18), true)
		draw_rect(rect, Color(accent, 0.22), false, 1.5)
		var l := 14.0
		var x0 := rect.position.x
		var y0 := rect.position.y
		var x1 := rect.end.x
		var y1 := rect.end.y
		for c in [
			[Vector2(x0, y0 + l), Vector2(x0, y0), Vector2(x0 + l, y0)],
			[Vector2(x1 - l, y0), Vector2(x1, y0), Vector2(x1, y0 + l)],
			[Vector2(x0, y1 - l), Vector2(x0, y1), Vector2(x0 + l, y1)],
			[Vector2(x1 - l, y1), Vector2(x1, y1), Vector2(x1, y1 - l)]
		]:
			draw_polyline(PackedVector2Array(c), Color(accent, 0.85), 2.5, true)

	func _draw() -> void:
		if race == null or race.track == null:
			return
		_draw_left_nav(Rect2(0, 0, 256, 384))
		_draw_center_core(Rect2(256, 0, 384, 384))
		_draw_right_aero(Rect2(640, 0, 256, 384))
		_draw_combiner(Rect2(256, 384, 512, 128))
		_draw_yoke_mini(Rect2(896, 0, 128, 128))

	func _draw_left_nav(r: Rect2) -> void:
		var inner := r.grow(-14.0)
		_frame(inner, ICE)
		_txt("NAV // INTEL", Vector2(r.position.x + 24, 38), 13, ICE, HORIZONTAL_ALIGNMENT_LEFT, true)
		_txt("P%02d" % race.place, Vector2(r.end.x - 50, 44), 26, VOLT, HORIZONTAL_ALIGNMENT_RIGHT, true)
		_txt("TR" if race.trial else "/06", Vector2(r.end.x - 24, 44), 13, SOFT, HORIZONTAL_ALIGNMENT_RIGHT)
		draw_line(Vector2(24, 52), Vector2(232, 52), Color(ICE, 0.25), 1.5)

		# Real-time track spline in heading frame
		var map_rect := Rect2(24, 60, 208, 196)
		draw_rect(map_rect, Color(0.01, 0.08, 0.14, 0.35), true)
		var origin := Vector2(map_rect.get_center().x, map_rect.end.y - 46.0)
		for rad in [46.0, 92.0]:
			draw_arc(origin, rad, 0.0, TAU, 36, Color(ICE, 0.12), 1.0, true)
		draw_line(Vector2(map_rect.position.x + 8, origin.y), Vector2(map_rect.end.x - 8, origin.y), Color(ICE, 0.10), 1.0)
		draw_line(Vector2(origin.x, map_rect.position.y + 8), Vector2(origin.x, map_rect.end.y - 8), Color(ICE, 0.10), 1.0)

		var road: Transform3D = race.track.frame(race.distance)
		var forward := -road.basis.z
		forward.y = 0.0
		forward = forward.normalized() if forward.length_squared() > 0.0001 else Vector3.FORWARD
		var right := forward.cross(Vector3.UP).normalized()

		var pts := PackedVector2Array()
		var extent := 180.0
		for i in range(-5, 32):
			var s: float = minf(race.track.length_m, race.distance + i * 8.0)
			var rel: Vector3 = race.track.frame(s).origin - road.origin
			var q := Vector2(rel.dot(right), -rel.dot(forward))
			pts.append(q)
			extent = maxf(extent, maxf(absf(q.x) * 1.45, -q.y * 0.95))
			if s >= race.track.length_m:
				break
		var scale_m := 136.0 / extent
		var mapped := PackedVector2Array()
		for p in pts:
			var sp := origin + p * scale_m
			sp.x = clampf(sp.x, map_rect.position.x + 8.0, map_rect.end.x - 8.0)
			sp.y = clampf(sp.y, map_rect.position.y + 8.0, map_rect.end.y - 8.0)
			mapped.append(sp)
		if mapped.size() >= 2:
			draw_polyline(mapped, Color(ICE, 0.25), 9.0, true)
			draw_polyline(mapped, Color(WHITE, 0.85), 3.2, true)

		if not race.trial:
			for i in race._ai_s.size():
				var gap_s: float = race._ai_s[i] - race.distance
				if gap_s < -40.0 or gap_s > 250.0:
					continue
				var rel: Vector3 = race.track.frame(race._ai_s[i]).origin - road.origin
				var rp := origin + Vector2(rel.dot(right) + race._ai_lane[i], -rel.dot(forward)) * scale_m
				if not map_rect.grow(-5.0).has_point(rp):
					continue
				if i == race.nemesis_index:
					var pulse_r := 8.5 + 2.5 * sin(race.elapsed * 8.0)
					draw_arc(rp, pulse_r, 0.0, TAU, 16, Color(RED, 0.85), 1.8, true)
				draw_circle(rp, 4.5, RED)

		var p_pos := origin + Vector2(race._lateral * scale_m, 0.0)
		p_pos.x = clampf(p_pos.x, map_rect.position.x + 12.0, map_rect.end.x - 12.0)
		draw_colored_polygon(PackedVector2Array([
			p_pos + Vector2(0, -9),
			p_pos + Vector2(7, 7),
			p_pos + Vector2(0, 4),
			p_pos + Vector2(-7, 7)
		]), VOLT)

		# Distance & split delta footer
		_txt("TO GO", Vector2(26, 282), 13, SOFT)
		_txt(race.controls.far(maxf(0.0, race.track.length_m - race.distance)), Vector2(230, 284), 17, WHITE, HORIZONTAL_ALIGNMENT_RIGHT, true)

		var prog := clampf(race.distance / race.track.length_m, 0.0, 1.0)
		_slash(26, 294, 202, 6, Color(ICE, 0.2))
		_slash(26, 294, 202 * prog, 6, VOLT)

		if race.split_timer > 0.0:
			var delta_txt: String = "%+.2f S" % race.split if race.pb > 0.0 else ("%05.2f S" % race.splits.back())
			var sc := (MINT if race.split <= 0.0 else RED) if race.pb > 0.0 else WHITE
			_txt("CP %02d  //  %s" % [race.checkpoint, delta_txt], Vector2(128, 326), 16, sc, HORIZONTAL_ALIGNMENT_CENTER, true)
		else:
			_txt("SECTOR %02d / %02d" % [mini(race.track.SECTORS, race.checkpoint + 1), race.track.SECTORS], Vector2(128, 326), 14, ICE, HORIZONTAL_ALIGNMENT_CENTER, true)

		if race.nemesis != "":
			_txt("RIVAL  %s  %+.0f %s" % [race.nemesis.to_upper(), race.gap * (1.0936 if race.controls.miles else 1.0), "YD" if race.controls.miles else "M"], Vector2(128, 350), 13, RED, HORIZONTAL_ALIGNMENT_CENTER, true)
		else:
			_txt("SEED %d" % race.track.course_seed, Vector2(128, 350), 13, SOFT, HORIZONTAL_ALIGNMENT_CENTER)

	func _draw_center_core(r: Rect2) -> void:
		var inner := r.grow(-14.0)
		_frame(inner, ICE if race.boosting else Color(0.35, 0.88, 1.0))
		var cx := r.get_center().x
		var tier: int = 2 if race.distance >= race.track.HIGH else (1 if race.distance >= race.track.MID else 0)
		var stratum: String = (["01 // UNDERCITY", "02 // AEROPORT", "03 // SKYLINE"] if race.track.stage == "city" else (["01 // TRANQUILITY", "02 // DUNE SEA", "03 // HIGHLANDS"] if race.track.stage == "moon" else (["01 // STORM WALL", "02 // THE DEEP", "03 // ABYSS"] if race.track.stage == "ocean" else (["01 // ICE", "02 // FOUNDRY", "03 // SUMMIT"] if race.track.stage == "hekla" else ["01 // OLD GROWTH", "02 // REWILD", "03 // ALPINE"]))))[tier]
		var alt_m := roundi(race.player.global_position.y) if race.player else 0
		_txt(stratum, Vector2(r.position.x + 26, 38), 14, VOLT, HORIZONTAL_ALIGNMENT_LEFT, true)
		_txt(race.controls.height(alt_m) + " ALT", Vector2(r.end.x - 26, 38), 14, SOFT, HORIZONTAL_ALIGNMENT_RIGHT)

		# Sweeping 3.2 MW / 4.5 MW arched power & speed plasma gauge (positioned high above yoke brow)
		var arc_c := Vector2(cx, 152)
		var arc_r := 104.0
		var a0 := deg_to_rad(145.0)
		var a1 := deg_to_rad(395.0)
		var speed_kmh: float = float(race.speed) * 3.6
		var frac := clampf(speed_kmh / 640.0, 0.0, 1.0)
		var active_col := ICE if race.boosting else WHITE

		draw_arc(arc_c, arc_r, a0, a1, 48, Color(ICE, 0.16), 11.0, true)
		for i in 25:
			var t := float(i) / 24.0
			var ang := lerpf(a0, a1, t)
			var dir := Vector2(cos(ang), sin(ang))
			var major := i % 4 == 0
			var r_in := arc_r - (14.0 if major else 9.0)
			var tick_c := (ICE if race.boosting else VOLT) if t <= frac else Color(ICE, 0.25)
			draw_line(arc_c + dir * r_in, arc_c + dir * (arc_r + 4.0), tick_c, 2.2 if major else 1.2, true)
		if frac > 0.005:
			var af := lerpf(a0, a1, frac)
			draw_arc(arc_c, arc_r, a0, af, 48, Color(active_col, 0.28), 16.0, true)
			draw_arc(arc_c, arc_r, a0, af, 48, ICE if race.boosting else VOLT, 7.5, true)
			var tip := arc_c + Vector2(cos(af), sin(af)) * arc_r
			draw_circle(tip, 5.5, WHITE)

		var mw := 4.5 if race.boosting else (0.4 + 2.8 * clampf(race.speed / 155.0, 0.0, 1.0))
		_txt("%.1f MW" % mw, Vector2(cx, 94), 15, ICE if race.boosting else MINT, HORIZONTAL_ALIGNMENT_CENTER, true)
		_txt("%03d" % race.controls.speed(race.speed), Vector2(cx, 166), 78, active_col, HORIZONTAL_ALIGNMENT_CENTER, true)
		_txt(race.controls.speed_unit(), Vector2(cx, 190), 14, SOFT, HORIZONTAL_ALIGNMENT_CENTER, true)

		# 3-Segment Boost Charge Bar
		var b_ratio := clampf(race.boost / maxf(1.0, float(race.segments)), 0.0, 1.0)
		var b_col := ICE if race.boosting else (VOLT if race.boost_ready else SOFT)
		var b_mode := "OVERBOOST" if race.boosting else ("SLINGSHOT" if race.sling > 0.0 else ("BOOST READY" if race.boost_ready else "CHARGING"))
		if race.wreck_timer > 0.: b_mode = "BOOST OFFLINE"
		elif race.boost_chain > 1:
			b_mode += "  ×%d" % race.boost_chain
		_txt(b_mode, Vector2(r.position.x + 32, 236), 15, b_col, HORIZONTAL_ALIGNMENT_LEFT, true)
		_txt("%03d%%" % roundi(b_ratio * 100.0), Vector2(r.end.x - 32, 236), 15, WHITE, HORIZONTAL_ALIGNMENT_RIGHT, true)

		var bar_x := r.position.x + 32.0
		var bar_w := r.size.x - 64.0
		var seg_w := bar_w / 3.0
		var b3 := b_ratio * 3.0
		for i in 3:
			var sx := bar_x + i * seg_w
			_slash(sx, 246, seg_w - 7.0, 12, Color(ICE, 0.18))
			var fill := clampf(b3 - float(i), 0.0, 1.0)
			if fill > 0.0:
				_slash(sx, 246, (seg_w - 7.0) * fill, 12, b_col)
		var min_bx: float = bar_x + seg_w * race.BOOST_MIN
		draw_line(Vector2(min_bx, 244), Vector2(min_bx, 260), Color(WHITE, 0.85), 2.0)

		# Live Drift Tier Charge Arc
		var d_col: Color = TURBO[race.drift_tier]
		var d_center := Vector2(cx, 356)
		var d_r := 82.0
		var da0 := deg_to_rad(212.0)
		var da1 := deg_to_rad(328.0)
		var d_prog := clampf(race.drift_charge / 3.0, 0.0, 1.0)
		draw_arc(d_center, d_r, da0, da1, 32, Color(ICE, 0.16), 7.0, true)
		if d_prog > 0.0:
			draw_arc(d_center, d_r, da0, lerpf(da0, da1, d_prog), 32, d_col, 7.0, true)
			_txt("DRIFT TIER %d" % race.drift_tier, Vector2(cx, 336), 15, d_col, HORIZONTAL_ALIGNMENT_CENTER, true)
		else:
			_txt("DRIFT STANDBY", Vector2(cx, 336), 13, SOFT, HORIZONTAL_ALIGNMENT_CENTER)

	func _draw_right_aero(r: Rect2) -> void:
		var inner := r.grow(-14.0)
		var airbrake: float = telemetry.get(&"airbrake", 0.0)
		var venting: float = telemetry.get(&"venting", 0.0)
		var thermal: float = telemetry.get(&"thermal", 0.25)
		var wing_l: float = telemetry.get(&"wing_l", 0.2)
		var wing_r: float = telemetry.get(&"wing_r", 0.2)
		var tail_ext: float = telemetry.get(&"tail_ext", 0.0)
		var side_flare: float = telemetry.get(&"side_flare", 0.0)
		var accel_g: float = telemetry.get(&"accel_g", 0.0)
		var lat_g: float = telemetry.get(&"lat_g", 0.0)

		var status_txt: String = race.aero_mode
		var status_col := MINT
		if airbrake > 0.25:
			status_col = RED
		elif race.boosting or race.wall_adhesion > 0.25:
			status_col = ICE
		elif race.drafting:
			status_col = VOLT
		elif venting > 0.25 or thermal > 0.72:
			status_col = AMBER

		_frame(inner, status_col if airbrake > 0.25 else ICE)
		_txt("AERO", Vector2(r.position.x + 24, 38), 13, ICE, HORIZONTAL_ALIGNMENT_LEFT, true)
		_txt(status_txt, Vector2(r.end.x - 24, 38), 13, status_col, HORIZONTAL_ALIGNMENT_RIGHT, true)
		draw_line(Vector2(r.position.x + 24, 48), Vector2(r.end.x - 24, 48), Color(ICE, 0.25), 1.5)

		# Live top-down vector wireframe silhouette of the hypercar
		var cx := r.get_center().x
		var cy := 134.0
		var hull := PackedVector2Array([
			Vector2(cx, cy - 64),
			Vector2(cx + 22, cy - 44),
			Vector2(cx + 30, cy - 12),
			Vector2(cx + 32, cy + 28),
			Vector2(cx + 24, cy + 54),
			Vector2(cx - 24, cy + 54),
			Vector2(cx - 32, cy + 28),
			Vector2(cx - 30, cy - 12),
			Vector2(cx - 22, cy - 44),
			Vector2(cx, cy - 64)
		])
		draw_colored_polygon(hull, Color(ICE, 0.10))
		draw_polyline(hull, Color(WHITE, 0.85), 2.0, true)
		# Canopy diamond & spine
		var canopy := PackedVector2Array([
			Vector2(cx, cy - 30), Vector2(cx + 12, cy - 4), Vector2(cx, cy + 24), Vector2(cx - 12, cy - 4), Vector2(cx, cy - 30)
		])
		draw_polyline(canopy, Color(ICE, 0.75), 1.6, true)

		# Rear long-tail extension schematic
		var tail_dy := tail_ext * 14.0
		var tail_pts := PackedVector2Array([
			Vector2(cx - 18, cy + 54), Vector2(cx - 14, cy + 62 + tail_dy),
			Vector2(cx + 14, cy + 62 + tail_dy), Vector2(cx + 18, cy + 54)
		])
		draw_polyline(tail_pts, VOLT if tail_ext > 0.35 else Color(ICE, 0.65), 2.2, true)

		# Active side flare skirts
		if side_flare > 0.1:
			var fc := Color(ICE if race.boosting else VOLT, clampf(side_flare, 0.25, 1.0))
			for s in [-1.0, 1.0]:
				draw_line(Vector2(cx + s * 35, cy - 8), Vector2(cx + s * 37, cy + 24), fc, 3.5, true)

		# Active left/right wing bars
		for pair in [[-1.0, wing_l, "L"], [1.0, wing_r, "R"]]:
			var s: float = pair[0]
			var wv: float = clampf(pair[1], 0.0, 1.0)
			var wc := RED if airbrake > 0.35 else ICE.lerp(VOLT, wv)
			var bx := cx + s * 48.0 - (6.0 if s < 0 else 0.0)
			draw_rect(Rect2(bx, cy + 16, 6.0, 38.0), Color(ICE, 0.18), true)
			draw_rect(Rect2(bx, cy + 54 - 38.0 * wv, 6.0, 38.0 * wv), wc, true)
			_txt(pair[2], Vector2(bx + 3.0, cy + 10), 11, SOFT, HORIZONTAL_ALIGNMENT_CENTER)

		# Airbrake & thermal core bars on engine deck
		if airbrake > 0.1:
			draw_rect(Rect2(cx - 20, cy + 44, 40, 6), Color(RED, clampf(airbrake, 0.3, 1.0)), true)
		var th_col := ICE.lerp(AMBER, clampf(thermal * 1.4, 0.0, 1.0)).lerp(RED, smoothstep(0.65, 1.0, thermal))
		draw_rect(Rect2(cx - 10, cy + 28, 7, 14), th_col, true)
		draw_rect(Rect2(cx + 3, cy + 28, 7, 14), th_col, true)

		# Lower aero readouts (left) + 2D G-force reticle (right)
		var fan_pct := clampi(roundi(20.0 + (race.speed / 178.0) * 75.0 + venting * 15.0), 0, 100)
		_txt("FAN RPM", Vector2(r.position.x + 24, 246), 12, SOFT)
		_txt("%03d%%" % fan_pct, Vector2(r.position.x + 24, 266), 17, ICE, HORIZONTAL_ALIGNMENT_LEFT, true)

		_txt("TAIL EXT", Vector2(r.position.x + 24, 290), 12, SOFT)
		_txt("%03d%%" % roundi(tail_ext * 100.0), Vector2(r.position.x + 24, 310), 17, VOLT if tail_ext > 0.35 else WHITE, HORIZONTAL_ALIGNMENT_LEFT, true)

		_txt("HULL", Vector2(r.position.x + 24, 334), 12, SOFT)
		var h_col := MINT if race.health >= 0.70 else (AMBER if race.health >= 0.35 else RED)
		_slash(r.position.x + 24, 342, 88, 7, Color(ICE, 0.16))
		_slash(r.position.x + 24, 342, 88 * clampf(race.health, 0.0, 1.0), 7, h_col)

		# 2D G-Force dot reticle
		var gc := Vector2(r.end.x - 66.0, 292.0)
		var gr := 36.0
		draw_arc(gc, gr, 0.0, TAU, 32, Color(ICE, 0.30), 1.5, true)
		draw_arc(gc, gr * 0.5, 0.0, TAU, 24, Color(ICE, 0.16), 1.0, true)
		draw_line(gc - Vector2(gr, 0), gc + Vector2(gr, 0), Color(ICE, 0.20), 1.0)
		draw_line(gc - Vector2(0, gr), gc + Vector2(0, gr), Color(ICE, 0.20), 1.0)
		var g_vec := Vector2(clampf(lat_g / 2.2, -1.0, 1.0), clampf(-accel_g / 2.2, -1.0, 1.0))
		if g_vec.length() > 1.0:
			g_vec = g_vec.normalized()
		var gp := gc + g_vec * (gr - 4.0)
		draw_line(gc, gp, Color(VOLT, 0.7), 2.0, true)
		draw_circle(gp, 5.0, VOLT)
		_txt("%.1fG" % Vector2(lat_g, accel_g).length(), Vector2(gc.x, 348), 13, WHITE, HORIZONTAL_ALIGNMENT_CENTER, true)

	func _draw_combiner(r: Rect2) -> void:
		# Transparent windshield HUD: zero background fill, center vanishing zone kept open.
		var cx := r.get_center().x
		var cy := r.get_center().y + 2.0
		var road: Transform3D = race.track.frame(race.distance)
		var fwd := -road.basis.z
		var hdg_deg := fposmod(rad_to_deg(atan2(fwd.x, -fwd.z)), 360.0)

		# Subtle compass / heading tape at top of combiner
		var tape_y := r.position.y + 16.0
		var px_per_deg := 2.4
		for step_deg in range(-45, 46, 15):
			var mark := fposmod(roundf((hdg_deg + step_deg) / 15.0) * 15.0, 360.0)
			var delta_deg := wrapf(mark - hdg_deg, -180.0, 180.0)
			var tx := cx + delta_deg * px_per_deg
			if tx < r.position.x + 86.0 or tx > r.end.x - 86.0:
				continue
			var major := int(mark) % 45 == 0
			draw_line(Vector2(tx, tape_y), Vector2(tx, tape_y + (8.0 if major else 5.0)), Color(ICE, 0.72 if major else 0.42), 1.6)
			if major:
				var card: String = {0: "N", 45: "NE", 90: "E", 135: "SE", 180: "S", 225: "SW", 270: "W", 315: "NW"}.get(int(mark), "%03d" % int(mark))
				_txt(card, Vector2(tx, tape_y - 2.0), 11, Color(ICE, 0.82), HORIZONTAL_ALIGNMENT_CENTER)
		draw_colored_polygon(PackedVector2Array([
			Vector2(cx - 4, tape_y + 11), Vector2(cx + 4, tape_y + 11), Vector2(cx, tape_y + 6)
		]), VOLT)

		# Artificial horizon / pitch-roll ladder (center +/- 82 px kept open!)
		var roll_ang: float = atan2(road.basis.x.y, road.basis.y.y) - float(race._steer) * 0.08
		var pitch_px := clampf(asin(clampf(road.basis.z.y, -0.9, 0.9)) * 90.0, -18.0, 18.0)
		var ca := cos(roll_ang)
		var sa := sin(roll_ang)
		var rot_pt := func(lx: float, ly: float) -> Vector2:
			return Vector2(cx + lx * ca - ly * sa, cy + pitch_px + lx * sa + ly * ca)

		for side in [-1.0, 1.0]:
			# Main horizon datum wing
			var h0: Vector2 = rot_pt.call(side * 86.0, 0.0)
			var h1: Vector2 = rot_pt.call(side * 158.0, 0.0)
			var h2: Vector2 = rot_pt.call(side * 158.0, 7.0)
			draw_polyline(PackedVector2Array([h0, h1, h2]), Color(ICE, 0.85), 2.2, true)
			# Pitch rungs at +-12 and +-24 px
			for rung_y in [-20.0, -10.0, 10.0, 20.0]:
				var r0: Vector2 = rot_pt.call(side * 102.0, rung_y)
				var r1: Vector2 = rot_pt.call(side * (132.0 if absf(rung_y) > 15.0 else 120.0), rung_y)
				draw_line(r0, r1, Color(ICE, 0.55), 1.5, true)

		# Active mode callout cleanly centered in lower combiner
		var callout := "STRATA  //  AR LINK"
		var c_col := Color(ICE, 0.82)
		if race.distance >= race.track.GAP_START and race.distance < race.track.GAP_END:
			callout = "AIRBORNE  //  %.2f S" % race.airtime
			c_col = ICE
		elif race.wall_adhesion > 0.05:
			callout = "WALL // %02d° MAG-LOCK" % roundi(race.wall_angle_deg)
			c_col = ICE
		elif race.braking:
			callout = "AIRBRAKE  //  ACTIVE"
			c_col = RED
		elif race.sling > 0.0:
			callout = "SLINGSHOT  //  ENGAGED"
			c_col = VOLT
		elif race.boosting:
			callout = "OVERBOOST  //  4.5 MW"
			c_col = ICE
		elif race.drafting:
			callout = "SLIPSTREAM  //  %02d%%" % roundi(100.0 * minf(1.0, race.draft_time))
			c_col = VOLT
		elif race.drift_charge > 0.0:
			callout = "DRIFT  //  TIER %d" % race.drift_tier
			c_col = TURBO[race.drift_tier]
		_txt(callout, Vector2(cx, r.end.y - 16.0), 15, c_col, HORIZONTAL_ALIGNMENT_CENTER, true)

	func _draw_yoke_mini(r: Rect2) -> void:
		_frame(r.grow(-8.0), ICE if race.boosting else Color(0.35, 0.88, 1.0))
		var cx := r.get_center().x
		var mode := "OVERBST" if race.boosting else ("AIRBRK" if race.braking else ("DRIFT" if race._drifting else "DRIVE"))
		var mc := ICE if race.boosting else (RED if race.braking else (VOLT if race._drifting else MINT))
		_txt(mode, Vector2(cx, 32), 12, mc, HORIZONTAL_ALIGNMENT_CENTER, true)
		_txt("%03d" % race.controls.speed(race.speed), Vector2(cx, 72), 34, WHITE, HORIZONTAL_ALIGNMENT_CENTER, true)
		var b_ratio := clampf(race.boost / maxf(1.0, float(race.segments)), 0.0, 1.0)
		_slash(20, 88, 88, 8, Color(ICE, 0.18))
		_slash(20, 88, 88 * b_ratio, 8, ICE if race.boosting else VOLT)

var cabin_root := Node3D.new()
var wheel := Node3D.new()
var sub_vp := SubViewport.new()
var holo_canvas := HoloCanvas.new()
var screen_mats: Array[ShaderMaterial] = []
var led_mats: Array[StandardMaterial3D] = []
var _prev_speed := 0.0
var _accel_g := 0.0
var _inertia := Vector3.ZERO

static func _car_float(car: Object, prop: StringName, fallback: float) -> float:
	if car == null:
		return fallback
	var v = car.get(prop)
	return float(v) if v != null else fallback

static func _make_curved_quad(w: float, h: float, curve_depth: float, segs: int = 16) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := w * 0.5
	var hh := h * 0.5
	for i in segs:
		var u0 := float(i) / float(segs)
		var u1 := float(i + 1) / float(segs)
		var n0 := u0 * 2.0 - 1.0
		var n1 := u1 * 2.0 - 1.0
		var x0 := n0 * hw
		var x1 := n1 * hw
		var z0 := curve_depth * n0 * n0
		var z1 := curve_depth * n1 * n1
		var p_tl := Vector3(x0, hh, z0)
		var p_tr := Vector3(x1, hh, z1)
		var p_bl := Vector3(x0, -hh, z0)
		var p_br := Vector3(x1, -hh, z1)
		st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p_tl)
		st.set_uv(Vector2(u1, 0.0)); st.add_vertex(p_tr)
		st.set_uv(Vector2(u1, 1.0)); st.add_vertex(p_br)
		st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p_tl)
		st.set_uv(Vector2(u1, 1.0)); st.add_vertex(p_br)
		st.set_uv(Vector2(u0, 1.0)); st.add_vertex(p_bl)
	st.generate_normals()
	return st.commit()

func _mount_screen(parent_node: Node3D, pos: Vector3, basis_rot: Basis, w: float, h: float, curve: float, uv_rect: Vector4, brightness: float, curve_alpha: float) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _make_curved_quad(w, h, curve, 16)
	mi.basis = basis_rot
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = HOLO_SHADER
	mat.set_shader_parameter("screen_tex", sub_vp.get_texture())
	mat.set_shader_parameter("uv_rect", uv_rect)
	mat.set_shader_parameter("brightness", brightness)
	mat.set_shader_parameter("tilt_glow", 0.0)
	mat.set_shader_parameter("curve_alpha", curve_alpha)
	mi.material_override = mat
	parent_node.add_child(mi)
	screen_mats.append(mat)

func _ready() -> void:
	add_child(cabin_root)
	var city = get_parent().get_parent().get_parent().get_node_or_null("City")
	cabin_root.add_child(wheel)
	wheel.position = Vector3(0.0, -0.356, -0.42)
	if city:
		for key in ["Cabin", "Yoke"]:
			if city.models.has(key):
				var n := MeshInstance3D.new()
				n.mesh = city.models[key]
				n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				(wheel if key == "Yoke" else cabin_root).add_child(n)

	# Shared 1024x512 MSAA4X SubViewport for all holographic panels + yoke mini-readout
	sub_vp.size = Vector2i(1024, 512)
	sub_vp.transparent_bg = true
	sub_vp.msaa_2d = SubViewport.MSAA_4X
	sub_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	sub_vp.add_child(holo_canvas)
	add_child(sub_vp)

	# Mount 4 curved holographic screens inside Cabin bezels + lower-windshield combiner
	var b_left := Basis.from_euler(Vector3(-0.20, 0.419, 0.0))
	_mount_screen(cabin_root, Vector3(-0.355, -0.388, -0.535) + b_left.z * 0.013, b_left, 0.220, 0.110, 0.007, Vector4(0.0, 0.0, 0.25, 0.75), 1.38, 1.0)

	var b_ctr := Basis.from_euler(Vector3(-0.18, 0.0, 0.0))
	_mount_screen(cabin_root, Vector3(0.0, -0.340, -0.588) + b_ctr.z * 0.013, b_ctr, 0.360, 0.120, 0.008, Vector4(0.25, 0.0, 0.375, 0.75), 1.44, 1.0)

	var b_right := Basis.from_euler(Vector3(-0.20, -0.419, 0.0))
	_mount_screen(cabin_root, Vector3(0.355, -0.388, -0.535) + b_right.z * 0.013, b_right, 0.220, 0.110, 0.007, Vector4(0.625, 0.0, 0.25, 0.75), 1.38, 1.0)

	var b_comb := Basis.from_euler(Vector3(-0.12, 0.0, 0.0))
	_mount_screen(cabin_root, Vector3(0.0, -0.205, -0.592), b_comb, 0.420, 0.088, 0.014, Vector4(0.25, 0.75, 0.50, 0.25), 1.35, 0.90)

	# Yoke center mini-screen readout
	_mount_screen(wheel, Vector3(0.0, -0.034, 0.0225), Basis.IDENTITY, 0.078, 0.036, 0.002, Vector4(0.875, 0.0, 0.125, 0.25), 1.35, 1.0)

	# 7 live LED boost/RPM pips along the top brow of Yoke
	var pip_mesh := BoxMesh.new()
	pip_mesh.size = Vector3(0.013, 0.0045, 0.003)
	for i in 7:
		var pip := MeshInstance3D.new()
		pip.mesh = pip_mesh
		pip.position = Vector3((i - 3) * 0.018, 0.015, 0.024)
		pip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var lm := StandardMaterial3D.new()
		lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lm.albedo_color = Color(0.05, 0.12, 0.16)
		pip.material_override = lm
		wheel.add_child(pip)
		led_mats.append(lm)

func _process(dt: float) -> void:
	var race = get_parent().get_parent()
	if race == null:
		return
	visible = race.bonnet and not race.finished
	sub_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if visible else SubViewport.UPDATE_DISABLED
	if not visible:
		return

	scale.y = tan(deg_to_rad(get_parent().fov * 0.5)) * 0.92
	wheel.rotation.z = -race._steer * 0.42

	var v_norm := clampf(race.speed / 178.0, 0.0, 1.0)
	if dt > 0.0001:
		var raw_g: float = (float(race.speed) - _prev_speed) / (dt * 9.81)
		_accel_g = lerpf(_accel_g, clampf(raw_g, -2.5, 2.5), 1.0 - exp(-dt * 10.0))
	_prev_speed = race.speed

	var p = race.player
	var raw_thermal := clampf((0.65 if race.boosting else 0.25) * v_norm + (0.20 if race._drifting else 0.0), 0.0, 1.0)
	var wing_l := _car_float(p, &"wing_l", clampf(0.15 + v_norm * 0.45 + maxf(0.0, -race._steer) * 0.4 + (0.4 if race.braking else 0.0), 0.0, 1.0))
	var wing_r := _car_float(p, &"wing_r", clampf(0.15 + v_norm * 0.45 + maxf(0.0, race._steer) * 0.4 + (0.4 if race.braking else 0.0), 0.0, 1.0))
	var airbrake := _car_float(p, &"airbrake", 1.0 if race.braking else 0.0)
	var tail_ext := _car_float(p, &"tail_ext", smoothstep(0.38, 1.0, v_norm))
	var side_flare := _car_float(p, &"side_flare", 1.0 if (race.boosting or race._drifting) else v_norm * 0.5)
	var thermal := _car_float(p, &"thermal", raw_thermal)
	var venting := _car_float(p, &"venting", 1.0 if (not race.boosting and raw_thermal > 0.55) else 0.0)
	var accel_g := _car_float(p, &"accel_g", _accel_g)
	var lat_g := _car_float(p, &"lat_g", clampf(race._steer * v_norm * 2.1, -2.5, 2.5))

	holo_canvas.race = race
	holo_canvas.telemetry = {
		&"wing_l": wing_l,
		&"wing_r": wing_r,
		&"airbrake": airbrake,
		&"tail_ext": tail_ext,
		&"side_flare": side_flare,
		&"thermal": thermal,
		&"venting": venting,
		&"accel_g": accel_g,
		&"lat_g": lat_g
	}
	holo_canvas.queue_redraw()

	# Subtle cockpit inertia offset under acceleration/braking/turning
	var motion_scale := 1.0 - float(race.controls.options.get("Reduced motion", 0))
	var target_inertia := Vector3(
		clampf(-lat_g * 0.006, -0.012, 0.012),
		clampf(-accel_g * 0.003, -0.008, 0.008),
		clampf(accel_g * 0.008, -0.014, 0.014)
	) * motion_scale
	_inertia = _inertia.lerp(target_inertia, 1.0 - exp(-maxf(dt, 0.016) * 10.0))
	cabin_root.position = _inertia

	# Tilt glow pulse on active boost / drift / airbrake
	var glow := 1.0 if race.boosting else (0.75 if race.braking else (0.55 if race.drift_charge > 0.0 else 0.0))
	for mat in screen_mats:
		mat.set_shader_parameter("tilt_glow", glow)

	# 7 live LED boost/RPM pips along top of Yoke
	if led_mats.size() == 7:
		var flash := 0.55 + 0.45 * sin(race.elapsed * 22.0)
		var active_pips := roundi(v_norm * 7.0)
		for i in 7:
			if race.braking:
				led_mats[i].albedo_color = Color(2.2, 0.25, 0.22) * flash
			elif race.boosting:
				led_mats[i].albedo_color = Color(0.32, 1.65, 2.1) * (0.7 + 0.3 * sin(race.elapsed * 26.0 - i * 0.6))
			elif race.boost_ready and (i == 0 or i == 6):
				led_mats[i].albedo_color = Color(0.28, 1.60, 1.95) * (0.65 + 0.35 * sin(race.elapsed * 9.0))
			elif i < active_pips:
				if i < 3:
					led_mats[i].albedo_color = Color(0.28, 1.35, 1.6)
				elif i < 5:
					led_mats[i].albedo_color = Color(1.2, 1.6, 0.25)
				else:
					led_mats[i].albedo_color = Color(1.9, 0.45, 0.22)
			else:
				led_mats[i].albedo_color = Color(0.05, 0.11, 0.15)
