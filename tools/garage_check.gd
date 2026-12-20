extends SceneTree
# godot --headless -s tools/garage_check.gd
func _initialize():
	call_deferred("check")

func check():
	var r=preload("res://career.gd").new()
	r._demo=true
	var car=preload("res://car.gd").new()
	car.name="PlayerCar"
	car.showroom=true
	root.add_child(car)
	r.player=car
	r.cycle_body(-1)
	r.buy_or_equip_garage()
	assert(r.credits==100 and r.profile.active_body==0 and car.kit==0)
	r.profile.credits=100000
	for i in r.BODIES.size():
		r.cycle_body(1)
		var balance=r.credits-r.body_price
		r.buy_or_equip_garage()
		r.buy_or_equip_garage()
		assert(r.body_equipped and r.credits==balance)
		assert(car._current_model==r.BODIES[i].glb and car.kit==r.BODIES[i].get("kit",0))
		check_aero(car,i)
		assert(car.wheels.size()==4)
		for wheel in car.wheels:
			var hub=wheel.position+wheel.get_aabb().get_center()
			assert(absf(hub.x)>1. and absf(hub.z)>1.4)
			if wheel.has_meta("hub"): assert(wheel.get_meta("hub")==hub)
	assert(r.LIVERY.size()==r.ITEMS.size() and r.TRAIL.size()==r.COST.size())
	for i in r.ITEMS.size():
		r.cycle_livery(1)
		var balance=r.credits-r.price
		r.buy_or_equip_garage()
		r.buy_or_equip_garage()
		assert(r.equipped and r.credits==balance and car.paint==Color(r.LIVERY[r.selection]))
	print("Garage checks passed for %d chassis and %d finishes"%[r.BODIES.size(),r.ITEMS.size()])
	r.free()
	car.free()
	quit()

func check_aero(car,index):
	var accent=Color("21ffad")
	car.paint=Color("ac183a")
	car.animate_aero(Vector4(0.,-.9,.85,0.),1.,accent,{})
	assert(not car.flight.visible)
	if car.endurance_wing or car.kit==2:
		assert(is_equal_approx(car.wing_l,car.wing_r))
	elif car.wing_l_node:
		assert(car.wing_l>car.wing_r)
	if car.dorsal_l: assert(car.dorsal_l.rotation.z<0.)
	var before=[]
	for part in car.aero_kit.parts: before.append(part.transform)
	car.animate_aero(Vector4(800.,0.,.85,-1.),1.,accent,{})
	if car.endurance_wing:
		assert(car.endplates.size()==2 and car.endurance_wing.rotation.x>.7)
		for plate in car.endplates: assert(plate.basis.is_equal_approx(car.endurance_wing.basis))
	assert(before.size()==(0 if index<5 else 1 if car.kit==2 else 2))
	for i in before.size(): assert(not before[i].is_equal_approx(car.aero_kit.parts[i].transform))
	car.animate_aero(Vector4(1365.,0.,.9,0.),1.,accent,{})
	var rig=car.flight
	assert(rig.visible and rig.lock.x>.7 and rig.lock.y>.7)
	assert(rig.finish.get_shader_parameter("tint")==car.paint)
	assert(rig.finish.get_shader_parameter("accent")==accent)
	var pose=rig.halves[0].transform
	car.animate_aero(Vector4(4000.,.8,.9,0.),1.,accent,{})
	assert(rig.deployment==1. and rig.lock==Vector2.ZERO)
	assert(absf(rig.halves[0].rotation.z)<.03)
	assert(rig.halves[0].get_instance_shader_parameter("flap")>0.)
	assert(rig.halves[1].get_instance_shader_parameter("flap")<0.)
	car.animate_aero(Vector4(1365.,0.,.9,0.),1.,accent,{})
	assert(rig.halves[0].transform.is_equal_approx(pose))
	car.animate_aero(Vector4.ZERO,1.,accent,{})
	assert(not rig.visible)
