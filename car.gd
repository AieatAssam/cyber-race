extends Node3D
## Drop-in vehicle scene for the 2062 Ion Wraith. Set `paint` before add_child()
## to tint the pearl body for rival cars while preserving the emissive hardware.

@export var paint: Color = Color.WHITE

var roll=0.
var fans=[]
var extension
var tail_rest
var contact
var _vehicle: Node3D

func _ready() -> void:
	var model="car" if name=="PlayerCar" else ("Sprint" if str(name).to_int()%2 else "Endurance")
	var packed: PackedScene = load("res://"+model+".glb")
	_vehicle = packed.instantiate() as Node3D
	_vehicle.rotation.y=PI
	add_child(_vehicle)
	hero=name=="PlayerCar"
	skin.shader=load("res://paint.gdshader")
	skin.set_shader_parameter("tint",paint)
	plasma.shader=preload("res://vehicle_light.gdshader")
	plasma.set_shader_parameter("radius",0.020)
	_ion_mats[0.020]=plasma
	_apply_paint(_vehicle)
	_add_rear_glow()
	if hero:
		jet.shader=load("res://jet.gdshader")
		for side in [-1,1]:
			var plume=MeshInstance3D.new()
			plume.mesh=PlaneMesh.new()
			plume.mesh.size=Vector2(.71,3.1)
			plume.position=Vector3(side*.68,.43,4.12)
			plume.material_override=jet
			plume.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(plume)
			var trail=Trail3D.new()
			trail.position=Vector3(.94*side,.77,2.57)
			trail.lifetime=.024
			trail.width=.04
			trail.color_gradient=Gradient.new()
			trail.color_gradient.colors=PackedColorArray([Color.WHITE,Color.TRANSPARENT])
			add_child(trail)
			trails.append(trail)
			spray(side)
	_shadow()

func _apply_paint(node: Node) -> void:
	if node is MeshInstance3D:
		var mesh_instance := node as MeshInstance3D
		for surface in mesh_instance.mesh.get_surface_count():
			var source := mesh_instance.get_active_material(surface) as StandardMaterial3D
			if source != null and (source.resource_name.contains("ceramic titanium") or source.resource_name.contains("continuous ceramic")):
				mesh_instance.set_surface_override_material(surface,skin)
			elif source and "smoked obsidian" in source.resource_name:
				var canopy=source.duplicate()
				canopy.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
				canopy.albedo_color=Color(.09,.21,.27,.63)
				canopy.clearcoat_enabled=true
				canopy.clearcoat=.94
				mesh_instance.set_surface_override_material(surface,canopy)
			elif source and "plasma vermilion" in source.resource_name:
				var sig=ShaderMaterial.new()
				sig.shader=plasma.shader
				sig.set_shader_parameter("radius",0.015 if node.name.begins_with("Wing") else 0.025)
				sig.set_shader_parameter("tint",Color(2.1,.24,.29) if hero else paint*1.73)
				mesh_instance.set_surface_override_material(surface,sig)
			elif source and "ion cyan" in source.resource_name:
				var ion_radius:=0.006 if node.name.begins_with("Axle") else (0.011 if node.name.begins_with("Extension") else 0.020)
				if not _ion_mats.has(ion_radius):
					var ion_mat=ShaderMaterial.new()
					ion_mat.shader=plasma.shader
					ion_mat.set_shader_parameter("radius",ion_radius)
					_ion_mats[ion_radius]=ion_mat
				mesh_instance.set_surface_override_material(surface,_ion_mats[ion_radius])
		if node.name.begins_with("Turbine"): fans.append(node)
		if node.name.begins_with("Extension"):
			extension=node
			tail_rest=node.position
		if node.name.begins_with("Scale"): scales.append(node)
		if node.name.begins_with("Axle"): wheels.append(node)
	for child in node.get_children():
		_apply_paint(child)

func _add_rear_glow() -> void:
	var tail_glow := OmniLight3D.new()
	tail_glow.name = "Rear plasma glow"
	tail_glow.position = Vector3(0.0, 0.58, 2.38)
	tail_glow.light_color = Color(1.0, 0.035, 0.055)
	tail_glow.light_energy = 1.5
	tail_glow.omni_range = 3.2
	add_child(tail_glow)

	var sill_glow := OmniLight3D.new()
	sill_glow.name = "Ion sill glow"
	sill_glow.position = Vector3(0.0, 0.24, 0.0)
	sill_glow.light_color = Color(0.025, 0.42, 1.0)
	sill_glow.light_energy = 0.42
	sill_glow.omni_range = 1.7
	add_child(sill_glow)

var aero:=0.0
var skin=ShaderMaterial.new()
var scales=[]
var wheels=[]
var trails=[]
var jet=ShaderMaterial.new()
var vapor=[]
var plasma=ShaderMaterial.new()
var _ion_mats:Dictionary={}
var hero=false
var suspension:=0.0
func _physics_process(delta):
	var race=get_parent()
	var slot=-1 if hero else race.opponents.find(self)
	var speed=race.speed if hero else race._ai_v[slot]
	var s=race.distance if hero else race._ai_s[slot]
	var v=speed/178.
	var color=race.trail_color if hero else paint
	if hero:
		_vehicle.visible=not race.bonnet or race.finished
		skin.set_shader_parameter("tint",paint)
		skin.set_shader_parameter("damage",race.impact)
		if race.drift_tier: color=[color,Color.CYAN,Color.ORANGE,Color.MAGENTA][race.drift_tier]
		jet.set_shader_parameter("tint",color)
		jet.set_shader_parameter("power",1. if race.boosting else v*.038)
		for trail in trails:
			trail.emitting=(race.boosting or race._drifting) and not race.finished
			trail.color=color*(3. if race.boosting else 1.4)
		for puff in vapor:
			puff.emitting=race.controls.options.get("Particles",1) and v>.17 and ([race.distance<4300,false,true][race.controls.options.get("Weather",0)] or race.impact>0 or race._drifting) and not race.finished
			puff.color=Color(4,1,.1) if race.impact>0 else Color(color,.22) if race._drifting else Color(.59,.77,.96,.067)
		for i in scales.size():
			scales[i].rotation.x=lerpf(scales[i].rotation.x,(.55+.2*sin(race.elapsed*16+i)) if race.braking else 0.,delta*12.)
	roll=fmod(roll+speed*delta/.45,TAU)
	for wheel in wheels:
		var steer=race._steer*(.075 if wheel.name.ends_with("B") else -.18) if hero else 0.
		wheel.basis=Basis(Vector3.UP,steer)*Basis(Vector3.RIGHT,roll)
	for fan in fans: fan.rotate_object_local(Vector3.BACK,delta*(14.+v*96.))
	var lengthening=.38*smoothstep(.38,1.,v)
	if extension: extension.position=tail_rest+Vector3.FORWARD*lengthening
	for trail in trails: trail.position.z=2.68+lengthening
	contact.visible=race.track.air_height(s)==0 and (not hero or race.hop_height<.2)
	for ion_mat in _ion_mats.values():
		ion_mat.set_shader_parameter("tint",color*1.55)
	skin.set_shader_parameter("velocity",v)
	var up=global_basis.y
	var sum=0.
	var hits=0
	for z in [-1.49,1.48]:
		for x in [-.96,.96]:
			var hub=global_transform*Vector3(x,0,z)
			var ray=PhysicsRayQueryParameters3D.create(hub+up*.72,hub-up*.72)
			var hit=get_world_3d().direct_space_state.intersect_ray(ray)
			if hit:
				sum+=(hit.position-hub).dot(up)
				hits+=1
	if hits:
		suspension=lerpf(suspension,clampf(sum/hits,-.09,.09),1.-exp(-delta*20.))
		_vehicle.position.y=suspension

func _shadow():
	var sh=MeshInstance3D.new()
	contact=sh
	sh.mesh=PlaneMesh.new()
	sh.mesh.size=Vector2(3.8,6.6)
	var mat=ShaderMaterial.new()
	mat.shader=load("res://contact.gdshader")
	sh.material_override=mat
	sh.position.y=.055
	sh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sh)

func spray(side):
	var puff=CPUParticles3D.new()
	puff.position=Vector3(side,.22,1.95)
	puff.amount=92
	puff.lifetime=.18
	puff.direction=Vector3(0,.39,1)
	puff.spread=24
	puff.initial_velocity_min=2.2
	puff.initial_velocity_max=13.
	puff.mesh=QuadMesh.new()
	puff.mesh.size=Vector2(.128,.168)
	var mat=StandardMaterial3D.new()
	var mist=GradientTexture2D.new()
	mist.fill=GradientTexture2D.FILL_RADIAL
	mist.fill_from=Vector2(.5,.5)
	mist.fill_to=Vector2(1.,.5)
	mist.gradient=Gradient.new()
	mist.gradient.colors=PackedColorArray([Color.WHITE,Color(1,1,1,0)])
	mat.albedo_texture=mist
	mat.vertex_color_use_as_albedo=true
	mat.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	puff.mesh.material=mat
	add_child(puff)
	vapor.append(puff)
