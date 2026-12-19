extends SceneTree
# godot --audio-driver Dummy --fixed-fps 30 -s tools/stage_switch.gd -- --demo --stage=city --balanced --verify
var phase := 0

func _initialize():
	if "--demo" not in OS.get_cmdline_user_args() or DisplayServer.get_name()=="headless":
		push_error("Stage switch test requires --demo and a display")
		quit(1)
		return
	change_scene_to_file("res://main.tscn")

func _process(_delta):
	if not current_scene or current_scene.warming: return false
	var menu=current_scene.console
	if not menu: return false
	var race=menu.r
	if phase==0:
		menu.open("Title")
		for i in 60: menu.activate("Location")
		assert(menu.selected_stage=="city" and not race.sound.stopping)
		menu.activate("Location",-1)
		assert(menu.selected_stage=="orbit" and current_scene.track.stage=="city")
		phase=1
		menu.activate("Time Trial")
	elif phase==1 and current_scene.track.stage=="orbit":
		assert(race.trial and not race.paused and not race.opponents[0].visible)
		menu.open("Title")
		menu.activate("Race")
		assert(not race.trial and race.opponents[0].visible)
		print("Stage selection and Time Trial passed")
		phase=2
	elif phase==2 and race.distance>3650.:
		race._demo=false
		race.controls.fingers[5]="Hop"
		race.controls.fingers[6]="Gas"
		phase=3
	elif phase==3 and race.distance>3800.:
		assert(race.hop_height>5.)
		race.controls.fingers.erase(5)
		phase=4
	elif phase==4 and race.distance>4050.:
		assert(race.hop_height<.1)
		race.controls.fingers.clear()
		race._demo=true
		print("Climb and descent passed")
		phase=5
	elif phase==5 and race.distance>12000.:
		assert(race.relay_hits>0)
		print("Relay scoring passed")
		phase=6
	return false
