extends SceneTree
# godot --headless -s tools/flux_check.gd
func _initialize():
	var pad=preload("res://controls.gd").new()
	pad.options={"Steering":0,"Size":5,"Left handed":0,"Auto accelerate":0,"Sensitivity":5}
	for hand in 2:
		pad.options["Left handed"]=hand
		pad.arrange(Rect2(70,0,1760,860),1.)
		var wheel=pad.center("Wheel")
		var gas=pad.center("Gas")
		assert(pad.drive(0,wheel,true,false)=="Wheel")
		pad.drive(1,gas,true,false)
		pad.drive(1,gas+Vector2.RIGHT*pad.layout.Gas.z*1.15,false,false)
		assert(pad.held("Gas"))
		pad.drive(0,wheel+Vector2(5,0),false,false)
		assert(is_zero_approx(pad.turn))
		pad.drive(0,wheel+Vector2(72,0),false,false)
		var standard=pad.turn
		pad.options.Sensitivity=10
		pad.drive(0,wheel+Vector2(72,0),false,false)
		assert(pad.turn>standard)
		pad.options.Sensitivity=5
		pad.drive(0,wheel+Vector2(310,0),false,false)
		assert(is_equal_approx(pad.turn,1.))
		pad.drive(0,wheel+Vector2(150,0),false,false)
		assert(pad.turn<0.)
		pad.drive(1,pad.center("Brake"),false,false)
		assert(pad.brake() and not pad.held("Gas"))
		pad.drive(0,wheel,false,true)
		pad.tick(.2)
		assert(is_zero_approx(pad.turn) and pad.brake())
		pad.reset()
		# On glass, full lock is a centimetre of thumb, and a thumb that lands near the side still reaches it both ways.
		pad.mm=9.
		pad.edge=1900.
		var out=-1. if hand==0 else 1.
		var rim=Vector2(120. if hand==0 else 1780.,600.)
		pad.drive(0,rim,true,false)
		pad.drive(0,rim+Vector2(out*110.,0),false,false)
		assert(is_equal_approx(pad.turn,out))
		pad.drive(0,rim-Vector2(out*110.,0),false,false)
		assert(is_equal_approx(pad.turn,-out))
		pad.reset()
		# A thumb already resting there when the race starts steers as soon as it moves.
		assert(pad.drive(0,rim,false,false)=="Wheel")
		# A palm that landed first gives way to the thumb, and takes over again when the thumb lifts.
		assert(pad.drive(2,rim-Vector2(out*200.,0),true,false)=="Wheel" and pad.wheel_id==2)
		pad.drive(2,rim,false,true)
		assert(pad.wheel_id==0)
		pad.reset()
		pad.mm=0.
	var r=preload("res://race.gd").new()
	r._demo=true
	r.track=preload("res://track.gd").new()
	r.track.course_seed=r.track.FLUX_SEED
	r.ghost=Node3D.new()
	for count in [4,9,2]:
		r._reset_recording()
		r._pads_hit=range(count)
		r._results({4:82.,9:88.,2:81.}[count],1,true,160.,0.)
		assert(r.pad_bonus==floori(count/4.)*50)
		if count==9: assert(r.profile.runs[r._run_key()].time==82.)
	assert(r.profile.runs[r._run_key()].pads==9)
	for total in [502.,521.,498.]: r._record_tour(total)
	assert(r.tour_best(r.track.FLUX_SEED)==498. and r.tour_best(2062)==0.)
	r.ghost.free()
	r.track.free()
	r.free()
	print("Flux records and touch controls passed")
	quit()
