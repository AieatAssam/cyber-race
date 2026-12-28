extends SceneTree
# godot --headless -s tools/copilot_check.gd -- --demo --stage=orbit
# Use the audio driver's real clock. Fixed simulation steps desync WAV playback.

func _initialize():
	if "--demo" not in OS.get_cmdline_user_args() or DisplayServer.get_name()!="headless":
		push_error("Use --headless and --demo to isolate this test from player saves.")
		quit(1)
		return
	change_scene_to_file("res://main.tscn")
	check.call_deferred()

func check():
	while not current_scene: await process_frame
	var race=current_scene.race
	race.set_physics_process(false)
	race._demo=false
	race.countdown=0.
	var radio=race.sound
	await create_timer(.35).timeout
	radio.speak("vo_boost_ready","turbo",2)
	radio.speak("vo_final_km","final",2)
	radio.speak("vo_turn_left","turn",1,7.5,.05)
	var heard: Dictionary = {}
	var bus := AudioServer.get_bus_index("Voice")
	for i in 95:
		await create_timer(.05).timeout
		if not race.paused: race.elapsed+=.05
		if i==8: race._set_paused(true)
		if i==16: race._set_paused(false)
		var db:=AudioServer.get_bus_peak_volume_left_db(bus,0)
		if radio.voice_player.playing and db > -45.:
			heard[radio.copilot_line]=maxf(heard.get(radio.copilot_line,-100.),db)
	var passed:bool=heard.has("turbo") and heard.has("final") and not heard.has("turn")
	race._reset_race()
	await process_frame
	await process_frame
	passed=passed and radio._vo_cooldowns.is_empty() and radio._vo_pending.is_empty()
	race.countdown=0.
	radio.speak("vo_online","retry",2)
	await create_timer(.15).timeout
	var prefix:String={"moon":"mn_", "preserve":"pr_", "ocean":"oc_", "hekla":"hk_"}.get(race.track.stage,"")
	passed=passed and radio.voice_player.playing and radio.voice_player.stream==radio.voice_clips["vo_"+prefix+"online"]
	race.controls.options.Copilot=0
	await create_timer(.1).timeout
	passed=passed and not radio.voice_player.playing
	race._demo=true
	await radio.shutdown()
	print(race.track.stage," voice peaks ",heard," passed ",passed)
	quit(0 if passed else 1)
