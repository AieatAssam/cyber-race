extends SceneTree
# godot --resolution 1280x720 -s tools/switch_all.gd -- --demo --stage=city --balanced
# Cycles the menu through every location and prints how long each switch blocks.
var todo := ["preserve","moon","ocean","hekla","orbit","city"]
var t0 := 0
var worst := 0
var last := 0

func _initialize():
	change_scene_to_file("res://main.tscn")

func _process(_delta):
	var now := Time.get_ticks_msec()
	if last: worst = maxi(worst, now - last)
	last = now
	if not current_scene or current_scene.warming or not current_scene.console: return false
	var menu = current_scene.console
	if menu.loading: return false
	if t0:
		print("Switched to ", current_scene.track.stage, " in ", now - t0, " ms, longest frame ", worst, " ms")
		assert(current_scene.track.stage == todo[0])
		todo.pop_front()
		t0 = 0
	if todo.is_empty(): return true
	menu.open("Title")
	menu.selected_stage = todo[0]
	t0 = now
	worst = 0
	menu.activate("Race")
	return false
