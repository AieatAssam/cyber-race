extends SceneTree
# godot --headless --fixed-fps 60 --audio-driver Dummy -s tools/copilot_timing.gd -- --demo --stage=hekla
# Drives a full-assist, full-throttle race and lists what the copilot says, where, and how long
# before the road event each line ends. Fails if a warning is missing, cut short or finishes after its event.
# Add --seed=206207 for the Flux Tour roads. Harder races, one at a time:
#   --stress=fast   the quickest car
#   --stress=surge  a slow car that goes flat out just as each warning falls due
#   --stress=dash   the quickest car, jumping just as each warning falls due
#   --stress=hurt   a hull warning asked for a second before each warning falls due

func _initialize():
	change_scene_to_file("res://main.tscn")
	check.call_deferred()

func bends(track) -> Array:
	# Runs of road bent hard enough for a sharp-turn call: [start, end, left or right, hardest].
	var out := []
	for s in range(60, 12960, 5):
		var b: float = current_scene.race._bend(track.frame(s), track.frame(s+35.))/35.
		if absf(b) <= .0046: continue
		if not out.is_empty() and s-out[-1][1] <= 60 and signf(out[-1][3]) == signf(b):
			out[-1][1] = s
			if absf(b) > absf(out[-1][3]): out[-1][3] = b
		else: out.append([s, s, "left" if b > 0. else "right", b])
	return out

# The unclaimed line said for the event at this metre: each line may answer for one event only.
func _line(radio, id: String, at: float, within: float, used: Array) -> Array:
	for l in radio.said:
		if l[0] == id and l[2] < at and l[2] > at-within and l not in used:
			used.append(l)
			return l
	return []

func check():
	while not current_scene or not current_scene.race: await process_frame
	var race = current_scene.race
	var track = race.track
	race.sound.queue_free()
	var radio = load("res://tools/copilot_radio.gd").new()
	race.sound = radio
	race.add_child(radio)
	race.controls.options["Steering Assist"] = 2
	race.controls.options["Copilot"] = 1
	race.controls.fingers[98] = "Gas"
	race.controls.fingers[99] = "Boost"
	race.countdown = 0.
	race._demo = false   # set only now, so no player save is read or written
	var stress := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stress="): stress = arg.get_slice("=",1)
	if stress in ["fast","surge","dash"]: race.profile.active_body = 9
	while race.distance < 12900. and race.elapsed < 250.:
		if stress == "surge":
			var hold := false
			for cue in race.copilot.ahead:
				var due: float = cue[0]-race.copilot._reach(cue[1], cue[3])
				if race.distance > due-500. and race.distance < due: hold = true
			if hold: race.speed = minf(race.speed, 85.)
			else: race.boost = 3.
		elif stress == "dash":
			race.controls.fingers.erase(97)
			for cue in race.copilot.ahead:
				var due: float = cue[0]-race.copilot._reach(cue[1], cue[3])
				if race.distance >= due and race.distance < cue[0]:
					race.jump_charge = 1. # every warning must hold, not one in ten seconds
					race.controls.fingers[97] = "Hop"
		elif stress == "hurt":
			for cue in race.copilot.ahead:
				var due: float = cue[0]-race.copilot._reach(cue[1], cue[3])
				if race.distance > due-race.speed and race.distance < due-race.speed+20.: radio.speak("vo_hull_warn", "WARNING", 3, 2.)
		await physics_frame
		race.health = 1. if stress != "hurt" else .4 # a hull warning rightly comes before any other line, and rivals' knocks vary
	race.set_physics_process(false)
	print("== ", track.stage, "  ", snappedf(race.elapsed,.1), " s, ", radio.said.size(), " lines")
	for l in radio.said: print("SAID %-20s %5.1f s  %5d m to %5d m" % [l[0], l[1], l[2], l[4]])
	for id in radio.asked:
		if not radio.said.any(func(l): return l[0] == id): print("NEVER HEARD ", id, " first asked at ", roundi(radio.asked[id]))
	var failed := false
	var used := []
	for cue in race.copilot.ahead:
		var id: String = radio._local(cue[1])
		var line := _line(radio, id, cue[0], 1500., used)
		var note := "ok"
		if line.is_empty(): note = "MISSED"
		# The wall release only reports what the car has just done, so its metre is not a hazard.
		elif line[4] > cue[0]+(60. if id == "vo_wall_release" else 15.) or line[4] < 0.: note = "LATE"
		elif not radio._recorded(id): note = "ok, subtitle only"
		elif line[3]-line[1] < radio.line_length(id)-.05: note = "CUT SHORT"
		if not note.begins_with("ok"): failed = true
		print("AHEAD %-20s at %5d m, line ends %5d m  %s" % [id, cue[0], -1 if line.is_empty() else line[4], note])
	# Not every turn and pad gets a call: warnings come first, and the same call is not repeated within seconds.
	var road := []
	for turn in race.copilot.turns: road.append([turn[0], "vo_turn_left" if turn[1] > 0. else "vo_turn_right"])
	for strip in track.STRIPS: road.append([float(strip), "vo_boost_pad"])
	var called := []
	for line in radio.said:
		if line[0] not in ["vo_turn_left","vo_turn_right","vo_boost_pad"]: continue
		# The first turn or pad of its kind still ahead when the words end.
		var match_at := -1.
		for event in road:
			if event[1] == line[0] and event[0] >= line[4]-15. and event[0] < line[2]+800. and (match_at < 0. or event[0] < match_at): match_at = event[0]
		called.append([line[0], match_at])
		var whole: bool = line[3]-line[1] > radio.line_length(line[0])-.05
		if match_at < 0. or (not whole and stress not in ["hurt","surge"]): failed = true
		print("ROAD %-14s for %5d m, line ends %5d m  %s" % [line[0], match_at, line[4], "LATE" if match_at < 0. else ("ok" if whole else "CUT SHORT")])
	for event in road:
		if [event[1], event[0]] not in called: print("QUIET %-14s at %5d m" % [event[1], event[0]])
	for b in bends(track): print("BEND %-5s %5d m to %5d m  %.4f" % [b[2], b[0], b[1], absf(b[3])])
	print("GAPS ", track.gaps(), " CLIMBS ", track.CLIMBS)
	race._demo = true
	await radio.shutdown()
	quit(1 if failed else 0)
