extends SceneTree
# godot --headless --audio-driver Dummy -s tools/jump_check.gd [-- <stage>]
# The jump: a hop with a short dash. A driver on Light assist is put behind a rival, in its lane and a little
# quicker, at centre-to-centre gaps of 6 to 16 m, and presses Jump. It must clear that car and land ahead of it.
# Then alone on the road: jumping whenever the charge is full must gain little time and no boost.
const GAPS := [6.,7.,8.,9.,10.,11.,12.,13.,14.,16.]
const SPAM := 1.5 # seconds a whole race may gain from jumping at every chance

class Pilot:
	var options := {"Steering Assist":1,"Auto accelerate":1}
	var touch := true
	var gamepad := false
	var race
	var aim := 0.
	var turn := 0.
	var late := []
	var jump := false
	var spam := false
	# The thumb of steer_check: a quarter of a second late, five positions.
	func think():
		late.append(roundf(clampf(-(race._lateral-aim+race._lateral_velocity*.45)*.16,-1.,1.)*2.)/2.)
		if late.size() > 15: turn = late.pop_front()
	func steer() -> float: return turn
	func gas() -> float: return 1.
	func brake() -> bool: return false
	func held(what: String) -> bool: return what == "Hop" and (jump or (spam and race.jump_charge >= 1. and race.elapsed*30.-floorf(race.elapsed*30.) < .5))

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

var race
var pilot
var failed := false
var by_gap := {}

func _initialize():
	call_deferred("run")

func expect(ok,what):
	if ok: return
	failed = true
	print("FAILED  ",what)

func begin(stage: String, alone: bool):
	if race.track: race.track.free()
	var path = preload("res://track.gd").new()
	path.build(2062,stage)
	race.track = path
	if not race.ghost: race._load_profile()
	race.profile.active_body = 0
	race.player.set_body(race.BODIES[0])
	pilot = Pilot.new()
	pilot.race = race
	race.controls = pilot
	race.trial = alone
	race.calibrating = alone
	race._reset_race()
	race.roster.rng.seed = hash([stage,2062])
	race.roster.remaining.clear()
	race._demo = true # a silent countdown
	race.begin_countdown()
	race._demo = false
	race.countdown = 0.
	race.pressed_at = 0.

func step():
	pilot.think()
	race._physics_process(1./60.)

func hazard(s: float) -> String:
	for span in race.track.gaps():
		if s+60. > span[0] and s < span[1]: return "ramp"
	if race.track.adhesion(s) > .5 or race.track.climb(s) > .3: return "wall"
	return ""

# A free spot behind a rival for this gap, or -1.
func pick(gap: float) -> int:
	var best := -1
	for i in race.AI_COUNT:
		var s: float = race._ai_s[i]-gap
		if s < 400. or race._ai_s[i] > race.track.length_m-400. or race.track.airborne(s): continue
		if race.track.stage == "orbit" and race._ai_s[i] > 3100.: continue
		if absf(race._ai_lane[i]) > 6.5: continue # where the thumb can hold a lane
		var free := true
		for k in race.AI_COUNT:
			if k != i and absf(race._ai_s[k]-s) < 6.5 and absf(race._ai_lane[k]-race._ai_lane[i]) < 2.6: free = false
		if free and (best < 0 or absf(race._ai_s[i]-race.distance) < absf(race._ai_s[best]-race.distance)): best = i
	return best

func rivals(stage: String):
	begin(stage,false)
	var tries := 0
	var clear := 0
	var core := [0,0] # same lane, 7 to 14 m
	var hit := 0
	var outrun := 0
	var pace := 0.
	var others := 0
	var walls := 0
	var ahead := []
	var hover := 0.
	var notes := []
	var target := -1
	var gap := 0.
	var since := 0
	var touched := false
	var other := false
	var hits := 0
	var tag := ""
	var settle := 0
	var landed := -1
	var from := 0.
	var how := ""
	for tick in 6000:
		if race.finished: break
		if target < 0:
			pilot.aim = clampf(race._lateral,-6.,6.)
			settle += 1
			if race.elapsed > 4. and race.jump_charge >= 1. and settle > 30 and race.wreck_timer <= 0. and race.impact <= 0.:
				gap = GAPS[tries%GAPS.size()]
				var i := pick(gap)
				if i >= 0:
					target = i
					race._player_s = race._ai_s[i]-gap
					race.distance = race._player_s
					race.distance_before = race._player_s
					race._lateral = race._ai_lane[i]
					race._lateral_velocity = 0.
					race._yaw = 0.
					race.speed = maxf(race.speed,race._ai_v[i]+3.)
					race.impact = 0.
					for k in race.AI_COUNT: race.touched[k] = false
					from = race._lateral
					pilot.aim = race._lateral
					pilot.late.clear()
					pilot.turn = 0.
					pilot.jump = true
					since = 0
					touched = false
					other = false
					landed = -1
					hits = race.barriers
					tag = hazard(race._player_s)
		step()
		if target < 0: continue
		since += 1
		pilot.jump = false
		if landed < 0:
			if race.touched[target] and not touched:
				touched = true
				how = "touched it %.2f s in, %.1f m up, %.1f m behind"%[since/60.,race.hop_height,race._ai_s[target]-race.distance]
			if since == 30: pace = race.speed-race._ai_v[target]
			if since > 3 and race.hop_time <= 0. and race.hop_height <= .01: landed = since
		for k in race.AI_COUNT:
			if k != target and race.touched[k] and absf(race._ai_s[k]-race.distance) < 8.: other = true
		if landed >= 0 and since >= landed+20:
			var lead: float = race.distance-race._ai_s[target]
			var ok: bool = not touched and lead > 0.
			race.jump_charge = 1. # the refill has its own check below
			if not ok and not touched and pace < 0.:
				# Nobody jumps a car that is pulling away.
				outrun += 1
				target = -1
				settle = 0
				continue
			tries += 1
			if not by_gap.has(gap): by_gap[gap] = [0,0]
			by_gap[gap][0] += 1
			by_gap[gap][1] += int(ok)
			clear += int(ok)
			hit += int(touched)
			others += int(other)
			walls += race.barriers-hits
			hover = maxf(hover,landed/60.-race.jump_span)
			if ok: ahead.append(lead)
			if gap >= 7. and gap <= 14.:
				core[0] += 1
				core[1] += int(ok)
			var long: float = landed/60.-race.jump_span
			if not ok or other or race.barriers > hits or long > .3: notes.append("%.0f m at %.0f m%s, lane %.1f to %.1f, %.2f s over: %s%s%s"%[gap,race.distance," "+tag if tag else "",from,race._lateral,long,how if touched else ("landed %.1f m behind"%-lead if lead <= 0. else "clear")," + another car" if other else ""," + wall" if race.barriers > hits else ""])
			target = -1
			settle = 0
	ahead.sort()
	print("%-9s %2d jumps, %2d clear, %2d touched the car, %d touched another, %d more at a car pulling away, walls %d, lands %.1f to %.1f m ahead (median %.1f), longest hover %.2f s"%[stage,tries,clear,hit,others,outrun,walls,ahead[0] if ahead else 0.,ahead[-1] if ahead else 0.,ahead[ahead.size()/2] if ahead else 0.,hover])
	for n in notes: print("            ",n)
	expect(tries >= 8,stage+": too few jumps to judge")
	expect(core[1]*4 >= core[0]*3,"%s: only %d of %d same-lane jumps from 7 to 14 m cleared the car"%[stage,core[1],core[0]])
	expect(walls == 0,stage+": a jump ended in the wall")

# Alone on the road at Light assist, the thumb keeping the middle.
func alone(stage: String, spam: bool) -> Array:
	begin(stage,true)
	pilot.spam = spam
	var jumps := 0
	var was := 0.
	var peak := 0.
	for tick in 9000:
		step()
		if race.hop_time > was: jumps += 1
		was = race.hop_time
		if race.track.stage != "orbit" or race.distance < 3200.: peak = maxf(peak,race.hop_height)
		if race.finished: break
	return [race.elapsed if race.finished else -1.,jumps,race.barriers,race.health,peak]

# One jump on a straight, against the same second without it.
func single(stage: String):
	var far := []
	for jump in 2:
		begin(stage,true)
		race._player_s = 700.
		race.distance = 700.
		race.speed = 125.
		race.boost = 1.2
		pilot.jump = bool(jump)
		var top := 0.
		var flight := 0
		var gained := 0.
		var refill := -1
		for tick in 900:
			var had: float = race.boost
			step()
			if race.hop_height >= .2: gained += maxf(0.,race.boost-had) # lower than that the car may slide again
			pilot.jump = false
			top = maxf(top,race.hop_height)
			if race.hop_height > 0.: flight += 1
			if tick == 120: far.append(race.distance)
			if jump and refill < 0 and tick > 5 and race.jump_charge >= 1.: refill = tick
		if jump:
			print("%-9s one jump: %.2f m high, %.2f s in the air, %.1f m further than without, ready again after %.1f s, boost gained in the air %.3f"%[stage,top,flight/60.,far[1]-far[0],refill/60.,gained])
			expect(gained < .0001,stage+": a jump charged the boost")
			expect(refill > 0 and absf(refill/60.-race.jump_span-race.JUMP_REFILL) < .2,stage+": the jump did not recharge in its own time")
			expect(top >= race.ROOF+.5,stage+": the jump does not clear a roof")
			expect(far[1]-far[0] > 8. and far[1]-far[0] < 30.,stage+": not a short dash")

func orbit_climb():
	begin("orbit",true)
	race._player_s = 3400.
	race.distance = 3400.
	race.speed = 125.
	pilot.jump = true
	for tick in 120: step()
	var top: float = race.hop_height
	pilot.jump = false
	for tick in 120: step()
	print("orbit     held past 3200 m: climbs to %.1f m, back to %.1f m two seconds after letting go"%[top,race.hop_height])
	expect(top > 5.,"orbit: the climb to the relay rings is gone")
	expect(race.hop_height < .01,"orbit: the climb never comes down")

func run():
	race = Driver.new()
	root.add_child(race)
	var stages = OS.get_cmdline_user_args()
	if stages.is_empty(): stages = PackedStringArray(["city","preserve","ocean","hekla","moon","orbit"])
	for stage in stages: rivals(stage)
	var line := "by gap:"
	for gap in GAPS:
		if by_gap.has(gap): line += "  %d m %d/%d"%[gap,by_gap[gap][1],by_gap[gap][0]]
	print(line)
	for stage in stages: single(stage)
	for stage in stages:
		var plain := alone(stage,false)
		var spam := alone(stage,true)
		print("%-9s alone: %.2f s without, %.2f s jumping at every chance (%d jumps, %+.2f s), walls %d and %d, hull %d%% and %d%%"%[stage,plain[0],spam[0],spam[1],spam[0]-plain[0],plain[2],spam[2],roundi(plain[3]*100.),roundi(spam[3]*100.)])
		expect(spam[0] > 0. and plain[0] > 0.,stage+": never finished")
		expect(plain[0]-spam[0] < SPAM,"%s: jumping at every chance gains %.2f s"%[stage,plain[0]-spam[0]])
		expect(spam[2] <= plain[2],stage+": jumping put the car in a wall")
		expect(spam[4] < 4.,stage+": a jump went %.1f m high"%spam[4])
	if "orbit" in stages: orbit_climb()
	print("Jump checks ","FAILED" if failed else "passed")
	quit(int(failed))
