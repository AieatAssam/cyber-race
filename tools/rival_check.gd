extends SceneTree
# godot --headless --audio-driver Dummy --path . -s tools/rival_check.gd [-- <stage> ...]
# The opponents against three drivers with a thumb a quarter of a second late, five races in a row each,
# once with the old fixed brain and once with the adaptive one. Margins are the player's time less the best
# rival's: below zero the player won. Writes nothing to the career.
const DRIVERS := ["weak","average","strong"]
const RACES := 5

class Pilot:
	var options := {"Steering Assist":1,"Auto accelerate":0,"Race intro":0}
	var touch := true
	var gamepad := false
	var race
	var kind := "average"
	var aim := 0.
	var turn := 0.
	var late := []
	var blocked := false
	func think():
		var lane := 0.
		var reach: float = {"weak":0.,"average":110.,"strong":220.}[kind]
		for p in race.track.PADS:
			var ahead: float = p[0]+race.track.PAD_LEN-race.distance
			if ahead > 0. and ahead < reach:
				lane = p[1]
				break
		for i in race.AI_COUNT:
			var ds: float = race._ai_s[i]-race.distance
			# The strong driver sits in a tow until close, then goes round.
			if kind == "strong" and ds > 18. and ds < 26. and absf(lane) < .5: lane = race._ai_lane[i]
		# Every driver looks before moving: the clear line nearest the one wanted, never across a car alongside.
		var best := INF
		var pick := lane
		blocked = false
		for line in [lane,-6.,-3.,0.,3.,6.,race._lateral]:
			var cost: float = absf(line-lane)+.2*absf(line-race._lateral)
			for i in race.AI_COUNT:
				var ds: float = race._ai_s[i]-race.distance
				var closing: float = race.speed-race._ai_v[i]
				var other: float = race._ai_lane[i]
				if absf(ds) < 7.:
					var away: float = signf(race._lateral-other)
					if (line-other)*away < 3.2: cost += 100.+10.*(3.2-(line-other)*away)
				elif ds > 0. and ds < 12.+maxf(0.,closing)*1.6 and absf(other-line) < 3.4: cost += 50.-ds*.3
			if cost < best:
				best = cost
				pick = line
		lane = pick
		# No clear line: stop boosting and ease off behind the car ahead.
		for i in race.AI_COUNT:
			var ds: float = race._ai_s[i]-race.distance
			var closing: float = race.speed-race._ai_v[i]
			if ds > 0. and ds < 6.+maxf(0.,closing)*1.2 and absf(race._ai_lane[i]-race._lateral) < 3. and closing > 6.: blocked = true
		aim = clampf(lane,-6.5,6.5)
		var stick := clampf(-(race._lateral-aim+race._lateral_velocity*.6)*.11,-1.,1.)
		# A reflex: never keep steering into a car about to be alongside.
		for i in race.AI_COUNT:
			var ds: float = race._ai_s[i]-race.distance
			if ds < -6. or ds > 9.: continue
			var off: float = race._ai_lane[i]-race._lateral
			if absf(off)-race._lateral_velocity*signf(off)*.5 < 3.4: stick = -signf(off)*(.5 if race._lateral_velocity*signf(off) > 0. else 0.)
		late.append(roundf(stick*2.)/2.)
		if late.size() > 15: turn = late.pop_front()
	func steer() -> float: return turn
	func gas() -> float: return 0. if blocked or kind == "weak" and fmod(race.elapsed,9.) > 7.8 else 1.
	func brake() -> bool: return false
	func held(what: String) -> bool:
		if what != "Boost" or kind == "weak" or blocked: return false
		return kind == "strong" or race.boost > .93 or (race._manual_boosting and race.boost > .55)

class Driver extends "res://race.gd":
	var damaging := 0
	var blame := {}
	var spec := 0
	func _ready():
		_demo = true # keeps _load_profile off the real career
		_make_cars()
		_load_profile()
		_make_camera()
		for car in [player]+opponents: car.set_physics_process(false)
		set_physics_process(false)
	func active_body_data() -> Dictionary: return BODIES[0 if calibrating else spec]
	func assist_level() -> int: return 1
	func _process(_dt): pass
	func _save_profile(): pass
	func _record(_t,_c): pass
	func _results(_t,_r,_c,_f,_l): pass
	var met := [0.,0.,0.,0.] # both cars' velocities before the contact changes them
	func _trade(a: int, b: int, n: Vector2):
		if a == 0: met = [_lateral_velocity,speed,_ai_lat[b-1],_ai_v[b-1]]
		super(a,b,n)
	func _touch(i: int, n: Vector2, closing: float, side: bool):
		var hull := health
		super(i,n,closing,side)
		if health < hull:
			damaging += 1
			var away := signf(_ai_lane[i]-_lateral)
			var mind: Dictionary = rivals.minds[i]
			var why := "rear-end by player" if not side else ("rival moved in" if -met[2]*away > met[0]*away else "player moved in")
			if mind.cover_t > 0.: why += ", covering"
			elif mind.pass == 0: why += ", passing player"
			elif _ai_s[i] < distance-6.: why += ", rival behind"
			why = (("new: " if profile.level == 1 else "L6: ") if adapt else "old: ")+why
			blame[why] = blame.get(why,0)+1

var race
var pilot
var failed := false

func _initialize():
	call_deferred("run")

func expect(ok,what):
	if ok: return
	failed = true
	print("FAILED  ",what)

func fresh_profile() -> Dictionary:
	return {"credits":0,"level":1,"wins":0,"heat":1.0,"pot":0,"owned":[0],"active":0,"bodies":[0],"active_body":0,"runs":{}}

func race_once(stage: String, kind: String, n: int) -> Dictionary:
	pilot = Pilot.new()
	pilot.race = race
	pilot.kind = kind
	race.controls = pilot
	var fast := 0
	for i in race.BODIES.size():
		if race.BODIES[i].speed_mult*race.BODIES[i].boost_mult > race.BODIES[fast].speed_mult*race.BODIES[fast].boost_mult: fast = i
	race.spec = fast if kind == "strong" else 0
	race.player.set_body(race.BODIES[race.spec])
	race.roster.rng.seed = hash([stage,n])
	race._demo = true # a silent countdown
	race._reset_race()
	race.begin_countdown()
	race._demo = false
	race.countdown = 0.
	race.pressed_at = 0.
	race.damaging = 0
	var ticks := 0
	var company := 0
	var swaps := 0
	var peak := 0.
	var own := 0. # the player's top speed
	var ahead := []
	for i in race.AI_COUNT: ahead.append(race._ai_s[i] > race.distance)
	while not race.finished and ticks < 12000:
		pilot.think()
		race._physics_process(1./60.)
		ticks += 1
		var near := false
		for i in race.AI_COUNT:
			var ds: float = race._ai_s[i]-race.distance
			near = near or absf(ds) < 50.
			if absf(ds) > 3. and (ds > 0.) != ahead[i]:
				ahead[i] = ds > 0.
				swaps += 1
			peak = maxf(peak,race._ai_v[i])
		company += int(near)
		own = maxf(own,race.speed)
	expect(race.finished,"%s %s never finished"%[stage,kind])
	# The finish already drove the rivals home and kept their times.
	var best := INF
	for t in race._ai_time.values(): best = minf(best,t)
	return {"place":race.place,"margin":race.elapsed-best,"time":race.elapsed,"company":float(company)/maxi(1,ticks),
		"swaps":swaps,"hits":race.damaging,"peak":peak,"own":own,"minds":race.rivals.minds.duplicate(true)}

func series(stage: String, kind: String, adapt: bool, level := 1) -> Array:
	race.adapt = adapt
	race.profile = fresh_profile()
	race.profile.level = level
	race.roster.remaining.clear()
	race.roster.previous.clear()
	var rows := []
	for n in RACES: rows.append(race_once(stage,kind,n))
	var line := "%-7s %-7s %s  " % [stage,kind,("new" if level == 1 else "L%d " % level) if adapt else "old"]
	for r in rows: line += " P%d %+5.1f" % [r.place,r.margin]
	line += "  | near %2d%%  swaps %4.1f  hits %2d  peak %3d" % [roundi(100.*mean(rows,"company")),mean(rows,"swaps"),total(rows,"hits"),roundi(rows.map(func(r): return r.peak).max())]
	if adapt: line += "  form %.3f edge %+.3f" % [race.profile.get("form",0.),race.profile.get("edge",0.)]
	print(line)
	return rows

func total(rows: Array, key: String) -> float:
	var sum := 0.
	for r in rows: sum += r[key]
	return sum
func mean(rows: Array, key: String) -> float: return total(rows,key)/maxi(1,rows.size())

func run():
	race = Driver.new()
	root.add_child(race)
	var stages := OS.get_cmdline_user_args()
	if stages.is_empty(): stages = PackedStringArray(["city","moon","ocean","hekla","orbit","preserve"])
	var all := {}
	for kind in DRIVERS:
		for brain in ["old","new"]: all[kind+brain] = []
	var hard := {"average":[],"strong":[]} # the adaptive rivals again at Difficulty 6
	for stage in stages:
		if race.track: race.track.free()
		var path = preload("res://track.gd").new()
		path.build(2062,stage)
		race.track = path
		race.controls = Pilot.new()
		race.controls.race = race
		race.profile = fresh_profile()
		race._demo = true
		race._calibrate()
		print("%s: the demo driver's reference is %.1f s" % [stage,race.reference])
		for kind in DRIVERS:
			all[kind+"old"] += series(stage,kind,false)
			all[kind+"new"] += series(stage,kind,true)
			if hard.has(kind): hard[kind] += series(stage,kind,true,6)
	print("\ndriver   brain  place  |margin|  within 3.0 s  within 3.5 s  podiums  near  swaps  hits  peak")
	for kind in DRIVERS:
		for brain in ["old","new"]:
			var rows: Array = all[kind+brain]
			var gap: float = rows.map(func(r): return absf(r.margin)).reduce(func(a,b): return a+b,0.)/rows.size()
			print("%-8s %-5s  %4.1f   %6.2f s   %3d%%          %3d%%          %2d/%d    %2d%%  %4.1f   %3d   %3d" % [kind,brain,mean(rows,"place"),gap,
				roundi(100.*rows.filter(func(r): return absf(r.margin) <= 3.).size()/rows.size()),
				roundi(100.*rows.filter(func(r): return absf(r.margin) <= 3.5).size()/rows.size()),rows.filter(func(r): return r.place <= 3).size(),rows.size(),
				roundi(100.*mean(rows,"company")),mean(rows,"swaps"),total(rows,"hits"),roundi(rows.map(func(r): return r.peak).max())])
	print("peak speed: strong player %d m/s, adaptive rivals %d m/s, fastest-car boost limit %d m/s" % [roundi(all.strongnew.map(func(r): return r.own).max()),roundi(all.strongnew.map(func(r): return r.peak).max()),roundi(157.*1.15*race.BODIES.map(func(b): return b.speed_mult*b.boost_mult).max())])
	# Difficulty: the same drivers over each series' last three races, once the rating has settled.
	for kind in hard:
		var late := func(rows: Array, key: String): 
			var picked: Array = []
			for k in rows.size():
				if k%RACES >= RACES-3: picked.append(rows[k])
			return mean(picked,key)
		var one: Array = all[kind+"new"]
		var six: Array = hard[kind]
		print("%-8s Difficulty 1: place %.2f margin %+.2f s   Difficulty 6: place %.2f margin %+.2f s" % [kind,late.call(one,"place"),late.call(one,"margin"),late.call(six,"place"),late.call(six,"margin")])
		expect(late.call(six,"margin") > late.call(one,"margin")+.3 and late.call(six,"place") > late.call(one,"place"),"Difficulty 6 is not harder than 1 for the %s driver" % kind)
	var used := []
	for i in race.AI_COUNT: used.append({"boosts":0,"passes":0,"covers":0,"slips":0,"wides":0})
	for kind in DRIVERS:
		for r in all[kind+"new"]:
			for i in race.AI_COUNT:
				for key in used[i]: used[i][key] += r.minds[i][key]
	for i in race.AI_COUNT:
		print("%-8s boost bursts %4d  moves to pass %4d  covering moves %3d  mistakes %3d  run wide under pressure %3d" % [race.NAMES[i],used[i].boosts,used[i].passes,used[i].covers,used[i].slips,used[i].wides])
		for key in ["boosts","passes","covers"]: expect(used[i][key] > 0,"%s never used %s"%[race.NAMES[i],key])
	expect(used.any(func(u): return u.wides > 0),"no rival was ever pressured into a mistake")
	var close := func(rows): return float(rows.filter(func(r): return absf(r.margin) <= 3.5).size())/rows.size()
	var size := func(rows): return rows.map(func(r): return absf(r.margin)).reduce(func(a,b): return a+b,0.)/rows.size()
	expect(close.call(all.strongnew) >= .6,"the strong driver's races are not mostly close")
	expect(size.call(all.strongnew) < size.call(all.strongold),"the strong driver still runs away")
	expect(all.weaknew.any(func(r): return r.place <= 3),"the weak driver never reaches the podium")
	expect(mean(all.weaknew,"company") >= .3,"the weak driver is left alone")
	var old_hits := 0.
	var new_hits := 0.
	for kind in DRIVERS:
		old_hits += total(all[kind+"old"],"hits")
		new_hits += total(all[kind+"new"],"hits")
	expect(new_hits <= old_hits*1.15+2.,"damaging contacts rose from %d to %d"%[old_hits,new_hits])
	print("damaging contacts by cause ",race.blame)
	print("rivals ","FAILED" if failed else "ok")
	quit(int(failed))
