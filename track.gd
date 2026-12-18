extends Node3D
## Distances are metres along the centreline, including the launch corridor.
const STEP = 4.0
const START = 60
const MID = 4300
const HIGH = 8700
var GAP_START = 11200
var GAP_END = 11400
# Stage-specific landmarks. A stage without one parks it beyond the course.
var WALL_START := 7500
var WALL_END := 8450
var GLASS_START := 9040
var GLASS_END := 9360
var RINGS := [950,5320,10580]
var stage := "city"
# Moon: open-vacuum stretches between airlocks [outer door, inner door]. Empty elsewhere.
var VACUUM := []
# Moon: pressurised colony domes the route crosses, [centre s, radius]. Empty elsewhere.
var HABITATS := []
const MOON_GRAVITY = 1.62
# Low-g arc over the Copernicus crater: apex for a 1.2 m ramp at ~140 m/s.
const MOON_APEX = 9.7
# Ocean: [start, end] of the drowned stretch (pressure curtain to surface breach).
var SUBMERGED := []
const OCEAN_CURTAIN = 3600.
const OCEAN_APEX = 16.
# Ocean corkscrew: the road rolls a full turn round the axis of a round glass tube.
const OCEAN_CORKSCREW := [4400., 4760.]
const CORKSCREW_AXIS = 7.2
# Hekla: the ice membrane the road punches through into the foundry, and the eruption jump.
const HEKLA_BREACH = 5200.
const HEKLA_APEX = 22.
var STRIPS = [410,980,1560,2350,2950,3950,4650,5340,6010,6650,7350,8090,8530,9540,10100,10610,11100,11710,12200,12720]
# Boost pads: [s, lateral centre]. Built from STRIPS per seed; pickup and visuals both read this.
var PADS := []
const PAD_LANE = 6.0
const PAD_HALF = 2.3
const PAD_LEN = 34.0
var pad_material: ShaderMaterial
const SECTORS = 25
var length_m := 13000.0
var frames: Array[Transform3D] = []
var course_seed := 2062

# Keep the route monotone along world -Z. Easing the oscillator's phase velocity
# to zero gives a straight approach to each rigid landmark for every seed.
func _turn_rate(s: float) -> float:
	if stage == "moon":
		# Straight through every vacuum stretch and the jump: no air, little grip.
		return (smoothstep(30.,185.,s) - smoothstep(1830.,2000.,s) + smoothstep(2650.,2820.,s)
			- smoothstep(6730.,6900.,s) + smoothstep(7500.,7670.,s)
			- smoothstep(10780.,10950.,s) + smoothstep(12450.,12620.,s) - smoothstep(12730.,12900.,s))
	if stage == "ocean":
		# Straight through the pressure curtain, the launch shaft and the breach jump.
		return (smoothstep(30.,185.,s) - smoothstep(3330.,3480.,s) + smoothstep(3950.,4100.,s)
			- smoothstep(9450.,9600.,s) + smoothstep(10950.,11100.,s) - smoothstep(12730.,12900.,s))
	if stage == "hekla":
		# Straight through the crevasse drop, the breakthrough, the broken viaduct, the
		# launch rail and the eruption jump.
		return (smoothstep(30.,185.,s) - smoothstep(2130.,2280.,s) + smoothstep(2560.,2710.,s)
			- smoothstep(4930.,5080.,s) + smoothstep(5420.,5570.,s)
			- smoothstep(6190.,6340.,s) + smoothstep(6540.,6690.,s)
			- smoothstep(9700.,9850.,s) + smoothstep(11150.,11300.,s) - smoothstep(12730.,12900.,s))
	if stage != "city":
		return (smoothstep(30.,185.,s) - smoothstep(10830.,11000.,s)
			+ smoothstep(11600.,11760.,s) - smoothstep(12730.,12900.,s))
	return (smoothstep(30.,185.,s)
		- smoothstep(2780.,2980.,s) + smoothstep(4020.,4230.,s)
		- smoothstep(WALL_START-170.,WALL_START,s) + smoothstep(WALL_END,WALL_END+170.,s)
		- smoothstep(10830.,11000.,s) + smoothstep(11600.,11760.,s)
		- smoothstep(12730.,12900.,s))

# A fixed vertical profile keeps the weather transition and cloud layer aligned.
func _altitude(s: float) -> float:
	if stage == "moon":
		return (40. + 6.*sin((s-950.)*TAU/480.)*smoothstep(950.,1150.,s)*(1.-smoothstep(1650.,1880.,s))
			+ 55.*smoothstep(2750.,3150.,s) - 120.*smoothstep(3200.,3550.,s) + 117.*smoothstep(3780.,3960.,s)
			- 37.*smoothstep(4100.,4450.,s)
			+ 7.*sin((s-4400.)*TAU/520.)*smoothstep(4500.,4700.,s)*(1.-smoothstep(6450.,6700.,s))
			- 15.*smoothstep(6700.,6880.,s)
			- 13.*smoothstep(7100.,7170.,s) + 13.*smoothstep(7230.,7300.,s)
			+ 90.*smoothstep(7600.,8300.,s) - 75.*smoothstep(9180.,9450.,s)
			+ 70.*smoothstep(9550.,9850.,s) - 85.*smoothstep(10350.,10850.,s)
			+ 1.2*clampf((s-11170.)/30.,0.,1.) + 10.*smoothstep(12500.,12900.,s))
	if stage == "ocean":
		# Sea wall 15 m over the storm, plunge through the curtain at sea level, seabed
		# tube, trench dive, launch shaft, breach jump onto the floating city at +14 m.
		return (15. + 2.*sin(s*TAU/700.)*smoothstep(200.,500.,s)*(1.-smoothstep(3000.,3300.,s))
			- 61.*smoothstep(3400.,4000.,s)
			+ 6.*sin((s-4000.)*TAU/600.)*smoothstep(4000.,4300.,s)*(1.-smoothstep(7900.,8200.,s))
			- 110.*smoothstep(8250.,8800.,s)
			+ 150.*smoothstep(9790.,10050.,s)
			+ 28.*smoothstep(10250.,10750.,s)
			+ 4.*smoothstep(11400.,12400.,s))
	if stage == "hekla":
		# Tundra plateau, crevasse dive, ice caves, foundry viaducts, magma tube sinking
		# to the launch rail, the climb up the vent, eruption jump onto the caldera rim.
		return (120. + 2.5*sin(s*TAU/640.)*smoothstep(200.,500.,s)*(1.-smoothstep(1900.,2200.,s))
			- 40.*smoothstep(2300.,2540.,s) - 12.*smoothstep(2540.,2900.,s)
			+ 5.*sin((s-2900.)*TAU/560.)*smoothstep(2900.,3200.,s)*(1.-smoothstep(4700.,5000.,s))
			- 14.*smoothstep(4300.,5000.,s)
			+ 7.*sin((s-5300.)*TAU/900.)*smoothstep(5300.,5700.,s)*(1.-smoothstep(7700.,8100.,s))
			- 26.*smoothstep(8150.,8900.,s)
			+ .97*_ramp(9900.,10020.,s) - .72*_ramp(10330.,10450.,s) - .25*_ramp(10540.,10600.,s)
			+ 34.*smoothstep(10600.,11000.,s)
			+ 3.*sin((s-11000.)*TAU/700.)*smoothstep(11000.,11300.,s)
			+ 22.*smoothstep(11800.,12900.,s))
	if stage != "city":
		# Forest, causeway 6 m over the lake, meadow hills, canyon, alpine climb, glacier.
		return (58. + 14.*smoothstep(300.,900.,s) - 16.*smoothstep(1100.,1700.,s)
			+ 12.*smoothstep(1900.,2400.,s) - 32.*smoothstep(2450.,2950.,s)
			+ 30.*smoothstep(4050.,4500.,s) + 38.*smoothstep(4700.,5300.,s)
			- 30.*smoothstep(5400.,5900.,s) + 44.*smoothstep(6000.,6600.,s)
			- 14.*smoothstep(6700.,7000.,s) + 36.*smoothstep(7050.,7450.,s)
			- 10.*smoothstep(7500.,7620.,s) - 35.*smoothstep(7660.,7780.,s) + 120.*smoothstep(8650.,9300.,s)
			+ 130.*smoothstep(9300.,10000.,s) + 50.*smoothstep(10050.,10300.,s) + 125.*smoothstep(10350.,10550.,s)
			- 30.*smoothstep(11600.,12000.,s) + 40.*smoothstep(12200.,12900.,s))
	return (48. + 56.*smoothstep(150.,760.,s) - 41.*smoothstep(820.,1240.,s)
		+ 96.*smoothstep(1300.,2060.,s) - 53.*smoothstep(2190.,2730.,s)
		+ 45.*smoothstep(2740.,3000.,s) + 54.*smoothstep(4000.,4320.,s)
		+ 121.*smoothstep(4450.,5130.,s) - 72.*smoothstep(5180.,5640.,s)
		+ 123.*smoothstep(5660.,6390.,s) - 65.*smoothstep(6500.,6960.,s)
		+ 113.*smoothstep(6990.,7500.,s) + 165.*smoothstep(8230.,8850.,s)
		+ 73.*smoothstep(8930.,9720.,s) - 96.*smoothstep(9760.,10210.,s)
		+ 118.*smoothstep(10240.,10960.,s) - 77.*smoothstep(11600.,12040.,s)
		+ 148.*smoothstep(12100.,12950.,s))

# Integral of smoothstep(a,b,.): altitude gained on a grade that eases in over a..b (hekla vent).
func _ramp(a: float, b: float, s: float) -> float:
	var t := clampf((s-a)/(b-a),0.,1.)
	return (b-a)*(t*t*t-.5*t*t*t*t) + maxf(0.,s-b)

func adhesion(s: float) -> float:
	if WALL_START >= length_m: return 0.
	return smoothstep(WALL_START,7770.,s)*(1.-smoothstep(8180.,WALL_END,s))

func build(seed_value, stage_name := "city"):
	course_seed = seed_value
	stage = stage_name
	if stage == "moon":
		VACUUM = [[2000.,2650.],[6900.,7500.],[10950.,12450.]]
		HABITATS = [[600.,250.],[8700.,270.]]
		GAP_END = 12160
		# Rille hop chain across the Mare stretch, and the mag-rail climb out of Shackleton.
		HOPS = [[2180.,2260.,4.,0.],[2310.,2390.,4.,0.],[2440.,2520.,4.,0.]]
		CLIMBS = [[3800.,3940.]]
		STRIPS = STRIPS.filter(func(x): return (x < GAP_START-60 or x > GAP_END+20) and (x < 2120 or x > 2540))
	if stage == "ocean":
		GAP_START = 10350
		GAP_END = 10700
		SUBMERGED = [[OCEAN_CURTAIN, 10420.]]
		# The storm-wall breach: a short violent hop over the broken wall.
		HOPS = [[2000., 2100., 6., 0.]]
		# The launch shaft: 150 m up in 260 m of road, 60 degrees at its steepest.
		CLIMBS = [[9850.,9990.]]
		STRIPS = STRIPS.filter(func(x): return (x < GAP_START-60 or x > GAP_END+20) and absf(x-OCEAN_CURTAIN) > 80.)
	if stage == "hekla":
		GAP_START = 10600
		GAP_END = 10950
		# Crevasse drop off the glacier lip, the broken viaduct over the magma lake, and the
		# near-vertical launch rail up the vent.
		HOPS = [[2300.,2540.,2.,40.],[6360.,6520.,6.,0.]]
		CLIMBS = [[9990.,10360.]]
		STRIPS = STRIPS.filter(func(x): return (x < GAP_START-60 or x > GAP_END+20) and absf(x-HEKLA_BREACH) > 80. and (x < 2240 or x > 2560))
	if stage == "preserve":
		# Waterfall drop off the canyon lip, and the mag-rail climb up the alpine headwall.
		HOPS = [[7660.,7780.,3.,35.]]
		CLIMBS = [[10370.,10530.]]
		STRIPS = STRIPS.filter(func(x): return x < 7600 or x > 7800)
	if stage != "city":
		WALL_START = 1000000
		WALL_END = 1000000
		GLASS_START = 2000000
		GLASS_END = 2000000
		RINGS = [9600]
	frames.clear()
	_frames(seed_value)
	_pads(seed_value)

func _frames(seed_value):
	var rng = RandomNumberGenerator.new()
	rng.seed = seed_value
	var phase = rng.randf_range(-PI,PI)
	var sweep = rng.randf_range(-PI,PI)
	var p = Vector3(0,_altitude(-START*STEP),0)
	var u = 0.
	var prev := 0.
	for i in range(-START,ceili((length_m+680.)/STEP)):
		var s = i*STEP
		u += STEP*_turn_rate(s)
		var heading = .47*sin(u/159.+phase)+.33*sin(u/306.+sweep)+.193*sin(u/45.+2.*phase)
		var curve = (heading-prev)/STEP if i > -START else 0.
		prev = heading
		var pitch = asin((_altitude(s+STEP)-_altitude(s))/STEP)
		var b = Basis(Vector3.UP,heading)*Basis(Vector3.RIGHT,pitch)*Basis(Vector3.BACK,curve*30.+PI*.5*adhesion(s))
		if stage == "ocean" and roll(s) != 0.:
			# Roll round the tube axis, not the road surface: shift the origin to match.
			var r: Basis = b*Basis(Vector3.BACK,roll(s))
			frames.append(Transform3D(r,p+(b.y-r.y)*CORKSCREW_AXIS))
			p -= b.z*STEP
			continue
		frames.append(Transform3D(b,p))
		p -= b.z*STEP

# Ocean corkscrew: one full roll, eased in and out (0 elsewhere and on every other stage).
func roll(s: float) -> float:
	if stage != "ocean": return 0.
	return TAU*smoothstep(OCEAN_CORKSCREW[0],OCEAN_CORKSCREW[1],s)*float(s > OCEAN_CORKSCREW[0] and s < OCEAN_CORKSCREW[1])

func frame(s:float)->Transform3D:
	var idx = clampf(s/STEP+START,0,frames.size()-1.001)
	return frames[int(idx)].interpolate_with(frames[int(idx)+1],idx-int(idx))

# Extra airborne set pieces beyond the main gap (Preserve, Moon): [start, end, apex, drop].
# A drop hop leaves a lip and lands on road `drop` metres lower; _altitude carries the drop
# as a smoothstep over the same span, so the arc stays above it. Empty for the city.
var HOPS := []
# Near-vertical mag-rail climbs, [start, end]: adhesion cue for HUD, camera and audio.
var CLIMBS := []

func _hop_height(s: float) -> float:
	for h in HOPS:
		if s >= h[0] and s < h[1]:
			var t: float = (s-h[0])/(h[1]-h[0])
			return 4.*h[2]*t*(1.-t) + 2.*h[3]*t*t*(1.-t)
	return 0.

# Every airborne span, main gap first.
func gaps() -> Array:
	var out := [[GAP_START, GAP_END]]
	for h in HOPS: out.append([h[0], h[1]])
	return out

func airborne(s: float) -> bool:
	if s >= GAP_START and s < GAP_END: return true
	for h in HOPS:
		if s >= h[0] and s < h[1]: return true
	return false

func climb(s: float) -> float:
	var c := 0.
	for w in CLIMBS: c = maxf(c, smoothstep(w[0]-30., w[0], s)*(1.-smoothstep(w[1], w[1]+30., s)))
	return c

func air_height(s: float) -> float:
	if not HOPS.is_empty() and not (s >= GAP_START and s < GAP_END): return _hop_height(s)
	var t := clampf(inverse_lerp(GAP_START,GAP_END,s),0.,1.)
	if stage == "moon": return 4.*MOON_APEX*t*(1.-t)
	if stage == "ocean": return 4.*OCEAN_APEX*t*(1.-t)
	if stage == "hekla": return 4.*HEKLA_APEX*t*(1.-t)
	return 40.*t*(1.-t)

# 1 inside a colony dome, easing over its 40 m wall zone.
func habitat(s: float) -> float:
	var h := 0.
	for c in HABITATS:
		h = maxf(h, 1.-smoothstep(c[1]-60., c[1]-20., absf(s-c[0])))
	return h

# Forcefield membranes: every vacuum door and every dome entrance.
func barriers() -> Array:
	var out := []
	for w in VACUUM: out.append_array([w[0]+8., w[1]-8.])
	for c in HABITATS: out.append_array([c[0]-c[1]+12., c[0]+c[1]-12.])
	if stage == "ocean": out.append(OCEAN_CURTAIN)
	if stage == "hekla": out.append(HEKLA_BREACH)
	return out

# Ocean: 1 below the surface (curtain to breach), 0 in air.
func submerged(s: float) -> float:
	for w in SUBMERGED:
		if s >= w[0] and s < w[1]: return 1.
	return 0.

# 1 inside an open-vacuum stretch, 0 under pressure.
func vacuum(s: float) -> float:
	for w in VACUUM:
		if s >= w[0]+8. and s < w[1]-8.: return 1.
	return 0.

func air_pitch(s: float) -> float:
	if not HOPS.is_empty() and _hop_height(s) > 0.:
		for h in HOPS:
			if s >= h[0] and s < h[1]:
				var u: float = (s-h[0])/(h[1]-h[0])
				return (4.*h[2]*(1.-2.*u) + 2.*h[3]*(2.*u-3.*u*u))/(h[1]-h[0])
	var t := clampf(inverse_lerp(GAP_START,GAP_END,s),0.,1.)
	var release := smoothstep(GAP_START-18.,GAP_START+14.,s)
	var recovery := 1.-smoothstep(GAP_END-14.,GAP_END+18.,s)
	if stage == "moon": return 4.*MOON_APEX/(GAP_END-GAP_START)*(1.-2.*t)*release*recovery
	if stage == "ocean": return 4.*OCEAN_APEX/(GAP_END-GAP_START)*(1.-2.*t)*release*recovery
	if stage == "hekla": return 4.*HEKLA_APEX/(GAP_END-GAP_START)*(1.-2.*t)*release*recovery
	return .16*(1.-2.*t)*release*recovery

# Pad lanes come from their own RNG so the course geometry never moves.
func _pads(seed_value):
	var prng := RandomNumberGenerator.new()
	prng.seed = hash([seed_value, "pads"])
	PADS.clear()
	for s in STRIPS:
		var side := prng.randi_range(-1, 1)
		var pair := prng.randf() < .35
		var other := prng.randi_range(0, 1)
		# No pads in the ocean corkscrew: a flashing pad there fills the rolled view.
		if stage == "ocean" and s+PAD_LEN > OCEAN_CORKSCREW[0] and s < OCEAN_CORKSCREW[1]: continue
		if _pad_locked(s): side = 0
		PADS.append([float(s), side*PAD_LANE])
		# Staggered twin in another lane: one is reachable, both is a skill.
		var s2 := float(s) + 22.
		if pair and not _pad_locked(s2):
			var side2: int = ([-1, 1][other] if side == 0 else (0 if other == 0 else -side))
			PADS.append([s2, side2*PAD_LANE])
	_pad_mesh()

# Centre only where the road leaves no room to choose: the 90 degree wall,
# forcefields, airlocks and the approach to a jump.
func _pad_locked(s: float) -> bool:
	if s+PAD_LEN > GAP_START-60. and s < GAP_END+20.: return true
	if s+PAD_LEN > length_m-120.: return true
	if s+PAD_LEN > WALL_START-40. and s < WALL_END+40.: return true
	if stage == "ocean":
		for h in HOPS:
			if s+PAD_LEN > h[0]-60. and s < h[1]+20.: return true
	if stage == "ocean" and s+PAD_LEN > OCEAN_CORKSCREW[0]-40. and s < OCEAN_CORKSCREW[1]+40.: return true
	for b in barriers():
		if s+PAD_LEN > b-40. and s < b+40.: return true
	return false

func _pad_mesh():
	for c in get_children(): c.queue_free()
	pad_material = ShaderMaterial.new()
	pad_material.shader = preload("res://pad.gdshader")
	var pal := {"city":[Color(.05,.95,1.), Color(1.,.12,.78)], "preserve":[Color(.25,1.,.45), Color(.05,.85,.8)], "moon":[Color(.5,.9,1.), Color(.92,.97,1.)], "ocean":[Color(.1,1.,.85), Color(.95,.3,1.)], "hekla":[Color(.3,1.,.75), Color(1.,.55,.1)]}
	var c: Array = pal.get(stage, pal.city)
	pad_material.set_shader_parameter("col_a", c[0])
	pad_material.set_shader_parameter("col_b", c[1])
	for i in PADS.size():
		var s0: float = PADS[i][0]
		var x: float = PADS[i][1]
		var origin := frame(s0)
		var local := origin.affine_inverse()
		var tag := float(i)/255.
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var n := 17
		for k in n:
			var a := s0 + PAD_LEN*k/n
			var b := s0 + PAD_LEN*(k+1)/n
			var fa := local*frame(a)
			var fb := local*frame(b)
			# Deck: UV.x -1..1 across, UV.y metres along; COLOR.r 0 = deck.
			var q := [fa*Vector3(x-PAD_HALF,.04,0), fa*Vector3(x+PAD_HALF,.04,0), fb*Vector3(x+PAD_HALF,.04,0), fb*Vector3(x-PAD_HALF,.04,0)]
			var uv := [Vector2(-1,a-s0), Vector2(1,a-s0), Vector2(1,b-s0), Vector2(-1,b-s0)]
			for j in [0,1,2,0,2,3]:
				st.set_color(Color(0,tag,0)); st.set_uv(uv[j]); st.add_vertex(q[j])
			# Holographic rails: COLOR.r 1, COLOR.b height 0..1.
			for side in [-1., 1.]:
				var e: float = x + side*(PAD_HALF+.05)
				var r := [fa*Vector3(e,.02,0), fb*Vector3(e,.02,0), fb*Vector3(e,1.1,0), fa*Vector3(e,1.1,0)]
				var h := [0.,0.,1.,1.]
				var rs := [a-s0, b-s0, b-s0, a-s0]
				for j in [0,1,2,0,2,3]:
					st.set_color(Color(1,tag,h[j])); st.set_uv(Vector2(side, rs[j])); st.add_vertex(r[j])
		# Entry gate: a hologram across the pad mouth, readable from far down the road
		# where the deck itself is a sliver. COLOR.r .5 = gate, COLOR.b height 0..1.
		var g := local*frame(s0+1.)
		var gq := [g*Vector3(x-PAD_HALF,.1,0), g*Vector3(x+PAD_HALF,.1,0), g*Vector3(x+PAD_HALF,2.1,0), g*Vector3(x-PAD_HALF,2.1,0)]
		var gx := [-1.,1.,1.,-1.]
		var gh := [0.,0.,1.,1.]
		for j in [0,1,2,0,2,3]:
			st.set_color(Color(.5,tag,gh[j])); st.set_uv(Vector2(gx[j],1.)); st.add_vertex(gq[j])
		var mi := MeshInstance3D.new()
		mi.name = "BoostPad%d" % i
		mi.mesh = st.commit()
		mi.transform = origin
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.material_override = pad_material
		add_child(mi)

func pad_flash(i: int, k: float):
	if pad_material: pad_material.set_shader_parameter("hit", Vector2(i, k))
