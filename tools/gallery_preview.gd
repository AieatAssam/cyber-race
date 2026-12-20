extends SceneTree
# Run via gallery.sh. Keep comparisons reproducible without seeding live races.
var frame := 0
var preview := false
var captured_drive := false

func _initialize():
	var args := OS.get_cmdline_user_args()
	preview = "--garage-shots" in args
	preload("res://grid_roster.gd").rng.seed = 2062
	change_scene_to_file("res://main.tscn")

func _process(_dt):
	if not preview or not current_scene: return false
	var game = current_scene
	if game.warming or not game.console or is_instance_valid(game.shutter): return false
	var menu = game.console
	var race = game.race
	frame += 1
	match frame:
		12:
			game.snapshot("res://captures/start-grid.png")
			menu.open("Title")
			menu.activate("Garage")
			menu.activate("Chassis", -1)
			menu.activate("Livery", 3)
			menu.activate("Aero test")
		316:
			game.snapshot("res://captures/garage-flight.png")
			menu.back()
			menu.open("")
			menu.pad.touch = true
		320:
			menu.tap(menu.pad.center("Gas"), 1)
			menu.tap(menu.pad.center("Wheel"), 2)
	if not captured_drive and race.distance >= 780.:
		game.snapshot("res://captures/touch-race.png")
		captured_drive = true
	if race.distance >= 3180.:
		game.snapshot("res://captures/flux-lotus.png")
		preview = false
		finish(race)
	return false

func finish(race):
	await race.sound.shutdown()
	quit()
