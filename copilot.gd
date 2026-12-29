extends RefCounted
# What the copilot says about the road, and when. A warning names the metre it is about. It starts early enough,
# at the current speed, for the whole line to finish before the car gets there.

# Per stage: [metre of the event, line, subtitle, seconds left after the line ends].
const AHEAD = {
	"city": [
		[7670., "vo_wall_engage", "ELECTROADHESION ENGAGED  //  VERTICAL WALL", 0.],
		[8960., "vo_wall_release", "ELECTROADHESION DISENGAGED", 0.],
		[11200., "vo_jump", "TOWER GAP AHEAD  //  MAGNETIC LAUNCH ARMED", .7]],
	"preserve": [
		[7250., "vo_pr_overpass", "WILDLIFE OVERPASS AHEAD", 1.],
		[7660., "vo_pr_falls_drop", "WATERFALL DROP AHEAD  //  HOLD IT STRAIGHT", .4],
		[9600., "vo_pr_seed_vault", "SEED VAULT PORTAL", .7],
		[10370., "vo_pr_headwall", "HEADWALL MAG-RAIL  //  ADHESION ENGAGED", .4],
		[11200., "vo_jump", "WATERFALL GORGE AHEAD  //  MAGNETIC LAUNCH ARMED", .7]],
	"moon": [
		# The rille call comes before the airlock, whose own two lines fill the road up to the first hop.
		[1740., "vo_mn_rilles", "RILLE CHAIN  //  THREE HOPS  //  LOW-G", .2],
		[2000., "vo_mn_airlock", "AIRLOCK AHEAD  //  CYCLING OUTER DOOR", .2],
		[3200., "vo_mn_crater", "CRATER PLUNGE  //  HOLD THE LINE", .2],
		[3800., "vo_mn_crater_wall", "CRATER WALL MAG-RAIL  //  ADHESION ENGAGED", .2],
		[6640., "vo_mn_mass_driver", "MASS DRIVER AHEAD", .2],
		[6900., "vo_mn_airlock", "AIRLOCK AHEAD  //  CYCLING OUTER DOOR", .2],
		[9180., "vo_mn_crater", "CRATER PLUNGE  //  HOLD THE LINE", .4],
		[10690., "vo_jump", "COPERNICUS LOW-G LEAP AHEAD  //  MAGNETIC LAUNCH ARMED", .15],
		[10950., "vo_mn_airlock", "AIRLOCK AHEAD  //  CYCLING OUTER DOOR", .2]],
	"ocean": [
		[2000., "vo_oc_wall_gap", "SEA WALL BREACHED  //  JUMP THE GAP", .7],
		[3420., "vo_oc_dive", "DIVE TUNNEL AHEAD  //  GOING UNDER", .4],
		[4400., "vo_oc_corkscrew", "CORKSCREW AHEAD  //  ADHESION LOCKED  //  ROLL WITH IT", .5],
		[8250., "vo_oc_trench", "TRENCH DIVE  //  LIGHTS ARE ALL WE HAVE", .3],
		[9790., "vo_oc_ascent", "LAUNCH SHAFT  //  VERTICAL CLIMB  //  FULL POWER TO THE SURFACE", .4],
		[10350., "vo_jump", "SURFACE BREACH AHEAD  //  MAGNETIC LAUNCH ARMED", .7]],
	"hekla": [
		[2300., "vo_hk_crevasse", "CREVASSE AHEAD  //  WE ARE GOING UNDER THE GLACIER", .6],
		[5200., "vo_hk_breach", "THERMAL BOUNDARY  //  BRACE FOR BREAKTHROUGH", .3],
		[6360., "vo_hk_hop", "VIADUCT DOWN  //  JUMP THE MAGMA LAKE", .7],
		[8200., "vo_hk_tube", "MAGMA TUBE  //  LAVA RISING ON THE RIGHT", 1.3],
		[9880., "vo_hk_rail", "LAUNCH RAIL CHARGED  //  RIDE THE ERUPTION", .3],
		[10600., "vo_jump", "ERUPTION LAUNCH AHEAD  //  MAGNETIC LAUNCH ARMED", .7]],
	"orbit": [
		[1950., "vo_mn_mass_driver", "MASS DRIVER AHEAD", .2],
		[11100., "vo_jump", "RELAY GAP AHEAD  //  MAGNETIC LAUNCH ARMED", .7]],
}
# Remarks on the place the car has just reached: [metre, line, subtitle].
const HERE = {
	"moon": [
		[300., "vo_mn_low_g", "LUNAR GRAVITY 1.62  //  TYRE LOAD DOWN  //  BRAKE EARLY"],
		[4450., "vo_mn_dust", "DUNE SEA  //  REGOLITH ON THE DECK"]],
	"ocean": [
		[300., "vo_oc_storm", "STORM SURGE ON THE SEA WALL  //  SPRAY ON THE DECK"],
		[4800., "vo_oc_deep", "WE ARE UNDER  //  HULL PRESSURE NOMINAL"],
		[6600., "vo_oc_drowned", "THE OLD COAST CITY  //  WHAT THE SEA TOOK"],
		[10900., "vo_oc_city", "WELCOME TO HALCYON  //  RING ROAD TO THE LINE"]],
	"hekla": [
		[320., "vo_hk_tundra", "POLAR NIGHT  //  ICE ON THE DECK  //  GRIP DOWN"],
		[3100., "vo_hk_glacier", "GLACIER INTERIOR  //  LIGHTS ON"],
		[5220., "vo_hk_foundry", "HEKLA FOUNDRY  //  HEAT SHIELD HOLDING"],
		[11050., "vo_hk_summit", "CALDERA RIM  //  OBSERVATORY AT THE LINE"]],
}
# Bend, in radians a metre, that counts as sharp on each stage. The city's streets turn far harder than the open
# roads, so one limit for all left the Moon and orbit with no turn calls.
const SHARP = {"city":.0046, "preserve":.0033, "moon":.0016, "ocean":.0022, "hekla":.0036, "orbit":.0013}

var race
var ahead := []
var here := []
var turns := []   # [start, 1 left or -1 right]

func _init(owner_race):
	race = owner_race
	var track = race.track
	ahead = AHEAD[track.stage].duplicate()
	for span in track.flux_spans:
		# A jump matters more than the airlock just before it, and there is only time for one call.
		ahead = ahead.filter(func(cue): return cue[0] <= span[0]-100. or cue[0] > span[0])
		ahead.append([span[0], "vo_jump_ahead", "JUMP AHEAD", .7])
	here = HERE.get(track.stage, [])
	var limit: float = SHARP[track.stage]
	var last := -999.
	var side := 0.
	for s in range(200, 12800, 5):
		var bend: float = race._bend(track.frame(s), track.frame(s+35.))/35.
		if absf(bend) <= limit: continue
		if (s-last > 60. or signf(bend) != side) and _open(track, s): turns.append([float(s), signf(bend)])
		last = s
		side = signf(bend)

# No turn calls on the wall, in the air or on the run up to a launch.
func _open(track, s: float) -> bool:
	if s > track.WALL_START-60. and s < track.WALL_END: return false
	for gap in track.gaps():
		if s > gap[0]-60. and s < gap[1]: return false
	return true

# The most metres the car could cover in this time from speed v, if it went flat out on full boost and jumped now.
# At today's speed alone, a driver who sped up during a line reached the jump before its last word.
func _cover(v: float, time: float) -> float:
	var body: Dictionary = race.active_body_data()
	var top: float = maxf(v, 181.*body.speed_mult*body.boost_mult)
	var gain: float = 30.*body.accel_mult
	var rising := minf(time, (top-v)/gain)
	return v*rising+.5*gain*rising*rising+top*(time-rising)+race.JUMP_DASH

# How far before its event a line must start to end this many seconds ahead of it.
func _reach(id: String, spare := 0.) -> float:
	return _cover(maxf(race.speed, 60.), race.sound.line_length(id)+spare)

# True if a line of this length would still be playing when the next warning is due.
# A warning can cut a routine line short, so those are judged at today's speed. Nothing cuts a hull alarm short,
# so with sure set the car is taken to go flat out.
func in_the_way(length: float, sure := false) -> bool:
	var v: float = maxf(race.speed, 60.)
	for cue in ahead:
		var due: float = cue[0]-_reach(cue[1], cue[3])
		if race.distance >= due and (race.distance >= _latest(cue) or race.sound.said_lately(cue[1])): continue
		if not sure:
			if race.distance+v*(length+.3) > due: return true
			continue
		# The car may be faster by the time this line ends, which brings the warning forward.
		var body: Dictionary = race.active_body_data()
		var later: float = maxf(v, minf(v+30.*body.accel_mult*length, 181.*body.speed_mult*body.boost_mult))
		if race.distance+_cover(v, length+.3) > cue[0]-_cover(later, race.sound.line_length(cue[1])+cue[3]): return true
	return false

# Past this metre the words would run into the event, so a delayed warning is dropped.
func _latest(cue: Array) -> float:
	return cue[0]-maxf(race.speed, 60.)*race.sound.line_length(cue[1])

func update():
	if race.elapsed < .5: return # the greeting comes first
	var s: float = race.distance
	var radio = race.sound
	for cue in ahead:
		if s >= cue[0]-_reach(cue[1], cue[3]) and s < _latest(cue): radio.speak(cue[1], cue[2], 3, 1.2 if cue[1] == "vo_jump_ahead" else 8., .05)
	for cue in here:
		if s >= cue[0] and s < cue[0]+70.: radio.speak(cue[1], cue[2], 2, 120., 6.)
	for turn in turns:
		var id := "vo_turn_left" if turn[1] > 0. else "vo_turn_right"
		if s >= turn[0]-_reach(id, 1.5) and s < turn[0]-_reach(id):
			radio.speak(id, "SHARP LEFT AHEAD" if turn[1] > 0. else "SHARP RIGHT AHEAD", 2, 7.5, .05)
			break
		# A boost pad call must not talk over a turn that is about to be called.
		if s < turn[0]-_reach(id, 1.5) and s+_reach("vo_boost_pad", .3) > turn[0]-_reach(id, 1.5) and not radio.said_lately(id): return
	for strip in race.track.STRIPS:
		if s < strip-_reach("vo_boost_pad", 2.2) or s >= strip-_reach("vo_boost_pad"): continue
		var lanes := []
		for pad in race.track.PADS:
			if absf(pad[0]-strip) < 30.:
				var lane: String = "LEFT" if pad[1] < -1. else ("RIGHT" if pad[1] > 1. else "CENTRE")
				if lane not in lanes: lanes.append(lane)
		if not lanes.is_empty(): radio.speak("vo_boost_pad", "BOOST PAD AHEAD  //  " + " + ".join(lanes), 2, 11., .05)
		break
