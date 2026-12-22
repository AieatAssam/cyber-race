extends SceneTree
# Offline clearance check in the same coordinate system as city.gd.
# Run godot --headless --script tools/clearance.gd
class Scan extends "res://city.gd":
	var samples={}
	var hits={}
	func prepare(path):
		for s in range(0,13000,2):
			var t=path.frame(s)
			var key=floori(t.origin.z/24.)
			if not samples.has(key): samples[key]=[]
			samples[key].append([s,t.translated_local(Vector3(0,path.air_height(s)+1.5,0))])
	func module(key,t,data):
		batch(key+"L0",t,data)
	func assemble(): pass
	func batch(key,t,_custom=Color.WHITE):
		# Test fixed scenery against the swept vehicle lane, excluding actors.
		if key in ["air","drones","lift","launch"] or t.origin.length()<30: return
		# Hollow frames need separate supports, not the bounding box across the road.
		if key=="Shade": return
		if key=="Portal":
			for d in [-1,1]:
				box("support",t,Vector3(d*12.5,3,0),Vector3(3,10,2))
				box("pod",t,Vector3(d*15,2,0),Vector3(5,4,8))
			box("header",t,Vector3(0,9,0),Vector3(24,6,2))
			return
		if key=="HoloArch":
			for d in [-1,1]:
				box("arch_leg",t,Vector3(d*14.2,4.5,0),Vector3(2.2,12,2.2))
			box("arch_top",t,Vector3(0,14.8,0),Vector3(26,2.2,2.2))
			return
		if key=="Mast":
			box("post",t,Vector3(0,4.5,0),Vector3(.54,9,.54))
			box("lamp",t,Vector3(-2,8.9,0),Vector3(4.4,.6,.4))
			return
		if key=="Fusion":
			for j in 48:
				box("coil",t.rotated_local(Vector3.UP,j*TAU/48),Vector3(52,0,0),Vector3(15,10,8))
			return
		if models.has(key):
			var bounds=models[key].get_aabb()
			t=t.translated_local(bounds.get_center()).scaled_local(bounds.size)
		var half=t.basis.get_scale().abs()*.5
		if key=="glass": t.origin+=t.basis.y*.5
		var b=t.basis.orthonormalized()
		var reach=abs(b.x.z)*half.x+abs(b.y.z)*half.y+abs(b.z.z)*half.z+11
		for z in range(floori((t.origin.z-reach)/24.),floori((t.origin.z+reach)/24.)+1):
			for item in samples.get(z,[]):
				var road_frame=item[1]
				var v=road_frame.origin-t.origin
				if v.length_squared()>pow(half.length()+11,2): continue
				var lateral=road_frame.basis.x*10.
				var vertical=road_frame.basis.y*1.12
				var encroaches=true
				for test_axis in [road_frame.basis.y,road_frame.basis.x,road_frame.basis.z,b.x,b.y,b.z]:
					var span=abs(test_axis.dot(b.x))*half.x+abs(test_axis.dot(b.y))*half.y+abs(test_axis.dot(b.z))*half.z
					if abs(test_axis.dot(v))>span+abs(test_axis.dot(lateral))+abs(test_axis.dot(vertical))+.03:
						encroaches=false
						break
				if encroaches: hits[str(key," ",floori(item[0]/20.)*20)]=half
	# A ring is hollow: test it as a chain of blocks, not as the box around it.
	func hoop(t,r,key,width,depth=0.):
		for j in 48: box(key,t.rotated_local(Vector3.BACK,TAU*j/48),Vector3(0,r,0),Vector3(r*TAU/48,width,depth if depth else width))
	func flush_batches(): pass
	func group_batch(): return Node3D.new()

# THE PRESERVE: every placed structure (gates, tunnel ribs, the eco-bridge, canopy
# walks, kites, drones, animals and the rest) against the same swept lane. Scatter
# already refuses the corridor in preserve.gd; this checks the hand-placed kit.
class Wild extends "res://preserve.gd":
	var samples={}
	var hits={}
	func prepare(path):
		for s in range(0,13600,2):
			if s>=path.GAP_START and s<path.GAP_END: continue
			var t=path.frame(s)
			var key=floori(t.origin.z/24.)
			if not samples.has(key): samples[key]=[]
			samples[key].append([s,t.translated_local(Vector3(0,path.air_height(s)+1.5,0))])
	func scan(path):
		track=path
		_tables()
		load_assets()
		for rule in RULES:
			for id in rule[0]: _measure(id)
		_plan_falls()
		_plan_herds()
		tunnel()
		structures()
		for key in _placed:
			var id:String=key.get_slice("|",0)
			# Deck furniture sits on or under the road by design.
			if id in ["Subdeck","Baffle","PylonCap","PylonShaft","PylonFoot","SensorMast"]: continue
			var a:AABB=mesh(id).get_aabb()
			for t in _placed[key]:
				if id in ["Gate","TunnelRib","SeedVault"]:
					# Hollow frames: test the legs and the header, not the box across the road.
					for d in [-1,1]: test(id,t,Vector3(d*(a.size.x*.5-.6),a.size.y*.5,a.get_center().z),Vector3(1.2,a.size.y,a.size.z))
					test(id,t,Vector3(0,a.end.y-.6,a.get_center().z),Vector3(a.size.x,1.2,a.size.z))
				elif FALLBACK.get(id,[0,""])[1] in ["conifer","broadleaf"]:
					# Trees: a box per height band at that band's reach, so a crown may spread above
					# the deck. Squared to the road so the box corners do not overstate a round crown.
					var l=locate(t.origin.x,t.origin.z)
					t=Transform3D(Basis.looking_at(_fw[int(l.x)]).scaled(t.basis.get_scale()),t.origin)
					var lo=0.
					for k in 4:
						var hi:float=BANDS[k] if k<3 else _height[id]
						if hi>lo: test(id,t,Vector3(0,(lo+hi)*.5,0),Vector3(2.*_radius[id][k],hi-lo,2.*_radius[id][k]))
						lo=maxf(lo,hi)
				elif id=="EcoBridge":
					test(id,t,Vector3(0,a.end.y-1.3,a.get_center().z),Vector3(a.size.x,2.6,a.size.z))
				else: test(id,t,a.get_center(),a.size)
		for n in get_children(): n.free()
	func test(key,t,pos,size):
		t=t.translated_local(pos).scaled_local(size)
		var half=t.basis.get_scale().abs()*.5
		var b=t.basis.orthonormalized()
		var reach=abs(b.x.z)*half.x+abs(b.y.z)*half.y+abs(b.z.z)*half.z+11
		for z in range(floori((t.origin.z-reach)/24.),floori((t.origin.z+reach)/24.)+1):
			for item in samples.get(z,[]):
				var road_frame=item[1]
				var v=road_frame.origin-t.origin
				if v.length_squared()>pow(half.length()+11,2): continue
				var lateral=road_frame.basis.x*10.
				var vertical=road_frame.basis.y*1.12
				var encroaches=true
				for test_axis in [road_frame.basis.y,road_frame.basis.x,road_frame.basis.z,b.x,b.y,b.z]:
					var span=abs(test_axis.dot(b.x))*half.x+abs(test_axis.dot(b.y))*half.y+abs(test_axis.dot(b.z))*half.z
					if abs(test_axis.dot(v))>span+abs(test_axis.dot(lateral))+abs(test_axis.dot(vertical))+.03:
						encroaches=false
						break
				if encroaches: hits[str(key," ",floori(item[0]/20.)*20)]=half


# MOON: landmarks, airlocks, gates and the mass driver against the swept lane.
# Tubes, ribs, airlocks and gates are hollow frames: walls and roof are tested,
# not the box across the road. Deck furniture and the launch ramp sit on the road by design.
class Lunar extends "res://moon.gd":
	var samples={}
	var hits={}
	func prepare(path):
		for s in range(0,13600,2):
			if s>=path.GAP_START-30 and s<path.GAP_END: continue
			var t=path.frame(s)
			var key=floori(t.origin.z/24.)
			if not samples.has(key): samples[key]=[]
			samples[key].append([s,t.translated_local(Vector3(0,path.air_height(s)+1.5,0))])
	func scan(path):
		track=path
		_tables()
		load_assets()
		tubes()
		structures()
		for key in _placed:
			var id:String=key.get_slice("|",0)
			if id in ["TubeFloor","Kerb","JumpRamp","TubePylon","TubeFoot"]: continue
			var a:AABB=mesh(id).get_aabb()
			if models.has(id+"_glass"): a=a.merge(models[id+"_glass"].get_aabb())
			for t in _placed[key]:
				if id in ["Tube","TubeRib","Airlock","Gate"]:
					for d in [-1,1]: test(id,t,Vector3(d*(a.size.x*.5-.6),a.get_center().y,a.get_center().z),Vector3(1.2,a.size.y,a.size.z))
					test(id,t,Vector3(0,a.end.y-.6,a.get_center().z),Vector3(a.size.x,1.2,a.size.z))
				else: test(id,t,a.get_center(),a.size)
		for n in get_children(): n.free()
	func test(key,t,pos,size):
		t=t.translated_local(pos).scaled_local(size)
		var half=t.basis.get_scale().abs()*.5
		var b=t.basis.orthonormalized()
		var reach=abs(b.x.z)*half.x+abs(b.y.z)*half.y+abs(b.z.z)*half.z+11
		for z in range(floori((t.origin.z-reach)/24.),floori((t.origin.z+reach)/24.)+1):
			for item in samples.get(z,[]):
				var road_frame=item[1]
				var v=road_frame.origin-t.origin
				if v.length_squared()>pow(half.length()+11,2): continue
				var lateral=road_frame.basis.x*10.
				var vertical=road_frame.basis.y*1.12
				var encroaches=true
				for test_axis in [road_frame.basis.y,road_frame.basis.x,road_frame.basis.z,b.x,b.y,b.z]:
					var span=abs(test_axis.dot(b.x))*half.x+abs(test_axis.dot(b.y))*half.y+abs(test_axis.dot(b.z))*half.z
					if abs(test_axis.dot(v))>span+abs(test_axis.dot(lateral))+abs(test_axis.dot(vertical))+.03:
						encroaches=false
						break
				if encroaches: hits[str(key," ",floori(item[0]/20.)*20)]=half

# OCEAN: sea-wall kit, curtain gate, tube, shaft rings and the Halcyon ring road.
# The sea wall and ring rail are the deck itself; tube, rings and gates are hollow frames.
class Deep extends "res://ocean.gd":
	var samples={}
	var hits={}
	func prepare(path):
		for s in range(0,13600,2):
			if s>=path.GAP_START-30 and s<path.GAP_END: continue
			var t=path.frame(s)
			var key=floori(t.origin.z/24.)
			if not samples.has(key): samples[key]=[]
			samples[key].append([s,t.translated_local(Vector3(0,path.air_height(s)+1.5,0))])
	func scan(path):
		track=path
		_noise.seed=track.course_seed
		_noise.frequency=.012
		_noise.fractal_octaves=4
		load_assets()
		structures()
		for key in _placed:
			var id:String=key.get_slice("|",0)
			if id in ["SeaWall","SeaWallRail","RingRail","TubeSaddle","RingPylon"]: continue
			var a:AABB=mesh(id).get_aabb()
			if models.has(id+"_glass"): a=a.merge(models[id+"_glass"].get_aabb())
			for t in _placed[key]:
				if id in ["Tube","LiftRing","DivePortal","DiveTunnel","DiveWindow","FinishArch","TubeRing","TubeCollar"]:
					for d in [-1,1]: test(id,t,Vector3(d*(a.size.x*.5-.6),a.get_center().y,a.get_center().z),Vector3(1.2,a.size.y,a.size.z))
					test(id,t,Vector3(0,a.end.y-.6,a.get_center().z),Vector3(a.size.x,1.2,a.size.z))
				else: test(id,t,a.get_center(),a.size)
		for n in get_children(): n.free()
	func test(key,t,pos,size):
		t=t.translated_local(pos).scaled_local(size)
		var half=t.basis.get_scale().abs()*.5
		var b=t.basis.orthonormalized()
		var reach=abs(b.x.z)*half.x+abs(b.y.z)*half.y+abs(b.z.z)*half.z+11
		for z in range(floori((t.origin.z-reach)/24.),floori((t.origin.z+reach)/24.)+1):
			for item in samples.get(z,[]):
				var road_frame=item[1]
				var v=road_frame.origin-t.origin
				if v.length_squared()>pow(half.length()+11,2): continue
				var lateral=road_frame.basis.x*10.
				var vertical=road_frame.basis.y*1.12
				var encroaches=true
				for test_axis in [road_frame.basis.y,road_frame.basis.x,road_frame.basis.z,b.x,b.y,b.z]:
					var span=abs(test_axis.dot(b.x))*half.x+abs(test_axis.dot(b.y))*half.y+abs(test_axis.dot(b.z))*half.z
					if abs(test_axis.dot(v))>span+abs(test_axis.dot(lateral))+abs(test_axis.dot(vertical))+.03:
						encroaches=false
						break
				if encroaches: hits[str(key," ",floori(item[0]/20.)*20)]=half

# HEKLA: tundra kit, glacier ice, foundry structures, tube ribs, launch hoops and the rim.
# Barriers, viaduct and rail guides are the deck itself; gates, ribs, hoops, the ice bridge
# and the gantry are hollow frames.
class Fire extends "res://hekla.gd":
	var samples={}
	var hits={}
	func prepare(path):
		for s in range(0,13600,2):
			if s>=path.GAP_START-30 and s<path.GAP_END: continue
			var t=path.frame(s)
			var key=floori(t.origin.z/24.)
			if not samples.has(key): samples[key]=[]
			samples[key].append([s,t.translated_local(Vector3(0,path.air_height(s)+1.5,0))])
	func scan(path):
		track=path
		_noise.seed=track.course_seed
		_noise.frequency=.012
		_noise.fractal_octaves=4
		load_assets()
		structures()
		for key in _placed:
			var id:String=key.get_slice("|",0)
			if id in ["Guard","Viaduct","ViaductPier","RailGuide"]: continue
			var a:AABB=mesh(id).get_aabb()
			if models.has(id+"_glass"): a=a.merge(models[id+"_glass"].get_aabb())
			for t in _placed[key]:
				if id in ["ColliderGate","IceRib","IceBridge","BreachGate","Gantry","TubeRib","RailRing","FinishArch"]:
					for d in [-1,1]: test(id,t,Vector3(d*(a.size.x*.5-.6),a.get_center().y,a.get_center().z),Vector3(1.2,a.size.y,a.size.z))
					test(id,t,Vector3(0,a.end.y-.6,a.get_center().z),Vector3(a.size.x,1.2,a.size.z))
				else: test(id,t,a.get_center(),a.size)
		for n in get_children(): n.free()
	func test(key,t,pos,size):
		t=t.translated_local(pos).scaled_local(size)
		var half=t.basis.get_scale().abs()*.5
		var b=t.basis.orthonormalized()
		var reach=abs(b.x.z)*half.x+abs(b.y.z)*half.y+abs(b.z.z)*half.z+11
		for z in range(floori((t.origin.z-reach)/24.),floori((t.origin.z+reach)/24.)+1):
			for item in samples.get(z,[]):
				var road_frame=item[1]
				var v=road_frame.origin-t.origin
				if v.length_squared()>pow(half.length()+11,2): continue
				var lateral=road_frame.basis.x*10.
				var vertical=road_frame.basis.y*1.12
				var encroaches=true
				for test_axis in [road_frame.basis.y,road_frame.basis.x,road_frame.basis.z,b.x,b.y,b.z]:
					var span=abs(test_axis.dot(b.x))*half.x+abs(test_axis.dot(b.y))*half.y+abs(test_axis.dot(b.z))*half.z
					if abs(test_axis.dot(v))>span+abs(test_axis.dot(lateral))+abs(test_axis.dot(vertical))+.03:
						encroaches=false
						break
				if encroaches: hits[str(key," ",floori(item[0]/20.)*20)]=half

func _initialize():
	var failed=false
	for seed_id in [2062,101,247,1551,819,206207]:
		var path=load("res://track.gd").new()
		path.build(seed_id)
		var city=Scan.new()
		var parent=load("res://main.gd").new()
		parent.add_child(city)
		city.prepare(path)
		city.build(path)
		print(seed_id," ",city.hits)
		failed=failed or not city.hits.is_empty()
		for n in city.express: n.free()
		for item in city.rotors+city.vtols: item[0].free()
		parent.status.free()
		parent.sun.free()
		parent.velocity.free()
		parent.free()
		path.free()
	for seed_id in [2062,7,101,1551,819,247,206207]:
		var path=load("res://track.gd").new()
		path.build(seed_id,"preserve")
		var wild=Wild.new()
		wild.prepare(path)
		wild.scan(path)
		print("preserve ",seed_id," ",wild.hits)
		failed=failed or not wild.hits.is_empty()
		wild.free()
		path.free()
	for seed_id in [2062,7,101,1551,819,247,206207]:
		var path=load("res://track.gd").new()
		path.build(seed_id,"moon")
		var lunar=Lunar.new()
		lunar.prepare(path)
		lunar.scan(path)
		print("moon ",seed_id," ",lunar.hits)
		failed=failed or not lunar.hits.is_empty()
		lunar.free()
		path.free()
	for seed_id in [2062,7,101,1551,819,247,206207]:
		var path=load("res://track.gd").new()
		path.build(seed_id,"ocean")
		var sea=Deep.new()
		sea.prepare(path)
		sea.scan(path)
		print("ocean ",seed_id," ",sea.hits)
		failed=failed or not sea.hits.is_empty()
		sea.free()
		path.free()
	for seed_id in [2062,7,101,1551,819,247,206207]:
		var path=load("res://track.gd").new()
		path.build(seed_id,"hekla")
		var fire=Fire.new()
		fire.prepare(path)
		fire.scan(path)
		print("hekla ",seed_id," ",fire.hits)
		failed=failed or not fire.hits.is_empty()
		fire.free()
		path.free()
	quit(int(failed))
