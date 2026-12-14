extends Control
var game
var hud
var r
var pad
var page=""
var garage_view=[]
var parent_page="Title"
var index=0
var hits=[]
var config=ConfigFile.new()
var opt={}
var choices={}
var binding=""
var pages={
	"Title":["Race","Time Trial","Daily","Career","Garage","Settings","Photo"],
	"Pause":["Resume","Restart","Camera","Settings","Photo","Title"],
	"Settings":["Driving","Display","Lighting","Surfaces","Lens","World","Accessibility","Audio","Keys","Back"],
	"Driving":["Auto accelerate","Tilt steering","Steering assist","Auto brake","Racing line","Difficulty","Cockpit","Back"],
	"Accessibility":["Reduced motion","Reduced flash","Safe colours","Subtitles","Back"],
	"Audio":["Announcer","Master","Music","Engine","SFX","Back"],
	"Garage":["Previous","Next","Buy / equip","Back"],
	"Career":["Start stage","Back"],
	"Display":["Preset","Resolution","Upscaler","AA","VSync","FPS limit","FOV","Frame stats","Back"],
	"Lighting":["Shadows","Shadow range","Soft shadows","Contact","Hero lights","Fog","Shafts","GI","Back"],
	"Surfaces":["SSR","Probes","Planar","Refraction","SSAO","SSIL","Detail","Back"],
	"Lens":["Bloom","Motion blur","Focus blur","Flares","Grain","Aberration","Grade","Auto exposure","Back"],
	"World":["Weather","Particles","View range","Traffic","Animation","Back"]}
const SAVE="user://display.cfg"
const CYAN=Color("4ff5fc")
const INK=Color("050e20ed")
var mobile=OS.has_feature("mobile") or (OS.has_feature("web") and DisplayServer.is_touchscreen_available()) or OS.has_feature("web_android") or OS.has_feature("web_ios")
var playback_test="--playback-test" in OS.get_cmdline_user_args() and "--demo" in OS.get_cmdline_user_args()
var testing="--ui-test" in OS.get_cmdline_user_args()
var frame=0
func _ready():
	process_mode=PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter=MOUSE_FILTER_IGNORE
	r=game.race
	pad=r.controls
	pad.options=opt
	pages.Keys=pad.keys.keys()+["Back"]
	setup()
func start():
	if game.auto_quality: preset([0,2,3][game.tier])
	if not r._demo and not Engine.has_meta("quick_start"): open("Title")
	Engine.remove_meta("quick_start")
	if testing: open("Title")
	apply()
func open(next):
	page=next
	index=0
	pad.fingers.clear()
	r._set_paused(page!="" and page!="Results")
	hud.visible=page in ["","Results"]
	if page in ["Title","Pause","Results"]: parent_page=page
	if page=="Photo": r.player.visible=true
	if page=="Garage":
		garage_view=[cam.transform,cam.fov,r.bonnet]
		r.bonnet=false
		var pose=r.player.transform
		cam.position=pose*Vector3(-5.8,2.9,7.6)
		cam.look_at(pose*Vector3(-1.85,.65,-1.3),pose.basis.y)
		cam.fov=43
		preview()
	queue_redraw()
func preview():
	r.player.paint=Color(r.LIVERY[r.selection])
func back():
	if page=="Garage":
		r.player.paint=Color(r.LIVERY[int(r.profile.active)])
		cam.transform=garage_view[0]
		cam.fov=garage_view[1]
		r.bonnet=garage_view[2]
	if page in ["Photo","Replay"]:
		restore()
		open(parent_page)
	elif page in ["Pause",""]: open("Pause" if page=="" else "")
	elif page in ["Settings","Garage","Career"]: open(parent_page)
	elif page not in ["Title","Results"]: open("Settings")
func rows():
	if page=="Results":
		return ["Retry","Bank","Garage","Replay","Title","Daily","New course"]+(["Raise"] if r.offer else [])
	return pages.get(page,[])
func save():
	for key in opt: config.set_value("options",key,opt[key])
	for key in pad.keys: config.set_value("keys",key,pad.keys[key])
	if not testing and not r._demo: config.save(SAVE)
func activate(a,d=1):
	if a in choices:
		opt[a]=posmod(opt[a]+d,choices[a].size())
		game.auto_quality=false
		if a=="Preset": preset(opt[a])
		if a=="Upscaler" and opt.Upscaler==2: opt.AA=0
		if a=="AA" and opt.Upscaler==2: opt.Upscaler=1
		apply()
		save()
	elif a in pad.keys: binding=a
	elif a in pages: open(a)
	else:
		match a:
			"Back": back()
			"Resume": open("")
			"Race","Time Trial","Retry","Restart","Daily","New course","Start stage":
				if a in ["Daily","New course","Start stage"]:
					game.seed_value=Time.get_date_string_from_system().hash() if a=="Daily" else (randi()%100000 if a=="New course" else stages[stage()])
					Engine.set_meta("quick_start",true)
					await r.sound.shutdown()
					get_tree().reload_current_scene()
					return
				if a in ["Race","Time Trial"]: r.trial=a=="Time Trial"
				r.retry=a in ["Retry","Restart"]
				r._reset_race()
				for car in r.opponents: car.visible=not r.trial
				open("")
			"Camera": r.bonnet=not r.bonnet
			"Previous": r._shop(KEY_LEFT); preview()
			"Next": r._shop(KEY_RIGHT); preview()
			"Buy / equip": r._shop(KEY_X)
			"Raise": r._shop(KEY_Y); opt.Difficulty=r.level-1
			"Bank": r._shop(KEY_B)
			"Photo","Replay": enter_camera(a)
			"Hide": clean=not clean
			"PNG": shoot()
			"F−","F+": cam.fov=clampf(cam.fov+(-5 if a=="F−" else 5),25,110)
			"EV−","EV+": exposure=clampf(exposure+(-.15 if a=="EV−" else .15),.25,3.)
			"DoF": focus=fposmod(focus+.15,.6)
const stages=[2062,101,1551,819,247]
func stage():
	for i in stages.size():
		if r.profile.runs.get("13km/"+str(stages[i]),{}).get("stars",0)<2: return i
	return stages.size()-1
func _input(e):
	if game.warming: return
	if e is InputEventScreenTouch or e is InputEventScreenDrag:
		pad.touch=true
		if clean and page=="Photo" and e is InputEventScreenTouch and e.pressed: clean=false; return
		if binding!="":
			if e is InputEventScreenTouch and e.pressed: binding=""
			return
		if e is InputEventScreenTouch and not e.pressed:
			pad.fingers.erase(e.index)
			return
		if e is InputEventScreenDrag and page=="Photo" and not pad.fingers.has(e.index):
			cam.rotate_y(-e.relative.x*.004)
			cam.rotate_object_local(Vector3.RIGHT,-e.relative.y*.004)
			return
		if e is InputEventScreenDrag and page not in ["","Photo"]: return
		pad.fingers.erase(e.index)
		for h in hits:
			if h[0].has_point(e.position):
				if h[1] in pad.keys or h[1] in ["Up","Down","Forward","Reverse"]:
					if page in ["","Photo"]: pad.fingers[e.index]=h[1]
					else: activate(h[1])
				elif e is InputEventScreenTouch: activate(h[1],h[2])
				if e is InputEventScreenTouch: Input.vibrate_handheld(18)
				break
		return
	if e is InputEventMouseButton and e.pressed and e.button_index==1:
		for h in hits:
			if h[0].has_point(e.position): activate(h[1],h[2]); return
	if e is InputEventJoypadMotion and absf(e.axis_value)>.35: pad.touch=false; pad.fingers.clear()
	if not (e is InputEventKey or e is InputEventJoypadButton) or not e.pressed or e.is_echo(): return
	pad.touch=false
	pad.fingers.clear()
	if page=="Photo" and e is InputEventJoypadButton:
		var map={JOY_BUTTON_A:"PNG",JOY_BUTTON_X:"Hide",JOY_BUTTON_Y:"DoF",JOY_BUTTON_RIGHT_SHOULDER:"F+",JOY_BUTTON_LEFT_SHOULDER:"F−",JOY_BUTTON_DPAD_LEFT:"EV−",JOY_BUTTON_DPAD_RIGHT:"EV+"}
		if map.has(e.button_index):
			activate(map[e.button_index])
			get_viewport().set_input_as_handled()
			return
	var key=e.keycode if e is InputEventKey else {JOY_BUTTON_START:KEY_ESCAPE,JOY_BUTTON_A:KEY_ENTER,JOY_BUTTON_B:KEY_ESCAPE,JOY_BUTTON_DPAD_UP:KEY_UP,JOY_BUTTON_DPAD_DOWN:KEY_DOWN,JOY_BUTTON_DPAD_LEFT:KEY_LEFT,JOY_BUTTON_DPAD_RIGHT:KEY_RIGHT,JOY_BUTTON_Y:KEY_C,JOY_BUTTON_BACK:KEY_R}.get(e.button_index,0)
	if binding!="":
		if key and key not in [KEY_ESCAPE,KEY_R,KEY_M,KEY_F,KEY_N,KEY_C,KEY_Q]:
			var other=pad.keys.find_key(key)
			if other!=null: pad.keys[other]=pad.keys[binding]
			pad.keys[binding]=key
			save()
		binding=""
	elif page=="":
		if key==KEY_ESCAPE: open("Pause")
		elif key==KEY_C: activate("Camera")
		elif key==KEY_R: activate("Restart")
		else: return
	elif key==KEY_ESCAPE: back()
	elif page=="Photo":
		if key in [KEY_H,KEY_P,KEY_MINUS,KEY_EQUAL,KEY_BRACKETLEFT,KEY_BRACKETRIGHT,KEY_F]:
			activate({KEY_H:"Hide",KEY_P:"PNG",KEY_MINUS:"F−",KEY_EQUAL:"F+",KEY_BRACKETLEFT:"EV−",KEY_BRACKETRIGHT:"EV+",KEY_F:"DoF"}[key])
	elif page=="Replay": back()
	elif page=="Results" and key in [KEY_B,KEY_Y,KEY_X,KEY_LEFT,KEY_RIGHT]: r._shop(key); opt.Difficulty=r.level-1
	elif rows():
		index=mini(index,rows().size()-1)
		if key in [KEY_DOWN,KEY_UP]: index=posmod(index+(1 if key==KEY_DOWN else -1),rows().size())
		elif key in [KEY_LEFT,KEY_RIGHT,KEY_ENTER,KEY_SPACE]: activate(rows()[index],-1 if key==KEY_LEFT else 1)
		elif page=="Results" and key in [KEY_R,KEY_N,KEY_F]: return
	get_viewport().set_input_as_handled()
var k=1.
var w=1600.
var frame_ms=0.
var inset=0.
func text(s,x,y,px=26,color=Color.WHITE):
	draw_string(ThemeDB.fallback_font,Vector2(x,y),str(s),HORIZONTAL_ALIGNMENT_LEFT,-1,px,color)
func tile(a,x,y,b,h,caption="",selected=false,d=1):
	var rect=Rect2(x,y,b,h)
	hits.append([Rect2(rect.position*k,rect.size*k),a,d])
	var active=selected or a in pad.fingers.values()
	draw_rect(rect,CYAN if active else Color("06152ac9"))
	draw_rect(rect,Color(CYAN,.58),false,2)
	draw_string(ThemeDB.fallback_font,Vector2(x,y+h*.5+9),a.to_upper() if caption=="" else caption,HORIZONTAL_ALIGNMENT_CENTER,b,25,INK if active else Color.WHITE)
func _draw():
	hits.clear()
	k=size.y/900.
	w=size.x/k
	var safe=DisplayServer.get_display_safe_area() if mobile else Rect2i()
	inset=30.+(maxf(safe.position.x,DisplayServer.screen_get_size().x-safe.end.x)*w/DisplayServer.screen_get_size().x if mobile and safe.has_area() else 0.)
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE*k)
	if page=="":
		if opt.Subtitles and game.district.announcement!="": text(game.district.announcement.to_upper(),w*.5-96,240,25,CYAN)
		if opt["Frame stats"]: text("%d FPS   %.1f ms"%[Engine.get_frames_per_second(),frame_ms],inset+18,284,22)
		if pad.touch:
			for i in 3: tile(["Pause","Restart","Camera"][i],w*.5-242+i*164,134,154,78)
			for i in 2:
				tile(["Left","Right"][i],inset+i*188,528,178,164,["◀","▶"][i])
				tile(["Brake","Gas"][i],w-inset-368+i*188,528,178,164)
			for i in 3: tile(["Hop","Drift","Boost"][i],w-inset-452+i*154,418,144,98)
		return
	if page=="Results":
		index=mini(index,rows().size()-1)
		for i in rows().size():
			var a=rows()[i]
			tile(a,w*.5-510+i%4*257,638+104*floori(i/4.),246,94,"Raise level" if a=="Raise" else "",i==index)
		return
	if page in ["Photo","Replay"]:
		camera_ui()
		return
	draw_rect(Rect2(0,0,w,900),Color("01061560"))
	var x=inset+38
	draw_rect(Rect2(x-32,0,706,900),INK)
	draw_texture_rect(preload("res://brand/strata.png"),Rect2(x,45,535,78),false)
	var title={"Title":"CHAMPIONSHIP   /   13 KM","Career":"STAGE %d   /   2 STARS TO ADVANCE"%(stage()+1),"Garage":"%s   /   %d CR   /   %d CR BANKED"%[r.cosmetic,r.price,r.credits]}.get(page,page.to_upper())
	text("PRESS A KEY" if binding else title,x,176,25,CYAN)
	var columns=pad.touch and rows().size()>7 and w>1470
	if columns: draw_rect(Rect2(x+674,0,692,900),INK)
	var step=111. if columns else minf(92,686./rows().size())
	for i in rows().size():
		var a=rows()[i]
		if columns and i==5: x+=700
		var y=198+(i%5 if columns else i)*step
		if a in choices or a in pad.keys:
			var value=str(choices[a][opt[a]]) if a in choices else OS.get_keycode_string(pad.keys[a])
			tile(a,x,y,394,step-6,a,i==index,-1)
			tile(a,x+400,y,244,step-6,value+"%" if a in ["Resolution","Music","SFX","Engine","Master"] else value,false)
		else:
			var caption=""
			if a=="Buy / equip":
				caption="EQUIPPED" if r.equipped else ("EQUIP" if not r.price else ("BUY" if r.price<=r.credits else "NEED %d CR"%(r.price-r.credits)))
			tile(a,x,y,644,step-6,caption,i==index)
	if page=="Garage":
		draw_rect(Rect2(x,608,644,34),Color(r.LIVERY[r.selection]))
		draw_rect(Rect2(x,658,644,8),Color(r.TRAIL[r.selection]))
var cam
var exposure=1.
var focus=0.
var clean=false
var bookmark
var play=0.
var compatibility=RenderingServer.get_current_rendering_method()=="gl_compatibility"
var forward=RenderingServer.get_current_rendering_method()=="forward_plus"
func setup():
	cam=r._chase_camera
	cam.attributes=CameraAttributesPractical.new()
	cam.attributes.dof_blur_far_distance=16.
	if DisplayServer.window_is_hdr_output_supported(): pages.Display.insert(7,"HDR")
	choices={"Preset":["Low","Medium","High","Ultra","Cinematic","Mobile"],"Resolution":[45,55,62,75,86,100],"Upscaler":["Linear","FSR","Temporal"] if forward else ["Linear"],"AA":["Off","FXAA","MSAA 2x","TAA"] if forward else ["Off","FXAA","MSAA 2x"],"FPS limit":["Free",30,60,90,120],"FOV":[52,57,62,67,72,77],"Shadows":["Off","Low","High"],"Shadow range":[60,100,180,310,480],"Fog":["Off","Light","Dense"],"SSR":["Off",16,32,64,96],"Probes":["Off","Sparse","Full"],"Grade":["Neutral","Ice","Ember","Silver"],"Weather":["Route","Dry","Storm"],"View range":[550,950,1500,2200,3200],"Traffic":["Quiet","Busy","Rush"],"Animation":["Low","Full"],"Difficulty":[1,2,3,4,5,6]}
	for a in ["Master","Engine","SFX","Music"]: choices[a]=[0,10,20,30,40,50,60,70,80,90,100]
	for section in ["Driving","Display","Lighting","Surfaces","Lens","World","Accessibility","Audio"]:
		for a in pages[section]:
			if a=="Back": continue
			if not a in choices: choices[a]=["Off","On"]
			opt[a]=0
	for a in ["Master","Music","Engine","SFX"]: opt[a]=10
	opt.FOV=2
	opt.VSync=1
	preset(5 if mobile or not forward else [0,2,3][game.tier])
	if not r._demo and not testing and config.load(SAVE)==OK:
		for a in opt: opt[a]=clampi(config.get_value("options",a,opt[a]),0,choices[a].size()-1)
		for a in pad.keys: pad.keys[a]=config.get_value("keys",a,pad.keys[a])
		game.auto_quality=false
	opt.Difficulty=r.level-1
	if compatibility: choices.AA=["Off","MSAA 2x"]
	if not forward:
		for a in ["GI","Fog","Shafts","SSR","SSIL","SSAO","Contact","Auto exposure","Soft shadows","Focus blur"]:
			for group in pages: pages[group].erase(a)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--preset="): preset(int(arg.split("=")[1])); game.auto_quality=false
	if mobile or not forward: game.auto_quality=false
func preset(p):
	opt.Preset=p
	var n=0 if p==5 else p
	opt.Resolution=[2,3,4,5,5,0][p]
	opt.Upscaler=2 if forward and n>=2 else int(forward)
	opt.AA=0 if compatibility or opt.Upscaler==2 else 1
	opt.Shadows=0 if p==5 else mini(2,n+1)
	opt["Shadow range"]=n
	opt.Fog=mini(2,n) if forward else 0
	opt.SSR=n if forward else 0
	opt.Probes=mini(2,n)
	opt["View range"]=mini(4,n+1) if p!=5 else 0
	opt.Traffic=mini(2,n)
	opt.Animation=int(n>0)
	for a in ["Contact","Shafts","Planar","SSAO","Detail","Bloom","Motion blur","Focus blur","Aberration","Particles","Refraction"]: opt[a]=int(n>0)
	for a in ["Soft shadows","Hero lights","SSIL","Grain","Flares"]: opt[a]=int(n>=3)
	opt.GI=int(n==4 and forward)
func apply():
	var vp=get_viewport()
	var env=game.env
	var sun=game.sun
	var city=game.get_node("City")
	if not game.auto_quality:
		game.tier=[0,1,1,2,2,0][opt.Preset]
		var metal=RenderingServer.get_current_rendering_driver_name()=="metal"
		vp.scaling_3d_mode=([0,3,4] if metal else [0,1,2])[opt.Upscaler]
		vp.scaling_3d_scale=choices.Resolution[opt.Resolution]*.01
		if not compatibility: vp.screen_space_aa=int(opt.AA==1)
		vp.msaa_3d=int(choices.AA[opt.AA]=="MSAA 2x")
		vp.use_taa=opt.AA==3
		DisplayServer.window_set_vsync_mode(opt.VSync)
		if "HDR" in opt: get_window().hdr_output_requested=bool(opt.HDR)
		Engine.max_fps=choices["FPS limit"][opt["FPS limit"]] if opt["FPS limit"] else 0
		sun.shadow_enabled=opt.Shadows>0
		if forward: RenderingServer.directional_soft_shadow_filter_set_quality([0,1,4][opt.Shadows])
		sun.directional_shadow_max_distance=choices["Shadow range"][opt["Shadow range"]]
		sun.light_angular_distance=.55 if opt["Soft shadows"] else 0.
		sun.shadow_contact_shadows_allow=forward and bool(opt.Contact)
		env.volumetric_fog_enabled=forward and opt.Fog>0
		if forward: RenderingServer.environment_set_volumetric_fog_volume_size(64 if opt.Fog==2 else 36,64 if opt.Fog==2 else 36)
		env.ssr_enabled=forward and opt.SSR>0
		if opt.SSR: env.ssr_max_steps=choices.SSR[opt.SSR]
		if forward: RenderingServer.environment_set_ssr_half_size(opt.SSR<3)
		env.ssao_enabled=forward and opt.SSAO>0
		env.ssil_enabled=forward and opt.SSIL>0
		env.sdfgi_enabled=forward and opt.GI>0
		env.glow_enabled=bool(opt.Bloom)
		var i=0
		for node in city.get_children():
			if node.has_meta("lod"):
				var lod=node.get_meta("lod")
				node.visible=opt.Preset!=5 or lod==2
				node.visibility_range_begin=0 if opt.Preset==5 else [0,161,340][lod]
			if node is ReflectionProbe:
				node.visible=opt.Probes==2 or (opt.Probes==1 and i%3==0)
				i+=1
			if node is SpotLight3D:
				node.shadow_enabled=bool(opt["Hero lights"])
				node.light_volumetric_fog_energy=2.8*opt.Shafts
			if node is MultiMeshInstance3D and node.has_meta("traffic"):
				node.multimesh.visible_instance_count=roundi(node.multimesh.instance_count*[.25,.65,1.][opt.Traffic])
	cam.far=choices["View range"][opt["View range"]]
	cam.attributes.auto_exposure_enabled=forward and opt["Auto exposure"]>0
	env.adjustment_saturation=[1.,.91,1.12,.08][opt.Grade]
	env.adjustment_color_correction.gradient.colors=PackedColorArray([Color(["000712","05132d","1b060a","020307"][opt.Grade]),Color(["ffefdf","dafaff","ffdaab","ffffff"][opt.Grade])])
	for a in ["Master","Engine","SFX","Music"]:
		var bus=AudioServer.get_bus_index(a)
		if bus>=0 and a!="Music": AudioServer.set_bus_volume_db(bus,{"Master":0,"SFX":-3,"Engine":-7}[a]+linear_to_db(maxf(.00001,opt[a]*.1)))
	if not r._demo and not testing:
		r.profile.level=opt.Difficulty+1
		if page in ["Title","Driving",""]: r.bonnet=bool(opt.Cockpit)
		if page=="Driving": r._save_profile()
	hud.modulate=Color("9cdfff") if opt["Safe colours"] else Color.WHITE
	for a in ["Grain","Flares"]: game.blur.set_shader_parameter(a.to_lower(),float(opt[a]))
	city.glass_deck.set_shader_parameter("refract_strength",float(opt.Refraction))
	city.road_material.set_shader_parameter("line_hint",float(opt["Racing line"]))
	city.road_material.set_shader_parameter("weather",float(opt.Weather))
	city.road_material.set_shader_parameter("detail",float(opt.Detail))
	for key in ["glass","stone","carbon","dark","alloy"]:
		city.mats[key].set_shader_parameter("relief",float(opt.Detail))
func enter_camera(a):
	bookmark=[cam.transform,cam.fov,r.distance,r.player.transform,r.bonnet]
	r.bonnet=false
	r.player._vehicle.visible=true
	for cabin in cam.get_children(): cabin.visible=false
	play=0.
	clean=false
	open(a)
func restore():
	cam.transform=bookmark[0]
	cam.fov=bookmark[1]
	r.distance=bookmark[2]
	r.player.transform=bookmark[3]
	r.bonnet=bookmark[4]
	cam.attributes.dof_blur_amount=.07
	exposure=1.
	focus=0.
	r._update_camera(0.)
func shoot():
	var was=clean
	clean=true
	queue_redraw()
	await RenderingServer.frame_post_draw
	game.snapshot("user://strata-%s.png"%Time.get_unix_time_from_system())
	clean=was
func camera_ui():
	if clean: return
	tile("Back",inset,32,166,86)
	if page=="Replay": return
	for i in 7: tile(["F−","F+","EV−","EV+","DoF","Hide","PNG"][i],w-inset-940+136*i,32,128,86)
	text("PHOTO    /    %d°    ×%.2f    DOF %.2f"%[cam.fov,exposure,focus],inset,165)
	if pad.touch:
		for i in 4: tile(["Left","Right","Forward","Reverse"][i],inset+172*i,740,164,110)
		for i in 2: tile(["Up","Down"][i],w-inset-344+172*i,740,164,110)
func _process(dt):
	frame_ms=lerpf(frame_ms,dt*1000.,.08)
	if game.warming: return
	if page=="Results" and not r.finished: open("")
	queue_redraw()
	if page=="" and r.finished and r.result_time>.65: open("Results")
	if page=="Garage": cam.attributes.dof_blur_far_enabled=false
	if page=="Photo":
		var keys=pad.fingers.values()
		var move=Vector3(pad.steer(),float(Input.is_key_pressed(KEY_E) or "Up" in keys)-float(Input.is_key_pressed(KEY_Q) or "Down" in keys),float(Input.is_key_pressed(KEY_S) or "Reverse" in keys)-float(Input.is_key_pressed(KEY_W) or "Forward" in keys))
		if not Input.get_connected_joypads().is_empty():
			move.z+=Input.get_joy_axis(0,JOY_AXIS_LEFT_Y)
			move.y+=Input.get_joy_axis(0,JOY_AXIS_TRIGGER_RIGHT)-Input.get_joy_axis(0,JOY_AXIS_TRIGGER_LEFT)
			cam.rotate_y(-Input.get_joy_axis(0,JOY_AXIS_RIGHT_X)*dt)
			cam.rotate_object_local(Vector3.RIGHT,-Input.get_joy_axis(0,JOY_AXIS_RIGHT_Y)*dt)
		cam.translate_object_local(move*dt*12.)
		cam.rotate_y((float(Input.is_key_pressed(KEY_LEFT))-float(Input.is_key_pressed(KEY_RIGHT)))*dt)
		cam.rotate_object_local(Vector3.RIGHT,(float(Input.is_key_pressed(KEY_UP))-float(Input.is_key_pressed(KEY_DOWN)))*dt)
		game.env.tonemap_exposure*=exposure
		cam.attributes.dof_blur_far_enabled=focus>.01
		cam.attributes.dof_blur_amount=focus
	elif page=="Replay":
		play+=dt*10.
		if int(play)+1>=r.film.size(): back(); return
		var a=r.film[int(play)]
		var b=r.film[int(play)+1]
		r.distance=lerpf(a[0],b[0],fmod(play,1.))
		for j in 6:
			var car=r.player if j==0 else r.opponents[j-1]
			car.transform=a[j+1].interpolate_with(b[j+1],fmod(play,1.))
		var pose=r.player.transform
		cam.position=pose*[Vector3(4,4,7),Vector3(-3,3,-8),Vector3(0,12,3)][int(play/42.)%3]
		cam.look_at(pose.origin,pose.basis.y)
		cam.fov=54
		cam.attributes.dof_blur_far_enabled=false
	if testing: test_ui()
	if playback_test and r.finished:
		frame+=1
		if frame==26:
			assert(page=="Results")
			game.snapshot("res://captures/results.png")
		if frame==28: tap(Vector2(w*.5+385,680),1)
		if frame==30: tap(Vector2.ZERO,1,false)
		if frame==64:
			assert(page=="Replay" and r.distance>0 and r.distance<13000)
			game.snapshot("res://captures/replay.png")
		if frame==66:
			back()
			assert(page=="Results")
			r.offer=true
		if frame==69: tap(Vector2(w*.5+385,795),1)
		if frame==72:
			assert(not r.offer and r.level==2)
			tap(Vector2(w*.5-120,682),2)
		if frame==74:
			assert(r.earned==0)
			playback_test=false
			await r.sound.shutdown()
			get_tree().quit()
func tap(pos,id,down=true):
	var e=InputEventScreenTouch.new()
	e.position=get_viewport().get_final_transform()*(pos*k)
	e.index=id
	e.pressed=down
	Input.parse_input_event(e)
func test_ui():
	frame+=1
	match frame:
		30: game.snapshot("res://captures/title.png")
		32: tap(Vector2(300,690),0)
		36: tap(Vector2(300,348),0)
		42:
			assert(page=="Display")
			game.snapshot("res://captures/settings.png")
		45: open("Title"); activate("Race")
		50: tap(Vector2(100,600),1); tap(Vector2(w-90,600),2)
		56:
			assert(pad.steer()<-.9 and pad.gas()>.9)
			game.snapshot("res://captures/touch.png")
			tap(Vector2.ZERO,1,false); tap(Vector2.ZERO,2,false)
		60: open("Pause"); activate("Photo")
		66: game.snapshot("res://captures/photo.png")
		69:
			back()
			open("Title")
			activate("Time Trial")
			assert(r.trial and not r.opponents[0].visible)
		70:
			open("Pause")
			activate("Settings")
			activate("Driving")
		73: tap(Vector2(550,248),0)
		75:
			assert(opt["Auto accelerate"]==1)
			tap(Vector2.ZERO,0,false)
			open("Title")
			activate("Garage")
		78: tap(Vector2(310,340),0)
		81:
			assert(page=="Garage" and r.selection==2)
			game.snapshot("res://captures/garage.png")
			back()
			open("Pause")
		84: tap(Vector2(300,242),1)
		87:
			assert(page=="")
			tap(Vector2.ZERO,1,false)
			var event=InputEventJoypadButton.new()
			event.button_index=JOY_BUTTON_START
			event.pressed=true
			Input.parse_input_event(event)
		90:
			assert(not pad.touch and page=="Pause")
			set_process(false)
			await r.sound.shutdown()
			get_tree().quit()
