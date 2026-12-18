extends Node3D
## Adaptive projector headlights. Any stage can turn them on with race.enable_headlights()
## (only the ocean does today) and drive `level` (0 off .. 1 full dark) every frame.
## Player: two shadowed spot beams that swivel into the corner ahead, soft haze cones with
## drifting motes, projected road graphics (racing-line chevrons, a curve arrow before sharp
## bends, a marker on the next boost pad, a bracket behind the car ahead) and a narrow
## tracking spot with a bracket on the most interesting thing ahead (rival, then whatever
## the stage offers in `targets`: [course s, world position] pairs). The beams dim while a
## rival sits in them. Rivals: one unshadowed spot and a faint cone, nothing else.
var race
var car: Node3D
var player := false
var quality := 1  # 0 low .. 2 high: beam shadows, motes, rival cones
var level := 0.
var targets: Array = []
var _beams: Array[SpotLight3D] = []
var _cones: Array[MeshInstance3D] = []
var _cone_mat := ShaderMaterial.new()
var _swivel := 0.
var _chevrons: Array[MeshInstance3D] = []
var _arrow: MeshInstance3D
var _pad: MeshInstance3D
var _bracket: MeshInstance3D
var _lane: MeshInstance3D
var _pool: MeshInstance3D
var _pool_mesh := ImmediateMesh.new()
var _pool_mat := ShaderMaterial.new()
var _tgt = null
var _tgt_t := 0.
var _rel := Vector3.ZERO
var _seek: SpotLight3D
var _mark: Sprite3D
var _motes: CPUParticles3D
var _aim := Vector3.ZERO
const COL := Color(.75, .95, 1.)
const GLYPH := Color(.35, 1., .95)

func setup(r, c: Node3D, is_player: bool):
	race = r
	car = c
	player = is_player
	top_level = true
	_cone_mat.shader = load("res://beam_cone.gdshader")
	for side in ([-1, 1] if player else [0]):
		var b := SpotLight3D.new()
		b.light_color = COL
		b.spot_range = 150. if player else 70.
		b.spot_angle = 28. if player else 20.
		b.spot_attenuation = .35
		b.spot_angle_attenuation = 1.6
		# Shadows: both beams on high quality, one on medium, none on low.
		b.shadow_enabled = player and quality >= (2 if side < 0 else 1)
		b.light_specular = .6
		b.set_meta("side", side)
		add_child(b)
		_beams.append(b)
		var cone := MeshInstance3D.new()
		var m := CylinderMesh.new()
		m.top_radius = .15
		m.bottom_radius = 13. if player else 6.
		m.height = 60. if player else 26.
		m.radial_segments = 16
		m.rings = 1
		m.cap_top = false
		m.cap_bottom = false
		cone.mesh = m
		cone.material_override = _cone_mat
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b.add_child(cone)
		# Cylinder axis is Y; the beam looks down -Z: tip at the lamp.
		cone.transform = Transform3D(Basis(Vector3.RIGHT, PI * .5), Vector3(0, 0, -m.height * .5))
		_cones.append(cone)
		cone.visible = player or quality >= 2
	if not player: return
	# The pool of light on the road ahead: a strip rebuilt along the road every frame.
	_pool_mat.shader = load("res://beam_pool.gdshader")
	_pool = MeshInstance3D.new()
	_pool.mesh = _pool_mesh
	_pool.material_override = _pool_mat
	_pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pool.extra_cull_margin = 200.
	add_child(_pool)
	for i in 4:
		_chevrons.append(_decal(_glyph("chevron"), Vector3(5., 6., 14.)))
	_arrow = _decal(_glyph("arrow"), Vector3(11., 6., 28.))
	_pad = _decal(_glyph("diamond"), Vector3(6., 6., 15.))
	_lane = _decal(_glyph("lane"), Vector3(1., 6., 1.))
	_bracket = _decal(_glyph("bracket"), Vector3(5., 6., 8.))
	_seek = SpotLight3D.new()
	_seek.light_color = Color(.6, 1., .95)
	_seek.spot_range = 220.
	_seek.spot_angle = 4.
	_seek.light_energy = 0.
	add_child(_seek)
	_mark = Sprite3D.new()
	_mark.texture = _glyph("corners")
	_mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_mark.shaded = false
	_mark.no_depth_test = true
	_mark.modulate = GLYPH
	_mark.pixel_size = .05
	_mark.visible = false
	add_child(_mark)
	_motes = CPUParticles3D.new()
	_motes.amount = [60, 120, 220][clampi(quality, 0, 2)]
	_motes.lifetime = 1.2
	_motes.local_coords = false
	_motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_motes.emission_box_extents = Vector3(9., 3., 30.)
	_motes.direction = Vector3(0, .2, 0)
	_motes.spread = 180.
	_motes.initial_velocity_min = .2
	_motes.initial_velocity_max = 1.
	_motes.gravity = Vector3.ZERO
	var q := QuadMesh.new()
	q.size = Vector2(.1, .1)
	var mm := StandardMaterial3D.new()
	# Soft round motes that fade out before they reach the lens.
	var g := GradientTexture2D.new()
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(.5, .5)
	g.fill_to = Vector2(1., .5)
	g.gradient = Gradient.new()
	g.gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	g.width = 32
	g.height = 32
	mm.albedo_texture = g
	mm.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mm.distance_fade_min_distance = 2.
	mm.distance_fade_max_distance = 9.
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mm.albedo_color = Color(.7, .95, 1., .6)
	q.material = mm
	_motes.mesh = q
	_motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_motes)

# Road projections: flat additive glyph quads laid on the road surface (decals did not
# reach the road/car materials on this stage), tinted and pulsed per frame.
func _decal(tex: Texture2D, size: Vector3) -> MeshInstance3D:
	var d := MeshInstance3D.new()
	var p := PlaneMesh.new()
	p.size = Vector2(size.x, size.z)
	d.mesh = p
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_texture = tex
	m.disable_receive_shadows = true
	m.disable_fog = true
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	d.material_override = m
	d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	d.visible = false
	add_child(d)
	return d

# Bold single-colour glyphs drawn once (white on clear; the decal tints them).
func _glyph(kind: String) -> ImageTexture:
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var u := (x + .5) / n * 2. - 1.
			var v := 1. - (y + .5) / n * 2.  # +v = forward (-Z)
			var a := 0.
			match kind:
				"chevron":  # points to -v (forward)
					var d := absf(v + absf(u) * 1.1 - .45)
					a = float(d < .3 and absf(u) < .85)
				"arrow":  # sweeping right turn: arc + head; flipped for left turns
					var shaft := absf(u + .5) < .16 and v > -.95 and v < .6
					var bar := absf(v - .45) < .15 and u > -.66 and u < .35
					var head := u >= .3 and u < .9 and absf(v - .45) < (.9 - u) * .75
					a = float(shaft or bar or head)
				"diamond":
					var dd := absf(u) + absf(v)
					a = float(dd < .9 and dd > .66)
				"bracket":
					a = float((absf(u) > .78 and absf(u) < .95 and absf(v) < .9) or (absf(v) > .72 and absf(v) < .9 and absf(u) > .5 and absf(u) < .95))
				"lane":  # dashed guide to the pad, brightening toward it (+v)
					a = float(absf(u) < .28 and fposmod(v * 3., 1.) < .62) * (.35 + .65 * (v + 1.) * .5)
				"corners":
					var cu := absf(u) > .62 and absf(u) < .78
					var cv := absf(v) > .62 and absf(v) < .78
					a = float((cu and absf(v) > .3 and absf(v) < .78) or (cv and absf(u) > .3 and absf(u) < .78))
			img.set_pixel(x, y, Color(a, a, a, a))
	if kind == "corners": return ImageTexture.create_from_image(img)
	# Soft glow: a blurred copy (down then up) under the sharp glyph.
	var halo := img.duplicate()
	halo.resize(20, 20, Image.INTERPOLATE_BILINEAR)
	halo.resize(n, n, Image.INTERPOLATE_CUBIC)
	for y in n:
		for x in n:
			var a := maxf(img.get_pixel(x, y).a, clampf(halo.get_pixel(x, y).a * .7, 0., 1.))
			img.set_pixel(x, y, Color(a, a, a, a))
	return ImageTexture.create_from_image(img)

func _road(s: float, lane: float, up := .09) -> Transform3D:
	var f: Transform3D = race.track.frame(s)
	return f.translated_local(Vector3(lane, up, 0.))

func _process(_dt):
	if not is_instance_valid(car): return
	var on := level > .02
	for b in _beams: b.visible = on
	if player:
		_motes.emitting = on
		for d in _decals(): d.visible = on and d.visible
		_seek.visible = on
		_pool.visible = on
	if not on:
		if player: _mark.visible = false
		return
	var track = race.track
	var s: float = race.distance if player else _rival_s()
	var ct: Transform3D = car.global_transform
	# Swivel: aim at the road 38 m ahead, ahead of the steering.
	var ahead: Vector3 = track.frame(s + 38.).origin + Vector3(0, .5, 0)
	var fwd: Vector3 = (-track.frame(s).basis.z).normalized()
	var to := (ahead - ct.origin).normalized()
	var want := clampf(fwd.signed_angle_to(to, Vector3.UP), -.45, .45)
	_swivel = lerpf(_swivel, want, .15)
	# Car-relative up, so the beams stay on the road through the corkscrew roll.
	var up: Vector3 = ct.basis.y.normalized()
	var dir: Vector3 = fwd.rotated(up, _swivel)
	dir = (dir - up * .13).normalized()
	# Dip while a rival sits in the beam ahead rather than dazzling it.
	var dip := 1.
	if player:
		for i in race.opponents.size():
			var ds: float = race._ai_s[i] - s
			if ds > 3. and ds < 45. and absf(race._ai_lane[i] - race._lateral) < 3.:
				dip = .55
	for b in _beams:
		var side: float = b.get_meta("side")
		var p: Vector3 = ct.origin + up * 1.1 + ct.basis.x * side * .8 + fwd * 3.1
		b.global_transform = Transform3D(Basis.looking_at(dir, up), p)
		b.light_energy = level * (110. if player else 40.) * dip
	_cone_mat.set_shader_parameter("strength", level * (.15 if player else .1) * dip)
	if not player: return
	_build_pool(s)
	_motes.global_transform = Transform3D(Basis.looking_at(fwd), ct.origin + fwd * 28. + Vector3(0, 1.5, 0))
	_projections(s)
	_track_target(s, ct)

func _decals() -> Array:
	var a: Array = _chevrons.duplicate()
	a.append_array([_arrow, _pad, _lane, _bracket])
	return a

func _rival_s() -> float:
	var i: int = race.opponents.find(car)
	return race._ai_s[i] if i >= 0 else race.distance

func _projections(s: float):
	var track = race.track
	# Curvature over the next 80 m: heading change of the road.
	var h0: Vector3 = -track.frame(s + 30.).basis.z
	var h1: Vector3 = -track.frame(s + 110.).basis.z
	var turn := Vector3(h0.x, 0, h0.z).signed_angle_to(Vector3(h1.x, 0, h1.z), Vector3.UP)
	var line := clampf(-turn * 9., -5., 5.)
	for i in _chevrons.size():
		var cs := s + 28. + i * 12. - fposmod(s, 12.)
		var d: MeshInstance3D = _chevrons[i]
		d.global_transform = _road(cs, lerpf(race._lateral, line, clampf(float(i) / 3., 0., 1.)))
		d.visible = true
	# Curve arrow before a sharp bend (> ~12 deg over 80 m).
	_arrow.visible = absf(turn) > .21
	if _arrow.visible:
		var t := _road(s + 72., race._lateral)
		_arrow.global_transform = t.scaled_local(Vector3(-1. if turn > 0. else 1., 1., 1.))
	# Next boost pad in reach: a ring on its lane.
	_pad.visible = false
	_lane.visible = false
	for p in track.PADS:
		var ps: float = p[0]
		if ps > s + 30. and ps < s + 160.:
			_pad.global_transform = _road(ps + 3., float(p[1]))
			_pad.visible = true
			# Dashed guide from 28 m ahead to the pad, on its lane.
			var l := ps - 6. - (s + 28.)
			if l > 8.:
				var mid := s + 28. + l * .5
				_lane.global_transform = _road(mid, float(p[1]), .085).scaled_local(Vector3(1.6, 1., l))
				_lane.visible = true
			break
	# Distance bracket behind the nearest car ahead.
	_bracket.visible = false
	var best := 999.
	for i in race.opponents.size():
		var ds: float = race._ai_s[i] - s
		if ds > 8. and ds < 120. and ds < best:
			best = ds
			_bracket.global_transform = _road(race._ai_s[i] - 6., race._ai_lane[i])
			_bracket.visible = true
	var pulse := .8 + .2 * sin(Time.get_ticks_msec() * .008)
	for d in _decals():
		d.material_override.albedo_color = Color(GLYPH.r * 2.2, GLYPH.g * 3.4, GLYPH.b * 3.4, level * pulse)

# 0..1 while any of the road 80 m ahead is rolled (the ocean corkscrew). The strip twists into
# a sheet across the tube and the spots hit the rolled road face-on, so both back off.
func _rolling(s: float) -> float:
	var r := 0.
	if race.track.has_method("roll"):
		for d in [0., 40., 80.]: r = maxf(r, clampf(absf(sin(race.track.roll(s + d) * .5)) * 4., 0., 1.))
	return r

func _build_pool(s: float):
	# 26 rows from the lamps to the cut-off 80 m out, centred on the car's lateral line
	# so it bends with the road ahead (the beams swivel into the corner).
	var lat: float = race._lateral
	_pool_mesh.clear_surfaces()
	_pool_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for k in 27:
		var v := float(k) / 26.
		var d := 2. + v * 78.
		var w := lerpf(3., 9., sqrt(v))
		var f := _road(s + d, lat, .05)
		for side in [-1., 1.]:
			_pool_mesh.surface_set_uv(Vector2(side, v))
			_pool_mesh.surface_add_vertex(f * Vector3(side * w, 0, 0))
	_pool_mesh.surface_end()
	_pool.global_transform = Transform3D.IDENTITY
	# Faded through the corkscrew roll, where the strip would light the rolled road too hard.
	var rolling := _rolling(s)
	_pool_mat.set_shader_parameter("strength", level * .6 * (1. - rolling))

# Comfortably on screen: in front of the camera and inside the middle of the frame.
func _in_view(p: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.is_position_behind(p): return false
	var sp := cam.unproject_position(p) / get_viewport().get_visible_rect().size
	return sp.x > .15 and sp.x < .85 and sp.y > .15 and sp.y < .75

func _track_target(s: float, ct: Transform3D):
	var fwd: Vector3 = -race.track.frame(s).basis.z
	# Candidates: [key, position]. Rivals first, then what the stage offers.
	var cands := []
	for o in race.opponents:
		var ds: float = (o.global_position - ct.origin).dot(fwd)
		if ds > 15. and ds < 160.: cands.append([o, o.global_position + Vector3(0, .6, 0), ds])
	if cands.is_empty():
		for t in targets:
			var ds: float = t[0] - s
			if ds > 30. and ds < 260.: cands.append([t[1].snapped(Vector3.ONE * 5.), t[1], ds])
	cands = cands.filter(func(c): return _in_view(c[1]))
	_tgt_t += get_process_delta_time()
	var cur = null
	for c in cands:
		if _tgt != null and typeof(c[0]) == typeof(_tgt) and c[0] == _tgt: cur = c
	# Hold a target at least 1.5 s while it stays in view, then take the nearest.
	if cur == null or _tgt_t > 1.5:
		var best = null
		for c in cands:
			if best == null or c[2] < best[2]: best = c
		if best != null and (cur == null or best[0] != cur[0]):
			if cur == null or _tgt_t > 1.5:
				cur = best
				_tgt = best[0]
				_tgt_t = 0.
	if cur == null:
		_tgt = null
		_mark.modulate.a = lerpf(_mark.modulate.a, 0., .15)
		_mark.visible = _mark.modulate.a > .03
		_seek.light_energy = lerpf(_seek.light_energy, 0., .2)
		return
	# Ease between targets in car-relative space (everything moves at 150 m/s).
	var rel: Vector3 = cur[1] - ct.origin
	_rel = rel if not _mark.visible else _rel.lerp(rel, .12)
	_aim = ct.origin + _rel
	var from := ct.origin + Vector3(0, 1.2, 0)
	if from.distance_to(_aim) < 1.: return
	_seek.global_transform = Transform3D(Basis.looking_at((_aim - from).normalized()), from)
	_seek.light_energy = lerpf(_seek.light_energy, level * 40., .2)
	_mark.visible = true
	_mark.modulate = Color(GLYPH, lerpf(_mark.modulate.a, 1., .15))
	_mark.global_position = _aim
	_mark.pixel_size = clampf(from.distance_to(_aim) * .0011, .02, .3)
