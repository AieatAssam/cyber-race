extends SubViewport

var car=preload("res://car.gd").new()
var camera=Camera3D.new()
var deck=ShaderMaterial.new()
var angle := -.83
var elevation := .32
var hold := 0.
var testing := false
var elapsed := 0.
var phase := ""
var light_color := Color.WHITE

func _ready():
	own_world_3d=true
	msaa_3d=Viewport.MSAA_4X if not OS.has_feature("mobile") else Viewport.MSAA_2X
	render_target_update_mode=SubViewport.UPDATE_ALWAYS
	var env=Environment.new()
	env.background_mode=Environment.BG_SKY
	env.sky=Sky.new()
	var sky=ShaderMaterial.new()
	sky.shader=preload("res://showroom_sky.gdshader")
	env.sky.sky_material=sky
	env.tonemap_mode=Environment.TONE_MAPPER_AGX
	env.glow_enabled=true
	env.glow_intensity=.45
	env.ambient_light_source=Environment.AMBIENT_SOURCE_SKY
	camera.environment=env
	add_child(camera)
	camera.current=true
	car.name="PlayerCar"
	car.showroom=true
	add_child(car)
	var floor_mesh=MeshInstance3D.new()
	var plane=PlaneMesh.new()
	plane.size=Vector2(150,150)
	floor_mesh.mesh=plane
	deck.shader=preload("res://showroom_floor.gdshader")
	floor_mesh.material_override=deck
	add_child(floor_mesh)
	for spec in [[Vector3(-4,5,-3),Color("dcf3ff"),1.48],[Vector3(4,2,1),Color("78baff"),1.1],[Vector3(-2,3,4),Color("ffe2bd"),.85]]:
		var lamp=DirectionalLight3D.new()
		lamp.light_color=spec[1]
		lamp.light_energy=spec[2]
		add_child(lamp)
		lamp.look_at(-spec[0])
	update_view(0.,false)

func preview(r):
	if car._current_model!=r.selected_body_data().glb or car.kit!=r.selected_body_data().get("kit",0):
		elapsed=0.
	car.set_body(r.selected_body_data())
	var accent=Color(r.TRAIL[r.selection])
	light_color=accent
	car.display_finish(Color(r.LIVERY[r.selection]),accent)
	deck.set_shader_parameter("accent",accent)

func drag(delta: Vector2):
	angle-=delta.x*.008
	elevation=clampf(elevation+delta.y*.004,.12,.95)
	hold=5.

func toggle_test():
	testing=not testing
	elapsed=0.
	if testing:
		angle=-.56
		elevation=.36
	else:
		car.animate_aero(Vector4(-1,0,0,0),1.,light_color,{})

func update_view(dt: float,rotate: bool,options: Dictionary={}):
	var zoom:=0.
	if testing:
		elapsed+=dt
		var s: float
		var steer:=0.
		var brake:=0.
		if elapsed<3.:
			phase="01    /    CORNERING"
			steer=sin(elapsed*TAU/3.)
			s=0.
		elif elapsed<4.5:
			phase="02    /    AIRBRAKE"
			s=0.
			brake=-1.
		elif elapsed<8.:
			phase="03    /    WING CAPTURE"
			s=1000.+(elapsed-4.5)*140.
		else:
			phase="04    /    DEPLOYMENT" if elapsed<10.5 else "05    /    FLIGHT"
			s=3160.+(elapsed-8.)*280.
			steer=sin((elapsed-8.)*2.)
		zoom=smoothstep(4.,6.,elapsed)
		car.animate_aero(Vector4(s,steer,.88,brake),dt,light_color,options)
		if elapsed>=13.: toggle_test()

	hold=maxf(hold-dt,0.)
	if rotate and not testing and hold==0.: angle+=dt*.16
	var aspect=float(size.x)/maxf(1.,size.y)
	camera.fov=rad_to_deg(2.*atan(maxf(.238,.38/aspect)*(1.+zoom*.39)))
	var at=Vector3(0,.66,0)
	camera.position=at+Vector3(sin(angle)*cos(elevation),sin(elevation),cos(angle)*cos(elevation))*9.5
	camera.look_at(at)
