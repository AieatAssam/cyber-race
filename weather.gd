extends Node3D
var pool=SubViewport.new()
var mirror=Camera3D.new()
var particles=[]
@onready var city=get_parent()
func _ready():
	pool.screen_space_aa=1
	pool.mesh_lod_threshold=3.
	pool.positional_shadow_atlas_size=0
	pool.size=Vector2i(640,360) if get_viewport().size.y>900 else Vector2i(416,234)
	pool.render_target_update_mode=SubViewport.UPDATE_DISABLED
	add_child(pool)
	pool.add_child(mirror)
	mirror.cull_mask=9
	mirror.far=130
	for s in range(130,4240,320):
		city.mist(city.track.frame(s).translated_local(Vector3(0,-8,0)),Vector3(95,18,245),.024)
		city.mist(city.track.frame(s).translated_local(Vector3(12,3,0)),Vector3(5,17,8),.19)
	for s in range(8410,8720,70):
		city.mist(city.track.frame(s),Vector3(150,54,96),.014)
	for i in 6:
		var p=CPUParticles3D.new()
		p.layers=16
		p.local_coords=true
		p.amount=[1080,395,85,120,1630,420][i]
		p.lifetime=[.33,.21,1.,1.4,.52,.42][i]
		p.emission_shape=CPUParticles3D.EMISSION_SHAPE_BOX
		p.emission_box_extents=Vector3(13,.1,17 if i!=4 else 24) if i!=5 else Vector3(13,9,22)
		p.direction=[Vector3(.29,-1,.6),Vector3.UP,Vector3.UP,Vector3.RIGHT,Vector3(.27,-1,.54),Vector3(-1,0,0)][i]
		p.initial_velocity_min=[31.,1.4,4.,2.,26.,24.][i]
		p.initial_velocity_max=p.initial_velocity_min*1.3
		p.spread=[2,47,14,45,7,5][i]
		p.gravity=Vector3(0,-9,0) if i==1 else Vector3.ZERO
		p.mesh=BoxMesh.new()
		p.mesh.size=Vector3(.014,.39 if i==0 else .034,.024)
		var m=StandardMaterial3D.new()
		m.albedo_color=[Color(.52,.71,.92,.25),Color(.67,.85,1.,.5),Color(1,.38,.07),Color(1,.84,.52,.35),Color.WHITE,Color.WHITE][i]
		m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		if i in [0,1,4,5]:
			p.mesh=QuadMesh.new()
			p.mesh.size=[Vector2(.021,.27),Vector2(.065,.114),Vector2.ZERO,Vector2.ZERO,Vector2(.037,.23),Vector2(.028,.34)][i]
			p.mesh.material=ShaderMaterial.new()
			p.mesh.material.shader=preload("res://rain.gdshader")
			p.mesh.material.set_shader_parameter("splash",i==1)
		else: p.mesh.material=m
		p.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p)
		particles.append(p)
func _process(_dt):
	var r=city.get_parent().race
	if not r: return
	var s=r.distance
	var opt=r.controls.options
	var wet=[s<4300,false,true][opt.get("Weather",0)]
	var on_wall=s>=7480 and s<=8470
	transform=city.track.frame(s)
	for i in 6:
		particles[i].visible=opt.get("Particles",1) and [wet,wet,s>4850 and s<5510,not wet,wet,on_wall][i]
		particles[i].position=Vector3(0,[10.,.12,.5,1.,12.,4.][i],-27 if i==4 else (-16 if i==5 else -10))
	if on_wall:
		particles[5].direction=(basis.inverse()*Vector3.DOWN).normalized()
	var active=wet and opt.get("Planar",0) and opt.get("Preset",2)!=5 and (opt.get("Preset",2)>=2 or s<380)
	pool.render_target_update_mode=SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED
	city.road_material.set_shader_parameter("planar",float(active))
	if active:
		var cam=r._chase_camera
		var n=basis.y
		mirror.position=cam.position-2.*n*n.dot(cam.position-position)
		mirror.basis=Basis.looking_at(-cam.basis.z.bounce(n),cam.basis.y.bounce(n))
		mirror.fov=cam.fov
		city.road_material.set_shader_parameter("reflected",pool.get_texture())
