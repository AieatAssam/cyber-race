extends SceneTree
# godot -s tools/campaign_check.gd -- --stage=city --demo --balanced
# Exercise actual scene reloads and synthetic finishes without changing saves.
var leg:=0
var ticks:=0
var closing:=false

func _initialize():
	if "--demo" not in OS.get_cmdline_user_args() or DisplayServer.get_name()=="headless":
		quit(1)
		return
	change_scene_to_file("res://main.tscn")

func _process(_delta):
	if closing or not current_scene or current_scene.warming: return false
	var game=current_scene
	var menu=game.console
	var race=game.race
	if not menu or menu.loading: return false
	ticks+=1
	if ticks==1:
		menu.set_process_input(false)
		game.set_process_unhandled_key_input(false)
		race.set_process_unhandled_input(false)
		if leg==0: menu.open("Title")
	if is_instance_valid(game.shutter): return false
	if leg==0 and menu.page=="Title":
		assert(menu.limit==0 and menu.hits[-1][1]=="Quit")
		if "--gallery-title" in OS.get_cmdline_user_args(): game.snapshot("res://captures/title.png")
		menu.activate("Flux Tour" if "--flux" in OS.get_cmdline_user_args() else "Campaign")
		ticks=1
		return false
	assert(game.tour_index==leg and game.track.stage==game.TOUR[leg])
	assert(game.track.course_seed==(game.track.FLUX_SEED if "--flux" in OS.get_cmdline_user_args() else 2062))
	assert(game.tour_points==leg*500 and game.tour_time==leg*80.)
	if ticks<20: return false
	if not race.finished:
		race.countdown=0.
		race.elapsed=80.
		race.score=500
		race.place=2
		race.finished=true
		race.result_time=2.
		race._results(80.,2,true,160.,0.)
		return false
	if menu.page!="Results": return false
	print("Campaign leg ",leg+1," ",game.track.stage," results ",menu.rows())
	if leg==game.TOUR.size()-1:
		assert(not menu.rows().has("Next race") and menu.advance_in==0.)
		menu.activate("Title")
		assert(game.tour_index==-1)
		closing=true
		close_test(race)
	else:
		assert(menu.rows()[0]=="Next race" and menu.advance_in>0.)
		leg+=1
		ticks=0
		if leg%2: menu.activate("Next race")
		else: menu.advance_in=.001
	return false

func close_test(race):
	await race.sound.shutdown()
	quit()
