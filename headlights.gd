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
		b.shadow_enabled = player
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
	if not player: return
	for i in 4:
		_chevrons.append(_decal(_glyph("chevron"), Vector3(3.4, 6., 9.)))
	_arrow = _decal(_glyph("arrow"), Vector3(7., 6., 16.))
	_pad = _decal(_glyph("diamond"), Vector3(4.5, 6., 11.))
	_bracket = _decal(_glyph("bracket"), Vector3(4.5, 6., 7.))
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
	_motes.amount = 220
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
	q.size = Vector2(.06, .06)
	var mm := StandardMaterial3D.new()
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
	var n := 96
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
				"corners":
					var cu := absf(u) > .62 and absf(u) < .78
					var cv := absf(v) > .62 and absf(v) < .78
					a = float((cu and absf(v) > .3 and absf(v) < .78) or (cv and absf(u) > .3 and absf(u) < .78))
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
	var dir: Vector3 = fwd.rotated(Vector3.UP, _swivel)
	dir = (dir + Vector3(0, -.13, 0)).normalized()
	# Dip while a rival sits in the beam ahead rather than dazzling it.
	var dip := 1.
	if player:
		for i in race.opponents.size():
			var ds: float = race._ai_s[i] - s
			if ds > 3. and ds < 45. and absf(race._ai_lane[i] - race._lateral) < 3.:
				dip = .55
	for b in _beams:
		var side: float = b.get_meta("side")
		var p: Vector3 = ct.origin + Vector3(0, 1.1, 0) + ct.basis.x * side * .8 + fwd * 3.1
		b.global_transform = Transform3D(Basis.looking_at(dir), p)
		b.light_energy = level * (160. if player else 40.) * dip
	_cone_mat.set_shader_parameter("strength", level * (.35 if player else .15) * dip)
	if not player: return
	_motes.global_transform = Transform3D(Basis.looking_at(fwd), ct.origin + fwd * 28. + Vector3(0, 1.5, 0))
	_projections(s)
	_track_target(s, ct)

func _decals() -> Array:
	var a: Array = _chevrons.duplicate()
	a.append_array([_arrow, _pad, _bracket])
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
		var cs := s + 26. + i * 18. - fposmod(s, 18.)
		var d: MeshInstance3D = _chevrons[i]
		d.global_transform = _road(cs, lerpf(race._lateral, line, clampf(float(i) / 3., 0., 1.)))
		d.visible = true
	# Curve arrow before a sharp bend (> ~12 deg over 80 m).
	_arrow.visible = absf(turn) > .21
	if _arrow.visible:
		var t := _road(s + 55., race._lateral)
		_arrow.global_transform = t.scaled_local(Vector3(-1. if turn > 0. else 1., 1., 1.))
	# Next boost pad in reach: a ring on its lane.
	_pad.visible = false
	for p in track.PADS:
		var ps: float = p[0]
		if ps > s + 15. and ps < s + 140.:
			_pad.global_transform = _road(ps + 3., float(p[1]))
			_pad.visible = true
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
		d.material_override.albedo_color = Color(GLYPH.r * 2.6, GLYPH.g * 2.6, GLYPH.b * 2.6, level * pulse)

func _track_target(s: float, ct: Transform3D):
	var pos := Vector3.INF
	var best := 1e9
	var fwd: Vector3 = -race.track.frame(s).basis.z
	for o in race.opponents:
		var ds: float = (o.global_position - ct.origin).dot(fwd)
		if ds > 15. and ds < 160. and ds < best:
			best = ds
			pos = o.global_position + Vector3(0, .6, 0)
	if pos == Vector3.INF:
		for t in targets:
			var ds: float = t[0] - s
			if ds > 30. and ds < 260. and ds < best:
				best = ds
				pos = t[1]
	if pos == Vector3.INF:
		_mark.visible = false
		_seek.light_energy = lerpf(_seek.light_energy, 0., .2)
		return
	_aim = pos
	var from := ct.origin + Vector3(0, 1.2, 0)
	if from.distance_to(_aim) < 1.: return
	_seek.global_transform = Transform3D(Basis.looking_at((_aim - from).normalized()), from)
	_seek.light_energy = lerpf(_seek.light_energy, level * 40., .2)
	_mark.visible = true
	_mark.global_position = _aim
	_mark.pixel_size = clampf(from.distance_to(_aim) * .0011, .02, .3)


