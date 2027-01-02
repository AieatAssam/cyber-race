extends SceneTree
# godot --audio-driver Dummy -s tools/finish_check.gd -- --stage=city --demo --balanced [--phone] [--out=DIR]
# Every button on the finish screen, its keys, and Replay. Needs a window. Does not touch saves.
var step:=0
var wait:=0
var credits:=0
var out:=""

func _initialize():
	if "--demo" not in OS.get_cmdline_user_args() or DisplayServer.get_name()=="headless":
		push_error("Finish check requires --demo and a display")
		quit(1)
		return
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out=a.get_slice("=",1)
	change_scene_to_file("res://main.tscn")

func key(menu,code):
	var e:=InputEventKey.new()
	e.keycode=code
	e.pressed=true
	menu._input(e)

func shot(name):
	if out!="": current_scene.snapshot(out+"/"+name+".png")

func check(ok:bool,what:String):
	if ok: return
	push_error("FINISH CHECK FAILED: "+what)
	quit(1)

func _process(_delta):
	var game=current_scene
	if not game or game.warming or not game.console or is_instance_valid(game.shutter): return false
	var menu=game.console
	var race=game.race
	if step==0:
		if race.film.size()<60: return false
		race.place=2
		race.finished=true
		race.result_time=2.
		credits=race.credits
		race._results(80.,2,true,160.,0.)
		race.offer=false
		step=1
		wait=60
		return false
	wait-=1
	if wait>0: return false
	wait=20
	step+=1
	var base:=["Retry","Garage","Replay","Title"]
	match step:
		2:
			check(race.won>0 and race.credits==credits+race.won,"prize money is paid at once")
			race.offer=true
			check(menu.page=="Results" and menu.rows()==base+["Raise"],"podium buttons "+str(menu.rows()))
			shot("podium")
			key(menu,KEY_RIGHT); key(menu,KEY_DOWN)
			check(menu.index==4,"down goes to the short last row")
			key(menu,KEY_DOWN)
			check(menu.index==4,"down stops at the last row")
			key(menu,KEY_UP)
			check(menu.index==0,"up returns to the first row")
			key(menu,KEY_F); key(menu,KEY_N)
			check(menu.page=="Results" and race.finished and not menu.loading,"F and N do nothing")
			key(menu,KEY_B)
			check(menu.rows()==base+["Raise"],"B does nothing")
			race.offer=false
		3:
			game.tour_index=0
			race.offer=true
		4:
			check(menu.rows()==["Next race"]+base+["Raise"],"tour buttons "+str(menu.rows()))
			shot("tour")
			game.tour_index=-1
			race.offer=false
			race.trial=true
		5:
			check(menu.rows()==base,"trial buttons "+str(menu.rows()))
			shot("trial")
			race.trial=false
			race.controls.touch=true
			menu.activate("Replay")
			wait=90
		6:
			check(menu.page=="Replay" and menu.play>1.,"replay plays")
			shot("replay")
			menu.back()
			check(menu.page=="Results" and race.finished,"replay returns to the finish screen")
			race.controls.touch=false
			menu.open("Title")
		7:
			check(not menu.rows().has("Daily"),"no daily race in the menu")
			shot("title")
			menu.open("Driving")
		8:
			shot("driving")
			check(menu.pages.Driving.has("Steering")==(menu.phone or DisplayServer.is_touchscreen_available()),"touch settings follow the screen")
			menu.open("Accessibility")
		9:
			shot("accessibility")
			menu.open("Results")
			race.result_time=2.
			key(menu,KEY_R)
			check(menu.page=="" and not race.finished and race.countdown>0.,"R races again")
			print("Finish screen passed")
			finish(race)
			step=100
	return false

func finish(race):
	wait=1<<30
	await race.sound.shutdown()
	quit()
