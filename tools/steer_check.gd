extends SceneTree
# How the car answers a person, on every location and steering assist level:
#   godot --headless --path . -s tools/steer_check.gd [-- hekla]
# Two drivers with real limits (a thumb that reacts a quarter of a second late and only holds five positions) plus a
# hands-off run on Full. They hold Gas and never brake. Also times a full-lock lane change from the middle of the road.
class Driver extends "res://race.gd":
	func active_body_data() -> Dictionary: return BODIES[0]
	var aid:=0
	func assist_level() -> int: return aid # touch steering would never go below Light
	func _ready():
		calibrating=true
		trial=true
		_make_cars()
		for car in [player]+opponents: car.set_physics_process(false)
		_make_camera()
		set_physics_process(false)
func _initialize():
	call_deferred("run")
var race
func begin(stage,assist):
	var path=preload("res://track.gd").new()
	path.build(2062,stage)
	race.track=path
	if not race.ghost: race._load_profile()
	race._demo=false
	race.controls.options["Steering Assist"]=assist
	race.controls.options["Auto accelerate"]=1
	race.controls.options["Auto brake"]=0
	race.controls.options["Steering"]=0
	race.controls.touch=true
	race.aid=assist
	race._reset_race()
	race.countdown=0.
	return path
func drive(stage,assist,hands,held={}):
	begin(stage,assist)
	race.controls.fingers=held
	var late=[]
	var touching=0
	var contacts=0
	var was=false
	var worst=1.
	var jerk=0.
	for frame in 9000:
		# What the driver sees now reaches the thumb 15 ticks later. It aims for the middle, using where the car is heading.
		var want=0.
		if hands: want=clampf(-(race._lateral+race._lateral_velocity*.45)*.16,-1.,1.)
		late.append(roundf(want*2.)/2.)
		if late.size()>15: race.controls.turn=late.pop_front()
		var v=race._lateral_velocity
		race._physics_process(1./60.)
		jerk=maxf(jerk,absf(race._lateral_velocity-v))
		var wall=absf(race._lateral)>=9.55
		if wall:
			touching+=1
			if not was: contacts+=1
		was=wall
		worst=minf(worst,race.health)
		if race.finished: break
	print("%-8s assist %d %-5s finish %6.1f s  wall touches %3d for %5.1f s  lowest hull %3d%%  hardest sideways jolt %4.1f m/s" % [stage,assist,"thumb" if hands else "none" if held.is_empty() else "slide",race.elapsed if race.finished else -1.,contacts,touching/60.,roundi(worst*100.),jerk])
func lane_change(assist):
	begin("city",assist)
	race.controls.turn=0.
	race._player_s=700.
	race.distance=700.
	race.speed=125.
	race._lateral=-3.
	race._yaw=0.
	race._lateral_velocity=0.
	race.controls.turn=1.
	var first=-1
	for frame in 120:
		race._physics_process(1./60.)
		if first<0 and race._lateral>-2.5: first=frame+1
		if race._lateral>=3.:
			print("lane change, assist ",assist,": moves half a metre after ",roundi(first*16.67)," ms, 6 m after ",roundi((frame+1)*16.67)," ms, sideways at ",snappedf(race._lateral_velocity,.1)," m/s")
			return
	print("lane change, assist ",assist,": only reached ",snappedf(race._lateral,.1)," m in 2 s")
# Hold the car against the wall for three seconds, then steer away.
func scrape(assist):
	begin("city",assist)
	race._player_s=700.
	race.distance=700.
	race.speed=125.
	race.controls.turn=1.
	var out=0
	var back=0.
	for frame in 400:
		if race._lateral>9.6: out+=1
		if out>180: race.controls.turn=-1.
		race._physics_process(1./60.)
		if out>5 and out<=180: back=minf(back,race._lateral_velocity)
		if out>180 and race._lateral<8.6:
			print("scrape, assist ",assist,": three seconds on the wall leaves ",roundi(race.speed)," of 125 m/s and ",roundi(race.health*100.),"% hull, thrown back at ",snappedf(-back,.1)," m/s, clear of the wall ",roundi((out-180)*16.67)," ms after steering away, hits counted ",race.barriers)
			return
	print("scrape, assist ",assist,": never left the wall, lateral ",race._lateral)
func run():
	race=Driver.new()
	root.add_child(race)
	var routes=OS.get_cmdline_user_args()
	if routes.is_empty(): routes=PackedStringArray(["city","preserve","ocean","hekla","moon","orbit"])
	for a in 3: lane_change(a)
	for a in 2: scrape(a)
	for stage in routes:
		for a in 3: drive(stage,a,true)
		drive(stage,2,false)
		drive(stage,2,false,{1:"Drift",2:"Boost"})
	quit()
