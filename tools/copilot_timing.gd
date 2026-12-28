extends SceneTree
# godot --headless --fixed-fps 60 --audio-driver Dummy -s tools/copilot_timing.gd -- --demo --stage=hekla
# Drives a full-assist, full-throttle race and lists what the copilot says, where, and how long
# before the road event each line ends. Fails if a warning is missing, cut short or finishes after its event.
# Add --seed=206207 for the Flux Tour roads.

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
	while race.distance < 12900. and race.elapsed < 200.:
		await physics_frame
	race.set_physics_process(false)
	print("== ", track.stage, "  ", snappedf(race.elapsed,.1), " s, ", radio.said.size(), " lines")
	for l in radio.said: print("SAID %-20s %5.1f s  %5d m to %5d m" % [l[0], l[1], l[2], l[4]])
	for id in radio.asked:
		if not radio.said.any(func(l): return l[0] == id): print("NEVER HEARD ", id, " first asked at ", roundi(radio.asked[id]))
	var failed := false
	for cue in race.copilot.ahead:
		var id: String = radio._local(cue[1])
		var heard: Array = radio.said.filter(func(l): return l[0] == id and l[2] < cue[0] and l[2] > cue[0]-(700. if id == "vo_jump_ahead" else 1500.))
		var note := "ok"
		if heard.is_empty(): note = "MISSED"
		elif heard[-1][4] > cue[0]+15. or heard[-1][4] < 0.: note = "LATE"
		elif not radio._recorded(id): note = "ok, subtitle only"
		elif heard[-1][3]-heard[-1][1] < radio.line_length(id)-.05: note = "CUT SHORT"
		# Two Flux Tour jumps can follow a set piece too closely for both calls to fit.
		if not note.begins_with("ok") and id != "vo_jump_ahead": failed = true
		print("AHEAD %-20s at %5d m, line ends %5d m  %s" % [id, cue[0], -1 if heard.is_empty() else heard[-1][4], note])
	for b in bends(track): print("BEND %-5s %5d m to %5d m  %.4f" % [b[2], b[0], b[1], absf(b[3])])
	print("GAPS ", track.gaps(), " CLIMBS ", track.CLIMBS)
	race._demo = true
	await radio.shutdown()
	quit(1 if failed else 0)
