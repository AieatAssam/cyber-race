extends SceneTree
# Lists every shader the game builds in code, so an export with the shader baker on can compile them ahead.
#   godot --path . --audio-driver Dummy --resolution 320x180 -s tools/bake_list.gd -- --balanced
# The baker only sees materials saved in files, and nearly all of this game's are made by scripts. This builds each
# location up to its first 3D frame, collects the materials and writes shader_bake.tres, which nothing loads in the
# game. tools/store_build.sh runs it before each export. Needs a display.
const OUT="res://shader_bake.tres"
var todo:=["city","preserve","moon","ocean","hekla","orbit"]
var seen:={}
var walked:={}
var found:=[]
var main

func _initialize():
	if DisplayServer.get_name()=="headless":
		push_error("bake_list.gd needs a display")
		quit(1)
		return
	Engine.set_meta("strata_seed_initialized",true)
	main=load("res://main.gd")
	# Shaders in files, including any no location happens to use on this machine.
	var folders:=["res://"]
	while folders:
		var folder: String=folders.pop_back()
		for sub in DirAccess.get_directories_at(folder):
			if not sub.begins_with(".") and sub not in ["build","captures","tools","store"]: folders.append(folder.path_join(sub))
		for file in DirAccess.get_files_at(folder):
			if file.ends_with(".gdshader"): add_shader(load(folder.path_join(file)))
	next_stage()

func next_stage():
	main.stage=todo.pop_front()
	change_scene_to_file("res://main.tscn")

func _process(_delta):
	var game=current_scene
	# main.gd waits here with 3D off, just before the first 3D frame.
	if not game or not game.console or not root.disable_3d or game.shutter.text!="PREPARING SHADERS": return false
	collect(game)
	walked.clear()
	print("Shaders after ",game.stage,": ",found.size())
	if todo:
		next_stage()
		return false
	# The garage has its own room and every car body.
	var studio=load("res://showroom.gd").new()
	root.add_child(studio)
	for body in game.race.BODIES:
		studio.car.set_body(body)
		collect(studio)
	var list:=Resource.new()
	list.set_meta("materials",found)
	var err:=ResourceSaver.save(list,OUT)
	print("Wrote ",OUT," with ",found.size()," materials")
	quit(0 if err==OK else 1)
	return false

# Everything reachable from a node: its properties, script variables and children.
func collect(value):
	if value is Array:
		if value.is_typed() and value.get_typed_builtin()!=TYPE_OBJECT: return
		for item in value: if item is Object or item is Array or item is Dictionary: collect(item)
		return
	if value is Dictionary:
		for key in value: if value[key] is Object or value[key] is Array or value[key] is Dictionary: collect(value[key])
		return
	if not is_instance_valid(value) or value is Script or value is Texture or walked.has(value.get_instance_id()): return
	if not (value is Node or value is Resource): return
	walked[value.get_instance_id()]=true
	if value is Shader:
		add_shader(value)
		return
	if value is ShaderMaterial and value.shader: add_shader(value.shader)
	elif value is Material: add_material(value)
	if value is Mesh and not value is PrimitiveMesh:
		for i in value.get_surface_count(): collect(value.surface_get_material(i))
	for p in value.get_property_list():
		if value is GPUParticles3D and p.name.begins_with("draw_pass_") and int(p.name.get_slice("_",2))>value.draw_passes: continue
		if p.type in [TYPE_OBJECT,TYPE_ARRAY,TYPE_DICTIONARY,TYPE_NIL] and p.name not in ["script","owner","multiplayer"]:
			var held=value.get(p.name)
			if held is Object or held is Array or held is Dictionary: collect(held)
	if value is MeshInstance3D and value.mesh:
		for i in value.get_surface_override_material_count(): collect(value.get_active_material(i))
	if value is Node: for child in value.get_children(true): collect(child)

func add_shader(shader: Shader):
	var key=shader.code
	if key=="" or seen.has(key): return
	seen[key]=true
	var m:=ShaderMaterial.new()
	m.shader=shader if shader.resource_path.ends_with(".gdshader") else shader.duplicate()
	found.append(m)

# Built-in materials differ by their switches, not by their colours and pictures.
func add_material(material: Material):
	var copy: Material=material.duplicate()
	var key:=[copy.get_class()]
	for p in copy.get_property_list():
		if not p.usage&PROPERTY_USAGE_STORAGE or p.name in ["resource_name","resource_local_to_scene","script"]: continue
		var held=copy.get(p.name)
		if p.name=="next_pass":
			if held: collect(held)
			copy.set(p.name,null)
		elif held is Texture:
			# A particle material turns features on by having the texture; a surface has a switch for each.
			if material is ParticleProcessMaterial:
				var stub: Texture2D=ClassDB.instantiate(held.get_class()) if held.get_class() in ["GradientTexture1D","CurveTexture","CurveXYZTexture"] else GradientTexture1D.new()
				copy.set(p.name,stub)
				key.append([p.name,stub.get_class()])
			else: copy.set(p.name,null)
		elif p.type in [TYPE_BOOL,TYPE_INT]: key.append([p.name,held])
		elif material is ParticleProcessMaterial and p.type in [TYPE_FLOAT,TYPE_VECTOR2,TYPE_VECTOR3]: key.append([p.name,held])
		elif p.type==TYPE_FLOAT and p.name in ["grow_amount","proximity_fade_distance"]: key.append([p.name,held!=0.])
	var id:=str(key)
	if seen.has(id): return
	seen[id]=true
	found.append(copy)
