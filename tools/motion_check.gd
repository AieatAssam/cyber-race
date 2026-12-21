extends SceneTree
# godot --headless --audio-driver Dummy --fixed-fps 144 -s tools/motion_check.gd -- --demo
# At 144 Hz every drawn frame must advance the car and camera by an even amount,
# and every simulation tick must start from the exact simulated state.
class Probe extends Node:
	var race
	var steps := []
	var gaps := []
	var last := Vector3.ZERO
	func _process(_dt): # Last in the frame: exactly what is drawn.
		var at: Vector3 = race.player.global_position
		steps.append(at.distance_to(last))
		gaps.append(at.distance_to(race._chase_camera.global_position))
		last = at

func _initialize():
	call_deferred("check")

func check():
	var game=load("res://main.tscn").instantiate()
	root.add_child(game)
	while not game.race or game.race.elapsed<4.: await process_frame
	var race=game.race
	var probe:=Probe.new()
	probe.race=race
	probe.process_priority=1000
	root.add_child(probe)
	for i in 146: await process_frame
	var steps: Array=probe.steps.slice(2)
	for i in range(1,steps.size()):
		assert(absf(steps[i]-steps[i-1])<race.speed/144.*.05,"Uneven steps %.3f m, %.3f m"%[steps[i-1],steps[i]])
		assert(absf(probe.gaps[i+2]-probe.gaps[i+1])<.12,"Camera jumped against the car")
	race._restore_tick()
	assert(race.distance==race._player_s,"Blended distance leaked into the simulation")
	print("Motion checks passed: %.3f to %.3f m a frame"%[steps.min(),steps.max()])
	quit()
