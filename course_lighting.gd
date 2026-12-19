extends Node3D
## Local reflection volumes and banked verge lights. Capture the world, excluding
## the reflective road (layer 3), HUD and the dedicated vehicle detail layer.
var probes: Array[ReflectionProbe] = []
var lamps: Array[SpotLight3D] = []
var fixtures: Array[MeshInstance3D] = []
var game
var scenery
var forward := false
var fog := 0
var density := 0
var previous := -100
const SPACING := 192
const LIGHT_PITCH := 80
const PALETTE = {
	"moon":["ffbd78","9edfff"],"ocean":["8edfff","65ffd7"],
	"hekla":["92dbff","ff7434"],"preserve":["ffe8ab","a5ffda"],
	"orbit":["a4e5ff","ffad78"]
}

func build(root, world):
	game=root
	scenery=world
	forward=RenderingServer.get_current_rendering_method()=="forward_plus"
	if not forward: return
	var route=game.track
	for s in range(0,13200,SPACING):
		var probe:=ReflectionProbe.new()
		probe.visible=false
		probe.cull_mask=9 | (64 if route.stage=="orbit" and s>3200 else 0)
		probe.transform=route.frame(s).translated_local(Vector3.UP*5.)
		probe.size=Vector3(146,98,248)
		probe.box_projection=route.stage!="orbit" or s<3200
		probe.blend_distance=26.
		probe.max_distance=210.
		probe.intensity=.86
		probe.ambient_mode=ReflectionProbe.AMBIENT_DISABLED
		add_child(probe)
		probes.append(probe)
	# Alternate warm and cool grazing light across the racing line. Every
	# fixture sits outside the barrier and shares its transform with its spot.
	var housing:=BoxMesh.new()
	housing.size=Vector3(.38,.54,4.6)
	var metal:=StandardMaterial3D.new()
	metal.albedo_color=Color("273749")
	metal.metallic=.78
	metal.roughness=.27
	housing.material=metal
	var post:=BoxMesh.new()
	post.size=Vector3(.28,1.3,.52)
	post.material=metal
	var strips: Array[BoxMesh]=[]
	for hex in PALETTE[route.stage]:
		var lens:=BoxMesh.new()
		lens.size=Vector3(.055,.19,4.12)
		var glow:=StandardMaterial3D.new()
		glow.albedo_color=Color(hex)
		glow.emission_enabled=true
		glow.emission=Color(hex)
		glow.emission_energy_multiplier=3.6
		lens.material=glow
		strips.append(lens)
	for s in range(36,13000,LIGHT_PITCH):
		if route.airborne(s) or (route.stage=="orbit" and s>3200): continue
		var side := 1 if s%(2*LIGHT_PITCH)>=LIGHT_PITCH else -1
		var hue := int(s>5200 and s<10800) if route.stage=="hekla" else int(side>0)
		var frame:Transform3D=route.frame(s)
		var fixture:=MeshInstance3D.new()
		fixture.mesh=housing
		fixture.transform=frame.translated_local(Vector3(side*11.72,1.03,0))
		fixture.visibility_range_end=310.
		add_child(fixture)
		fixtures.append(fixture)
		for end in [-1,1]:
			var support:=MeshInstance3D.new()
			support.mesh=post
			support.position=Vector3(-side*.1,-.8,end*1.64)
			support.visibility_range_end=310.
			fixture.add_child(support)
		var strip:=MeshInstance3D.new()
		strip.mesh=strips[hue]
		strip.position.x=-side*.203
		strip.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		strip.visibility_range_end=310.
		fixture.add_child(strip)
		var lamp:=SpotLight3D.new()
		lamp.visible=false
		lamp.position=frame*Vector3(side*11.29,1.08,0)
		lamp.basis=Basis.looking_at(frame.basis*Vector3(-side*9.,-1.1,-4.),frame.basis.y)
		lamp.light_color=Color(PALETTE[route.stage][hue])
		lamp.light_energy=6.5
		lamp.light_size=.42
		lamp.light_indirect_energy=.8
		lamp.spot_range=22.
		lamp.spot_angle=57.
		lamp.spot_attenuation=1.25
		lamp.spot_angle_attenuation=1.5
		lamp.distance_fade_enabled=true
		lamp.distance_fade_begin=98.
		lamp.distance_fade_shadow=56.
		lamp.distance_fade_length=38.
		lamp.shadow_bias=.035
		lamp.shadow_normal_bias=.72
		add_child(lamp)
		lamps.append(lamp)

func configure(tier: int, settings: Dictionary):
	var detailed := bool(settings.get("Detail",tier>0))
	var refract := float(settings.get("Refraction",tier>0))
	if game.track.stage=="ocean":
		var ocean=get_parent()
		for mat in [ocean._bio_cache.get("glass_tube"),ocean._curtain_mat,ocean._lens_mat]:
			if mat: mat.set_shader_parameter("optics",refract)
	elif game.track.stage=="hekla":
		var volcano=get_parent()
		for mat in [volcano._swap.get("ice_clear"),volcano._haze_mat]:
			if mat: mat.set_shader_parameter("optics",refract)
	elif game.track.stage=="moon":
		for mat in get_parent().dome_materials: mat.set_shader_parameter("optics",refract)
	fog=int(settings.get("Fog",tier)) if forward else 0
	var shadows := int(settings.get("Shadows",tier))>0
	scenery.configure(detailed,shadows,bool(settings.get("Particles",tier>0)),bool(settings.get("Animation",tier>0)))
	for fixture in fixtures: fixture.visible=detailed
	density=int(settings.get("Probes",tier)) if forward else 0
	previous=-100
	for lamp in lamps:
		lamp.visible=detailed and (tier>0 or settings.get("Hero lights",false))
		lamp.shadow_enabled=shadows and bool(settings.get("Hero lights",false))
		lamp.light_volumetric_fog_energy=1.8 if settings.get("Shafts",tier==2) else 0.
	_update_volumes(0. if not game.race else game.race.distance)

# Carve the near scattering component out of the stage's distance haze.
# Keep the far water/sky extinction and never scatter light in vacuum.
func atmosphere(env: Environment, s: float):
	if game.track.stage=="preserve":
		# The grove already authors a dense dawn mist. Retain silhouettes
		# against the rising sun and separate the two fog quality levels.
		env.volumetric_fog_enabled=fog>0
		env.volumetric_fog_density=minf(.0052,env.volumetric_fog_density)*(.62 if fog==1 else 1.)
		return
	var air := 1.
	match game.track.stage:
		"moon": air=game.track.habitat(s)
		"orbit": air=1.-smoothstep(2360.,3200.,s)
	env.volumetric_fog_enabled=fog>0 and air>.001
	if not env.volumetric_fog_enabled: return
	var portion := minf(.0022,env.fog_density*.29)*air*(1. if fog==2 else .56)
	env.fog_density-=portion
	env.volumetric_fog_density=portion
	env.volumetric_fog_albedo=Color(.62,.72,.83).lerp(env.fog_light_color,.36)
	env.volumetric_fog_sky_affect=0.
	env.volumetric_fog_ambient_inject=.14

func _process(_delta):
	if game.race and density: _update_volumes(game.race.distance)

func _update_volumes(s: float):
	# Warm upcoming probes several seconds ahead. Never recapture every frame.
	var cell:=roundi(s/SPACING)
	if previous==cell: return
	previous=cell
	for i in probes.size():
		probes[i].visible=density>0 and (density==2 or i%3==0) and i>=cell-2 and i<=cell+4
