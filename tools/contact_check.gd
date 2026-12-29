extends SceneTree
# godot --headless --audio-driver Dummy -s tools/contact_check.gd [-- <stage>]
# Rams, squeezes, brake-tests and hops at real rosters. The drawn bodies, measured from their
# meshes with the aero deployed, may never overlap by more than 5 cm nor jump sideways.
const LIMIT := .05
const STEP := .3 # metres sideways in one tick beyond what the car's own lateral speed explains

class Pilot:
	# Reduced motion leaves out the barrel roll over a Flux gap: it is only drawn, and this check measures flat outlines.
	var options := {"Steering Assist":0,"Reduced motion":1}
	var touch := false
	var race
	var tick := 0
	func target() -> int:
		var best := 0
		for i in race.AI_COUNT:
			if absf(race._ai_s[i]-race.distance) < absf(race._ai_s[best]-race.distance): best = i
		return best
	# Side ram, rear ram, brake test, barrier squeeze and hopping into traffic, six seconds each.
	func play() -> int: return int(race.elapsed/6.)%5
	func steer() -> float:
		var i := target()
		var lane: float = race._ai_lane[i]
		match play():
			1,2: pass
			3: lane = 9.2*signf(lane) if absf(race._ai_s[i]-race.distance) > 4. else 0.
			_: lane += signf(lane-race._lateral)*2.
		var want := clampf((lane-race._lateral)*.05-race._lateral_velocity*.006,-.2,.2)
		var road: float = race._bend(race.track.frame(race.distance),race.track.frame(race.distance+8.))/8.
		return clampf((want-race._yaw)*5.8-road*race.speed*.6,-1.,1.)
	func gap() -> float: return race._ai_s[target()]-race.distance
	func gas() -> float: return 0. if play() == 2 and gap() > -9. else (1. if gap() > (0. if play() != 1 else -20.) else .0)
	func brake() -> bool: return play() == 2 and gap() < 4. and gap() > -12. and race.speed > 90.
	func held(what: String) -> bool:
		if what == "Boost": return gap() > 9.
		return what == "Hop" and play() == 4 and race.elapsed*2. - floorf(race.elapsed*2.) < .5

class Driver extends "res://race.gd":
	func _ready():
		_demo = true
		_make_cars()
		_make_camera()
		for car in [player]+opponents: car.set_physics_process(false)
		set_physics_process(false)
	func _process(_dt): pass
	func _save_profile(): pass
	func _record(_t,_c): pass
	func _results(_t,_r,_c,_f,_l): pass

var hulls := {}

func _initialize():
	call_deferred("run")

func hull(car: Node3D) -> PackedVector2Array:
	var id := [car._current_model,car.kit]
	if hulls.has(id): return hulls[id]
	var points := PackedVector2Array()
	for state in [Vector4(-1,0,1,0),Vector4(-1,.5,1,0),Vector4(-1,-.5,1,0)]:
		for i in 4: car.animate_aero(state,1.,Color.WHITE,{})
		for part in car._vehicle.find_children("*","MeshInstance3D",true,false):
			var pose: Transform3D = car.global_transform.affine_inverse()*part.global_transform
			for surface in part.mesh.get_surface_count():
				for v in part.mesh.surface_get_arrays(surface)[0]:
					var p: Vector3 = pose*v
					points.append(Vector2(p.x,p.z))
	hulls[id] = Geometry2D.convex_hull(points)
	return hulls[id]

func depth(a: Node3D, b: Node3D) -> float:
	var rel: Transform3D = a.global_transform.affine_inverse()*b.global_transform
	if rel.origin.length() > 7. or absf(rel.origin.y) > 1.2: return 0.
	var p := hull(a)
	var q := PackedVector2Array()
	for v in hull(b):
		var w: Vector3 = rel*Vector3(v.x,0.,v.y)
		q.append(Vector2(w.x,w.z))
	var least := INF
	for ring in [p,q]:
		for i in ring.size()-1:
			var axis: Vector2 = (ring[i+1]-ring[i]).orthogonal().normalized()
			var lo := [INF,INF]
			var hi := [-INF,-INF]
			for k in 2:
				for v in [p,q][k]:
					lo[k] = minf(lo[k],v.dot(axis))
					hi[k] = maxf(hi[k],v.dot(axis))
			least = minf(least,minf(hi[0]-lo[1],hi[1]-lo[0]))
			if least <= 0.: return 0.
	return least

func run():
	var race := Driver.new()
	root.add_child(race)
	var failed := false
	var stages = OS.get_cmdline_user_args()
	if stages.is_empty(): stages = PackedStringArray(["city","hekla","moon","orbit"])
	for stage in stages:
		for course in [2062,7,101,206207]:
			var path = preload("res://track.gd").new()
			path.build(course,stage)
			race.track = path
			if not race.ghost: race._load_profile()
			for body in {2062:[0],7:[9],101:[6],206207:[4]}[course]: # Wraith, Zenith, Vesper, Helios
				race.profile.active_body = body
				race.player.set_body(race.BODIES[body])
				var pilot := Pilot.new()
				pilot.race = race
				race.controls = pilot
				race._reset_race()
				race.roster.rng.seed = hash([course,body])
				race.roster.remaining.clear()
				race._demo = true # a silent countdown
				race.begin_countdown()
				race._demo = false
				race.countdown = 0.
				race.pressed_at = 0.
				var worst := 0.
				var where := ""
				var jump := 0.
				var leap := ""
				var hits := [0,0]
				for tick in 5400:
					var lanes: Array = [race._lateral]+race._ai_lane
					var drift: Array = [race._lateral_velocity]+race._ai_lat
					race._physics_process(1./60.)
					var now: Array = [race._lateral]+race._ai_lane
					var after: Array = [race._lateral_velocity]+race._ai_lat
					for i in 6:
						var leapt := absf(now[i]-lanes[i])-maxf(absf(drift[i]),absf(after[i]))/60.
						if leapt > jump:
							jump = leapt
							leap = "car %d at %.0f m, play %d"%[i,race.distance,pilot.play()]
					if race.impact > .35: hits[0] += 1
					if race.touched.has(true): hits[1] += 1
					var cars: Array = [race.player]+race.opponents
					for a in 6:
						if a == 0 and race.hop_height > 1.3: continue # flying over the roofs
						for b in range(a+1,6):
							var d := depth(cars[a],cars[b])
							if d > worst:
								worst = d
								where = "cars %d %d at %.0f m, play %d, hop %.2f"%[a,b,race.distance,pilot.play(),race.hop_height]
					if race.finished: break
				var bad := worst > LIMIT or jump > STEP
				failed = failed or bad
				print("%s%s %d %s: overlap %.3f m, step %.3f m (%s), hits %d, contact ticks %d, barriers %d, %s"%["FAIL " if bad else "",stage,course,race.BODIES[body].name,worst,jump,leap,hits[0],hits[1],race.barriers,where])
			await process_frame
			path.free()
	race.free()
	print("Contact checks ","FAILED" if failed else "passed")
	quit(int(failed))
