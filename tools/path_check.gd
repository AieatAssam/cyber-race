extends SceneTree
# godot --headless -s tools/path_check.gd [-- <stage>]
# Use the reference driver with actual chassis multipliers. Skip recording,
# rendering and sound while stepping the same 60 Hz physics and contacts.
class Driver extends "res://race.gd":
	var spec:=0
	func active_body_data() -> Dictionary: return BODIES[spec]
	func _ready():
		_demo=true
		calibrating=true
		_make_cars()
		for car in [player]+opponents: car.set_physics_process(false)
		_make_camera()
		set_physics_process(false)

func _initialize():
	call_deferred("run")

func run():
	var race=Driver.new()
	root.add_child(race)
	var failed:=false
	var count:=0
	race.roster.rng.seed=2062
	var routes=OS.get_cmdline_user_args()
	if routes.is_empty(): routes=PackedStringArray(["city","preserve","ocean","hekla","moon","orbit"])
	for stage in routes:
		for course in [2062,206207,101,1551,819,247]:
			var path=preload("res://track.gd").new()
			path.build(course,stage)
			race.track=path
			if not race.ghost: race._load_profile()
			var spans=path.gaps()
			var bodies=[]
			var hits=0
			for i in race.BODIES.size():
				race.spec=i
				race.player.set_body(race.BODIES[i])
				race._reset_race()
				race.begin_countdown()
				race.countdown=0.
				var seen={}
				for j in race.opponents.size():
					var opponent=race.opponents[j]
					var body=race.BODIES[race.roster.models[j]]
					assert(opponent.kit==body.get("kit",0) and opponent._current_model==body.glb)
					assert(opponent.paint not in seen and opponent.paint!=Color(race.LIVERY[0]))
					seen[opponent.paint]=true
					if stage=="orbit":
						opponent.animate_aero(Vector4(4000.,.5,.8,0.),1.,opponent.accent,{})
						assert(opponent.flight.last_light==opponent.accent and opponent.flight.last_color==opponent.paint)
				for idx in race.roster.models:
					if idx in bodies: failed=true
					bodies.append(idx)
				if i%2==1: bodies.clear()
				var landed=0
				var peak:=0.
				for frame in 7200:
					var before=race.distance
					var old_hits=race.barriers
					race._physics_process(1./60.)
					if race.barriers>old_hits: print("WALL ",stage," ",course," ",i," ",int(before))
					peak=maxf(peak,absf(race._lateral))
					for span in spans:
						if before<span[1] and race.distance>=span[1]: landed+=1
					if not is_finite(race.distance) or race.distance<before or race._ai_lane.min() < -7.13 or race._ai_lane.max()>7.13:
						failed=true
						break
					if race.finished: break
				if not race.finished or landed!=spans.size() or peak>=9.68 or race.barriers>0:
					failed=true
					print("PATH FAIL ",stage," ",course," ",i," at ",race.distance)
				if race.barriers:
					print("CONTACT ",stage," ",course," ",i," ",race.barriers)
				hits+=race.barriers
				count+=1
			print(stage," ",course," cars ",race.BODIES.size()," gaps ",spans.size()," contacts ",hits)
			await process_frame
			path.free()
	race.free()
	print("RUNS ",count," failed ",failed)
	quit(int(failed))
