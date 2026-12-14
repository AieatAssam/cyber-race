extends Node3D
## Distances are metres along the centreline, including the launch corridor.
const STEP = 4.0
const START = 60
const MID = 4300
const HIGH = 8700
const WALL_START = 7500
const WALL_END = 8450
const GAP_START = 11200
const GAP_END = 11400
const GLASS_START = 9040
const GLASS_END = 9360
const RINGS = [950,5320,10580]
const STRIPS = [410,980,1560,2350,2950,3950,4650,5340,6010,6650,7350,8090,8530,9540,10100,10610,11100,11710,12200,12720]
const SECTORS = 25
var length_m := 13000.0
var frames: Array[Transform3D] = []
var course_seed := 2062

# Keep the route monotone along world -Z. Easing the oscillator's phase velocity
# to zero gives a straight approach to each rigid landmark for every seed.
func _turn_rate(s: float) -> float:
	return (smoothstep(30.,185.,s)
		- smoothstep(2780.,2980.,s) + smoothstep(4020.,4230.,s)
		- smoothstep(WALL_START-170.,WALL_START,s) + smoothstep(WALL_END,WALL_END+170.,s)
		- smoothstep(10830.,11000.,s) + smoothstep(11600.,11760.,s)
		- smoothstep(12730.,12900.,s))

# A fixed vertical profile keeps the weather transition and cloud layer aligned.
func _altitude(s: float) -> float:
	return (48. + 56.*smoothstep(150.,760.,s) - 41.*smoothstep(820.,1240.,s)
		+ 96.*smoothstep(1300.,2060.,s) - 53.*smoothstep(2190.,2730.,s)
		+ 45.*smoothstep(2740.,3000.,s) + 54.*smoothstep(4000.,4320.,s)
		+ 121.*smoothstep(4450.,5130.,s) - 72.*smoothstep(5180.,5640.,s)
		+ 123.*smoothstep(5660.,6390.,s) - 65.*smoothstep(6500.,6960.,s)
		+ 113.*smoothstep(6990.,7500.,s) + 165.*smoothstep(8230.,8850.,s)
		+ 73.*smoothstep(8930.,9720.,s) - 96.*smoothstep(9760.,10210.,s)
		+ 118.*smoothstep(10240.,10960.,s) - 77.*smoothstep(11600.,12040.,s)
		+ 148.*smoothstep(12100.,12950.,s))

func build(seed_value):
	course_seed = seed_value
	frames.clear()
	var rng = RandomNumberGenerator.new()
	rng.seed = seed_value
	var phase = rng.randf_range(-PI,PI)
	var sweep = rng.randf_range(-PI,PI)
	var p = Vector3(0,48,0)
	var u = 0.
	var prev := 0.
	for i in range(-START,ceili((length_m+680.)/STEP)):
		var s = i*STEP
		u += STEP*_turn_rate(s)
		var heading = .47*sin(u/159.+phase)+.33*sin(u/306.+sweep)+.193*sin(u/45.+2.*phase)
		var curve = (heading-prev)/STEP if i > -START else 0.
		prev = heading
		var pitch = asin((_altitude(s+STEP)-_altitude(s))/STEP)
		var adhesion = smoothstep(WALL_START,7770.,s)*(1.-smoothstep(8180.,WALL_END,s))
		var b = Basis(Vector3.UP,heading)*Basis(Vector3.RIGHT,pitch)*Basis(Vector3.BACK,curve*30.+PI*.5*adhesion)
		frames.append(Transform3D(b,p))
		p -= b.z*STEP

func frame(s:float)->Transform3D:
	var idx = clampf(s/STEP+START,0,frames.size()-1.001)
	return frames[int(idx)].interpolate_with(frames[int(idx)+1],idx-int(idx))

func air_height(s: float) -> float:
	var t := clampf(inverse_lerp(GAP_START,GAP_END,s),0.,1.)
	return 40.*t*(1.-t)

func air_pitch(s: float) -> float:
	var t := clampf(inverse_lerp(GAP_START,GAP_END,s),0.,1.)
	var release := smoothstep(GAP_START-18.,GAP_START+14.,s)
	var recovery := 1.-smoothstep(GAP_END-14.,GAP_END+18.,s)
	return .16*(1.-2.*t)*release*recovery
