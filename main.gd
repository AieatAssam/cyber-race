extends Node3D
var course_lighting
var district
var console
var env=Environment.new()
var track
var race
var tier=1
var velocity=ColorRect.new()
var blur=ShaderMaterial.new()
var sun=DirectionalLight3D.new()
var sample_time=0.
var samples=0
var started=0
var shots=[1310,1340,1360,1390,3180,3210,3240,3260,4780,4810,4840,4860,6280,6310,6340,6370,6380,6390,9870,9920,9950,9990,11560,11600,11615,11625,11640,11670,35,202,220,246,286,310,330,440,465,485,505,530,612,890,1070,1540,1580,1610,1640,1660,1680,2050,2220,2500,2540,2555,2600,2700,2780,2870,3120,3450,3510,3550,3570,3600,3940,3970,3990,4220,4270,4480,4530,4560,4590,4630,4690,4960,5040,5410,5580,5730,5765,5790,6070,6150,6520,6570,6600,6820,6850,6870,6890,6910,6930,7210,7240,7260,7300,7690,7800,7910,8030,8130,8580,8610,8640,8860,8960,9120,9180,9250,9300,9520,9580,9610,9650,9690,9710,10185,10240,10630,10870,10925,10960,11070,11160,11205,11230,11270,11310,11610,11750,11800,11860,11900,11950,11980,12010,12040,12460,12835,12865,12890,12910,12935]
var warming=0
var initial_tier=1
var grid_start_usec=0
var grid_frames=0
var buffer_tier=1
var load_start=Time.get_ticks_msec()
var shutter # the loading screen, loader.gd
var verification_frames=PackedFloat32Array()
# Renderer-measured GPU and CPU frame time (verify runs): headroom past a vsync/display cap.
var render_gpu=PackedFloat32Array()
var render_cpu=PackedFloat32Array()
var last_usec=0
var verify=false
var sky_phase=-1.
var gallery_pad := 0
var pad_approach_saved := false
var sweep=-1
var courier_pixel=Vector2.ZERO
var capture=false
var auto_quality=true
var status=Label.new()
var status_time=0.
static var seed_value=2062
const STAGES=["city","preserve","moon","ocean","hekla","orbit"]
static var stage="city"
const TOUR=["city","preserve","ocean","hekla","moon","orbit"]
const LOCATIONS={"city":"STRATA CITY","preserve":"THE PRESERVE","moon":"MARE TRANQUILLITATIS","ocean":"THE DROWNED COAST","hekla":"HEKLA DEEP","orbit":"ORBITAL RELAY"}
# Only completed legs are committed, so a retry replaces the current finish.
static var tour_index := -1
static var tour_time := 0.
static var tour_points := 0
var capture_dir="user://" if OS.has_feature("mobile") else "/tmp/"
var shot_path=capture_dir+"strata-s%d.png"
# One drawn frame per build step, so the loading screen shows where it is.
func _loading(text:String,part:float):
	if not is_instance_valid(shutter): return
	shutter.step(text,part)
	await RenderingServer.frame_post_draw

# With --profile-load, every frame the loading screen stood still for.
func _watch():
	var last:=Time.get_ticks_msec()
	while is_instance_valid(shutter) and shutter.modulate.a==1.:
		await get_tree().process_frame
		var now:=Time.get_ticks_msec()
		if now-last>100: print("Stall ",now-last," ms at ",now-load_start," ms, ",shutter.text)
		last=now

func _load_stamp(section:String):
	if "--profile-load" in OS.get_cmdline_user_args():
		# Pipelines queued by: mesh, surface, draw (the frame waited for it), specialisation (built in the background).
		print("Load ",stage," ",section," ",Time.get_ticks_msec()-load_start," ms, pipelines ",PIPELINES.map(func(i): return RenderingServer.get_rendering_info(i)))

func _ready():
	process_mode=Node.PROCESS_MODE_ALWAYS
	verify="--verify" in OS.get_cmdline_user_args()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="): shot_path=arg.get_slice("=",1)+"/s%d.png"
	if "--sweep" in OS.get_cmdline_user_args():
		sweep=0
		RenderingServer.frame_post_draw.connect(record_courier)
	shots.sort()
	capture="--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name()!="headless"
	auto_quality="--auto" in OS.get_cmdline_user_args()
	get_tree().paused=false
	if not Engine.has_meta("strata_seed_initialized"):
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--seed="): seed_value=int(arg.get_slice("=",1))
			if arg.begins_with("--stage=") and arg.get_slice("=",1) in STAGES: stage=arg.get_slice("=",1)
		# Normal launches reopen the last location chosen in the menu; any run with arguments (demo, verify, captures) stays on the city unless --stage says otherwise.
		var scripted=not OS.get_cmdline_user_args().is_empty()
		var saved=ConfigFile.new()
		if not scripted and saved.load("user://display.cfg")==OK and saved.get_value("game","stage","city") in STAGES: stage=saved.get_value("game","stage","city")
		Engine.set_meta("strata_seed_initialized",true)
	# Present feedback before constructing the 3D world, including on cold
	# starts where Metal may still need to compile render pipelines.
	if DisplayServer.get_name()!="headless":
		warming=1
		set_process(false)
		var loading_layer:=CanvasLayer.new()
		loading_layer.layer=8
		add_child(loading_layer)
		shutter=preload("res://loader.gd").new()
		shutter.stage=stage
		shutter.place=LOCATIONS[stage]
		shutter.continues="START RACE" if Engine.has_meta("quick_start") else "CONTINUE"
		loading_layer.add_child(shutter)
		if "--profile-load" in OS.get_cmdline_user_args(): _watch()
		# Present the loading screen and let the old scene finish releasing its resources.
		await RenderingServer.frame_post_draw
		await get_tree().process_frame
	var world=WorldEnvironment.new()
	env.background_mode=Environment.BG_SKY
	env.sky=Sky.new()
	var sky_mat=ShaderMaterial.new()
	sky_mat.shader=load("res://sky.gdshader")
	env.sky.sky_material=sky_mat
	env.tonemap_mode=Environment.TONE_MAPPER_AGX
	env.tonemap_exposure=.83
	env.tonemap_agx_white=5.
	env.tonemap_agx_contrast=1.36
	env.glow_blend_mode=Environment.GLOW_BLEND_MODE_SCREEN
	env.glow_hdr_threshold=1.19
	for i in 7: env.set_glow_level(i,[.1,.33,.75,.72,.5,.3,.2][i])
	var dirt=NoiseTexture2D.new()
	dirt.noise=FastNoiseLite.new()
	dirt.noise.frequency=.21
	env.glow_map=dirt
	env.glow_map_strength=.16
	var lut=GradientTexture1D.new()
	lut.gradient=Gradient.new()
	lut.gradient.colors=PackedColorArray([Color("000712"),Color("fffaf2")])
	env.adjustment_enabled=true
	env.adjustment_color_correction=lut
	env.fog_aerial_perspective=.29
	env.volumetric_fog_density=.002
	env.volumetric_fog_length=110.
	env.volumetric_fog_temporal_reprojection_amount=.45
	env.volumetric_fog_sky_affect=.05
	env.ambient_light_source=Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy=.46
	env.glow_enabled=true
	env.glow_intensity=.245
	env.glow_bloom=.015
	env.fog_enabled=true
	env.fog_density=.00138
	env.fog_sky_affect=.07
	env.fog_light_color=Color("728baa")
	env.fog_sun_scatter=.034
	world.environment=env
	add_child(world)
	add_child(sun)
	sun.look_at(Vector3(.36,-.15,.92))
	sun.light_color=Color("ffdbb7")
	sun.light_energy=1.2
	sun.shadow_contact_shadows_allow=RenderingServer.get_current_rendering_method()=="forward_plus"
	sun.shadow_enabled=true
	sun.shadow_bias=.035
	sun.shadow_normal_bias=1.25
	sun.directional_shadow_blend_splits=true
	quality(2 if "--ultra" in OS.get_cmdline_user_args() else 1)
	await _loading("LAYING TRACK",.1)
	if shutter: await _fetch()
	track=load("res://track.gd").new()
	track.breathes=shutter!=null
	add_child(track)
	track.build(seed_value,stage)
	_load_stamp("track")
	await _loading("BUILDING "+LOCATIONS[stage],.2)
	var city=load("res://city.gd" if stage=="city" else "res://"+stage+".gd").new()
	city.name="City"
	env.ssao_radius=2.4
	env.ssao_intensity=2.3
	# Held still until the cars are in too: the build hands frames back to the loading screen as it goes.
	city.process_mode=Node.PROCESS_MODE_DISABLED
	add_child(city)
	await city.build(track)
	if stage!="city" and DisplayServer.get_name()!="headless":
		var scenery=preload("res://living_world.gd").new()
		city.add_child(scenery)
		scenery.build(track)
		await track.breathe()
		course_lighting=preload("res://course_lighting.gd").new()
		city.add_child(course_lighting)
		course_lighting.build(self,scenery)
		course_lighting.configure(tier,{})
	_load_stamp("world")
	if stage!="city": shots=city.SHOTS.duplicate()
	if "--gallery-pad" in OS.get_cmdline_user_args():
		gallery_pad = {"city":980, "preserve":1560, "moon":2950}.get(stage, 0)
	# Review frames just before each boost pad (chase camera sees the pad ahead).
	if "--pad-shots" in OS.get_cmdline_user_args():
		shots=[]
		for p in track.PADS: shots.append_array([int(p[0])-28,int(p[0])+8])
		shots.sort()
	# Any distances: --at=300,1650. A burst of frames in a row: --at=300x4.
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--at="):
			shots=[]
			quit_after_shots=true
			for part in arg.get_slice("=",1).split(","):
				for i in maxi(1,part.get_slice("x",1).to_int() if "x" in part else 1): shots.append(part.get_slice("x",0).to_int()+i)
	if ResourceLoader.exists("res://race.gd") and ResourceLoader.exists("res://car.gd") and ResourceLoader.exists("res://car.glb"):
		await _loading("ROLLING OUT THE GRID",.42)
		race=load("res://race.gd").new()
		race.track=track
		add_child(race)
		_load_stamp("grid")
		var layer=CanvasLayer.new()
		add_child(layer)
		blur.shader=load("res://velocity.gdshader")
		velocity.material=blur
		velocity.mouse_filter=Control.MOUSE_FILTER_IGNORE
		layer.add_child(velocity)
		velocity.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		if DisplayServer.get_name()!="headless":
			if stage=="city":
				district=preload("res://district.gd").new()
				add_child(district)
				district.build(city,race)
			var hud=load("res://hud.gd").new()
			hud.race=race
			layer.add_child(hud)
			console=load("res://console.gd").new()
			console.game=self
			console.hud=hud
			layer.add_child(console)
		layer.add_child(status)
		status.position=Vector2(46,300)
		if DisplayServer.get_name()!="headless":
			initial_tier=tier if auto_quality else [0,1,1,2,2,0][console.opt.Preset]
			warming=9 if auto_quality and console.forward and not console.mobile else 2
			race.set_physics_process(false)
			race.bonnet="--cockpit" in OS.get_cmdline_user_args()
			var cabin=load("res://cabin.gd").new()
			race._chase_camera.add_child(cabin)
			_load_stamp("cockpit")
			# The player's own graphics settings, before the first 3D frame: applied as the loading screen
			# lifted, they rebuilt the reflections, shadows and shaders in plain sight on a first launch.
			if not auto_quality: console.apply()
	else:
		var cam=Camera3D.new()
		add_child(cam)
		cam.transform=track.frame(0).translated_local(Vector3(0,2.6,6))
		cam.fov=76
	city.process_mode=Node.PROCESS_MODE_INHERIT
	if shutter: await _compile()
	set_process(true)
	# Demos keep their capture and benchmark timing.
	if shutter and console and not auto_quality and not race._demo: await _settle()

# Load the big files on one other thread, so the loading screen keeps moving. Not with load_threaded_request: that uses the
# engine's worker threads, and a mesh whose shader is still compiling makes its loader wait for those same threads. Several at
# once held all of them, and loading never ended.
const MODELS={"city":["kits.glb","city/city_kit.glb"],"preserve":["kits.glb","nature/flora.glb","nature/preserve_kit.glb","nature/preserve_rock.glb","nature/preserve_tech.glb"],
	"moon":["kits.glb","moon/moon_kit.glb","moon/moon_flora.glb","moon/moon_farm.glb"],"ocean":["ocean/ocean_kit.glb"],"hekla":["hekla/hekla_kit.glb"],"orbit":["orbit/orbit_kit.glb","orbit/orbit_ship.glb","orbit/orbit_range.glb"]}
var fetched=[] # keeps them loaded until the location and cars have taken what they need
func _fetch():
	var files: Array=MODELS[stage]+["landmarks.glb","fleet.glb","car.glb","Sprint.glb","Helios.glb","Spectre.glb","Endurance.glb",stage+".gd","race.gd","hud.gd","console.gd","cabin.gd","living_world.gd","course_lighting.gd","district.gd"]
	var fetcher:=Thread.new()
	fetcher.start(func():
		for file in files: fetched.append(load("res://"+file)))
	while fetcher.is_alive():
		await get_tree().process_frame
		shutter.step("LOADING "+LOCATIONS[stage],.1+.1*fetched.size()/files.size())
	fetcher.wait_to_finish()

# Compile the shaders before any of them is drawn. The first real 3D frame waits for every pipeline it needs, about
# 45 s on a phone after an install, with the screen frozen. A tiny view of the same world that shows nothing makes the
# engine queue them all on its worker threads instead, while the loading screen carries on.
func _compile():
	var view:=get_viewport()
	view.disable_3d=true
	await _loading("PREPARING SHADERS",.5)
	if RenderingServer.get_current_rendering_method()!="gl_compatibility":
		var scout:=SubViewport.new()
		scout.size=Vector2i(64,64)
		scout.world_3d=view.find_world_3d()
		scout.use_taa=view.use_taa
		scout.msaa_3d=view.msaa_3d
		# The upscaler decides whether the scene draws motion vectors, which needs its own set of shaders.
		scout.scaling_3d_mode=view.scaling_3d_mode
		scout.scaling_3d_scale=view.scaling_3d_scale
		scout.screen_space_aa=view.screen_space_aa
		scout.render_target_update_mode=SubViewport.UPDATE_ALWAYS
		var eye:=Camera3D.new()
		eye.cull_mask=0
		scout.add_child(eye)
		# Real probes would draw the world into themselves here. One that sees nothing asks for the same shaders.
		var probes: Array=get_node("City").find_children("*","ReflectionProbe",true,false).filter(func(n): return n.visible)
		for n in probes: n.visible=false
		eye.position=Vector3(0,-6000,0)
		if probes:
			var blind:=ReflectionProbe.new()
			blind.cull_mask=0
			blind.position=Vector3(0,-6000,-2)
			scout.add_child(blind)
		add_child(scout)
		eye.current=true
		var began:=Time.get_ticks_msec()
		await _idle(240000,func(): shutter.step("PREPARING SHADERS",.5+.36*(1.-exp((began-Time.get_ticks_msec())/20000.))))
		scout.queue_free()
		for n in probes: if is_instance_valid(n): n.visible=true
		_load_stamp("shaders")
	await _loading("FINAL CHECKS",.88)
	view.disable_3d=false
	await get_tree().process_frame
	await get_tree().process_frame
	_load_stamp("first frame")

# Wait until no pipeline has been queued for a while and the last of them is built.
# Compiles are counted as they are queued, so also wait for a task queued behind the last of them.
func _idle(patience:int,each:=Callable()):
	var give_up:=Time.get_ticks_msec()+patience
	var built:=-1
	var still:=0
	var last_job:=-1
	while Time.get_ticks_msec()<give_up:
		await get_tree().process_frame
		if each: each.call()
		var now:=0
		for info in PIPELINES: now+=RenderingServer.get_rendering_info(info)
		if now!=built:
			built=now
			still=0
			if last_job>=0: writes.append(last_job)
			last_job=-1
			continue
		still+=1
		if still<12: continue
		if last_job<0: last_job=WorkerThreadPool.add_task(func(): pass)
		elif WorkerThreadPool.is_task_completed(last_job): break
	if last_job>=0: writes.append(last_job)

# Behind the loading screen: draw the grid and the course ahead once, then wait until nothing is left to compile.
# Otherwise the first race after an install swaps materials and stalls while it is being driven.
var settling:=false
func _settle():
	settling=true
	var limit:=Engine.max_fps
	Engine.max_fps=0 # a phone held to 30 FPS would take twice as long
	var cam: Camera3D=race._chase_camera
	var home:=cam.global_transform
	# The countdown swings from ahead of the grid to behind the player's car.
	var views:=[]
	for v in [Vector3(4,3,-14),Vector3(-3,2,-6),Vector3(4,3,10),Vector3(0,2.6,22)]:
		views.append(track.frame(0)*Transform3D(Basis.IDENTITY,v))
	for i in 64: views.append(track.frame(track.length_m*(i+.5)/64.)*Transform3D(Basis.IDENTITY,Vector3(0,3,0)))
	# Jets, sparks, waves and other parts that only appear once the race is on. Each is drawn once wherever it stands,
	# with the location and cars held still so they do not hide them again.
	var stage_node:=get_node("City")
	var staged:=stage_node.is_processing()
	stage_node.set_process(false)
	var cars: Array=([race.player]+race.opponents).filter(func(n): return is_instance_valid(n) and n.is_physics_processing())
	for n in cars: n.set_physics_process(false)
	var hidden: Array=(race.find_children("*","Node3D",true,false)+stage_node.find_children("*","Node3D",true,false)).filter(func(n): return not n.visible and not n is Light3D and not n is ReflectionProbe)
	var quiet: Array=(race.find_children("*","GPUParticles3D",true,false)+stage_node.find_children("*","GPUParticles3D",true,false)).filter(func(n): return not n.emitting)
	var margins:=hidden.map(func(n): return n.extra_cull_margin if n is GeometryInstance3D else 0.)
	# A probe keeps its first picture, so it must not take one here in the light of the starting grid.
	var probes: Array=get_node("City").find_children("*","ReflectionProbe",true,false).filter(func(n): return n.visible and n.global_position.distance_to(home.origin)>400.)
	for n in probes: n.visible=false
	await get_tree().process_frame
	for i in views.size():
		if i<4:
			for n in hidden: if is_instance_valid(n):
				n.visible=true
				if n is GeometryInstance3D: n.extra_cull_margin=16384.
			for n in quiet: if is_instance_valid(n): n.emitting=true
		cam.global_transform=views[i]
		shutter.step("FINAL CHECKS",.88+.1*i/views.size())
		await get_tree().process_frame
		if i==3:
			for j in hidden.size():
				var n=hidden[j]
				if not is_instance_valid(n): continue
				n.visible=false
				if n is GeometryInstance3D: n.extra_cull_margin=margins[j]
			for n in quiet: if is_instance_valid(n):
				n.restart() # clears what it threw out
				n.emitting=false
			stage_node.set_process(staged)
			for n in cars: if is_instance_valid(n): n.set_physics_process(true)
	_load_stamp("course")
	cam.global_transform=home
	# The other camera, so the first switch does not stall.
	var cockpit: bool=race.bonnet
	race.bonnet=not cockpit
	for i in 2: await get_tree().process_frame
	race.bonnet=cockpit
	for n in probes: if is_instance_valid(n): n.visible=true
	# What is still queued now only makes drawing faster, so it can finish during the menu or the countdown.
	await _idle(8000)
	_load_stamp("ready")
	await shutter.finish(OS.get_cmdline_user_args().is_empty())
	Engine.max_fps=limit
	settling=false
const PIPELINES=[RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]

func quality(level,resize=true):
	tier=level
	if RenderingServer.get_current_rendering_method()!="forward_plus":
		tier=0
		get_viewport().scaling_3d_scale=.55
		sun.shadow_enabled=false
		return
	env.ssao_enabled=tier>=1
	env.ssil_enabled=tier==2
	env.ssil_normal_rejection=.45
	env.volumetric_fog_enabled=tier>0
	env.ssr_enabled=tier>=1
	env.ssr_max_steps=32 if tier==1 else 64
	sun.directional_shadow_max_distance=[100,180,310][tier]
	# Resizing MetalFX and reflection histories can stall a driving frame.
	# During a lap adapt effects now and apply buffer changes on the next grid.
	if resize:
		buffer_tier=tier
		RenderingServer.environment_set_ssr_half_size(tier!=2)
		if DisplayServer.get_name()!="headless" and RenderingServer.get_current_rendering_method()=="forward_plus":
			var metal=RenderingServer.get_current_rendering_driver_name()=="metal"
			get_viewport().scaling_3d_mode=(Viewport.SCALING_3D_MODE_METALFX_SPATIAL if metal else Viewport.SCALING_3D_MODE_FSR) if tier==0 else Viewport.SCALING_3D_MODE_BILINEAR
			get_viewport().use_taa=tier>0
			get_viewport().msaa_3d=Viewport.MSAA_2X if tier>0 else Viewport.MSAA_DISABLED
			get_viewport().anisotropic_filtering_level=Viewport.ANISOTROPY_16X if tier else Viewport.ANISOTROPY_4X
			get_viewport().texture_mipmap_bias=.15 if tier else 0.
			RenderingServer.directional_shadow_atlas_set_size(4096 if tier else 2048,true)
			# Otherwise console.apply() sets it before anything is drawn. Two values in one load build the shaders twice.
			if auto_quality: soft_shadows(4 if tier else 1)
			sun.light_angular_distance=.55 if tier else 0.
		get_viewport().screen_space_aa=Viewport.SCREEN_SPACE_AA_SMAA
		if blur.shader: blur.set_shader_parameter("finish_edges",tier>0)
		get_viewport().scaling_3d_scale=[.62,1.,1.][tier]
	if has_node("City"): get_node("City").set_tier(tier)
	if course_lighting: course_lighting.configure(tier,{})
	status.text=["PERFORMANCE","BALANCED","ULTRA  /  SSIL"][tier]
	status_time=2.

# Setting the shadow filter makes the engine wait on the main thread for every shader still compiling, even when
# the value is the one it already has. As the menu opened after an install that froze the game for long enough
# that an iPad closed it. So only a real change goes through.
static var shadow_filter:=-1
static func soft_shadows(level:int):
	if level==shadow_filter: return
	shadow_filter=level
	RenderingServer.directional_soft_shadow_filter_set_quality(level)

func adapt_quality(fps,resize):
	if fps<42 and tier>0:
		quality(tier-1,resize)
	elif fps>90 and tier<2:
		quality(tier+1,resize)

func _unhandled_key_input(e):
	if e.pressed and not e.echo:
		if warming or not console or console.loading: return
		if e.keycode==KEY_Q:
			auto_quality=false
			quality((tier+1)%3)
			initial_tier=tier
			if console:
				console.preset([0,2,3][tier])
				console.apply()
				console.save()

# Save the projection with its rendered frame. The next physics tick moves
# the chase camera before snapshot() reads this image.
func record_courier():
	if not district or district.fleet.is_empty(): return
	var vp=get_viewport()
	var pixel=vp.get_camera_3d().unproject_position(district.fleet[0].global_position)
	courier_pixel=vp.get_final_transform()*pixel

var quit_after_shots=false
var writes=[]
func snapshot(path):
	var img=get_viewport().get_texture().get_image()
	writes.append(WorkerThreadPool.add_task(func():
		if img.save_png(path)!=OK: push_error("Could not save "+path)))

func _exit_tree():
	for job in writes: WorkerThreadPool.wait_for_task_completion(job)

func _process(delta):
	if warming:
		if warming==9: quality(0)
		if warming==6: quality(2)
		if warming==3 and auto_quality: quality(initial_tier)
		# Ignore the first two frames after restoring the requested resolution.
		# Use real time here so a fixed simulation step cannot bias the result.
		if warming==1 and auto_quality and grid_start_usec>=0:
			var stamp=Time.get_ticks_usec()
			if not grid_start_usec: grid_start_usec=stamp
			if stamp-grid_start_usec<450000:
				grid_frames+=1
				return
			adapt_quality(grid_frames*1000000./(stamp-grid_start_usec),true)
			grid_start_usec=-1
			warming=3
		if not settling: warming-=1
		if not warming:
			print("Grid ready ms ",Time.get_ticks_msec()-load_start," tier ",tier)
			race.set_physics_process(true)
			console.start()
			if "--details" in OS.get_cmdline_user_args() and race._demo:
				var editor=preload("res://tools/details.gd").new()
				add_child(editor)
				get_tree().create_timer(.75).timeout.connect(editor.photograph.bind(self))
			create_tween().tween_property(shutter,"modulate:a",0.,.36).finished.connect(shutter.get_parent().queue_free)
	if verify:
		var now=Time.get_ticks_usec()
		if last_usec and race and race.countdown<=0:
			verification_frames.append((now-last_usec)*.001)
			var vp=get_viewport().get_viewport_rid()
			RenderingServer.viewport_set_measure_render_time(vp,true)
			render_gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
			render_cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(vp)+RenderingServer.get_frame_setup_time_cpu())
		last_usec=now
	if started==0: started=Time.get_ticks_msec()
	if race and "--preset-shot" in OS.get_cmdline_user_args() and race._demo and race.distance>=510:
		var preset=console.opt.Preset
		var vp=get_viewport()
		print("Preset camera ",Engine.get_process_frames()," ",race.distance," ",vp.get_camera_3d().global_transform," ",vp.get_camera_3d().fov)
		print("Preset ",preset," MSAA ",vp.msaa_3d," SSAO ",env.ssao_enabled," SSIL ",env.ssil_enabled," GI ",env.sdfgi_enabled," contact ",sun.shadow_contact_shadows_allow," soft ",sun.light_angular_distance," SSR ",env.ssr_max_steps if env.ssr_enabled else 0," fog ",env.volumetric_fog_density if env.volumetric_fog_enabled else 0.)
		snapshot("res://captures/preset-"+["low","medium","high","ultra","cinematic"][preset]+".png")
		set_process(false)
		await race.sound.shutdown()
		get_tree().quit()
		return
	if race and sweep>=0 and race.countdown<=0:
		if sweep<=13000 and (race.distance>=sweep or race.finished):
			snapshot(capture_dir+"b7-%05d.png"%sweep)
			if district:
				print("Courier ",sweep," ",roundi(courier_pixel.x)," ",roundi(courier_pixel.y))
			sweep+=250
		if Engine.get_process_frames() in range(179,187): snapshot(capture_dir+"motion7-%d.png"%Engine.get_process_frames())
	if gallery_pad and race and race._demo:
		if not pad_approach_saved and race.distance >= gallery_pad - 28:
			snapshot("res://captures/pad-%s.png" % stage)
			pad_approach_saved = true
		elif race.distance >= gallery_pad + 8:
			snapshot("res://captures/pad-%s-on.png" % stage)
			set_process(false)
			await race.sound.shutdown()
			get_tree().quit()
			return
	if race and capture and shots and race.distance>=shots[0]:
		var point=shots.pop_front()
		if not race.bonnet or point==1070 or "--bonnet-shots" in OS.get_cmdline_user_args(): snapshot(shot_path%point)
		if quit_after_shots and shots.is_empty(): get_tree().quit()
		if point==1070 and race.bonnet and race._demo and "--cabin-shot" in OS.get_cmdline_user_args():
			set_process(false)
			await race.sound.shutdown()
			get_tree().quit()
			return
	if race:
		var mid=smoothstep(4030.,4370.,race.distance)
		var high=smoothstep(8400.,8800.,race.distance)
		var phase=mid*.57+high*.43
		var urban=track.stage=="city"
		if not urban:
			# Each other stage owns its sky, sun, fog and exposure.
			get_node("City").atmosphere(self,race.distance)
			if course_lighting: course_lighting.atmosphere(env,race.distance)
		elif phase!=sky_phase:
			env.sky.sky_material.set_shader_parameter("daybreak",phase)
			sky_phase=phase
		if urban:
			env.tonemap_exposure=.886-.076*mid-.177*high-.048*smoothstep(8850.,9040.,race.distance)*(1.-smoothstep(9360.,9520.,race.distance))
			env.fog_light_color=Color("161e32").lerp(Color("4d4256"),mid).lerp(Color("455777"),high)
			env.fog_density=.0022-mid*.00065-high*.0006
			sun.light_energy=.68+mid*.42+high*.32
		var settings=race.controls.options
		if console:
			var intensity=0. if settings.get("Reduced flash",0) or settings.get("Reduced motion",0) else 1.
			get_node("City").road_material.set_shader_parameter("induction",Vector4(race.distance,race.zoom*intensity,race.pad_flash*intensity,float(seed_value==track.FLUX_SEED)))
		blur.set_shader_parameter("cab",float(race.bonnet))
		blur.set_shader_parameter("rain",[1.-mid,0.,1.][settings.get("Weather",0)] if urban else 0.)
		blur.set_shader_parameter("boost",race.zoom*settings.get("Aberration",1))
		blur.set_shader_parameter("heat",0. if race.bonnet else race.zoom*settings.get("Refraction",1))
		blur.set_shader_parameter("draft",float(race.drafting))
		blur.set_shader_parameter("adhesion",race.wall_adhesion)
		blur.set_shader_parameter("airbrake",float(race.braking)*clampf(race.speed/120.,0.,1.))
		var cam=get_viewport().get_camera_3d()
		if cam:
			if not cam.attributes:
				cam.attributes=CameraAttributesPractical.new()
				cam.attributes.dof_blur_far_distance=16.
				cam.attributes.dof_blur_amount=.07
			cam.attributes.dof_blur_far_enabled=race.controls.options.get("Focus blur",1)>0 and tier>0 and race.finished
		velocity.visible=tier>0 and (warming or race.speed>15.0 or settings.get("AA",2)==2) and not race.paused and not race.finished
		blur.set_shader_parameter("amount",settings.get("Motion blur",1)*(1-settings.get("Reduced motion",0))*smoothstep(45.,171.,race.speed)*(.075 + .29*race.zoom))
	status_time-=delta
	status.visible=status_time>0 and not race.paused and not race.controls.touch
	if auto_quality and not warming and race and race.countdown>0 and buffer_tier!=tier:
		quality(tier)
	if not warming and race and not race.paused and race.countdown<=0 and not race.finished:
		sample_time+=delta
		samples+=1
	if sample_time>6:
		var fps=samples/sample_time
		print("STRATA fps ",fps," tier ",tier)
		if verify:
			print("draws ",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)," triangles ",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)," scale ",get_viewport().scaling_3d_scale," ms ",verification_frames[-1] if verification_frames else 0.)
		if auto_quality: adapt_quality(fps,false)
		sample_time=0.
		samples=0
	if capture and Engine.get_process_frames() in [45,78,295,680,1240,1800,2460,3180,3850,4190,182,371,570,805,1005,1105]:
		snapshot(capture_dir+"strata%d.png"%Engine.get_process_frames())
	if verify and race:
		if race.finished:
			verification_frames.sort()
			if verification_frames.size():
				# The historical WALL metric includes loading and the countdown.
				# Use measured wall intervals after GO even under --fixed-fps.
				var race_ms := 0.
				for frame_ms in verification_frames: race_ms+=frame_ms
				print("RACE FPS ",snappedf(1000.*verification_frames.size()/maxf(race_ms,.001),.01)," frames ",verification_frames.size()," p95_ms ",snappedf(verification_frames[int(verification_frames.size()*.95)],.01))
				print("Seed ",seed_value," race ms p99 ",verification_frames[int(verification_frames.size()*.99)]," max ",verification_frames[-1])
			if render_gpu.size()>60 and DisplayServer.get_name()!="headless":
				var g=render_gpu.slice(30); var c=render_cpu.slice(30)
				var gm=0.; var cm=0.
				for x in g: gm+=x
				for x in c: cm+=x
				gm/=g.size(); cm/=c.size()
				g.sort()
				print("RENDER gpu_ms mean ",snappedf(gm,.01)," p95 ",snappedf(g[int(g.size()*.95)],.01)," cpu_ms mean ",snappedf(cm,.01)," gpu_fps_equiv ",snappedf(1000./maxf(gm,cm),.1))
			print("WALL FPS ",Engine.get_process_frames()*1000./(Time.get_ticks_msec()-started)," viewport ",get_viewport().size)
			print("FINISH ",race.elapsed," position ",race.place," height ",race.player.position.y)
			if stage=="orbit": print("Relay links ",race.relay_hits," barriers ",race.barriers)
			if stage=="moon": print("Moon barriers ",race.barriers)
			if stage=="ocean": print("Ocean barriers ",race.barriers)
			print("Pads hit %d/%d" % [race._pads_hit.size(),track.PADS.size()])
			set_process(false)
			await race.sound.shutdown()
			get_tree().quit()
		elif Engine.get_physics_frames()>9600:
			push_error("Demo timed out")
			get_tree().quit(1)
