extends SceneTree
# godot -s tools/sound_check.gd -- --stage=moon --demo --balanced
# Godot puts the sound driver to sleep after three seconds with nothing playing, as in a slow load, and only a new
# sound wakes it. A race loaded after that must still be heard. Needs a window and a sound device (no --audio-driver
# Dummy). Plays muted and does not touch saves.
var step:=0
var since:=0

func done(ok:bool,what:String):
	print("Sound check ","passed: " if ok else "FAILED: ",what)
	quit(int(not ok))

func _initialize():
	if "--demo" not in OS.get_cmdline_user_args() or AudioServer.get_driver_name()=="Dummy":
		done(false,"needs --demo and a real sound driver")
		return
	since=Time.get_ticks_msec()

func _process(_delta):
	AudioServer.set_bus_mute(0,true)
	var waited:=Time.get_ticks_msec()-since
	if step==0:
		if waited<4500: return false
		print("Driver %s, %.1f s since it last mixed"%[AudioServer.get_driver_name(),AudioServer.get_time_since_last_mix()])
		if AudioServer.get_time_since_last_mix()<.5:
			done(false,"the driver never went to sleep, so this proves nothing")
			return false
		change_scene_to_file("res://main.tscn")
		step=1
		since=Time.get_ticks_msec()
		return false
	var game=current_scene
	if not game or not game.race or not game.race.sound:
		if waited>120000: done(false,"the race never loaded")
		return false
	if step==1:
		step=2
		since=Time.get_ticks_msec()
		return false
	var sound=game.race.sound
	if sound.mixer and AudioServer.get_time_since_last_mix()<.5 and sound.loops.values().all(func(p): return p.playing):
		done(true,"music and engine play %.1f s after the race loads"%(waited/1000.))
	elif waited>15000: done(false,"still silent 15 s after the race loaded")
	return false
