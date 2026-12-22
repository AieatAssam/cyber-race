extends Node3D
## Drop-in vehicle scene for the 2062 Ion Wraith. Set `paint` before add_child()
## to tint the pearl body for rival cars while preserving the emissive hardware.

@export var paint: Color = Color.WHITE
var accent := Color.WHITE
@export var model_name: String = ""

# Shared active-aero & chassis telemetry contract (read by cabin.gd).
var wing_l: float = 0.0
var wing_r: float = 0.0
var airbrake: float = 0.0
var tail_ext: float = 0.0
var side_flare: float = 0.0
var thermal: float = 0.0
var venting: float = 0.0
var accel_g: float = 0.0
var lat_g: float = 0.0

var roll=0.
var fans=[]
var extension
var tail_rest
var contact
var magnetic_field: MeshInstance3D
var _vehicle: Node3D

var wing_l_node: Node3D
var wing_r_node: Node3D
var endurance_wing: Node3D
var dorsal_l: Node3D
var dorsal_r: Node3D
var side_pod_l: Node3D
var side_pod_r: Node3D
var louvres: Array[Node3D] = []

var _wing_l_rest := Vector3.ZERO
var _wing_r_rest := Vector3.ZERO
var _endurance_wing_rest := Vector3.ZERO
var _pod_l_rest := Vector3.ZERO
var _pod_r_rest := Vector3.ZERO

var aero:=0.0
var showroom := false
const FlightRig=preload("res://flight_rig.gd")
var kit := 0
var aero_kit
var flight: FlightRig
var endplates := []
# Distance (-1 off Orbit), steering, normalised speed, throttle mode.
var aero_frame := Vector4(-1,0,0,0)
var skin=ShaderMaterial.new()
var scales=[]
var wheels=[]
var _vortices: Array[MeshInstance3D] = []
var _vortex_mat=ShaderMaterial.new()
var _vortex := 0.
var plumes: Array[MeshInstance3D] = []
var spinners := [] # blur discs over the wheel covers and turbine blades
static var _spin_mat: ShaderMaterial
static var _carbon: ShaderMaterial
var jolt := 0. # signed body rock after a knock
var scrape := 0. # seconds of sparks left at scrape_at
var scrape_at := Vector3.ZERO
var _hit_sparks: CPUParticles3D
var _jet_x := .665
var _squat := 0.
var _squat_speed := 0.
var _was_up := false
var thrust := 0.0
var jet=ShaderMaterial.new()
var vapor=[]
var _vent_plumes=[]
var _vent_particles=[]
var _vent_mat=ShaderMaterial.new()
var plasma=ShaderMaterial.new()
var _ion_mats:Dictionary={}
var _brake_mats:Array[ShaderMaterial]=[]
var _brake_base_tint:=Color(2.1,.24,.29)
var _heat_core_mat:ShaderMaterial
var hero=false
var _suspension_ray := PhysicsRayQueryParameters3D.new()
var suspension:=0.0
var _chassis_pitch:=0.0

var _current_model := ""
var _sill_glow: OmniLight3D
var _damage_smoke: CPUParticles3D
var _damage_sparks: CPUParticles3D
var _wall_sparks: CPUParticles3D
var _prev_speed:=0.0
var _prev_boosting:=false
var _vent_timer:=0.0
var _dyn_init:=false

func _ready() -> void:
	hero=name=="PlayerCar"
	_brake_base_tint=Color(2.1,.24,.29) if hero else paint*1.73
	skin.shader=load("res://paint.gdshader")
	skin.set_shader_parameter("tint",paint)
	plasma.shader=preload("res://vehicle_light.gdshader")
	plasma.set_shader_parameter("radius",0.020)
	_ion_mats[0.020]=plasma
	var init_model := model_name if not model_name.is_empty() else ("car" if hero else ("Sprint" if str(name).to_int()%2 else "Endurance"))
	_load_vehicle(init_model)
	if showroom:
		set_physics_process(false)
		return
	_add_rear_glow()
	jet.shader=load("res://jet.gdshader")
	for side in [-1,1]:
		var plume=MeshInstance3D.new()
		plume.mesh = BoxMesh.new()
		plume.position = Vector3(side*.665,.422,2.57)
		plume.set_instance_shader_parameter("phase",float(side)*1.7)
		plume.material_override=jet
		plume.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		plume.visible=false
		add_child(plume)
		plumes.append(plume)
	_vortex_mat.shader=preload("res://vortex.gdshader")
	for side in [-1,1]:
		var vortex=MeshInstance3D.new()
		var strip=PlaneMesh.new()
		strip.size=Vector2.ONE
		strip.subdivide_depth=10
		vortex.mesh=strip
		vortex.position=Vector3(.74*side,.85,4.4)
		vortex.scale=Vector3(1.,1.,3.8)
		vortex.set_instance_shader_parameter("phase",float(side)*1.7)
		vortex.material_override=_vortex_mat
		vortex.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		vortex.visible=false
		add_child(vortex)
		_vortices.append(vortex)
	if not hero:
		spray(0)
	if hero:
		_vent_mat.shader=preload("res://vent.gdshader")
		for side in [-1,1]:
			spray(side)
			_add_vent_jet(Vector3(side*1.11,.45,.86),Vector3(-82.,18.*side,0.),.82,.115)
			_add_vent_jet(Vector3(side*.20,.96,1.92),Vector3(-66.,6.*side,0.),.68,.095)
		_add_vent_particles(Vector3(0.,.95,1.88))
		_add_vent_particles(Vector3(0.,.45,.86))
		_add_fx_particles()
	_shadow()

func set_body(body: Dictionary) -> void:
	var glb_name: String = body.glb
	var next_kit: int = body.get("kit",0)
	if next_kit == kit and glb_name == _current_model and is_instance_valid(_vehicle):
		return
	kit = next_kit
	_load_vehicle(glb_name)

func display_finish(base: Color, trim: Color):
	paint=base
	accent=trim
	if not hero:
		_brake_base_tint=paint*1.73
		_sill_glow.light_color=accent
	skin.set_shader_parameter("tint",base)
	skin.set_shader_parameter("accent",accent)
	for mat in _ion_mats.values(): mat.set_shader_parameter("tint",accent*1.8)

func _load_vehicle(glb_name: String) -> void:
	_current_model = glb_name
	if is_instance_valid(_vehicle):
		remove_child(_vehicle)
		_vehicle.queue_free()
		_vehicle = null
	flight=null
	aero_kit=null
	endplates.clear()
	wing_l=0.
	wing_r=0.
	fans.clear()
	scales.clear()
	wheels.clear()
	spinners.clear()
	louvres.clear()
	_brake_mats.clear()
	_heat_core_mat = null
	extension = null
	wing_l_node = null
	wing_r_node = null
	endurance_wing = null
	dorsal_l = null
	dorsal_r = null
	side_pod_l = null
	side_pod_r = null
	var packed: PackedScene = load("res://" + glb_name + ".glb")
	_vehicle = packed.instantiate() as Node3D
	_vehicle.rotation.y = PI
	add_child(_vehicle)
	_apply_paint(_vehicle)
	skin.set_shader_parameter("edition",kit)
	aero_kit=preload("res://aero_kit.gd").new()
	aero_kit.build(_vehicle,kit,skin,plasma,glb_name=="Helios")
	louvres.sort_custom(func(a: Node3D, b: Node3D): return a.name < b.name)

func _apply_paint(node: Node) -> void:
	if node is MeshInstance3D:
		var mesh_instance := node as MeshInstance3D
		for surface in mesh_instance.mesh.get_surface_count():
			var source := mesh_instance.get_active_material(surface) as StandardMaterial3D
			if source != null and (source.resource_name.contains("ceramic titanium") or source.resource_name.contains("continuous ceramic")):
				mesh_instance.set_surface_override_material(surface,skin)
				mesh_instance.set_instance_shader_parameter("panel_origin",mesh_instance.position)
			elif source and "satin graphite" in source.resource_name:
				if not _carbon:
					_carbon=ShaderMaterial.new()
					_carbon.shader=preload("res://carbon.gdshader")
				mesh_instance.set_surface_override_material(surface,_carbon)
			elif source and "smoked obsidian" in source.resource_name:
				var canopy=ShaderMaterial.new()
				canopy.shader=preload("res://canopy.gdshader")
				canopy.set_shader_parameter("center_height",node.position.y)
				mesh_instance.set_surface_override_material(surface,canopy)
			elif source and "plasma vermilion" in source.resource_name:
				var sig=ShaderMaterial.new()
				sig.shader=plasma.shader
				var r:=0.015 if (node.name.begins_with("Wing") or node.name=="AeroWing") else (0.011 if node.name=="Shell" else 0.025)
				sig.set_shader_parameter("radius",r)
				sig.set_shader_parameter("tint",_brake_base_tint)
				mesh_instance.set_surface_override_material(surface,sig)
				if node.name=="Shell":
					_heat_core_mat=sig
				else:
					_brake_mats.append(sig)
			elif source and "ion cyan" in source.resource_name:
				var ion_radius:=0.006 if node.name.begins_with("Axle") else (0.011 if node.name.begins_with("Extension") else 0.020)
				if not _ion_mats.has(ion_radius):
					var ion_mat=ShaderMaterial.new()
					ion_mat.shader=plasma.shader
					ion_mat.set_shader_parameter("radius",ion_radius)
					_ion_mats[ion_radius]=ion_mat
				mesh_instance.set_surface_override_material(surface,_ion_mats[ion_radius])
		# Some exports bake the hub offset into mesh vertices. Rotate those
		# meshes around the actual hub rather than the vehicle origin.
		if node.name.begins_with("Axle") or node.name.begins_with("Turbine"):
			var offset=mesh_instance.get_aabb().get_center()
			if offset.length()>.5:
				mesh_instance.set_meta("hub",offset)
			_add_spinner(mesh_instance,offset)
		if node.name.begins_with("Turbine"): fans.append(node)
		elif node.name.begins_with("Extension"):
			extension=node
			tail_rest=node.position
		elif node.name.begins_with("Scale"): scales.append(node)
		elif node.name.begins_with("Axle"): wheels.append(node)
		elif node.name.begins_with("Endplate"): endplates.append(node)
		elif node.name=="AeroWingL":
			wing_l_node=node
			_wing_l_rest=node.position
		elif node.name=="AeroWingR":
			wing_r_node=node
			_wing_r_rest=node.position
		elif node.name=="AeroWing":
			endurance_wing=node
			_endurance_wing_rest=node.position
		elif node.name=="DorsalL": dorsal_l=node
		elif node.name=="DorsalR": dorsal_r=node
		elif node.name=="SidePodL":
			side_pod_l=node
			_pod_l_rest=node.position
		elif node.name=="SidePodR":
			side_pod_r=node
			_pod_r_rest=node.position
		elif node.name.begins_with("Louvre"):
			louvres.append(node)
	for child in node.get_children():
		_apply_paint(child)

func _add_spinner(part: MeshInstance3D, hub: Vector3):
	if not _spin_mat:
		_spin_mat=ShaderMaterial.new()
		_spin_mat.shader=preload("res://spin.gdshader")
	var fan := part.name.begins_with("Turbine")
	if fan: _jet_x=absf(part.position.x+hub.x)
	var cone := CylinderMesh.new()
	cone.top_radius=.05
	cone.bottom_radius=.3
	cone.height=.004 if fan else .024
	cone.cap_top=false
	cone.cap_bottom=false
	cone.radial_segments=40
	cone.rings=1
	var disc := MeshInstance3D.new()
	disc.mesh=cone
	disc.material_override=_spin_mat
	disc.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	disc.visibility_range_end=60.
	disc.visible=false
	disc.set_instance_shader_parameter("vane",float(fan))
	# The imported chassis faces +Z, so the turbines breathe out towards -Z.
	var out := Vector3.FORWARD if fan else Vector3.RIGHT*signf(part.position.x+hub.x)
	disc.basis=Basis(Quaternion(Vector3.UP,out))
	disc.position=hub+out*(.125 if fan else .183)
	part.add_child(disc)
	spinners.append(disc)

# Condensation off the wingtips, gone within a car length.
func _wisps(dt: float,on: bool,tone: Color,strength: float,clock: float):
	_vortex=move_toward(_vortex,strength if on else 0.,dt*5.)
	_vortex_mat.set_shader_parameter("power",_vortex)
	_vortex_mat.set_shader_parameter("tone",tone)
	_vortex_mat.set_shader_parameter("clock_s",clock)
	for i in 2:
		_vortices[i].visible=_vortex>.01
		_vortices[i].position.y=.85+.2*[wing_l,wing_r][i]

# Above the wagon-wheel speed the visible step settles below half a spoke pitch.
func _visible_turn(turn: float, most: float) -> float:
	return turn/sqrt(1.+turn*turn/(most*most))

func _add_vent_jet(pos: Vector3, rot_deg: Vector3, length: float, end_rad: float) -> void:
	var pivot := Node3D.new()
	pivot.position = pos
	pivot.rotation_degrees = rot_deg
	pivot.visible = false
	var cone := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.020
	cyl.bottom_radius = end_rad
	cyl.height = length
	cyl.radial_segments = 14
	cyl.rings = 6
	cyl.cap_top = false
	cyl.cap_bottom = false
	cone.mesh = cyl
	cone.position = Vector3(0.0, -length * 0.5, 0.0)
	cone.material_override = _vent_mat
	cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(cone)
	add_child(pivot)
	_vent_plumes.append(pivot)

func _add_vent_particles(pos: Vector3) -> void:
	var puff := CPUParticles3D.new()
	puff.position = pos
	puff.amount = 28
	puff.lifetime = 0.22
	puff.direction = Vector3(0.0, 0.28, 1.0)
	puff.spread = 28.0
	puff.initial_velocity_min = 4.5
	puff.initial_velocity_max = 10.5
	puff.damping_min = 6.0
	puff.damping_max = 12.0
	var qm := QuadMesh.new()
	qm.size = Vector2(0.14, 0.14)
	var mat := StandardMaterial3D.new()
	var mist := GradientTexture2D.new()
	mist.fill = GradientTexture2D.FILL_RADIAL
	mist.fill_from = Vector2(0.5, 0.5)
	mist.fill_to = Vector2(1.0, 0.5)
	mist.gradient = Gradient.new()
	mist.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	mat.albedo_texture = mist
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.material = mat
	puff.mesh = qm
	puff.emitting = false
	puff.visible = false
	add_child(puff)
	_vent_particles.append(puff)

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
	_sill_glow = sill_glow

func _make_glow_puff(pos: Vector3, amount: int, life: float, dir: Vector3, spread: float, v_min: float, v_max: float, q_size: Vector2, additive: bool) -> CPUParticles3D:
	var puff := CPUParticles3D.new()
	puff.position = pos
	puff.amount = amount
	puff.lifetime = life
	puff.direction = dir
	puff.spread = spread
	puff.initial_velocity_min = v_min
	puff.initial_velocity_max = v_max
	puff.gravity = Vector3(0.0, -4.0 if additive else 1.8, 0.0)
	var qm := QuadMesh.new()
	qm.size = q_size
	var mat := StandardMaterial3D.new()
	var grad := GradientTexture2D.new()
	grad.fill = GradientTexture2D.FILL_RADIAL
	grad.fill_from = Vector2(0.5, 0.5)
	grad.fill_to = Vector2(1.0, 0.5)
	grad.gradient = Gradient.new()
	grad.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	mat.albedo_texture = grad
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.material = mat
	puff.mesh = qm
	puff.emitting = false
	add_child(puff)
	return puff

func _add_fx_particles() -> void:
	_damage_smoke = _make_glow_puff(Vector3(0.0, 0.84, 1.75), 34, 0.62, Vector3(0.0, 0.45, 1.0), 22.0, 2.5, 6.0, Vector2(0.32, 0.32), false)
	_damage_sparks = _make_glow_puff(Vector3(0.0, 0.35, 0.4), 38, 0.24, Vector3(0.0, 0.35, 1.0), 42.0, 6.0, 14.0, Vector2(0.03, 0.08), true)
	_hit_sparks = _make_glow_puff(Vector3.ZERO, 140, .2, Vector3(0., .5, 1.), 52., 4., 13., Vector2(.03,.085), true)
	_hit_sparks.color = Color(4.2,2.1,.75,.95)
	_wall_sparks = _make_glow_puff(Vector3(0.0, 0.16, 0.0), 42, 0.20, Vector3(0.0, 0.22, 1.0), 36.0, 5.0, 12.0, Vector2(0.034, 0.09), true)

func _physics_process(delta):
	var dt := maxf(delta, 0.001)
	var race=get_parent()
	if race.paused: return
	var slot=-1 if hero else race.opponents.find(self)
	if not hero and slot < 0: return
	var speed: float = race.speed if hero else race._ai_v[slot]
	var s: float = race.distance if hero else race._ai_s[slot]
	var v: float = clampf(speed/178.,0.,1.2)
	var color: Color = race.trail_color if hero else accent

	if not _dyn_init:
		_prev_speed = speed
		_dyn_init = true

	var raw_accel: float = (speed - _prev_speed) / dt
	_prev_speed = speed
	accel_g = lerpf(accel_g, clampf(raw_accel / 9.81, -4.5, 4.5), 1.0 - exp(-dt * 9.0))

	var steer: float = 0.0
	var is_braking := false
	var is_boosting := false
	var is_drifting := false
	if hero:
		steer = race._steer
		is_braking = race.braking
		is_boosting = race.boosting
		is_drifting = race._drifting
	else:
		steer = race._ai_steer[slot]
		is_braking = race._ai_brake[slot] > 0.
		is_boosting = race._ai_burn[slot] > 0.
		is_drifting = absf(steer) > .8 and speed > 70.

	var target_lat_g := steer * v * (2.6 if is_drifting else 1.8)
	lat_g = lerpf(lat_g, target_lat_g, 1.0 - exp(-dt * 10.0))

	if _prev_boosting and not is_boosting:
		_vent_timer = 1.15
	_prev_boosting = is_boosting
	_vent_timer = maxf(0.0, _vent_timer - dt)

	var hard_decel := is_braking or (hero and raw_accel < -14.0)
	var thermal_target := clampf((0.95 if is_boosting else 0.0) + (0.65 if hard_decel else 0.0) + v * 0.28, 0.0, 1.0)
	thermal = lerpf(thermal, thermal_target, 1.0 - exp(-dt * (3.5 if thermal_target > thermal else 1.4)))

	var purge_wave := clampf(_vent_timer / 1.15, 0.0, 1.0)
	var vent_target := clampf(maxf(purge_wave, (0.78 if hard_decel and speed > 22.0 else 0.0) * (0.5 + 0.5 * thermal)), 0.0, 1.0)
	venting = lerpf(venting, vent_target, 1.0 - exp(-dt * (16.0 if vent_target > venting else 6.5)))

	aero_frame=Vector4(s if race.track.stage=="orbit" else -1.,steer,v,-1. if hard_decel else float(is_boosting))
	var pose=aero_frame
	if race.countdown>0. and not race.trial and not race.controls.options.get("Reduced motion",0):
		var beat: float=1.+(slot+1)*.33
		pose.w=-1. if absf(race.countdown-beat)<.16 else 0.
	if flight: _tuck_wings(race,slot+1,1.-exp(-dt*9.))
	animate_aero(pose,dt,color,race.controls.options,race.damage_zones if hero else Vector4.ZERO,race.elapsed)

	# Chassis pitch (accel squat / brake dive) & ground-effect crouch + magnetic wall clamp squat.
	var wall_t: float = race.wall_adhesion if hero else 0.0
	_chassis_pitch = lerpf(_chassis_pitch, clampf(accel_g * 0.011, -0.045, 0.028), 1.0 - exp(-dt * 10.0))
	var crouch := -0.045 * smoothstep(0.40, 1.0, v) * (1.20 if is_boosting else 1.0) - 0.052 * wall_t

	var show_ext: bool = not hero or not race.bonnet or race.finished
	var firing: bool = is_boosting and not race.finished and (not hero or race.wreck_timer<=0.)
	thrust = lerpf(thrust,1. if firing else 0.,1.-exp(-dt*(24. if firing else 12.)))
	var quiet_fx := bool(race.controls.options.get("Reduced flash",0))
	var particles := bool(race.controls.options.get("Particles",1))
	var atmosphere: bool = race.track.stage!="orbit" or s<1800.
	var jet_col := color.lerp(Color(.24,.63,1.),.25)
	# A short pilot flame at cruise, out under braking, full length on boost.
	var flame := maxf(thrust,0. if hard_decel or race.finished else .2*smoothstep(.2,.8,v))
	var jet_length: float = .16 + flame*(1.05+.68*v+(race.kick*6. if hero else 0.))
	for plume in plumes:
		plume.visible = show_ext and flame>.015
		if plume.visible:
			plume.scale = Vector3(.82,.63,jet_length)
			plume.position.x = signf(plume.position.x)*_jet_x
			plume.position.z = 2.53 + jet_length*.5
	if flame>.015:
		jet.set_shader_parameter("tint", jet_col)
		jet.set_shader_parameter("power", flame*flame*(.58 if quiet_fx else 1.)) # a faint core at cruise
		jet.set_shader_parameter("clock_s",race.elapsed)
	if not hero:
		var near: bool = absf(s-race.distance) < 130. and not race.finished
		# The car whose wake is towing the player sheds bright vortices from its tail.
		var towing: bool = race.draft_slot==slot
		_wisps(dt,atmosphere and near and speed > 60. and (firing or towing or is_braking),Color.WHITE if towing else color,1.6 if towing else 1.,race.elapsed)
		for puff in vapor:
			puff.emitting = atmosphere and particles and near and v>.17 and race._wet() and race.track.climb(s)<.05 and not race.track.airborne(s)
			puff.color = Color(.59,.77,.96,.08)
	if hero:
		_vehicle.visible = show_ext
		var hull_dmg: float = clampf(1.0 - race.health, 0.0, 1.0)
		skin.set_shader_parameter("tint",paint)
		skin.set_shader_parameter("accent",color)
		skin.set_shader_parameter("damage",race.impact)
		skin.set_shader_parameter("impact_flash",race.damage_flash)
		skin.set_shader_parameter("zone_damage",race.wreck_zones if race.wreck_timer>0. else race.damage_zones)
		skin.set_shader_parameter("rebuild",race.repair_progress if race.wreck_timer>0. else -1.)
		skin.set_shader_parameter("quiet_fx",bool(race.controls.options.get("Reduced flash",0)))
		skin.set_shader_parameter("hull_damage",hull_dmg)
		if race.drift_tier: color=[color,Color.CYAN,Color.ORANGE,Color.MAGENTA][race.drift_tier]
		var vortex_on: bool = atmosphere and show_ext and speed > 82.0 and (absf(steer) > 0.24 or is_braking or is_drifting) and not race.finished
		_wisps(dt,vortex_on,color if race.drift_tier and is_drifting else Color.WHITE,1.,race.elapsed)
		for puff in vapor:
			puff.emitting=atmosphere and race.controls.options.get("Particles",1) and v>.17 and (race._wet() or race.impact>0 or race._drifting) and not race.finished and race.track.climb(race.distance) < 0.05  # puffs lie on a steep climb
			puff.color=Color(4,1,.1) if race.impact>0 else Color(color,.22) if race._drifting else Color(.59,.77,.96,.067)

		var parts_ok: bool = particles and show_ext and not race.finished
		if _damage_smoke:
			_damage_smoke.emitting = parts_ok and hull_dmg > 0.25 and race.wreck_timer<=0.
			_damage_smoke.color = Color(0.14, 0.15, 0.18, clampf((hull_dmg - 0.25) * 0.85, 0.12, 0.65))
		if _damage_sparks:
			var spark_on: bool = parts_ok and not race.controls.options.get("Reduced flash",0) and (race.wreck_timer>0. or race.impact > 0.05 or (hull_dmg > 0.50 and sin(race.elapsed * 19.0) > 0.35))
			_damage_sparks.emitting = spark_on
			_damage_sparks.position.x = -0.95 if race.damage_zones.x > race.damage_zones.y else (0.95 if race.damage_zones.y > 0.1 else 0.0)
			_damage_sparks.position.z = lerpf(-2.25,2.25,race.repair_progress) if race.wreck_timer>0. else 1.7
			_damage_sparks.color = Color(.24,1.7,3.8,.96)
		scrape = maxf(0.,scrape-dt)
		_hit_sparks.position = scrape_at
		_hit_sparks.emitting = parts_ok and not quiet_fx and scrape > 0.
		if _wall_sparks:
			_wall_sparks.emitting = parts_ok and wall_t > 0.08 and speed > 25.0 and race.track.adhesion(race.distance) > 0.08  # not on mag-rail climbs
			_wall_sparks.color = Color(0.28, 0.86, 1.0, 0.85 * wall_t)
		if _sill_glow:
			_sill_glow.light_color = Color(0.025, 0.42, 1.0).lerp(Color(0.32, 0.68, 1.0), wall_t)
			_sill_glow.light_energy = lerpf(0.42, 3.4, wall_t) + (0.6 if race.boost_ready and not race.boosting else 0.0)
			_sill_glow.position.z = thrust*2.82
			_sill_glow.light_color = _sill_glow.light_color.lerp(jet_col,thrust)
			_sill_glow.light_energy += thrust*2.8
			_sill_glow.omni_range = lerpf(1.7, 5.5, wall_t)+1.45*thrust

		# Thermal / cryo venting plumes & particles.
		var vent_active: bool = atmosphere and show_ext and venting >= 0.02 and not race.finished
		var cryo_mode := purge_wave > 0.08 and not hard_decel
		var vent_col := Color(0.28, 0.88, 1.0, 1.0) if cryo_mode else Color(1.0, 0.56, 0.22, 1.0)
		_vent_mat.set_shader_parameter("tint", vent_col)
		_vent_mat.set_shader_parameter("intensity", venting * (1.35 if cryo_mode else 1.0))
		_vent_mat.set_shader_parameter("speed", 22.0 if cryo_mode else 13.0)
		for vp in _vent_plumes:
			vp.visible = vent_active
		var p_on: bool = vent_active and bool(race.controls.options.get("Particles", 1)) and race.track.climb(race.distance) < 0.05
		for vp_em in _vent_particles:
			vp_em.visible = vent_active
			vp_em.emitting = p_on
			vp_em.color = Color(vent_col.r, vent_col.g, vent_col.b, 0.38 * venting)

	var turn: float = speed*delta/.45
	var smear := smoothstep(.25,.95,turn)
	roll=fmod(roll+_visible_turn(turn,.3),TAU)
	for disc in spinners:
		disc.visible=smear>.01
		disc.set_instance_shader_parameter("blur",smear)
	for wheel in wheels:
		var w_steer=race._steer*(.075 if wheel.name.ends_with("B") else -.18) if hero else steer*(.075 if wheel.name.ends_with("B") else -.18)
		var camber := (-0.14 if wheel.name.contains("L") else 0.14) * wall_t
		wheel.basis=Basis(Vector3.UP,w_steer)*Basis(Vector3.BACK,camber)*Basis(Vector3.RIGHT,roll)
		if wheel.has_meta("hub"):
			var hub: Vector3=wheel.get_meta("hub")
			wheel.position=hub-wheel.basis*hub
	for fan in fans:
		fan.rotate_object_local(Vector3.BACK,_visible_turn(delta*(14.+v*96.),.16))
		if fan.has_meta("hub"):
			var hub: Vector3=fan.get_meta("hub")
			fan.position=hub-fan.basis*hub
	contact.visible=not (race.track.stage=="orbit" and s>=3200.) and race.track.air_height(s)==0 and (not hero or race.hop_height<.2)
	var lock: float = wall_t if hero else maxf(race.track.adhesion(s), race.track.climb(s))
	if race.track.stage == "ocean":
		var angle := absf(race.track.roll(s))
		lock = maxf(lock, smoothstep(0., .45, minf(angle, TAU-angle)))
	magnetic_field.visible = contact.visible and lock > .001 and (not hero or (race.hop_height <= 0. and race.wreck_timer <= 0.))
	if magnetic_field.visible:
		# Keep the field on the road while the chassis leans into a turn.
		var road_up: Vector3 = global_basis.inverse() * race.track.frame(s).basis.y
		magnetic_field.basis = Basis(Quaternion(Vector3.UP, road_up.normalized()))
		var options: Dictionary = race.controls.options
		var mat: ShaderMaterial = magnetic_field.material_override
		var quiet := bool(options.get("Reduced flash",0))
		mat.set_shader_parameter("strength", lock * (1. if hero else .55) * (.52 if quiet else 1.))
		mat.set_shader_parameter("phase", 0. if quiet or options.get("Reduced motion",0) else fmod(race.elapsed*1.65,1.))
	var dmg_flicker := 1.0
	if hero and race.health < 0.55 and sin(race.elapsed * 37.0) > 0.72:
		dmg_flicker = 0.25
	var ion_pulse := 1.55 + thrust*1.45 + ((0.35 + 0.35 * sin(race.elapsed * 8.0)) if (hero and race.boost_ready and not race.boosting) else 0.0)
	for ion_mat in _ion_mats.values():
		ion_mat.set_shader_parameter("tint",color*ion_pulse*dmg_flicker)
	# Rivals carry livery-coloured tail lamps; stop lamps are red on every car.
	var brake_tint := _brake_base_tint * dmg_flicker
	if hard_decel: brake_tint = Color(5.2,.42,.40) * dmg_flicker
	for bm in _brake_mats:
		bm.set_shader_parameter("tint", brake_tint)
	if _heat_core_mat:
		var hc_col := Color(0.28, 0.88, 1.0) if (purge_wave > 0.08 and not hard_decel) else Color(1.4, 0.18, 0.08)
		_heat_core_mat.set_shader_parameter("tint", hc_col * (0.35 + 2.6 * maxf(thermal, venting)))
	skin.set_shader_parameter("velocity",v)
	var space := get_world_3d().direct_space_state
	var up=global_basis.y
	var sum=0.
	var hits=0
	for z in [-1.49,1.48]:
		for x in [-.96,.96]:
			var hub=global_transform*Vector3(x,0,z)
			_suspension_ray.from = hub + up*.72
			_suspension_ray.to = hub - up*.72
			var hit = space.intersect_ray(_suspension_ray)
			if hit:
				sum+=(hit.position-hub).dot(up)
				hits+=1
	if hits:
		suspension=lerpf(suspension,clampf(sum/hits,-.09,.09),1.-exp(-dt*20.))
	var up_now: bool = race.track.airborne(s) or (hero and race.hop_height > .05)
	if _was_up and not up_now: _squat_speed = -1.5
	_was_up = up_now
	_squat_speed += (-300.*_squat-18.*_squat_speed)*dt
	_squat = clampf(_squat+_squat_speed*dt,-.065,.05)
	jolt *= exp(-dt*5.5)
	_vehicle.position.y=suspension+crouch+_squat
	_vehicle.rotation.x=-_chassis_pitch
	_vehicle.rotation.z=jolt*cos(race.elapsed*27.)

# Fold a wing upwards far enough that two cars side by side share the space between them.
func _tuck_wings(race,me: int,k: float):
	var want := Vector2.ZERO
	for other in race.opponents.size()+1:
		if other==me or (race.trial and other>0): continue
		var ds := absf(race._along(other)-race._along(me))
		var dl: float = race._across(other)-race._across(me)
		var near := 1.-smoothstep(7.,16.,ds)
		var i := int(dl>0.)
		want[i]=maxf(want[i],near*acos(clampf((absf(dl)*.5-1.4)/2.2,0.,1.)))
	flight.tuck=flight.tuck.lerp(want,k)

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

	magnetic_field = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(4.6, 6.9)
	magnetic_field.mesh = plane
	magnetic_field.position = Vector3(0., .075, .69)
	var field_material := ShaderMaterial.new()
	field_material.shader = preload("res://adhesion.gdshader")
	magnetic_field.material_override = field_material
	magnetic_field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	magnetic_field.visible = false
	add_child(magnetic_field)

func spray(side):
	var puff=CPUParticles3D.new()
	puff.position=Vector3(side,.22,1.95 if side else 2.5)
	puff.amount=92 if side else 44
	puff.lifetime=.18
	puff.direction=Vector3(0,.39,1)
	puff.spread=24 if side else 40
	puff.initial_velocity_min=2.2
	puff.initial_velocity_max=13.
	puff.mesh=QuadMesh.new()
	puff.mesh.size=Vector2(.128,.168) if side else Vector2(.2,.22)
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


func animate_aero(state: Vector4,dt: float,trim: Color,options: Dictionary,damage:=Vector4.ZERO,clock_time:=0.):
	var steer:=state.y
	var v:=state.z
	var hard_decel:=state.w<-.5
	var is_boosting:=state.w>.5
	var lock:=Vector2.ZERO
	if state.x>=0. and not flight:
		flight=FlightRig.new()
		_vehicle.add_child(flight)
		flight.build(_current_model,kit)
	if flight:
		flight.colorize(paint,trim)
		flight.dock(state.x,bool(options.get("Reduced motion",0)),bool(options.get("Reduced flash",0)))
		lock=flight.lock
	airbrake = lerpf(airbrake, 1.0 if hard_decel else 0.0, 1.0 - exp(-dt * 14.0))

	# Split Rear Wing / Airbrake targets (normalized 0..1 corresponding to 0..58 deg pitch).
	var base_wing_norm := 0.0
	var base_lift := 0.0
	if is_boosting:
		base_wing_norm = -0.10
		base_lift = 0.028
	elif v > 0.30:
		var hi := smoothstep(0.30, 1.0, v)
		base_wing_norm = 0.16 * hi
		base_lift = 0.075 * hi

	var wl_target := base_wing_norm
	var wr_target := base_wing_norm
	var wl_lift_target := base_lift
	var wr_lift_target := base_lift
	if absf(steer) > 0.10 and v > 0.16:
		var turn_amt := clampf((absf(steer) - 0.10) / 0.90, 0.0, 1.0)
		var corner_norm := lerpf(0.55, 0.85, turn_amt)
		if steer < 0.0:
			wl_target = maxf(wl_target, corner_norm)
			wl_lift_target = maxf(wl_lift_target, 0.13)
			wr_target = minf(wr_target, 0.08)
			wr_lift_target = minf(wr_lift_target, 0.035)
		else:
			wr_target = maxf(wr_target, corner_norm)
			wr_lift_target = maxf(wr_lift_target, 0.13)
			wl_target = minf(wl_target, 0.08)
			wl_lift_target = minf(wl_lift_target, 0.035)

	wl_target = lerpf(wl_target,1.,airbrake)
	wr_target = lerpf(wr_target,1.,airbrake)
	wl_lift_target = lerpf(wl_lift_target, 0.21, airbrake)
	wr_lift_target = lerpf(wr_lift_target, 0.21, airbrake)

	# The unitary planes rotate on one shaft. Split flaps can salute each
	# lock separately, while the dorsal fins clear the incoming tips.
	if endurance_wing or kit==2:
		var incidence:=lerpf(base_wing_norm+absf(steer)*v*.16,1.,airbrake)
		wl_target=incidence
		wr_target=incidence
	elif wing_l_node:
		wl_target=lerpf(wl_target,maxf(wl_target,.66),lock.x)
		wr_target=lerpf(wr_target,maxf(wr_target,.66),lock.y)
		wl_lift_target=lerpf(wl_lift_target,.17,lock.x)
		wr_lift_target=lerpf(wr_lift_target,.17,lock.y)
	var dmg_l:=damage.x
	var dmg_r:=damage.y
	var dmg_wobble := sin(clock_time * 26.0) * 0.09 if hero else 0.0
	var wing_k := 1.0 - exp(-dt * 14.0)
	var travel:=58. if _current_model=="car" else (43. if _current_model=="Spectre" else 36.)
	wing_l = lerpf(wing_l, clampf(wl_target, 0.0, 1.0), wing_k)
	wing_r = lerpf(wing_r, clampf(wr_target, 0.0, 1.0), wing_k)
	if wing_l_node:
		wing_l_node.position.y = lerpf(wing_l_node.position.y, _wing_l_rest.y + wl_lift_target - dmg_l * 0.03, wing_k)
		wing_l_node.rotation.x = lerpf(wing_l_node.rotation.x, deg_to_rad(travel * wl_target), wing_k)
		wing_l_node.rotation.z = lerpf(wing_l_node.rotation.z, dmg_l * (0.24 + dmg_wobble), wing_k)
	if wing_r_node:
		wing_r_node.position.y = lerpf(wing_r_node.position.y, _wing_r_rest.y + wr_lift_target - dmg_r * 0.03, wing_k)
		wing_r_node.rotation.x = lerpf(wing_r_node.rotation.x, deg_to_rad(travel * wr_target), wing_k)
		wing_r_node.rotation.z = lerpf(wing_r_node.rotation.z, -dmg_r * (0.24 + dmg_wobble), wing_k)

	# Endurance wing & Sprint/Helios twin dorsal fins.
	if endurance_wing:
		var end_deg := (48. if kit==3 else 53.)*wl_target+(1.-airbrake)*lock.x*(18. if kit==3 else 27.)
		endurance_wing.rotation.x = lerpf(endurance_wing.rotation.x, deg_to_rad(end_deg), wing_k)
		endurance_wing.rotation.z = lerpf(endurance_wing.rotation.z, (dmg_l - dmg_r) * 0.14, wing_k)
		for plate in endplates:
			plate.basis=endurance_wing.basis
			plate.position=_endurance_wing_rest-plate.basis*_endurance_wing_rest
	if dorsal_l and dorsal_r:
		var cant := steer * (.24 if _current_model=="Helios" else .4)
		dorsal_l.rotation.z = lerpf(dorsal_l.rotation.z, cant + airbrake * 0.26 + lock.x*.52, 1.0 - exp(-dt * 12.0))
		dorsal_r.rotation.z = lerpf(dorsal_r.rotation.z, cant - airbrake * 0.26 - lock.y*.52, 1.0 - exp(-dt * 12.0))

	if aero_kit: aero_kit.pose(kit,wing_l,wing_r,airbrake,float(is_boosting),lock)
	if flight: flight.steer(steer,airbrake)

	# Scale rear-fender louvers (asymmetric cornering + post-boost purge + braking).
	for i in scales.size():
		var sc_node: Node3D = scales[i]
		var is_left_sc := sc_node.position.x > 0.0
		var turn_in := 1.0 if ((is_left_sc and steer < -0.12) or (not is_left_sc and steer > 0.12)) else 0.0
		var brake_deg := 50.0 * airbrake + (4.0 * sin(clock_time * 16.0 + i) if hard_decel else 0.0)
		var sc_deg := maxf(brake_deg, maxf(24.0 * turn_in * absf(steer), 20.0 * venting))
		sc_node.rotation.x = lerpf(sc_node.rotation.x, deg_to_rad(sc_deg), 1.0 - exp(-dt * 12.0))

	# Rear spine heat louvres (tilt open under braking & post-boost thermal purge).
	var louvre_open := clampf(maxf(airbrake, venting), 0.0, 1.0)
	for i in louvres.size():
		var stagger := 1.0 - float(i) * 0.04
		louvres[i].rotation.x = lerpf(louvres[i].rotation.x, deg_to_rad(32.0 * louvre_open * stagger), 1.0 - exp(-dt * 13.0))

	# Side-pod bypass intake doors flare outward.
	var flare_target := clampf(v * 0.45 + (0.45 if is_boosting else 0.0) + absf(steer) * 0.40 + venting * 0.55, 0.0, 1.0)
	side_flare = lerpf(side_flare, flare_target, 1.0 - exp(-dt * 10.0))
	var door:=Vector2.ONE*side_flare
	if flight:
		# Open the receiving sockets, then clamp the intakes flush.
		door=door*(1.-smoothstep(1120.,1160.,state.x))+lock
	var pod_ang := deg_to_rad(22.0) * door
	if side_pod_l:
		side_pod_l.rotation.y = -pod_ang.x
		side_pod_l.rotation.z = dmg_l * 0.16
		side_pod_l.position.x = _pod_l_rest.x + 0.085 * door.x
	if side_pod_r:
		side_pod_r.rotation.y = pod_ang.y
		side_pod_r.rotation.z = -dmg_r * 0.16
		side_pod_r.position.x = _pod_r_rest.x - 0.085 * door.y

	# Long-tail Extension morphing.
	var tail_target := clampf(smoothstep(0.28, 1.0, v) * 0.80 + (0.20 if is_boosting else 0.0) - airbrake * 0.28, 0.0, 1.0)
	tail_ext = lerpf(tail_ext, tail_target, 1.0 - exp(-dt * 8.0))
	# Short rear cowls must retain overlap with the fixed turbine shrouds.
	var travel_m:=.11 if _current_model=="Helios" else (.18 if _current_model=="Spectre" else .25)
	var lengthening := travel_m * tail_ext
	if extension: extension.position = tail_rest + Vector3.FORWARD * lengthening
