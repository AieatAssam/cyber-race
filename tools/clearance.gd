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
	func batch(key,t,custom=Color.WHITE):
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
				var road=item[1]
				var v=road.origin-t.origin
				if v.length_squared()>pow(half.length()+11,2): continue
				var lateral=road.basis.x*10.
				var vertical=road.basis.y*1.12
				var encroaches=true
				for axis in [road.basis.y,road.basis.x,road.basis.z,b.x,b.y,b.z]:
					var span=abs(axis.dot(b.x))*half.x+abs(axis.dot(b.y))*half.y+abs(axis.dot(b.z))*half.z
					if abs(axis.dot(v))>span+abs(axis.dot(lateral))+abs(axis.dot(vertical))+.03:
						encroaches=false
						break
				if encroaches: hits[str(key," ",floori(item[0]/20.)*20)]=half
	func flush_batches(): pass
	func group_batch(): return Node3D.new()

func _initialize():
	var failed=false
	for seed_id in [2062,101,247,1551,819]:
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
	quit(int(failed))
