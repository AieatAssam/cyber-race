extends RefCounted
# The opponents' racecraft: who they are, how quick the player is and what each of them does about it.
# The demo driver and medal calibration only ever see NEUTRAL, so neither changes.

# What _drive_ai reads. These are the fixed values; think() overwrites them for a real race.
const NEUTRAL := {"on":false,"top":0.,"cap":178.,"correction":0.,"torque":0.,"reach":150.,"catch":3.5,"rate":0.,"room":.3,"lane":NAN,"slip":false,"wide":false,"give":4.,"sides":{}}
# One row per name in race.NAMES. pace: share on top of the player's expected speed. from, to: metres ahead of the
# player each one races for, early and late. slip: mistake chance, %. reach: how far off a pad is sought, m.
# rate: m/s across the road when attacking. draft, boost, defend: how well and how readily, 0 to 1.
const TRAITS := [
	{"pace":.014,"from":90.,"to":30.,"slip":4,"reach":240.,"rate":4.5,"draft":1.,"boost":1.,"defend":.9},   # Vega: quickest, shuts the door
	{"pace":.006,"from":55.,"to":10.,"slip":7,"reach":200.,"rate":5.,"draft":.8,"boost":.95,"defend":.5},  # Kestrel: attacks, gets it wrong more
	{"pace":-.001,"from":20.,"to":-5.,"slip":5,"reach":180.,"rate":3.5,"draft":1.,"boost":.75,"defend":1.}, # Oni: hard to get past
	{"pace":-.009,"from":-30.,"to":-20.,"slip":4,"reach":270.,"rate":3.,"draft":.7,"boost":.85,"defend":.3}, # Rook: tidy, works the pads
	{"pace":-.017,"from":-55.,"to":-35.,"slip":9,"reach":160.,"rate":4.,"draft":.9,"boost":.7,"defend":.35}, # Nova: lives off the slipstream
]
const PRIOR := .94 # rating assumed for a driver never seen
const LOW := .68
const HIGH := 1.14
# Tuned with tools/rival_check.gd: cruising top speed over the average speed wanted from it.
const CRUISE := 1.013
const BURN := 1.11 # boost, a little under the player's 1.15
const CATCH := .05 # the most that being 150 m from its point adds or takes

var form := PRIOR # the stored rating: reference time over the player's time, 1.0 drives like the demo driver
var rating := PRIOR # this race's estimate
var first := PRIOR # what that estimate started from
var edge := 0. # up after a win, down after finishing off the podium
var fresh := true
var minds := []

func live(race) -> bool: return race.adapt and not (race._demo or race.calibrating)

func reset(race):
	var stored = race.profile.get("form")
	fresh = stored == null
	if fresh: stored = race.reference/race.pb if race.pb > 0. and race.reference > 0. else PRIOR
	form = clampf(float(stored),LOW,HIGH)
	# A course driven before says more about this race than an average over all of them. The best is a good day, so not all of it.
	rating = form
	if not fresh and race.pb > 0. and race.reference > 0.: rating = clampf(lerpf(form,race.reference/race.pb,.75),LOW,HIGH)
	first = rating
	edge = float(race.profile.get("edge",0.))
	minds = []
	for i in race.AI_COUNT:
		minds.append({"boost":1.,"burn":0.,"pass":-1,"side":0.,"pass_t":0.,"cover_t":0.,"cover":0.,"covered":false,"sector":0,"slip":false,"wide":false,"press":0.,"erred":0,"slips":0,"wides":0,
			"boosts":0,"passes":0,"covers":0})

# Every tick: lean the estimate towards what the splits of this race say, more the further it has gone.
func watch(race, dt: float):
	var done: int = race.splits.size()
	var target := first
	if done > 0 and done <= race.ref_splits.size():
		var seen: float = clampf(race.ref_splits[done-1]/race.splits[done-1],LOW,HIGH)
		target = lerpf(first,seen,minf(1.,float(done)/race.track.SECTORS*2.5)) # all of it by 40% of the way
	rating = move_toward(rating,target,dt*.03)

# A finished career race moves what the next one starts from.
func learn(race, time: float, rank: int, lead: float):
	if not live(race) or race.reference <= 0. or time <= 0.: return
	var seen := clampf(race.reference/time,LOW,HIGH)
	form = lerpf(form,seen,.7 if fresh else .5)
	edge = clampf(edge+(clampf(lead*.008,.004,.024) if rank == 1 else (-.01 if rank >= 4 else 0.)),least(race),.035)
	race.profile.form = form
	race.profile.edge = edge

# How far losing can ease the rivals off. A higher Difficulty gives less away, so it stays harder.
func least(race) -> float: return -.035+(race.level-1)*.004

# Count the mistakes that reach the road, once each. wide: forced by a player close behind.
func erred(i: int, sector: int, wide: bool):
	if minds[i].erred == sector: return
	minds[i].erred = sector
	minds[i]["wides" if wide else "slips"] += 1

# The plan for rival i this tick.
func think(race, i: int, dt: float, plan: Dictionary):
	var t: Dictionary = TRAITS[i]
	var mind: Dictionary = minds[i]
	var s: float = race._ai_s[i]
	var v: float = race._ai_v[i]
	var lane: float = race._ai_lane[i]
	var length: float = race.track.length_m
	var progress: float = race.distance/length
	var skill := clampf((rating-.8)/.28,0.,1.)
	var back: float = s-race.distance # how far the player is behind
	var me: Array = race._box(i+1)
	plan.on = true
	plan.room = 1.6 # more air beside the player than between themselves
	plan.sides = {}

	# Pace: the speed this player is expected to average, then each rival's place around it.
	var usual: float = length/race.reference if race.reference > 0. else 165.
	var pace: float = usual*rating*(1.+maxf(edge,least(race))+t.pace+(race.level-1)*.0045)
	var late := smoothstep(0.,.8,progress)
	var error: float = race.distance+lerpf(t.from,t.to,late)+(race.level-1)*10.-s
	plan.correction = clampf(error/150.,-1.,1.)*CATCH*(1.-smoothstep(.8,1.,progress))
	plan.top = pace*CRUISE+sin(race.elapsed*.83+race._ai_phase[i])*2.5
	var fastest := 0.
	for body in race.BODIES: fastest = maxf(fastest,body.speed_mult*body.boost_mult)
	plan.cap = 157.*1.15*fastest

	# Slipstream behind any car, the player's included, by the player's own rule. None in a vacuum.
	var towed := false
	if not (race.track.stage == "moon" and race.track.vacuum(s) > 0.):
		for j in range(1 if race.finished else 0,race.AI_COUNT+1):
			if j == i+1: continue
			var ds: float = race._along(j)-s
			if ds > 0. and ds < 26. and absf(race._across(j)-lane) < 1.1+ds*.075: towed = true
	if towed:
		plan.torque += 5.5*t.draft*skill
		plan.top *= 1.+.045*t.draft*(.4+.6*skill)

	# Boost: a charge like the player's, spent in bursts when there is something to spend it on.
	mind.boost = minf(1.,mind.boost+dt*(.009+(.12 if towed else 0.)))
	for p in race.track.PADS:
		if s >= p[0] and s-v*dt < p[0] and absf(lane-p[1]) < race.track.PAD_HALF: mind.boost = minf(1.,mind.boost+.35)
	if mind.burn <= 0. and mind.boost >= 1.-.7*t.boost*(.3+.7*skill) and error > -70.:
		var attack: bool = not race.finished and back < -3. and back > -90.
		var chase := error > 35.
		var sprint := s > length-1400. and absf(back) < 250.
		if attack or chase or sprint:
			mind.burn = .5+2.2*skill
			mind.boosts += 1
	if mind.burn > 0.:
		mind.burn -= dt
		mind.boost -= dt*.33
		if mind.boost <= 0.:
			mind.boost = 0.
			mind.burn = 0.
		plan.top *= BURN
		plan.torque += 5.
		race._ai_burn[i] = maxf(race._ai_burn[i],.1)

	# Mistakes: fewer from a rival facing a good driver. One hounded for a while may also run wide. Decided once a sector.
	var pressed: bool = not race.finished and back > 3. and back < 25.
	mind.press = clampf(mind.press+(dt if pressed else -dt*.5),0.,6.)
	var sector := int(s/race.MISTAKE_SPAN)
	if sector != mind.sector:
		mind.sector = sector
		mind.slip = posmod(hash([race.track.course_seed,i,sector]),100) < t.slip*lerpf(1.6,.4,skill)
		mind.wide = mind.press > 2.5 and posmod(hash([race.track.course_seed,i,sector,"wide"]),100) < t.slip*lerpf(7.,4.,skill)
	plan.slip = mind.slip
	plan.wide = mind.wide

	plan.reach = t.reach*(.75+.5*skill)
	plan.catch = 3.5+2.*skill

	# Overtaking: held up, pick the side with room and go round. The choice holds until it is done.
	mind.pass_t -= dt
	if mind.pass >= 0:
		var ds: float = race._along(mind.pass)-s
		if ds < -14. or ds > 45. or mind.pass_t <= 0. or (race.finished and mind.pass == 0): mind.pass = -1
	if mind.pass < 0:
		for j in range(1 if race.finished else 0,race.AI_COUNT+1):
			if j == i+1: continue
			var ds: float = race._along(j)-s
			var room: float = me[0]+race._box(j)[0]+.5
			var other: float = race.speed if j == 0 else race._ai_v[j-1]
			if ds < 3. or ds > 38. or v < other-.5 or absf(race._across(j)-lane) > room: continue
			if towed and ds > 16. and v < other+3.: continue # stay in the tow a moment longer
			var best := -INF
			for side in [-1.,1.]:
				var line: float = race._across(j)+side*(room+(plan.room-.5 if j == 0 else 0.))
				var score: float = race.RIVAL_EDGE-absf(line)-absf(line-lane)*.25
				for k in range(1 if race.finished else 0,race.AI_COUNT+1):
					if k == i+1 or k == j: continue
					var near: float = race._along(k)-s
					if near > -8. and near < 35. and absf(race._across(k)-line) < room: score -= 8.
				if score > best:
					best = score
					mind.side = side
			mind.pass = j
			mind.pass_t = 2.2
			mind.passes += 1
			break
	if mind.pass >= 0:
		plan.sides[mind.pass] = mind.side
		plan.lane = race._across(mind.pass)+mind.side*(me[0]+race._box(mind.pass)[0]+(plan.room if mind.pass == 0 else .5))
		plan.rate = maxf(plan.rate,t.rate)

	# Defending: one move across per approach, only with time for the player to answer it, never alongside.
	# The line stays far enough from either wall for a car to get by.
	mind.cover_t -= dt
	if back > 70. or back < -30.: mind.covered = false
	var closing: float = race.speed-v
	if not race.finished and not mind.covered and back > 12. and back < 50. and closing > 2. and closing < 10.:
		var time := (back-6.)/closing
		if time > .9 and time < 2.8:
			mind.covered = true
			if posmod(hash([race.track.course_seed,i,sector,"cover"]),100) < 100.*t.defend*skill:
				var open: float = race.WALL-2.*race._box(0)[0]-me[0]-.4
				mind.cover = clampf(clampf(race._lateral,lane-2.6,lane+2.6),-open,open)
				mind.cover_t = 1.4
				mind.covers += 1
	if mind.cover_t > 0.:
		if back < 9.: mind.cover_t = 0.
		else:
			plan.lane = mind.cover
			plan.rate = 3.
	# Anyone gets out of the way of a car arriving far faster; the meek ones sooner.
	plan.give = 4. if t.defend < .4 else 10.

# Quick to get out of a rub: only ever away from the player.
func dodge(race, i: int, lane: float) -> float:
	var off: float = race._ai_lane[i]-race._lateral
	return 8. if not race.finished and absf(race._ai_s[i]-race.distance) < 9. and absf(off) < 5. and (lane-race._ai_lane[i])*off > 0. else 0.

# No chopping across the nose of a car that is about to arrive.
func no_chop(race, i: int, lane: float) -> float:
	var ahead: float = race._ai_s[i]-race.distance
	if race.finished or ahead <= 0. or ahead > 10.+maxf(0.,race.speed-race._ai_v[i])*1.5: return lane
	var off: float = race._ai_lane[i]-race._lateral
	if absf(off) < 3.4 or (lane-race._lateral)*signf(off) >= 3.4: return lane
	return race._lateral+signf(off)*3.4
