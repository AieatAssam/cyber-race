extends Node
# Editorial cameras in the live city. Hold the grid while history converges.
func photograph(game):
	var r=game.race
	var cam=r._chase_camera
	var track=game.track
	game.console.hud.hide()
	game.console.hide()
	r.set_physics_process(false)
	game.status_time=0
	game.district.set_process(false)
	var beacon=track.frame(11260).translated_local(Vector3(13,track.air_height(11260),0))
	var views=[
		["beacon",beacon,Vector3(-2.3,1.45,2.1),Vector3.ZERO,31],
		["drone",game.district.fleet[1].transform,Vector3(1.25,.62,1.56),Vector3.ZERO,29],
		["cars",r.opponents[0].transform,Vector3(-4.65,1.84,5.31),Vector3(0,.7,.35),31],
		["wing",r.opponents[1].transform,Vector3(4.8,1.86,5.42),Vector3(0,.7,.48),30],
		["rear",r.player.transform,Vector3(-1.31,1.08,5.86),Vector3(0,.57,2.26),32],
		["people",track.frame(1900),Vector3(10.75,3.35,3.15),Vector3(16,2.62,0),38],
		["craft",track.frame(1520),Vector3(9.5,4.6,2.6),Vector3(16.5,1.5,9),32],
		["trees",track.frame(9794),Vector3(16.8,6.32,8.3),Vector3(15,5.62,0),37],
		["furniture",track.frame(98),Vector3(7.2,1.74,5),Vector3(11.45,1,0),34],
		["ribbons",track.frame(1354),Vector3(1,6,8),Vector3(-6,12,-20),44]]
	for v in views:
		cam.global_position=v[1]*v[2]
		cam.look_at(v[1]*v[3])
		cam.fov=v[4]
		for i in 18: await get_tree().process_frame
		game.snapshot("res://captures/detail-"+v[0]+".png")
	await r.sound.shutdown()
	get_tree().quit()
