extends SceneTree
# How the car answers a person, on every location and steering assist level:
#   godot --headless --path . -s tools/steer_check.gd [-- hekla]
# A simulated thumb reacts a quarter of a second late and only holds five positions; it keeps the middle of the road on Gas
# and never brakes. No rivals. Fails if the car cannot be driven like that, throws the driver back or wears itself out.
class Driver extends "res://race.gd":
	var aid:=0
	var spec:=0
	func assist_level() -> int: return aid
	func active_body_data() -> Dictionary: return BODIES[spec]
	func _ready():
		calibrating=true
		trial=true
		_make_cars()
		for car in [player]+opponents: car.set_physics_process(false)
		_make_camera()
		set_physics_process(false)
var race
var failed:=false
func _initialize():
	call_deferred("run")
func expect(ok,what):
	if ok: return
	failed=true
	print("FAILED  ",what)
func begin(stage,assist,course=2062):
	var path=preload("res://track.gd").new()
	path.build(course,stage)
	race.track=path
	if not race.ghost: race._load_profile()
	race._demo=false
	race.controls.options.merge({"Auto accelerate":1,"Auto brake":0,"Steering":0},true)
	race.controls.touch=true
	race.controls.fingers={}
	race.controls.turn=0.
	race.aid=assist
	race.spec=0
	race._reset_race()
	race.countdown=0.
func at(s,speed):
	race._player_s=s
	race.distance=s
	race.speed=speed
func step(n:=1):
	for i in n: race._physics_process(1./60.)
# hands: 1 thumb, 0 none, -1 or 1. held over by over=.
func drive(stage,assist,label,opts={}):
	begin(stage,assist)
	race.controls.fingers=opts.get("held",{})
	race.controls.options["Auto brake"]=opts.get("brake",0)
	race.spec=opts.get("spec",0)
	var late=[]
	var back:=0.
	var widest:=0.
	var drift:=0
	for frame in 9000:
		var want=opts.get("over",0.)
		if opts.get("thumb",false): want=clampf(-(race._lateral+race._lateral_velocity*.45)*.16,-1.,1.)
		late.append(roundf(want*2.)/2.)
		if late.size()>15: race.controls.turn=late.pop_front()
		var hits=race.barriers
		step()
		# The tick a wall is met: any speed back towards the road is a bounce.
		if race.barriers>hits: back=maxf(back,-race._lateral_velocity*signf(race._lateral))
		widest=maxf(widest,absf(race._lateral))
		if race._drifting: drift+=1
		if race.finished: break
	var name="%s %s %s"%[stage,["Off","Light","Full"][assist],label]
	print("%-28s finish %6.1f s  walls %2d  hull %3d%%  widest %4.1f m  drifting %4.1f s" % [name,race.elapsed if race.finished else -1.,race.barriers,roundi(race.health*100.),widest,drift/60.])
	expect(race.finished,name+": never finished")
	expect(back<.1,name+": thrown back at %.1f m/s"%back)
	# With no assist an occasional brush is the driver's own doing.
	if assist>0: expect(race.barriers==0,name+": hit a wall")
	else: expect(race.barriers<=10 and race.health>.6,name+": too hard to keep off the walls")
	if label=="hands off, slide held": expect(drift==0,name+": drifted without steering")
func lane_change(assist,speed):
	begin("city",assist)
	at(700.,speed)
	race._lateral=-3.
	race.controls.turn=1.
	var first:=0
	var frames:=0
	while race._lateral<3. and frames<120:
		step(); frames+=1
		if not first and race._lateral>-2.5: first=frames
	print("lane change at %d m/s, assist %d: moving after %d ms, 6 m across after %d ms" % [speed,assist,roundi(first*16.67),roundi(frames*16.67)])
	expect(first*16.67<=300. and frames*16.67<=1000.,"lane change too slow")
# Three seconds against the wall, let go for three, then steer away.
func scrape(assist):
	begin("city",assist)
	at(700.,125.)
	race.controls.turn=1.
	while race.barriers==0 and race.distance<1500.: step()
	if race.barriers==0:
		print("scrape, assist ",assist,": the assist kept the car off the wall")
		return
	step(180)
	var hull=race.health
	var pace=race.speed
	at(700.,race.speed) # back to the straight
	race.controls.turn=0.
	step(180)
	var rested=race.health
	race.controls.turn=-1.
	var frames:=0
	while absf(race._lateral)>8.6 and frames<120: step(); frames+=1
	print("scrape, assist %d: three seconds takes the hull to %d%% at %d m/s, letting go for three more leaves %d%%, clear %d ms after steering away" % [assist,roundi(hull*100.),roundi(pace),roundi(rested*100.),roundi(frames*16.67)])
	expect(hull<.95 and hull>.4,"scraping should wear the hull, slowly")
	# With no assist the road itself still turns into the car.
	expect(hull-rested<(.05 if assist else .1),"letting go still wears the hull")
	expect(frames*16.67<=350.,"slow to leave the wall")
# A drift answers the stick itself, so holding it over keeps the drift charging.
func drift(assist):
	begin("city",assist)
	at(700.,125.)
	race._lateral=-7.
	race.controls.turn=1.
	race.controls.fingers={1:"Drift"}
	var held:=0
	while held<70:
		step()
		if not race._drifting: break
		held+=1
	print("drift, assist %d: held for %.1f s with the stick over, tier %d" % [assist,held/60.,race.drift_tier])
	expect(held>=60,"the drift ended by itself")
func run():
	race=Driver.new()
	root.add_child(race)
	var routes=OS.get_cmdline_user_args()
	if routes.is_empty(): routes=PackedStringArray(["city","preserve","ocean","hekla","moon","orbit"])
	for a in 3:
		for speed in [40.,125.,180.]: lane_change(a,speed)
	for a in 3: scrape(a)
	for a in 3: drift(a)
	var fast:=0
	for i in race.BODIES.size():
		if race.BODIES[i].speed_mult*race.BODIES[i].boost_mult>race.BODIES[fast].speed_mult*race.BODIES[fast].boost_mult: fast=i
	for stage in routes:
		for a in 3: drive(stage,a,"thumb",{"thumb":true})
		drive(stage,0,"thumb, fastest, boost",{"thumb":true,"spec":fast,"held":{2:"Boost"}})
		drive(stage,2,"hands off, slide held",{"held":{1:"Drift",2:"Boost"}})
		drive(stage,2,"held right",{"over":1.,"brake":1})
	print("steering ","FAILED" if failed else "ok")
	quit(int(failed))
