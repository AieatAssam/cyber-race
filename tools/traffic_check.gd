extends SceneTree
# godot --headless -s tools/traffic_check.gd
# Check moving scenery against the lane, including jumps, manual hops and orbital wings.
var hits := {}
var checks := 0

func check(path, station:float, pose:Transform3D, craft:Node3D, key:String):
	var hull:MeshInstance3D=craft.get_child(0)
	var bounds:=hull.mesh.get_aabb()
	var origin:=pose*bounds.get_center()
	var ds:float=path.frame(station).basis.z.dot(path.frame(station).origin-origin)
	var centre:=roundi(station+ds)
	var extent:=ceili((pose*bounds).size.length()+12.)
	var width:=15. if path.stage=="orbit" else 11.
	var ceiling:=9. if path.stage=="orbit" else 6. if path.stage=="moon" else 5.
	for s in range(centre-extent,centre+extent+1,4):
		var local:Transform3D=path.frame(s).affine_inverse()*pose
		var box:AABB=local*bounds
		if box.position.z>2. or box.end.z< -2.: continue
		var road:float=path.air_height(s)
		if box.end.x< -width or box.position.x>width or box.position.y>road+ceiling or box.end.y<road: continue
		hits[key]=s
		break
	checks+=1

func _initialize():
	for stage in ["preserve","ocean","moon","hekla","orbit"]:
		var world=load("res://"+stage+".gd").new()
		if stage in ["preserve","moon"]: world.load_assets()
		for seed_id in [2062,206207]:
			var path=preload("res://track.gd").new()
			path.build(seed_id,stage)
			var fleet=preload("res://stage_traffic.gd").new()
			fleet.build(path,world)
			for p in fleet.patrols:
				for j in 32:
					fleet.update(p.at,j*TAU/(32.*p.speed))
					for body in p.node.get_children():
						check(path,p.at,p.node.transform*body.transform,body,stage+str(p.at))
			for mark in fleet.PASSES[stage][4]:
				for d in range(-420,1040,12):
					fleet.update(mark-d,(mark-d)/150.)
					for i in fleet.escorts.size():
						var body:Node3D=fleet.escorts[i]
						check(path,mark-.59*d+33*i,body.transform,body,stage+" escort "+str(mark))
			fleet.free()
			path.free()
		world.free()
	print("Traffic samples ",checks," overlaps ",hits)
	quit(int(not hits.is_empty()))
