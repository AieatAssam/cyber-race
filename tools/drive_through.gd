extends SceneTree
# godot --audio-driver Dummy -s tools/drive_through.gd -- --demo --stage=preserve
# Flies the driving line and the chase camera's line through the real triangles of the built stage and
# lists every surface that crosses them: a wall, cap or bulkhead the player would drive through.
# It also drops a line from the roof to just above the tyres' contact: a ramp or slab the car would sink into.
# Needs a window: headless Godot keeps no MultiMesh transforms, so batched scenery would go untested.
const STEP := 4.
const CELL := 48.
const SOFT := ["Label3D","GPUParticles3D","CPUParticles3D","Decal"]
var lines := []   # [s, from, to]
var grid := {}
var hits := {}
var faces := {}
var where := {}
var tested := 0

func _initialize():
	call_deferred("check")

func up(track,s: float) -> float: return track.air_height(s)+track.ramp_lift(s)

func key(p: Vector3) -> Vector3i: return Vector3i((p/CELL).floor())

func check():
	assert(DisplayServer.get_name()!="headless","Run this with a window")
	var game=load("res://main.tscn").instantiate()
	root.add_child(game)
	while not game.race or game.race.elapsed<.1: await process_frame
	var race=game.race
	var track=race.track
	for s in range(40,12960,int(STEP)):
		var a: Transform3D=track.frame(s)
		var b: Transform3D=track.frame(s+STEP)
		for x in [-7.,0.,7.]:
			for y in [1.3,3.2]:
				var from: Vector3=a*Vector3(x,y+up(track,s),0)
				var to: Vector3=b*Vector3(x,y+up(track,s+STEP),0)
				var i := lines.size()
				lines.append([s,from,to,"%.0f m across, %.1f m up"%[x,y]])
				var k := key(from)
				if not grid.has(k): grid[k]=[]
				grid[k].append(i)
			var i := lines.size()
			lines.append([s,a*Vector3(x,1.2+up(track,s),0),a*Vector3(x,.2+up(track,s),0),"sunk %.0f m across"%x])
			var k := key(lines[i][1])
			if not grid.has(k): grid[k]=[]
			grid[k].append(i)
	var skip: Array=[race.player]+race.opponents
	walk(game,skip)
	var names := hits.keys()
	names.sort()
	for n in names:
		var at: Array=hits[n]
		print("CROSS %s: %d m to %d m, %d hits, last %s"%[n,at.min(),at.max(),at.size(),where[n]])
	print("Drive-through check: %d instances near the road, %d surfaces cross it"%[tested,hits.size()])
	quit()

func walk(n: Node,skip: Array):
	if n in skip or n.get_class() in SOFT or n.name.begins_with("BoostPad"): return
	if n is Node3D and not n.visible: return
	# The preserve's horizon copy of the hills: its shader discards everything near the camera.
	if n is MeshInstance3D and n.material_override is ShaderMaterial and n.material_override.get_shader_parameter("distant")==true: return
	if n is MeshInstance3D and n.mesh: solid(n.mesh,n.global_transform,label(n,n.mesh))
	elif n is MultiMeshInstance3D and n.multimesh and n.multimesh.mesh:
		var mm: MultiMesh=n.multimesh
		var count: int=mm.instance_count if mm.visible_instance_count<0 else mm.visible_instance_count
		for i in count: solid(mm.mesh,n.global_transform*mm.get_instance_transform(i),label(n,mm.mesh))
	for c in n.get_children(): walk(c,skip)

func label(n: Node,mesh: Mesh) -> String:
	var m: Material=n.material_override if n.material_override else (mesh.surface_get_material(0) if mesh.get_surface_count() else null)
	var look := ""
	if m is ShaderMaterial and m.shader: look=m.shader.resource_path.get_file()
	elif m and m.resource_name: look=m.resource_name
	elif m is BaseMaterial3D: look="plain "+m.albedo_color.to_html()
	var size := mesh.get_aabb().size
	return "%s %s %.1f x %.1f x %.1f m"%[mesh.resource_name if mesh.resource_name else String(n.name),look,size.x,size.y,size.z]

func solid(mesh: Mesh,t: Transform3D,what: String):
	var box := mesh.get_aabb()
	if absf(t.basis.determinant())<1e-9: return
	var world := (t*box).grow(STEP)
	var lo := key(world.position)
	var hi := key(world.end)
	var near := []
	if (hi.x-lo.x+1)*(hi.y-lo.y+1)*(hi.z-lo.z+1)<200:
		for x in range(lo.x,hi.x+1):
			for y in range(lo.y,hi.y+1):
				for z in range(lo.z,hi.z+1): near.append_array(grid.get(Vector3i(x,y,z),[]))
	else: near=range(lines.size())
	if near.is_empty(): return
	var back := t.affine_inverse()
	var asked := false
	for i in near:
		var from: Vector3=back*lines[i][1]
		var to: Vector3=back*lines[i][2]
		if not box.grow(.01).intersects_segment(from,to): continue
		if not faces.has(mesh): faces[mesh]=mesh.generate_triangle_mesh()
		if not faces[mesh]: return
		if not asked: tested+=1
		asked=true
		if faces[mesh].intersect_segment(from,to).is_empty(): continue
		if not hits.has(what): hits[what]=[]
		hits[what].append(lines[i][0])
		where[what]="%s, piece at %s sized %s"%[lines[i][3],t.origin.round(),(box.size*t.basis.get_scale()).snappedf(.1)]
