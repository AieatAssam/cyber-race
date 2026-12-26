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
# Elevated energy pickups on the orbital course, [distance, lateral offset].
const RELAYS = [[4470.,0.],[5810.,-4.],[7080.,3.],[8580.,0.],[9490.,-3.],[10590.,4.],[12140.,0.]]
const MOON_GRAVITY = 1.62
# Low-g arc over the Copernicus crater: apex for a 1.2 m ramp at ~140 m/s.
const MOON_APEX = 9.7
# Ocean: [start, end] of the drowned stretch (waterline in the dive tunnel to surface breach).
var SUBMERGED := []
const OCEAN_PORTAL = 3420. # dive tunnel mouth on the sea wall
const OCEAN_WATERLINE = 3600.
const OCEAN_GLASS = 3780. # the bore gives way to the glass tube
const OCEAN_APEX = 16.
# Ocean corkscrew: the road rolls a full turn round the axis of a round glass tube.
const OCEAN_CORKSCREW := [4400., 4760.]
const CORKSCREW_AXIS = 7.2
# Hekla: the ice membrane the road punches through into the foundry, and the eruption jump.
const HEKLA_BREACH = 5200.
const HEKLA_INTAKE = HEKLA_BREACH - 540.
# The last heat shield opens onto the lake, past the chilled basalt bore.
# Long builds call this between steps: it hands a frame back to the loading screen when the last one is getting old.
var breathes:=false
var _breath:=0
func breathe():
	if not breathes or Time.get_ticks_msec()-_breath<12: return
	await get_tree().process_frame
	_breath=Time.get_ticks_msec()
# The same for a job on the worker threads.
func finished(group:int):
	while breathes and not WorkerThreadPool.is_group_task_completed(group): await get_tree().process_frame
	WorkerThreadPool.wait_for_group_task_completion(group)

func hekla_heat(s:float) -> float:
	return smoothstep(HEKLA_INTAKE, HEKLA_BREACH + 100., s)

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
const FLUX_SEED = 206207
# Extra takeoffs are on the 4 m deck grid. The original set pieces retain
# their audio, scenery and terrain transitions.
const FLUX_SPANS = {
	"city": [[9780.,9900.,4.5,0.],[10220.,10380.,6.,0.]],
	"preserve": [[3120.,3240.,3.5,0.],[3376.,3520.,5.,0.],[3656.,3824.,7.,0.]],
	"ocean": [[2700.,2832.,6.,0.]],
	"hekla": [[5904.,6056.,5.,0.],[6640.,6760.,4.5,0.]],
	"moon": [[6960.,7080.,5.,0.],[7312.,7440.,6.,0.]],
	"orbit": [[5000.,5240.,8.,0.],[7792.,8096.,11.,0.]]
}
var flux_spans := []
var flux_art := []

# Heading keys [course metre, degrees]. Repeated headings hold a straight.
# Positive angles turn left. Keep the centreline moving down -Z so terrain
# lookup remains unambiguous. City retains its original seeded street grid.
const HEADINGS = {
	"orbit": [
		[90,0],[510,-24],[1020,23],[1530,0],[4200,0],
		[4890,-34],[5520,20],[6280,-29],[7090,39],[7900,-27],
		[8500,14],[9400,-42],[10200,31],[10950,-9],[11650,-9],
		[12200,28],[12870,0]],
	# Short forest slalom, long lake crossing, then climbing switchbacks.
	"preserve": [
		[100,0],[390,32],[720,-33],[1040,27],[1370,-41],[1750,36],
		[2110,-24],[2520,38],[2950,-15],[3360,-15],[4070,45],
		[4770,-38],[5370,20],[5840,-28],[6520,48],[7020,-40],
		[7530,24],[7840,24],[8260,-37],[8670,42],[9110,-46],
		[9560,44],[10070,-38],[10320,-12],[10580,-12],[11000,23],
		[11600,23],[12050,-36],[12490,32],[12880,0]],
	# Crater-rim arcs with long sightlines into the low-gravity crossings.
	"moon": [
		[120,0],[940,-48],[1810,37],[2720,37],[3190,-18],
		[3710,-54],[4010,-54],[5020,51],[5660,22],[6670,-51],
		[7590,-51],[8510,44],[9010,44],[9600,-25],[10100,-52],
		[10760,10],[12500,10],[12880,0]],
	# Sea-wall sweep, level axis through the roll, then tightening turns
	# amongst the submerged towers before the straight-up launch.
	"ocean": [
		[90,0],[620,46],[1300,-47],[1890,8],[2180,8],[2670,-41],
		[3320,36],[3940,36],[4340,-8],[4820,-8],[5360,-52],
		[6020,40],[6480,-30],[6870,38],[7210,-24],[7520,29],
		[7900,-37],[8360,35],[9030,-48],[9510,4],[11000,4],
		[11860,54],[12600,-24],[12900,0]],
	# Fast plateau, angular ice chicanes, sustained foundry turn, then
	# a left-right sequence that opens into the vent and caldera rim.
	"hekla": [
		[120,0],[650,-24],[1020,39],[1420,-34],[1920,12],
		[2610,12],[2910,-38],[3190,15],[3460,-35],[3810,29],
		[4100,-25],[4450,37],[4930,-16],[5460,-16],[6170,53],
		[6630,53],[7340,-45],[7740,23],[8090,-41],[8530,37],
		[8900,-28],[9300,41],[9740,-9],[11170,-9],[11950,-54],
		[12520,32],[12850,0]]
}

func _city_turn_rate(s: float) -> float:
	return (smoothstep(30.,185.,s)
		- smoothstep(2780.,2980.,s) + smoothstep(4020.,4230.,s)
		- smoothstep(WALL_START-170.,WALL_START,s) + smoothstep(WALL_END,WALL_END+170.,s)
		- smoothstep(10830.,11000.,s) + smoothstep(11600.,11760.,s)
		- smoothstep(12730.,12900.,s))

# A fixed vertical profile keeps the weather transition and cloud layer aligned.
func _altitude(s: float) -> float:
	if stage == "orbit":
		# Accelerate up a continuously curved rail, crest above the planet,
		# then dive through the debris fields on a magnetic flight path.
		return (26. + 18.*smoothstep(540.,1240.,s)
			+ .945*(_ramp(1820.,2530.,s)-_ramp(3400.,4250.,s))
			- 116.*smoothstep(4290.,5100.,s) + 88.*smoothstep(5420.,6130.,s)
			- 140.*smoothstep(6450.,7520.,s) + 105.*smoothstep(8010.,8830.,s)
			- 125.*smoothstep(9230.,10120.,s) + 65.*smoothstep(10200.,10900.,s)
			- 92.*smoothstep(11600.,12400.,s))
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
		# Sea wall 15 m over the storm, dive tunnel crossing sea level at 3600, seabed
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
	if stage == "orbit":
		CLIMBS = [[2270.,3100.]]
		GAP_START = 11100
		GAP_END = 11600
		STRIPS = [410,980,1640,3950,4690,5380,6200,6830,7520,8220,9030,9730,10300,10800,11850,12450]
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
		SUBMERGED = [[OCEAN_WATERLINE, 10420.]]
		# The storm-wall breach: a short violent hop over the broken wall.
		HOPS = [[2000., 2100., 6., 0.]]
		# The launch shaft: 150 m up in 260 m of road, 60 degrees at its steepest.
		CLIMBS = [[9850.,9990.]]
		STRIPS = STRIPS.filter(func(x): return (x < GAP_START-60 or x > GAP_END+20) and absf(x-OCEAN_WATERLINE) > 80.)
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
		RINGS = [1740,2650,3140] if stage == "orbit" else [9600]
	if course_seed==FLUX_SEED:
		flux_spans=FLUX_SPANS[stage]
		HOPS.append_array(flux_spans)
		for span in flux_spans:
			STRIPS=STRIPS.filter(func(x): return x+PAD_LEN+22.<span[0]-45. or x>span[1]+32.)
	frames.clear()
	_frames(seed_value)
	_pads(seed_value)
	flux_art.clear()
	if DisplayServer.get_name()!="headless":
		for span in flux_spans:
			var guide=preload("res://flux_span.gd").new()
			add_child(guide)
			guide.build(self,span)
			flux_art.append(guide)

func _frames(seed_value):
	var rng = RandomNumberGenerator.new()
	rng.seed = seed_value
	var phase = rng.randf_range(-PI,PI)
	var sweep = rng.randf_range(-PI,PI)
	var p = Vector3(0,_altitude(-START*STEP),0)
	var u = 0.
	var prev := 0.
	var keys: Array = HEADINGS.get(stage, [])
	var segment := 0
	# Seed variation changes the depth of each turn without shifting its
	# entry or exit into a jump. Both ends of a straight share one angle.
	var angles := PackedFloat32Array()
	for key in keys:
		var angle := deg_to_rad(float(key[1]))
		angles.append(angle * (.94 + .10*sin(angle*5. + phase) + .055*cos(angle*9. + sweep)))
	for i in range(-START,ceili((length_m+680.)/STEP)):
		var s = i*STEP
		var heading: float
		if stage == "city":
			u += STEP*_city_turn_rate(s)
			heading = .47*sin(u/159.+phase)+.33*sin(u/306.+sweep)+.193*sin(u/45.+2.*phase)
		else:
			while segment < keys.size()-2 and s > keys[segment+1][0]:
				segment += 1
			var t := smoothstep(keys[segment][0], keys[segment+1][0], s)
			heading = lerpf(angles[segment], angles[segment+1], t)
		# Flux bends away from the original line. Keep the authored straight
		# corridors and elevation keys for jumps, tubes and the loop.
		if seed_value == FLUX_SEED:
			heading = -heading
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
	return (-TAU if course_seed==FLUX_SEED else TAU)*smoothstep(OCEAN_CORKSCREW[0],OCEAN_CORKSCREW[1],s)*float(s > OCEAN_CORKSCREW[0] and s < OCEAN_CORKSCREW[1])

func frame(s:float)->Transform3D:
	var idx = clampf(s/STEP+START,0,frames.size()-1.001)
	return frames[int(idx)].interpolate_with(frames[int(idx)+1],idx-int(idx))

# Extra airborne set pieces beyond the main gap (Preserve, Moon): [start, end, apex, drop].
# A drop hop leaves a lip and lands on road `drop` metres lower; _altitude carries the drop
# as a smoothstep over the same span, so the arc stays above it.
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

# Moon: how far the launch ramps moon.gd stands on the deck lift a car above its line. The pose and the camera only;
# the race runs on distance and lane. Same curve as JumpRamp in tools/moon_kit.py: 1.2 m over its length, to the power 1.7.
func ramp_lift(s: float) -> float:
	if stage != "moon": return 0.
	if s > GAP_START-30. and s < GAP_START+120.:
		if s < GAP_START: return 1.2*pow((s-GAP_START+30.)/30.,1.7)
		# Leaves the lip at the ramp's own slope and eases into the leap.
		var u: float = (s-GAP_START)/120.
		return 1.2*(1.+u*u*(2.*u-3.)) + 1.2*1.7/30.*120.*u*(1.-u)*(1.-u)
	for h in HOPS:
		if s > h[0]-14.5 and s < h[0]+6.5: return maxf(0.,1.2*pow((s-h[0]+14.5)/21.,1.7)-_hop_height(s))
	return 0.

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
	if stage == "hekla": out.append(HEKLA_BREACH)
	return out

# Ocean: 1 below the surface (waterline to breach), 0 in air.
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
	for h in flux_spans:
		if s>=h[0]-16. and s<h[1]+16.:
			var t:=clampf(inverse_lerp(h[0],h[1],s),0.,1.)
			var arc: float=4.*h[2]*(1.-2.*t)/(h[1]-h[0])
			return atan(arc)*smoothstep(h[0]-16.,h[0]+6.,s)*(1.-smoothstep(h[1]-6.,h[1]+16.,s))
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
	var pal := {"orbit":[Color(.2,1.,.7),Color(.05,.74,1.)],"city":[Color(.05,.95,1.), Color(1.,.12,.78)], "preserve":[Color(.25,1.,.45), Color(.05,.85,.8)], "moon":[Color(.5,.9,1.), Color(.92,.97,1.)], "ocean":[Color(.1,1.,.85), Color(.95,.3,1.)], "hekla":[Color(.3,1.,.75), Color(1.,.55,.1)]}
	var c: Array = pal.get(stage, pal.city)
	if course_seed == FLUX_SEED:
		c = [Color(1.,.68,.16),Color(.94,.14,1.)]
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
		# Segmented induction coils share the pad surface and its draw call.
		for ring in ([2.,15.,28.] if course_seed == FLUX_SEED else [2.,28.]):
			var pose := local*frame(s0+ring)
			for j in 32:
				for corner in [0,1,2,0,2,3]:
					var t := (j+int(corner==1 or corner==2))/32.
					var outer := float(corner>=2)
					var radius := 2.44+outer*.42
					var angle := t*PI
					st.set_color(Color(.75,tag,outer))
					st.set_uv(Vector2(t,ring))
					st.add_vertex(pose*Vector3(x+cos(angle)*radius,.06+sin(angle)*radius,-.21*sin(angle)))
		var mi := MeshInstance3D.new()
		mi.name = "BoostPad%d" % i
		mi.mesh = st.commit()
		mi.transform = origin
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.material_override = pad_material
		add_child(mi)

func pad_flash(i: int, k: float):
	if pad_material: pad_material.set_shader_parameter("hit", Vector2(i, k))
