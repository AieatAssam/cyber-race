extends Control
var game
var hud
var r
var pad
var page=""
var selected_stage: String
var loading := false
var advance_in := 0.
var studio
var parent_page="Title"
var index=0
var hits=[]
var config=ConfigFile.new()
var opt={}
var choices={}
var binding=""
var pages={
	"Title":["Race","Location","Campaign","Flux Tour","Time Trial","Career","Garage","Settings","Photo"],
	"Pause":["Resume","Restart","Camera","Settings","Photo","Title"],
	"Settings":["Driving","Units","Display","Lighting","Surfaces","Lens","World","Accessibility","Audio","Keys","Credits","Back"],
	"Credits":["Back"],
	"Driving":["Auto accelerate","Steering","Sensitivity","Left handed","Size","Opacity","Customise layout","Steering Assist","Auto brake","Racing line","Difficulty","Cockpit","Back"],
	"Accessibility":["Reduced motion","Reduced flash","Safe colours","Subtitles","Back"],
	"Audio":["Race intro","Copilot","Master","Music","Engine","SFX","Back"],
	"Garage":["Chassis","Livery","Aero test","Buy / equip","Back"],
	"Career":["Location","Start course","Back"],
	"Display":["Preset","Resolution","Upscaler","AA","MSAA","Temporal","Sharpening","Anisotropy","VSync","FPS limit","FOV","Frame stats","Back"],
	"Lighting":["Shadows","Shadow range","Soft shadows","Contact","Hero lights","Fog","Shafts","GI","Back"],
	"Surfaces":["SSR","Probes","Planar","Refraction","SSAO","SSIL","Detail","Back"],
	"Lens":["Bloom","Motion blur","Focus blur","Flares","Grain","Aberration","Grade","Auto exposure","Back"],
	"World":["Weather","Particles","View range","Traffic","Animation","Back"]}
# What the player reads, where the setting's own name is engine shorthand.
const NAMES={"Race intro":"Race announcer","Title":"Main menu","Photo":"Photo mode","Master":"Overall volume","SFX":"Sound effects","Keys":"Keyboard controls","Size":"Button size","Opacity":"Button opacity","Sensitivity":"Steering sensitivity","Cockpit":"Start in cockpit view","Steering Assist":"Steering assist","Preset":"Quality preset","Resolution":"Render resolution","AA":"Edge smoothing","MSAA":"Extra edge smoothing (MSAA)","Temporal":"Temporal smoothing (TAA)","Anisotropy":"Texture sharpness","FOV":"Field of view","Frame stats":"Show frame rate","Contact":"Contact shadows","Hero lights":"Spotlight shadows","Shafts":"Light shafts","GI":"Bounced light (GI)","SSR":"Screen reflections (SSR)","Probes":"Scenery reflections","Planar":"Mirror reflections","Refraction":"Heat haze and glass","SSAO":"Corner shading (SSAO)","SSIL":"Close-up bounced light (SSIL)","Detail":"Road detail","Grain":"Film grain","Aberration":"Colour fringing","Grade":"Colour grade","Flares":"Lens flares","Focus blur":"Depth of field","View range":"View distance","Safe colours":"Single-colour HUD","Subtitles":"City landmark names","Hop":"Jump"}
const HELP={"Race":"One race against five rivals at the chosen location.","Location":"Choose where to race.","Campaign":"Six races in a row, one at each location. Your total time counts.","Flux Tour":"Six races on alternate routes built around big jumps.","Time Trial":"No rivals. Beat the target times and race your own ghost.","Career":"Five courses at each location. Earn stars to unlock the next.","Garage":"Buy and fit cars and liveries.","Photo":"Fly the camera around and save a picture.","Units":"Show speed and distance in kilometres or miles.","Driving":"Steering, assists, difficulty and touch controls.","Display":"Quality preset, resolution and frame rate.","Lighting":"Shadows, fog and light.","Surfaces":"Reflections and road detail.","Lens":"Bloom, blur and other camera effects.","World":"Weather, traffic and view distance.","Credits":"Who and what made the game, and the licences it uses.","Accessibility":"Motion, flashing, colours and landmark names.","Audio":"Volumes, announcer and copilot.","Keys":"Change the driving keys.","Auto accelerate":"The car holds the throttle for you.","Steering Assist":"Light follows most of each bend. Full follows it all and keeps you off the walls.","Auto brake":"Brakes for you when you run wide at speed.","Racing line":"Shows a guide line on the road.","Difficulty":"Rival level. Each level pays 10% more prize money.","Preset":"Sets every graphics option at once.","Resolution":"Lower is faster and softer.","Upscaler":"How a lower resolution is enlarged to fit the screen.","VSync":"Stops tearing by matching the screen's refresh rate.","FPS limit":"A lower limit saves battery and heat.","Planar":"Exact reflections on wet road and glass. Lowers the frame rate.","SSR":"Reflections of what is on screen.","GI":"Light that bounces off surfaces.","Reduced motion":"Less camera shake, tilt and zoom.","Reduced flash":"Softens lightning and bright flashes.","Safe colours":"Tints the whole HUD blue instead of red, green and yellow.","Subtitles":"Names each Strata City landmark as you near it.","Weather":"Rain or a dry road in Strata City and on the Drowned Coast.","Copilot":"The voice that warns of bends, pads and jumps.","Race intro":"The spoken introduction before the start."}
const SAVE="user://display.cfg"
# Every option a quality preset sets, and so what a device's starting graphics cover.
const TUNED=["Preset","Resolution","Upscaler","AA","MSAA","Temporal","Sharpening","Anisotropy","Shadows","Shadow range","Fog","SSR","Probes","View range","Traffic","Animation","Detail","Bloom","Particles","Planar","Motion blur","Focus blur","Aberration","Refraction","Shafts","Flares","SSAO","Contact","Soft shadows","SSIL","GI","Hero lights","Grain"]
# Try an iPhone or iPad's starting graphics on a Mac: --gpu="Apple A17 Pro GPU" --ram=8 --screen=2556x1179
var gpu=argument("--gpu=",RenderingServer.get_video_adapter_name())
var apple_device=OS.get_name()=="iOS" or gpu!=RenderingServer.get_video_adapter_name()
var starting={} # the graphics this device starts with, kept beside the saved options
const CYAN=Color("4ff5fc")
const INK=Color("050e20ed")
var mobile=OS.has_feature("mobile") or (OS.has_feature("web") and DisplayServer.is_touchscreen_available()) or OS.has_feature("web_android") or OS.has_feature("web_ios")
var screen_dpi=DisplayServer.screen_get_dpi() # once: iOS logs the model name on every call for a device it has no DPI for
var playback_test="--playback-test" in OS.get_cmdline_user_args() and "--demo" in OS.get_cmdline_user_args()
var testing="--ui-test" in OS.get_cmdline_user_args()
var frame=0
# Phone screens are under 4 inches tall: menu rows grow to a 44 pt touch target.
var phone="--phone" in OS.get_cmdline_user_args() or (mobile and DisplayServer.screen_get_size().y<4*screen_dpi)
var step=91.
var shown=0. # menu fade-in, 0 to 1
var reveal=0. # seconds the results card has been up, after the lap of honour
var skipped=false
var saved=0.
var stick_wait=0.
const HONOUR=1.8
func revealed() -> bool:
	return r.result_time>=HONOUR or skipped or playback_test
func blip(id,pitch=1.,gain=.3):
	if r.sound: r.sound.ui(id,pitch,gain)
func _joy(_id,connected):
	if connected: return
	if pad.gamepad and page=="" and not r._demo and not r.finished: open("Pause")
	if Input.get_connected_joypads().is_empty(): pad.gamepad=false
func _ready():
	process_mode=PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter=MOUSE_FILTER_IGNORE
	r=game.race
	selected_stage=game.stage
	pad=r.controls
	pad.options=opt
	pages.Keys=pad.keys.keys()+["Back"]
	Input.joy_connection_changed.connect(_joy)
	setup()
func start():
	if game.auto_quality: preset([0,2,3][game.tier])
	if not r._demo and not Engine.has_meta("quick_start"): open("Title")
	Engine.remove_meta("quick_start")
	if testing: open("Title")
	apply()
	# Leaving the app while the race loads opens the pause menu; the countdown then waits behind it.
	if page in ["","Pause"]: r.begin_countdown()
func open(next):
	if next=="Title":
		game.tour_index=-1
		advance_in=0.
	if next=="Results" and page=="" and has_next_leg():
		advance_in=10.
	if page!=next: shown=float(testing) # a fade would leave the test's captured pages half drawn
	stick_wait=INF # a stick held into a page must return to centre before it navigates
	page=next
	scroll=0.
	limit=0.
	velocity=0.
	pointer=-1
	index=0
	pad.reset()
	r._set_paused(page!="" and page!="Results")
	hud.visible=page in ["","Results"]
	if page in ["Title","Pause","Results"]: parent_page=page
	if page=="Photo": r.player.visible=true
	if page=="Garage":
		studio=preload("res://showroom.gd").new()
		add_child(studio)
		preview()
	queue_redraw()

func preview():
	if studio: studio.preview(r)

func back():
	if page not in ["","Title","Results"]: blip("tick",.75,.25)
	if page=="Customise layout": save(); open("Driving"); return
	if page=="Garage":
		studio.queue_free()
		studio=null
		r.player.set_body(r.active_body_data())
		r.player.display_finish(Color(r.LIVERY[int(r.profile.active)]),r.trail_color)
		r.player.animate_aero(r.player.aero_frame,1.,r.trail_color,opt,r.damage_zones,r.elapsed)
	if page in ["Photo","Replay"]:
		restore()
		open(parent_page)
	elif page in ["Pause",""]: open("Pause" if page=="" else "")
	elif page in ["Settings","Garage","Career"]: open(parent_page)
	elif page not in ["Title","Results"]: open("Settings")
func has_next_leg() -> bool:
	return game.tour_index>=0 and game.tour_index+1<game.TOUR.size()

func rows():
	# The offers come last, so taking one never moves the buttons before it.
	if page=="Results":
		return (["Next race"] if has_next_leg() else [])+["Retry","Garage","Replay","Title"]+(["Bank"] if r.earned>0 else [])+(["Raise"] if r.offer else [])
	return pages.get(page,[])
static func argument(name,fallback):
	for a in OS.get_cmdline_user_args():
		if a.begins_with(name): return a.get_slice("=",1)
	return fallback
func save():
	if starting: config.set_value("game","starting graphics",starting)
	config.set_value("touch","layout",pad.custom)
	config.set_value("game","stage",selected_stage)
	for key in opt: config.set_value("options",key,opt[key])
	for key in pad.keys: config.set_value("keys",key,pad.keys[key])
	if not testing and not r._demo: config.save(SAVE)
func activate(a,d=1):
	if loading: return
	if page=="Results": advance_in=0.
	if page!="" and a not in ["Back","Done"] and a not in SLIDERS: blip("tier",1.,.22)
	if a in choices:
		opt[a]=posmod(opt[a]+d,choices[a].size())
		if page in ["Display","Lighting","Surfaces","Lens","World"]: game.auto_quality=false
		if a=="Preset": preset(opt[a])
		if a=="Upscaler" and opt.Upscaler==2: opt.Temporal=1
		if a=="Temporal" and not opt.Temporal and opt.Upscaler==2: opt.Upscaler=0
		apply()
		save()
	elif a in pad.keys: binding=a
	elif a in pages: open(a)
	else:
		match a:
			"Customise layout":
				selected="Brake" if opt["Auto accelerate"] else "Gas"
				open(a)
			"Done","Back": back()
			"Reset layout": pad.custom.clear()
			"Smaller","Larger": pad.adjust(selected,Vector2.ZERO,.1 if a=="Larger" else -.1)
			"Resume": open("")
			"Campaign","Flux Tour":
				var route=game.track.FLUX_SEED if a=="Flux Tour" else 2062
				game.tour_index=0
				game.tour_time=0.
				game.tour_points=0
				selected_stage=game.TOUR[0]
				if game.track.stage!=selected_stage or game.seed_value!=route:
					game.seed_value=route
					await launch(false)
				else:
					activate("Race")
			"Next race":
				if not has_next_leg() or not r.finished: return
				game.tour_time+=r.elapsed
				game.tour_points+=r.score
				game.tour_index+=1
				selected_stage=game.TOUR[game.tour_index]
				await launch(false)
			"Race","Time Trial","Retry","Restart","Start course":
				if a=="Start course":
					game.seed_value=stages[stage()]
					await launch(false)
					return
				if a in ["Race","Time Trial"] and page=="Title" and game.tour_index<0:
					game.seed_value=2062 # not the Career or Flux course raced last
				if a in ["Race","Time Trial"] and (selected_stage!=game.track.stage or game.seed_value!=game.track.course_seed):
					await launch(a=="Time Trial")
					return
				if a in ["Race","Time Trial"]: r.trial=a=="Time Trial"
				r.retry=a in ["Retry","Restart"]
				r._reset_race()
				r.begin_countdown()
				for car in r.opponents: car.visible=not r.trial
				open("")
			"Camera": r.bonnet=not r.bonnet
			"Location":
				selected_stage=game.STAGES[posmod(game.STAGES.find(selected_stage)+d,game.STAGES.size())]
				save()
				queue_redraw()
			"Chassis": r.cycle_body(d); preview()
			"Livery": r.cycle_livery(d); preview()
			"Aero test": studio.toggle_test()
			"Paint swatch":
				r.cycle_livery(d-r.selection)
				index=rows().find("Livery")
				preview()
			"Buy / equip": r.buy_or_equip_garage()
			"Quit":
				await r.sound.shutdown()
				get_tree().quit()
			"Raise": r.raise_level(); opt.Difficulty=r.level-1; index=0
			"Bank": r.collect(); index=0
			"Photo","Replay": enter_camera(a)
			"Hide": clean=not clean
			"PNG": shoot()
			"F−","F+": cam.fov=clampf(cam.fov+(-5 if a=="F−" else 5),25,110)
			"EV−","EV+": exposure=clampf(exposure+(-.15 if a=="EV−" else .15),.25,3.)
			"DoF": focus=fposmod(focus+.15,.6)
func launch(time_trial: bool):
	loading=true
	queue_redraw()
	await r.sound.shutdown()
	game.stage=selected_stage
	Engine.set_meta("quick_start",true)
	Engine.set_meta("quick_trial",time_trial)
	get_tree().reload_current_scene()

const stages=[2062,101,1551,819,247]
func stage():
	for i in stages.size():
		if r.profile.runs.get(r._stage_key("13km",selected_stage)%stages[i],{}).get("stars",0)<2: return i
	return stages.size()-1
var art=preload("res://touch_art.gd").new()
var area=Rect2(0,0,1600,900)
var selected="Gas"
var pointer=-1
var origin=Vector2.ZERO
var last=Vector2.ZERO
var pending=[]
var moving=false
var scroll=0.
var limit=0.
var velocity=0.
var last_time=0
const SLIDERS=["Size","Opacity","Sensitivity","Master","Music","Engine","SFX","FOV","Shadow range","View range","Resolution"]
func _notification(what):
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_WM_WINDOW_FOCUS_OUT,NOTIFICATION_APPLICATION_PAUSED] and pad:
		pad.reset()
		pointer=-1
		if page=="" and not r._demo: open("Pause")

func slider(p):
	var a=pending[1]
	var rect=pending[0]
	var value=roundi(clampf((p.x-rect.position.x)/rect.size.x,0,1)*(choices[a].size()-1))
	if opt[a]!=value: activate(a,value-opt[a])

func menu_input(id,pos,down,up):
	var p=pos/k
	if down:
		if pointer!=-1: return
		pointer=id
		origin=p
		last=p
		last_time=Time.get_ticks_msec()
		moving=false
		velocity=0.
		pending=[]
		for h in hits:
			if h[0].has_point(pos):
				pending=h
				break
		if page=="Customise layout" and not pending:
			var a=pad.hit(p,true)
			if a: selected=a; moving=true
		if pending and pending[1] in SLIDERS: slider(pos)
	elif id==pointer:
		if up:
			pointer=-1
			if pending and not moving and pending[1] not in SLIDERS and pending[0].has_point(pos):
				Input.vibrate_handheld(14)
				activate(pending[1],pending[2])
			return
		if pending and pending[1] in SLIDERS: slider(pos)
		elif page=="Garage" and not pending:
			studio.drag(p-last)
		elif page=="Customise layout":
			if moving: pad.adjust(selected,p-last)
		elif limit>0 and origin.distance_to(p)>10:
			moving=true
			scroll=clampf(scroll+last.y-p.y,0,limit)
			var now=Time.get_ticks_msec()
			velocity=clampf((last.y-p.y)*1000./maxi(8,now-last_time),-1900,1900)
			last_time=now
		last=p

func _input(e):
	if game.warming or loading: return
	# A press during the lap of honour only brings the results up.
	if page=="Results" and not revealed() and (e is InputEventKey or e is InputEventJoypadButton or e is InputEventMouseButton or e is InputEventScreenTouch) and e.pressed:
		# Keys still held from the race repeat; only a fresh press skips.
		if not e.is_echo(): skipped=true
		get_viewport().set_input_as_handled()
		return
	if page=="Results" and (e is InputEventKey or e is InputEventJoypadButton or e is InputEventMouseButton or e is InputEventScreenTouch) and e.pressed and not e.is_echo():
		advance_in=0.
	if e is InputEventScreenTouch or e is InputEventScreenDrag:
		pad.touch=true
		pad.gamepad=false
		if e is InputEventScreenTouch and e.canceled:
			pad.drive(e.index,e.position/k,false,true)
			if pointer==e.index: pointer=-1
			return
		if clean and page=="Photo" and e is InputEventScreenTouch and e.pressed: clean=false; return
		if binding!="":
			if e is InputEventScreenTouch and e.pressed: binding=""
			return
		var down=e is InputEventScreenTouch and e.pressed
		var up=e is InputEventScreenTouch and (not e.pressed or e.canceled)
		if page=="":
			var action=pad.drive(e.index,e.position/k,down,up)
			if action in ["Pause","Camera"]: activate(action)
			return
		if page!="Photo":
			menu_input(e.index,e.position,down,up)
			return
		if e is InputEventScreenTouch and not e.pressed:
			pad.fingers.erase(e.index)
			return
		if e is InputEventScreenDrag and page=="Photo" and not pad.fingers.has(e.index):
			cam.rotate_y(-e.relative.x*.004)
			cam.rotate_object_local(Vector3.RIGHT,-e.relative.y*.004)
			return
		pad.fingers.erase(e.index)
		for h in hits:
			if h[0].has_point(e.position):
				if h[1] in pad.keys or h[1] in ["Up","Down","Forward","Reverse"]:
					pad.fingers[e.index]=h[1]
				elif e is InputEventScreenTouch: activate(h[1],h[2])
				if e is InputEventScreenTouch: Input.vibrate_handheld(18)
				break
		return
	if page and e is InputEventMouseButton:
		if e.button_index==1: menu_input(-2,e.position,e.pressed,not e.pressed)
		elif e.pressed and e.button_index in [4,5]: velocity=0.; scroll=clampf(scroll+(91 if e.button_index==5 else -91),0,limit)
	if e is InputEventMouseMotion and pointer==-2: menu_input(-2,e.position,false,false)
	elif e is InputEventMouseMotion and page and e.relative!=Vector2.ZERO:
		for h in hits:
			if h[0].has_point(e.position) and h[1] in rows(): index=rows().find(h[1])
	if e is InputEventJoypadMotion and absf(e.axis_value)>.35 and (pad.touch or not pad.gamepad):
		pad.touch=false
		pad.gamepad=true
		pad.reset()
	if not (e is InputEventKey or e is InputEventJoypadButton) or not e.pressed or e.is_echo(): return
	pad.touch=false
	pad.gamepad=e is InputEventJoypadButton
	pad.reset()
	if binding!="" and pad.gamepad:
		binding=""
		get_viewport().set_input_as_handled()
		return
	if page=="Photo" and e is InputEventJoypadButton:
		var map={JOY_BUTTON_A:"PNG",JOY_BUTTON_X:"Hide",JOY_BUTTON_Y:"DoF",JOY_BUTTON_RIGHT_SHOULDER:"F+",JOY_BUTTON_LEFT_SHOULDER:"F−",JOY_BUTTON_DPAD_LEFT:"EV−",JOY_BUTTON_DPAD_RIGHT:"EV+"}
		if map.has(e.button_index):
			activate(map[e.button_index])
			get_viewport().set_input_as_handled()
			return
	var key=e.keycode if e is InputEventKey else {JOY_BUTTON_START:KEY_ESCAPE,JOY_BUTTON_A:KEY_ENTER,JOY_BUTTON_B:KEY_ESCAPE,JOY_BUTTON_DPAD_UP:KEY_UP,JOY_BUTTON_DPAD_DOWN:KEY_DOWN,JOY_BUTTON_DPAD_LEFT:KEY_LEFT,JOY_BUTTON_DPAD_RIGHT:KEY_RIGHT,JOY_BUTTON_Y:KEY_C,JOY_BUTTON_BACK:KEY_R,JOY_BUTTON_LEFT_SHOULDER:KEY_T}.get(e.button_index,0)
	if page=="Results" and pad.gamepad:
		key={JOY_BUTTON_X:KEY_B,JOY_BUTTON_Y:KEY_Y}.get(e.button_index,key)
	if not mobile and e is InputEventKey and (key == KEY_F11 or (key == KEY_ENTER and e.alt_pressed)):
		if "Display mode" in opt:
			opt["Display mode"] = 0 if opt["Display mode"] > 0 else 1
			game.auto_quality = false
			apply()
			save()
			get_viewport().set_input_as_handled()
			return
	if binding!="":
		if key and key not in [KEY_ESCAPE,KEY_R,KEY_M,KEY_C,KEY_V,KEY_TAB,KEY_Q,KEY_F11,KEY_T]:
			var other=pad.keys.find_key(key)
			if other!=null: pad.keys[other]=pad.keys[binding]
			pad.keys[binding]=key
			save()
		binding=""
	elif page=="":
		if key==KEY_ESCAPE:
			open("Pause")
			blip("tick",.75,.3)
		elif key in [KEY_C,KEY_V,KEY_TAB]: activate("Camera")
		elif key==KEY_R: activate("Restart")
		elif key==KEY_T:
			activate("Steering Assist")
			hud.assist_toast=1.8
		else: return
	elif key==KEY_ESCAPE: back()
	elif page=="Photo":
		if key in [KEY_H,KEY_P,KEY_MINUS,KEY_EQUAL,KEY_BRACKETLEFT,KEY_BRACKETRIGHT,KEY_F]:
			activate({KEY_H:"Hide",KEY_P:"PNG",KEY_MINUS:"F−",KEY_EQUAL:"F+",KEY_BRACKETLEFT:"EV−",KEY_BRACKETRIGHT:"EV+",KEY_F:"DoF"}[key])
	elif page=="Replay": back()
	elif page=="Results" and key in [KEY_B,KEY_Y]:
		var offer="Bank" if key==KEY_B else "Raise"
		if offer in rows(): activate(offer)
	elif page=="Results" and key==KEY_R: activate("Retry")
	elif page=="Results" and key in [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN]:
		var last_tile=rows().size()-1
		if key in [KEY_LEFT,KEY_RIGHT]: index=posmod(index+(1 if key==KEY_RIGHT else -1),last_tile+1)
		elif key==KEY_UP: index-=4 if index>3 else 0
		elif index<4 and last_tile>3: index=mini(index+4,last_tile)
		blip("tick",1.6,.15)
	elif rows():
		index=mini(index,rows().size()-1)
		var cols=2 if phone and page in ["Title","Pause","Garage"] else 1
		# Sideways only adjusts a value: a nudge of the stick must not start a race.
		var adjusts: bool=rows()[index] in choices or rows()[index] in ["Location","Camera","Chassis","Livery"]
		if key in [KEY_DOWN,KEY_UP] or (key in [KEY_LEFT,KEY_RIGHT] and cols==2 and not adjusts):
			index=posmod(index+{KEY_UP:-cols,KEY_DOWN:cols,KEY_LEFT:-1,KEY_RIGHT:1}[key],rows().size())
			scroll=clampf(floori(index/float(cols))*step-step*3,0,limit)
			velocity=0.
			blip("tick",1.6,.15)
		elif key in [KEY_LEFT,KEY_RIGHT,KEY_ENTER,KEY_SPACE]:
			if adjusts or key in [KEY_ENTER,KEY_SPACE]:
				activate(rows()[index],-1 if key==KEY_LEFT else 1)
	get_viewport().set_input_as_handled()
var k=1.
var w=1600.
var frame_ms=0.
var inset=0.
func text(s,x,y,px=26,color=Color.WHITE):
	draw_string(ThemeDB.fallback_font,Vector2(x,y),str(s),HORIZONTAL_ALIGNMENT_LEFT,-1,px,color)
func card(target,rect,c,rad,border=Color("b6f7ff30")):
	var style=StyleBoxFlat.new()
	style.bg_color=c
	style.set_corner_radius_all(rad)
	style.corner_detail=12
	style.set_border_width_all(1)
	style.border_color=border
	target.draw_style_box(style,rect)

func tile(a,x,y,b,h,caption="",selected_row=false,d=1):
	var rect=Rect2(x,y,b,maxf(h,101.) if phone else h)
	h=rect.size.y
	hits.append([Rect2(rect.position*k,rect.size*k),a,d])
	var active=selected_row or a in pad.fingers.values()
	card(self,rect,CYAN if active else Color("112941df"),int(h*.42))
	draw_string(hud.body,Vector2(x,y+h*.5+9),a.to_upper() if caption=="" else caption,HORIZONTAL_ALIGNMENT_CENTER,b,24,INK if active else Color.WHITE)

func symbol(a,p,c):
	match a:
		"Race","Resume","Start course":
			draw_colored_polygon([p+Vector2(-9,-15),p+Vector2(15,0),p+Vector2(-9,15)],c)
		"Flux Tour":
			for offset in [-6,6]:
				draw_arc(p+Vector2(offset,7),12,PI,TAU,18,c,3,true)
		"Campaign":
			draw_circle(p,9,c,false,3,true)
			for i in 8:
				var v=Vector2.UP.rotated(i*PI/4)
				draw_line(p+v*13,p+v*18,c,3,true)
		"Career":
			for i in 3:
				var q=p+Vector2(-12+12*i,15)
				draw_line(q,q-Vector2(0,[18,32,12][i]),c,8,true)
		"Time Trial","Restart":
			draw_circle(p,15,c,false,3,true)
			draw_polyline([p+Vector2.UP*10,p,p+Vector2(8,4)],c,3,true)
		"Settings","Driving","Display","Lighting","Audio","Accessibility","World","Surfaces","Lens","Keys","Credits":
			for j in 3:
				var q=p+Vector2(0,(j-1)*11)
				draw_line(q-Vector2(16,0),q+Vector2(16,0),c,2,true)
				draw_circle(q+Vector2(7 if j==1 else -7,0),4,c,true,-1,true)
		"Garage":
			draw_polyline([p+Vector2(-17,12),p+Vector2(-17,-3),p+Vector2(-10,-13),p+Vector2(10,-13),p+Vector2(17,-3),p+Vector2(17,12)],c,3,true)
			for y in [-2,8]: draw_line(p+Vector2(-17,y),p+Vector2(17,y),c,3,true)
		"Chassis":
			draw_polyline([p+Vector2(-16,7),p+Vector2(-10,-5),p+Vector2(9,-5),p+Vector2(16,4),p+Vector2(16,11),p+Vector2(-16,11),p+Vector2(-16,7)],c,2.8,true)
			draw_circle(p+Vector2(-9,11),4.5,c,false,2.5,true)
			draw_circle(p+Vector2(9,11),4.5,c,false,2.5,true)
		"Livery":
			draw_circle(p,12,c,false,2.8,true)
			draw_circle(p,5,c,true,-1,true)
		"Quit":
			draw_arc(p,12,-PI*0.32,PI*1.32,24,c,3,true)
			draw_line(p+Vector2(0,-15),p+Vector2(0,-2),c,3,true)
		"Photo","Camera":
			draw_polyline([p+Vector2(-18,12),p+Vector2(-18,-9),p+Vector2(0,-16),p+Vector2(18,-9),p+Vector2(18,12),p+Vector2(-18,12)],c,3,true)
			draw_circle(p,6,c,false,3,true)
		_:
			var dir=-1 if a in ["Back","Previous"] else 1
			for offset in [-7,6]:
				var q=p+Vector2(offset,0)
				draw_polyline([q+Vector2(-5*dir,-11),q+Vector2(5*dir,0),q+Vector2(-5*dir,11)],c,3,true)

func _draw():
	hits.clear()
	k=minf(size.y/900.,size.x/1380.)
	w=size.x/k
	var screen=Vector2(DisplayServer.screen_get_size())
	area=Rect2(Vector2.ZERO,size/k)
	var safe=DisplayServer.get_display_safe_area() if mobile else get_meta("safe",Rect2i())
	if safe.has_area():
		area=Rect2(Vector2(safe.position)*size/k/screen,Vector2(safe.size)*size/k/screen)
	inset=30.+maxf(area.position.x,w-area.end.x)
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE*k)
	if loading:
		draw_rect(area,INK)
		draw_string(hud.body,Vector2(0,area.get_center().y),"LOADING COURSE",HORIZONTAL_ALIGNMENT_CENTER,w,32,CYAN)
		return
	if page in ["","Customise layout"] and (pad.touch or page or not pad.layout):
		var dpi=screen_dpi*5./screen.y if mobile else 1.
		pad.arrange(area,dpi)
		pad.mm=screen_dpi/25.4/k if mobile else 0.
		pad.edge=w
		if page:
			draw_rect(Rect2(Vector2.ZERO,size/k),Color("03132793"))
			var cx=area.get_center().x
			text("DRAG TO MOVE     /     "+selected.to_upper(),cx-192,area.position.y+65,25,CYAN)
			var y=area.position.y+94
			tile("Smaller",cx-351,y,99,82,"−")
			tile("Larger",cx-240,y,99,82,"+")
			tile("Reset layout",cx-122,y,223,82)
			tile("Done",cx+120,y,189,82,"",true)
		if pad.touch or page: art.paint(self,page!="")
	if page in ["","Customise layout"]:
		if opt.Subtitles and game.district and game.district.announcement!="": text(game.district.announcement.to_upper(),w*.5-96,240,25,CYAN)
		if opt["Frame stats"]: text("%d FPS   %.1f ms"%[Engine.get_frames_per_second(),frame_ms],inset+18,284,22)
		return
	if page=="Results":
		if not revealed(): return
		index=mini(index,rows().size()-1)
		for i in rows().size():
			var a=rows()[i]
			# The results card is drawn in the safe area (hud.results), so centre on it, not the screen:
			# a camera cutout on one side shifted the buttons off the card. Four tiles span its 1000-wide content.
			var c=area.get_center()
			tile(a,c.x-500+i%4*252.67,c.y+188+(106 if phone else 96)*floori(i/4.),242,83,{"Raise":"HARDER RIVALS","Retry":"RACE AGAIN","Title":"MAIN MENU","Bank":"COLLECT","Replay":"WATCH REPLAY"}.get(a,""),i==index)
		return
	if page in ["Photo","Replay"]:
		camera_ui()
		return
	draw_rect(Rect2(Vector2.ZERO,size/k),Color("01061540"))
	var x=inset+39
	var y0=area.get_center().y-416
	var cols=2 if phone and page in ["Title","Pause","Garage"] else 1
	var b=636 if (page in ["Title","Garage","Pause"] and cols==1) or page=="Career" else (720 if page=="Garage" else 780)
	if page=="Credits": b=minf(1120.,area.end.x-x-34.)
	if page=="Garage":
		draw_rect(Rect2(Vector2.ZERO,size/k),INK)
		var left=x+b+16.
		var window=Rect2(left,0,w-left,size.y/k)
		var pixels=window.size*k*get_viewport().get_final_transform().get_scale()
		var target=Vector2i(pixels*minf(1.,(1152. if mobile else 1800.)/pixels.x))
		if studio.size!=target: studio.size=target
		draw_texture_rect(studio.get_texture(),window,false)
		draw_string(hud.display,Vector2(left,y0+102),r.selected_body_data().name.to_upper(),HORIZONTAL_ALIGNMENT_CENTER,window.size.x,52,Color.WHITE)
		var counter="CHASSIS    %02d   /   %02d"%[r.body_selection+1,r.BODIES.size()]
		if studio.testing: counter=studio.phase
		draw_string(hud.body,Vector2(left,y0+146),counter,HORIZONTAL_ALIGNMENT_CENTER,window.size.x,20,CYAN)
		draw_string(hud.body,Vector2(left,y0+710),"RIGHT STICK TO ROTATE" if pad.gamepad else "‹    DRAG TO ROTATE    ›",HORIZONTAL_ALIGNMENT_CENTER,window.size.x,19,Color("b2daef"))
		var pitch=minf(70.,(area.end.x-left-34.)/r.LIVERY.size())
		var start=left+(area.end.x-left-pitch*r.LIVERY.size())*.5
		for j in r.LIVERY.size():
			var rect=Rect2(start+j*pitch,y0+730,pitch,101 if phone else 78)
			var pos=rect.get_center()
			var rad=pitch*.32
			draw_circle(pos,rad,Color(r.LIVERY[j]),true,-1,true)
			var chosen=j==r.selection
			draw_circle(pos,rad+4.,Color.WHITE if chosen else Color("ffffff36"),false,4 if chosen else 1.5,true)
			if j==int(r.profile.active):
				draw_line(pos+Vector2(-9,rad+12),pos+Vector2(9,rad+12),CYAN,3,true)
			hits.append([Rect2(rect.position*k,rect.size*k),"Paint swatch",j])
	var compact_menu: bool = page in ["Title","Pause"]
	var list=rows()
	# Keep the entire title menu, including desktop Quit, visible without scrolling.
	step=106. if phone else (minf(80.,648./list.size()) if compact_menu else (72. if page=="Garage" else 91.))
	var row_h=101. if phone else (step-8. if compact_menu or page=="Garage" else 80.)
	var lines=ceili(list.size()/float(cols))
	limit=maxf(0,lines*step-(648. if compact_menu else 637.))
	var card_h: float = 832. if limit>0 or page=="Credits" else (826. if page=="Garage" else 190.+step*lines+(130. if page=="Career" else 0.))
	card(self,Rect2(x-28,y0,b+56,card_h),Color("051329dc"),42)
	draw_texture_rect(preload("res://brand/strata.png"),Rect2(x+18,y0+27,435,63),false)
	var place_name: String=game.LOCATIONS[selected_stage]
	var title={"Title":place_name+"    ·    "+("8.1 MI" if pad.miles else "13 KM"),"Career":"COURSE %d OF %d    ·    2 STARS TO ADVANCE"%[stage()+1,stages.size()],"Garage":"%s   /   %s   /   BALANCE  %d CR"%[r.garage_item_name.to_upper(),"OWNED" if not r.garage_item_price else "%d CR"%r.garage_item_price,r.credits]}.get(page,NAMES.get(page,page).to_upper())
	text("PRESS A KEY" if binding else title,x+24,y0+139,23,CYAN)
	if limit:
		if page!="Title": tile("Back",x+b-156,y0+22,146,80,"‹   BACK")
		card(self,Rect2(x+b+10,y0+177+scroll/limit*478,4,124),CYAN,2)
	for i in list.size():
		var a=list[i]
		var y=y0+167+floori(i/float(cols))*step-scroll
		if y<y0+156 or y>y0+(731. if phone else 780.): continue
		var active=i==index
		var c=INK if active else Color.WHITE
		var rx=x+(i%cols)*(b/cols)
		var rect=Rect2(rx,y,b/cols-(8 if cols>1 else 0),row_h)
		if active: card(self,rect,CYAN,29)
		elif a=="Back" or floori(i/float(cols))%2==1: card(self,rect,Color("4f8abb22"),29,Color.TRANSPARENT)
		# Rows of values need no icon; a menu of destinations does.
		var plain: bool=page not in ["Title","Pause","Settings","Garage","Career"] and a!="Back"
		if not plain: symbol(a,Vector2(rx+43,y+row_h*.5),INK if active else CYAN)
		var tx: float=rx+(30 if plain else 84)
		var caption=NAMES.get(a,a)
		if a in ["Campaign","Flux Tour"]:
			var best=r.tour_best(game.track.FLUX_SEED if a=="Flux Tour" else 2062)
			if best>0.: caption=a+("  " if cols>1 else "    ·    Best  ")+hud.clock(best)
		if a=="Aero test" and studio.testing: caption="Stop aero test"
		if a=="Buy / equip":
			var kind_lbl: String = "Chassis" if r.garage_mode == 0 else "Livery"
			caption = (kind_lbl+" equipped") if r.garage_item_equipped else (("Equip "+kind_lbl) if not r.garage_item_price else (("Buy "+kind_lbl+" · %d CR"%r.garage_item_price) if r.garage_item_price<=r.credits else "Need %d CR"%(r.garage_item_price-r.credits)))
			# The two-column phone tile has no room for the long form.
			if cols==2: caption=caption.replace(" "+kind_lbl,"")
		# Two-column rows stack the value under the name.
		var stacked: bool=cols==2 and a in ["Chassis","Livery","Location","Camera"]
		draw_string(hud.body,Vector2(tx,y+row_h*.5+(-4 if stacked else 10)),caption,HORIZONTAL_ALIGNMENT_LEFT,rect.size.x-92,30 if cols==1 or page!="Garage" else 26,c)
		if a in ["Camera","Location"]:
			var value_text="‹  %s  ›"%place_name if a=="Location" else ("‹  COCKPIT  ›" if r.bonnet else "‹  CHASE  ›")
			# In the two-column phone menu the place is already in the card title.
			if cols==1: draw_string(hud.body,Vector2(x+b-39-360,y+row_h*.5+9),value_text,HORIZONTAL_ALIGNMENT_RIGHT,360,24,c)
			if cols==2: draw_string(hud.body,Vector2(rx+84,y+row_h-14),value_text,HORIZONTAL_ALIGNMENT_LEFT,rect.size.x-92,22,c)
			if a=="Location" and cols==1:
				var arrow_x=x+b-39-hud.body.get_string_size("‹  %s  ›"%place_name,HORIZONTAL_ALIGNMENT_LEFT,-1,24).x-16
				hits.append([Rect2(arrow_x*k,y*k,60*k,row_h*k),a,-1])
			hits.append([Rect2(rect.position*k,rect.size*k),a,1])
			continue
		if a in ["Chassis","Livery"]:
			var g_val: String = ("‹  %s  ›" % r.BODIES[r.body_selection].name.to_upper()) if a == "Chassis" else ("‹  %s  ›" % r.ITEMS[r.selection].to_upper())
			if cols==1: draw_string(hud.body,Vector2(x+b-39-220,y+row_h*.5+9),g_val,HORIZONTAL_ALIGNMENT_RIGHT,220,24,c)
			else: draw_string(hud.body,Vector2(rx+84,y+row_h-14),g_val,HORIZONTAL_ALIGNMENT_LEFT,rect.size.x-92,22,c)
			hits.append([Rect2(rx*k,y*k,rect.size.x*.5*k,row_h*k),a,-1])
			hits.append([Rect2((rx+rect.size.x*.5)*k,y*k,rect.size.x*.5*k,row_h*k),a,1])
			continue
		if a in choices or a in pad.keys:
			var value=str(choices[a][opt[a]]) if a in choices else OS.get_keycode_string(pad.keys[a])
			if a in ["Resolution","Music","SFX","Engine","Master","Size","Opacity","Sensitivity"]: value+="%"
			var value_width=386 if a=="Preset" else 176
			draw_string(hud.body,Vector2(x+b-39-value_width,y+row_h*.5+9),value,HORIZONTAL_ALIGNMENT_RIGHT,value_width,25,c)
			if a in SLIDERS:
				var slider_origin=Vector2(x+327,y+row_h*.5)
				draw_line(slider_origin,slider_origin+Vector2(270,0),Color(c,.33),6,true)
				var end=slider_origin+Vector2(270.*opt[a]/(choices[a].size()-1),0)
				draw_line(slider_origin,end,c,6,true)
				draw_circle(end,13,c,true,-1,true)
				hits.append([Rect2(slider_origin.x*k,y*k,270*k,row_h*k),a,1])
				continue
			hits.append([Rect2(x*k,y*k,b*.5*k,row_h*k),a,-1])
		elif a not in ["Back","Previous","Quit"] and cols==1:
			draw_polyline([Vector2(x+b-49,y+row_h*.5-10),Vector2(x+b-39,y+row_h*.5),Vector2(x+b-49,y+row_h*.5+10)],Color(c,.6),3,true)
		hits.append([Rect2(rect.position*k,rect.size*k),a,1])
	if index<list.size() and page!="Garage": help(list[index],x+b+60.)
	if page=="Career": ladder(x,y0+190.+step*lines,b)
	if page=="Credits": credits(x+30.,y0+196.+step*lines,b-60.)
	if page=="Pause" and not mobile and not pad.touch and not phone and w >= 1180.0:
		hud.draw_controls_card(self, Rect2(x + b + 60.0, y0 + 167.0, minf(560.0, w - (x + b + 96.0)), 520.0))
	if page=="Garage":
		var bd: Dictionary = r.selected_body_data()
		var sy: float = y0 + 558.
		text(bd.name.to_upper() + "   —   " + bd.tagline.to_upper(), x + 10, sy, 19, CYAN)
		var stats := [["TOP SPEED", bd.speed], ["ACCELERATION", bd.accel], ["AERO GRIP", bd.aero], ["BOOST", bd.boost], ["ARMOUR", bd.armor]]
		for s_i in stats.size():
			var row_y: float = sy + 24. + s_i * 33.
			text(stats[s_i][0], x + 10, row_y + 14, 16, Color(Color.WHITE, 0.85))
			var bar_x: float = x + 170.
			var bar_w: float = b - 240.
			draw_line(Vector2(bar_x, row_y + 8), Vector2(bar_x + bar_w, row_y + 8), Color(CYAN, 0.20), 9, true)
			draw_line(Vector2(bar_x, row_y + 8), Vector2(bar_x + bar_w * float(stats[s_i][1]) * 0.01, row_y + 8), CYAN, 9, true)
			text(str(stats[s_i][1]), x + b - 52, row_y + 14, 16, Color.WHITE)
		text("PAINT  %02d / %02d"%[r.selection+1,r.ITEMS.size()], x + 10, y0 + 768, 16, Color.WHITE)
		var sw_w: float = (b - 250.0) * 0.55
		card(self, Rect2(x + 170, y0 + 752, sw_w, 18), Color(r.LIVERY[r.selection]), 9)
		text("TRAIL", x + 170 + sw_w + 18, y0 + 768, 14, Color(CYAN, 0.85))
		card(self, Rect2(x + 170 + sw_w + 78, y0 + 756, b - 170 - sw_w - 88, 10), Color(r.TRAIL[r.selection]), 5)
const CREDITS=[["STRATA 2062","© 2026 AieatAssam"],
	["MUSIC, VOICES AND SOUND EFFECTS","Created in collaboration with ElevenLabs (elevenlabs.io). Music by Eleven Music."],
	["SCANNED PLANTS, ROCKS AND MATERIALS","Poly Haven (polyhaven.com), CC0 1.0"],
	["GAME ENGINE","Godot Engine (godotengine.org/license), under the licence below."]]
func credits(x,y,wide):
	for entry in CREDITS:
		text(entry[0],x,y,18,CYAN)
		draw_string(hud.body,Vector2(x,y+31),entry[1],HORIZONTAL_ALIGNMENT_LEFT,wide,25)
		y+=76.
	# Godot's licence asks for its full text wherever the engine ships. Unwrap its lines so they refill the card.
	var licence=Engine.get_license_text().strip_edges().replace("\n\n","\r").replace("\n"," ").replace("\r","\n")
	draw_multiline_string(hud.body,Vector2(x,y+4),licence,HORIZONTAL_ALIGNMENT_LEFT,wide,15,-1,Color(1,1,1,.78))
# The five courses of the ladder at this location and the stars taken on each.
func ladder(x,y,b):
	var current=stage()
	for i in stages.size():
		var stars=int(r.profile.runs.get(r._stage_key("13km",selected_stage)%stages[i],{}).get("stars",0))
		var cx=x+b*(i+.5)/stages.size()
		draw_string(hud.body,Vector2(cx-60,y+24),"COURSE %d"%(i+1),HORIZONTAL_ALIGNMENT_CENTER,120,18,CYAN if i==current else Color(1,1,1,.7))
		for j in 4:
			draw_circle(Vector2(cx-27+j*18,y+52),6,hud.VOLT if j<stars else Color(1,1,1,.2),true,-1,true)
		if i==current: draw_line(Vector2(cx-32,y+74),Vector2(cx+32,y+74),CYAN,3,true)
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
	if not mobile:
		pages.Title.append("Quit")
		pages.Pause.append("Quit")
		pages.Display.insert(1,"Display mode")
	if DisplayServer.window_is_hdr_output_supported(): pages.Display.insert(8 if not mobile else 7,"HDR")
	choices={"Preset":["Low","Medium","High","Ultra","Cinematic · Photo/Replay","Mobile"],"Display mode":["Windowed","Borderless","Fullscreen"],"Resolution":[45,55,62,75,86,100],"Upscaler":["Linear","FSR","Temporal"] if forward else ["Linear"],"AA":["Off","FXAA","SMAA"],"MSAA":["Off","2×","4×"],"Sharpening":[0,10,20,30,40],"Anisotropy":["1×","2×","4×","8×","16×"],"FPS limit":["Free",30,60,90,120],"FOV":[52,57,62,67,72,77],"Shadows":["Off","Low","High"],"Shadow range":[60,100,180,310,480],"Fog":["Off","Light","Dense"],"SSR":["Off",16,32,64,96],"Probes":["Off","Sparse","Full"],"Grade":["Neutral","Ice","Ember","Silver"],"Weather":["Route","Dry","Storm"],"View range":[550,950,1500,2200,3200],"Traffic":["Quiet","Busy","Rush"],"Animation":["Low","Full"],"Difficulty":[1,2,3,4,5,6]}
	for a in ["Master","Engine","SFX","Music"]: choices[a]=[0,10,20,30,40,50,60,70,80,90,100]
	choices.Steering=["Floating","Paddles","Tilt"]
	choices["Steering Assist"]=["Off","Light","Full"]
	choices.Size=range(75,126,5)
	choices.Opacity=range(30,101,5)
	choices.Sensitivity=range(50,151,10)
	for section in ["Driving","Display","Lighting","Surfaces","Lens","World","Accessibility","Audio"]:
		for a in pages[section]:
			if a in ["Back","Customise layout"]: continue
			if not a in choices: choices[a]=["Off","On"]
			opt[a]=0
	for a in ["Master","Music","Engine","SFX"]: opt[a]=10
	opt.Copilot=1
	# Miles by default where road signs use them.
	choices.Units=["Kilometres","Miles"]
	opt.Units=int(not r._demo and OS.get_locale().get_slice("_",OS.get_locale().get_slice_count("_")-1) in ["US","GB","LR","MM"])
	opt["Race intro"]=1
	opt["Steering Assist"]=1
	opt["Auto accelerate"]=int(mobile) # a thumb held on Gas cannot also reach Boost or Hop
	opt.Size=5
	opt.Opacity=12
	opt.Sensitivity=5
	opt.FOV=2
	opt.VSync=int(not "--uncapped" in OS.get_cmdline_user_args())
	preset(5 if not forward else (device_preset(RenderingServer.get_video_adapter_name(),OS.get_memory_info().physical/1e9) if mobile else [0,2,3][game.tier]))
	if mobile: print("Probe gpu ",RenderingServer.get_video_adapter_name()," ram_gb ",snappedf(OS.get_memory_info().physical/1e9,.1)," method ",RenderingServer.get_current_rendering_method()," preset ",opt.Preset)
	if mobile and opt.Preset!=5:
		# Phone panels are dense and thermally limited: render at 62%, FSR 1 upscale, TAA resolve.
		# Measured on a Galaxy Z Flip7 (Xclipse 950): 37 FPS against 34 for FSR 2 at the same scale.
		opt.Resolution=2
		opt.Upscaler=1
		opt.Planar=1 # the mirror tower is the stage's signature surface
	if mobile: opt["FPS limit"]=2 # 60: divides a 120 Hz panel evenly and halves the heat of running uncapped
	var before={}
	if apple_device and forward:
		# What builds up to 24 Dec 2026 started with, to tell their untouched saves from a player's own choices.
		before=old_apple_graphics()
		var ram=float(argument("--ram=",OS.get_memory_info().physical/1e9))
		var screen_px=argument("--screen=","%dx%d"%[DisplayServer.screen_get_size().x,DisplayServer.screen_get_size().y]).split_floats("x")
		var profile=device_profile(gpu,ram,screen_px[0]*screen_px[1])
		preset(profile.Preset)
		for a in profile: opt[a]=profile[a]
		for a in TUNED+["FPS limit"]: starting[a]=opt[a]
		print("Device graphics ",gpu," ram_gb ",snappedf(ram,.1)," screen ",screen_px," ",profile)
	if not r._demo and not testing and config.load(SAVE)==OK:
		pad.custom=config.get_value("touch","layout",{})
		if config.get_value("options","Tilt steering",0): opt.Steering=2
		# The old two-state option: On was today's Full assist.
		if config.get_value("options","Steering assist",0): opt["Steering Assist"]=2
		for a in opt: opt[a]=clampi(config.get_value("options",a,opt[a]),0,choices[a].size()-1)
		# Saves from before sliding was automatic: its Space key is now the jump, unless the player had chosen another.
		if config.has_section_key("keys","Drift"):
			if config.get_value("keys","Hop",KEY_E)==KEY_E: config.set_value("keys","Hop",config.get_value("keys","Drift"))
			config.erase_section_key("keys","Drift")
		for a in pad.keys: pad.keys[a]=config.get_value("keys",a,pad.keys[a])
		if starting:
			var chosen=config.get_value("game","starting graphics",before)
			for a in retuned(opt,chosen): opt[a]=starting[a]
		game.auto_quality=false
	opt.Difficulty=r.level-1
	if config.has_section("options") and not config.has_section_key("options","MSAA") and not r._demo and not testing:
		opt.AA=0 if forward and opt.Preset in [3,4] else 2
		opt.Temporal=int(forward and opt.Preset in [1,2,3,4])
	# These only change the on-screen controls and tilt.
	if not mobile and not phone and not testing and not DisplayServer.is_touchscreen_available():
		for a in ["Auto accelerate","Steering","Sensitivity","Left handed","Size","Opacity","Customise layout"]: pages.Driving.erase(a)
	if compatibility: pages.Display.erase("AA")
	if not forward: pages.Display.erase("Temporal")
	if not forward:
		for a in ["GI","Fog","Shafts","SSR","SSIL","SSAO","Contact","Auto exposure","Soft shadows","Focus blur"]:
			for group in pages: pages[group].erase(a)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--preset="): preset(int(arg.split("=")[1])); game.auto_quality=false
		# Device tuning knob: --opt=Upscaler=1 sets one option by choice index after the preset.
		if arg.begins_with("--opt=") and arg.get_slice("=",1) in opt: opt[arg.get_slice("=",1)]=clampi(int(arg.get_slice("=",2)),0,choices[arg.get_slice("=",1)].size()-1)
	if mobile or not forward: game.auto_quality=false
# Starting preset for an unsaved profile on a phone or tablet: 1 Medium, 5 Mobile.
# iPhones and iPads use device_profile instead.
# ponytail: Android thresholds are guesses until measured on hardware; replace with a boot benchmark if the list grows.
static func device_preset(gpu:String,ram_gb:float)->int:
	var r=RegEx.create_from_string("Apple M\\d|Apple A(\\d+)|Adreno \\(TM\\) (\\d+)|Xclipse (\\d+)|Immortalis")
	var m=r.search(gpu)
	if not m or (ram_gb>0 and ram_gb<5.5): return 5 # Android reports no RAM figure: unknown passes
	if m.get_string().begins_with("Apple"): return 5
	for g in [[2,740],[3,940]]:
		if m.get_string(g[0]): return 1 if int(m.get_string(g[0]))>=g[1] else 5
	return 1
# Graphics options that still hold the values the device started with, so an update may retune them. Changing any one
# graphics option keeps them all as the player left them; the frame rate limit counts on its own.
static func retuned(now:Dictionary,then:Dictionary)->Array:
	var same=TUNED if TUNED.all(func(a): return now[a]==then.get(a)) else []
	return same+(["FPS limit"] if now["FPS limit"]==then.get("FPS limit") else [])
func old_apple_graphics()->Dictionary:
	preset(5)
	if gpu.begins_with("Apple M"):
		for a in ["SSR","Probes","Detail"]: opt[a]=1
		opt.MSAA=0
	var old={"FPS limit":2}
	for a in TUNED: old[a]=opt[a]
	return old
# GPU speed against the M5, which tools/device_cost.gd measured. Estimates from public benchmarks, on the low side.
const APPLE_A={12:.13,13:.18,14:.22,15:.3,16:.33,17:.4,18:.42,19:.53,20:.6}
const APPLE_M={1:.48,2:.62,3:.65,4:.76,5:1.}
# Starting graphics for an iPhone or iPad, from its chip, memory and screen size.
static func device_profile(name:String,ram_gb:float,pixels:float)->Dictionary:
	var m=RegEx.create_from_string("Apple (A|M)(\\d+)(X|Z| Pro)?").search(name)
	var power=.3 # not recognised: treat it as an A15
	if m:
		var table=APPLE_A if m.get_string(1)=="A" else APPLE_M
		power=table[clampi(int(m.get_string(2)),table.keys()[0],table.keys()[-1])]
		if m.get_string(1)=="A": power*={"X":1.8,"Z":1.9," Pro":1.15}.get(m.get_string(3),1.) if m.get_string(2)!="17" else 1.
	# Milliseconds on the M5: a fixed part, then a part for each million pixels drawn. Richest first, each with the
	# lowest render resolution at which it is worth having.
	var setups=[
		[{"Preset":1,"Upscaler":1,"Planar":1},2.8,5.1,2], # Medium
		[{"Preset":5,"SSR":1,"Probes":1,"Detail":1,"MSAA":0},2.2,4.6,1], # Mobile with wet roads and reflections
		[{"Preset":5,"Probes":1,"Detail":1,"MSAA":0},2.6,2.9,1],
		[{"Preset":5},2.6,2.9,0]]
	if ram_gb<5.5: setups=setups.slice(2)
	var scales=[.45,.55,.62,.75]
	# 13.5 of the 16.7 ms a 60 FPS frame allows, because a warm phone slows down.
	for s in setups:
		for i in range(3,s[3]-1,-1):
			if s[1]+s[2]*pixels*1e-6*scales[i]*scales[i]<=13.5*power: return s[0].merged({"Resolution":i,"FPS limit":2})
	# Close enough at the lowest resolution, or a steady 30 rather than an uneven 45.
	if 2.6+2.9*pixels*1e-6*.2025<=16.*power: return {"Preset":5,"Resolution":0,"FPS limit":2}
	return {"Preset":5,"Resolution":1 if 2.6+2.9*pixels*1e-6*.3025<=27.*power else 0,"FPS limit":1}
# iOS has no MetalFX here and falls back to FSR with a warning.
func _metalfx():
	return RenderingServer.get_current_rendering_driver_name()=="metal" and OS.get_name()!="iOS"
func preset(p):
	opt.Preset=p
	var n=0 if p==5 else p
	# Keep cost increases cumulative. Medium used to turn on contact shadows,
	# SSAO, a longer view and more shadow taps than High.
	# On a Mac, High draws at 75% and MetalFX rebuilds the rest: about a fifth faster and hard to tell from native.
	opt.Resolution=[1,4,3 if forward and _metalfx() else 5,5,5,1][p]
	# At native scale MetalFX is the sharpest temporal resolve on a Mac: thin beams and leaves hold together.
	opt.Upscaler=2 if forward and n>=2 and _metalfx() else 0
	# With temporal resolve and MSAA, a third full-screen AA pass blurs
	# fine detail. The separate AA selector remains available as an override.
	opt.AA=0 if forward and n>=3 and opt.Upscaler!=2 else 2
	opt.MSAA=[0,0,0,1,2,1][p] if forward else int(compatibility or p==5)
	opt.Temporal=int(forward and n>=1)
	opt.Sharpening=2 if forward and n>=1 else 0
	opt.Anisotropy=[2,3,4,4,4,2][p]
	opt.Shadows=mini(2,n)
	opt["Shadow range"]=[0,0,1,3,4,0][p]
	opt.Fog=[0,0,0,1,2,0][p] if forward else 0
	opt.SSR=[0,0,2,3,4,0][p] if forward else 0
	opt.Probes=[0,1,1,2,2,0][p]
	opt["View range"]=[0,0,1,3,4,0][p]
	opt.Traffic=mini(2,n)
	opt.Animation=int(n>0)
	for a in ["Detail","Bloom","Particles"]: opt[a]=int(n>0)
	for a in ["Planar","Motion blur","Focus blur","Aberration","Refraction"]: opt[a]=int(n>=2)
	for a in ["Shafts","Flares"]: opt[a]=int(n>=3)
	for a in ["SSAO","Contact"]: opt[a]=int(forward and n>=2)
	for a in ["Soft shadows","SSIL"]: opt[a]=int(forward and n>=3)
	for a in ["GI","Hero lights","Grain"]: opt[a]=int(forward and n==4)
func apply():
	var vp=get_viewport()
	var env=game.env
	var sun=game.sun
	var city=game.get_node("City")
	if not game.auto_quality:
		game.tier=[0,1,1,2,2,0][opt.Preset]
		var next_mode=([0,3,4] if _metalfx() else [0,1,2])[opt.Upscaler]
		if opt.Upscaler==2:
			vp.msaa_3d=0
			vp.use_taa=false
		vp.scaling_3d_mode=next_mode
		vp.scaling_3d_scale=choices.Resolution[opt.Resolution]*.01
		if not compatibility: vp.screen_space_aa=opt.AA
		if opt.Upscaler!=2:
			vp.msaa_3d=opt.MSAA
			vp.use_taa=forward and bool(opt.Temporal)
		vp.anisotropic_filtering_level=opt.Anisotropy
		vp.fsr_sharpness=2.
		game.blur.set_shader_parameter("finish_edges",forward and opt.AA==2)
		game.blur.set_shader_parameter("sharpening",opt.Sharpening*.1)
		vp.texture_mipmap_bias=.15 if opt.Temporal else 0.
		RenderingServer.directional_shadow_atlas_set_size(4096 if opt.Preset in [3,4] else 2048,true)
		DisplayServer.window_set_vsync_mode(opt.VSync)
		var automated: bool = r._demo or testing or game.capture or DisplayServer.get_name() == "headless"
		if not mobile and not automated and "Display mode" in opt:
			var target_mode: int = [DisplayServer.WINDOW_MODE_WINDOWED,DisplayServer.WINDOW_MODE_FULLSCREEN,DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN][opt["Display mode"]]
			if DisplayServer.window_get_mode() != target_mode:
				DisplayServer.window_set_mode(target_mode)
		if "HDR" in opt: get_window().hdr_output_requested=bool(opt.HDR)
		Engine.max_fps=choices["FPS limit"][opt["FPS limit"]] if opt["FPS limit"] else 0
		sun.shadow_enabled=opt.Shadows>0
		if forward: RenderingServer.directional_soft_shadow_filter_set_quality([0,1,[1,1,1,2,4,1][opt.Preset]][opt.Shadows])
		sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if opt.Shadows==2 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_split_1=.075
		sun.directional_shadow_split_2=.205
		sun.directional_shadow_split_3=.485
		sun.directional_shadow_max_distance=choices["Shadow range"][opt["Shadow range"]]
		sun.light_angular_distance=.55 if opt["Soft shadows"] else 0.
		sun.shadow_contact_shadows_allow=forward and bool(opt.Contact)
		env.volumetric_fog_length=240. if opt.Fog==2 else 180.
		env.volumetric_fog_density=.0095 if opt.Fog==2 else .0048
		env.volumetric_fog_anisotropy=.55
		env.volumetric_fog_ambient_inject=.45 if opt.Fog==2 else .22
		if game.track.stage=="city":
			# Night haze: thin and blue. Any denser, the bounced window light paints far towers flat tan.
			env.volumetric_fog_density=.0026 if opt.Fog==2 else .0018
			env.volumetric_fog_albedo=Color(.5,.6,.78)
			env.volumetric_fog_ambient_inject=.12
			env.volumetric_fog_gi_inject=.15
		env.volumetric_fog_enabled=forward and opt.Fog>0
		if forward: RenderingServer.environment_set_volumetric_fog_volume_size(64 if opt.Fog==2 else 36,64 if opt.Fog==2 else 36)
		env.ssr_enabled=forward and opt.SSR>0
		if opt.SSR: env.ssr_max_steps=choices.SSR[opt.SSR]
		if forward: RenderingServer.environment_set_ssr_half_size(opt.SSR<3)
		env.ssao_enabled=forward and opt.SSAO>0
		env.ssil_enabled=forward and opt.SSIL>0
		env.ssil_radius=9.
		env.ssil_intensity=2.15 if opt.Preset==4 else 1.85
		env.ssil_sharpness=.85
		# A two-metre inner grid spans a full city block. SSIL resolves
		# near-field bounce while the outer grid covers the skyline.
		env.sdfgi_min_cell_size=2.0 if game.track.stage=="city" else 1.0
		env.sdfgi_use_occlusion=true
		env.sdfgi_read_sky_light=true
		env.sdfgi_normal_bias=1.1
		env.sdfgi_probe_bias=1.15
		env.sdfgi_cascades=2 if game.track.stage=="city" else 3
		env.sdfgi_energy=.92
		env.sdfgi_bounce_feedback=.65
		if forward:
			RenderingServer.environment_set_ssao_quality(3 if opt.Preset==4 else 1,true,.5,1 if opt.Preset in [2,3] else 2,40. if opt.Preset==2 else 50.,160. if opt.Preset==2 else 300.)
			RenderingServer.environment_set_ssil_quality(3 if opt.Preset==4 else 1,true,.5,1 if opt.Preset==3 else 2,50.,300.)
		env.sdfgi_enabled=forward and opt.GI>0
		env.glow_enabled=bool(opt.Bloom)
		city.configure_bounce(env)
		city.set_tier(game.tier)
		var i=0
		for node in city.get_children():
			if node.has_meta("lod"):
				var lod=node.get_meta("lod")
				node.visible=opt.Preset not in [0,5] or lod==2
				var begins=[0,150,320] if opt.Preset==3 else ([0,200,400] if opt.Preset==4 else [0,112,250])
				var ends=[151,321,1300] if opt.Preset==3 else ([201,401,1300] if opt.Preset==4 else [161,318,1300])
				node.visibility_range_begin=0 if opt.Preset in [0,5] else begins[lod]
				node.visibility_range_end=1300 if opt.Preset in [0,5] else ends[lod]
				node.set_instance_shader_parameter("lod_cell",node.get_meta("cell") if opt.Preset in [1,2] else Vector4.ZERO)
			if node is ReflectionProbe:
				node.visible=opt.Probes==2 or (opt.Probes==1 and i%3==0)
				i+=1
			if node is SpotLight3D:
				node.shadow_enabled=bool(opt["Hero lights"]) and not node.has_meta("minor_spot")
				node.light_volumetric_fog_energy=(6.5 if opt.Preset==4 else 4.2)*opt.Shafts
			if node is MultiMeshInstance3D and node.has_meta("traffic"):
				node.multimesh.visible_instance_count=roundi(node.multimesh.instance_count*[.25,.65,1.][opt.Traffic])
	vp.mesh_lod_threshold=[4.,2.5,1.55,1.,.8,4.][opt.Preset]
	cam.far=choices["View range"][opt["View range"]]
	cam.attributes.auto_exposure_enabled=forward and opt["Auto exposure"]>0
	env.adjustment_saturation=[1.,.91,1.12,.08][opt.Grade]
	env.adjustment_color_correction.gradient.colors=PackedColorArray([Color(["000712","05132d","1b060a","020307"][opt.Grade]),Color(["fffaf2","dafaff","ffdaab","ffffff"][opt.Grade])])
	for a in ["Master","Engine","SFX","Music"]:
		var bus=AudioServer.get_bus_index(a)
		if bus>=0 and a!="Music": AudioServer.set_bus_volume_db(bus,{"Master":0,"SFX":-3,"Engine":-7}[a]+linear_to_db(maxf(.00001,opt[a]*.1)))
	if not r._demo and not testing:
		r.profile.level=opt.Difficulty+1
		if page in ["Title","Driving",""]: r.bonnet=bool(opt.Cockpit)
		if page=="Driving": r._save_profile()
	hud.modulate=Color("9cdfff") if opt["Safe colours"] else Color.WHITE
	for a in ["Grain","Flares"]: game.blur.set_shader_parameter(a.to_lower(),float(opt[a]))
	if game.course_lighting: game.course_lighting.configure(game.tier,{} if game.auto_quality else opt)
	city.glass_deck.set_shader_parameter("refract_strength",float(opt.Refraction))
	city.road_material.set_shader_parameter("line_hint",float(opt["Racing line"]))
	for guide in game.track.flux_art:
		guide.material.set_shader_parameter("motion",0. if opt["Reduced motion"] or opt["Reduced flash"] else 1.)
	game.track.pad_material.set_shader_parameter("motion",1.-opt["Reduced motion"])
	game.track.pad_material.set_shader_parameter("reaction",1.-opt["Reduced flash"])
	city.road_material.set_shader_parameter("weather",float(opt.Weather) if game.track.stage in ["city","ocean"] else 1.)
	city.road_material.set_shader_parameter("detail",float(opt.Detail))
	for key in ["glass","stone","carbon","dark","alloy","glass_lod","stone_lod","carbon_lod","dark_lod","alloy_lod"]:
		if city.mats.get(key) is ShaderMaterial: city.mats[key].set_shader_parameter("relief",float(opt.Detail))
func enter_camera(a):
	bookmark=[cam.transform,cam.fov,r.distance,r.player.transform,r.bonnet]
	r.bonnet=false
	r.player._vehicle.visible=true
	for cabin in cam.get_children(): cabin.visible=false
	play=0.
	clean=false
	open(a)
func restore():
	if page=="Replay":
		for car in [r.player]+r.opponents:
			car.animate_aero(car.aero_frame,1.,r.trail_color if car==r.player else car.accent,opt)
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
	blip("tick",1.8,.5)
	saved=1.6
	var was=clean
	clean=true
	queue_redraw()
	await RenderingServer.frame_post_draw
	game.snapshot("user://strata-%s.png"%Time.get_unix_time_from_system())
	clean=was
# One plain sentence about the focused row, beside the card.
func help(a,left):
	var wide: float=minf(640.,w-left-inset)
	if wide<300. or not HELP.has(a): return
	var lines: Vector2=hud.body.get_multiline_string_size(HELP[a],HORIZONTAL_ALIGNMENT_LEFT,wide-56.,24)
	var top: float=area.end.y-62.-lines.y
	card(self,Rect2(left,top-20.,lines.x+56.,lines.y+34.),Color("051329dc"),24)
	draw_multiline_string(hud.body,Vector2(left+28.,top+20.),HELP[a],HORIZONTAL_ALIGNMENT_LEFT,wide-56.,24)

func camera_ui():
	if clean: return
	tile("Back",inset,32,166,86)
	if not pad.touch:
		var hint="ANY BUTTON   RETURN" if page=="Replay" else ("LS / RS  FLY + LOOK     LT / RT  HEIGHT     LB RB  ZOOM     ◀ ▶  EXPOSURE     Y  FOCUS     X  HIDE     A  SAVE" if pad.gamepad else "WASD QE  FLY     ARROWS  LOOK     - =  ZOOM     [ ]  EXPOSURE     F  FOCUS     H  HIDE     P  SAVE")
		draw_string_outline(hud.body,Vector2(inset,area.end.y-28),hint,HORIZONTAL_ALIGNMENT_LEFT,-1,19,6,Color("030914cc"))
		draw_string(hud.body,Vector2(inset,area.end.y-28),hint,HORIZONTAL_ALIGNMENT_LEFT,-1,19)
	if saved>0.: text("PHOTO SAVED",inset,205,26,CYAN)
	if page=="Replay":
		# Named and timed, or it looks as if the race had started again.
		var line="REPLAY     %s  /  %s"%[hud.clock(play*.1),hud.clock(r.film.size()*.1)]
		draw_string_outline(hud.display,Vector2(inset+196,88),line,HORIZONTAL_ALIGNMENT_LEFT,-1,34,8,Color("030914cc"))
		draw_string(hud.display,Vector2(inset+196,88),line,HORIZONTAL_ALIGNMENT_LEFT,-1,34,CYAN)
		return
	for i in 7: tile(["F−","F+","EV−","EV+","DoF","Hide","PNG"][i],w-inset-1080+156*i,32,148,86,["ZOOM +","ZOOM −","DARKER","BRIGHTER","FOCUS","HIDE UI","SAVE"][i])
	card(self,Rect2(inset-14,134,660,44),Color("112941df"),18)
	text("FIELD OF VIEW %d°    EXPOSURE ×%.2f    BLUR %d%%"%[cam.fov,exposure,roundi(focus/.6*100.)],inset,165)
	if pad.touch:
		for i in 4: tile(["Left","Right","Forward","Reverse"][i],inset+172*i,740,164,110)
		for i in 2: tile(["Up","Down"][i],w-inset-344+172*i,740,164,110)
func _process(dt):
	pad.tick(dt)
	shown=minf(1.,shown+dt*7.)
	saved=maxf(0.,saved-dt)
	if not r.finished:
		reveal=0.
		skipped=false
	elif revealed(): reveal+=dt
	self_modulate.a=1. if page in ["","Photo","Replay","Customise layout"] else (minf(1.,reveal*3.) if page=="Results" else shown)
	if page not in ["","Photo","Replay"] and (page!="Results" or revealed()): stick(dt)
	if page=="Garage" and studio:
		var turn=Vector2(dead(JOY_AXIS_RIGHT_X),dead(JOY_AXIS_RIGHT_Y))
		if turn!=Vector2.ZERO: studio.drag(turn*dt*420.)
	if pointer==-1:
		scroll=clampf(scroll+velocity*dt,0,limit)
		velocity*=exp(-8.*dt)
		if absf(velocity)<40.:
			velocity=0.
			scroll=move_toward(scroll,minf(limit,roundf(scroll/step)*step),dt*450.)
	frame_ms=lerpf(frame_ms,dt*1000.,.08)
	if game.warming or loading: return
	if page=="Results" and not r.finished: open("")
	if page=="Results" and advance_in>0. and revealed():
		advance_in=maxf(0.,advance_in-dt)
		if advance_in==0.:
			activate("Next race")
			return
	queue_redraw()
	if page=="" and r.finished and r.result_time>.65: open("Results")
	if page=="Garage":
		studio.update_view(dt,not testing and not opt["Reduced motion"] and pointer==-1,opt)
	if page=="Photo":
		var keys=pad.fingers.values()
		var move=Vector3(pad.steer(),float(Input.is_key_pressed(KEY_E) or "Up" in keys)-float(Input.is_key_pressed(KEY_Q) or "Down" in keys),float(Input.is_key_pressed(KEY_S) or "Reverse" in keys)-float(Input.is_key_pressed(KEY_W) or "Forward" in keys))
		move.z+=dead(JOY_AXIS_LEFT_Y)
		move.y+=dead(JOY_AXIS_TRIGGER_RIGHT)-dead(JOY_AXIS_TRIGGER_LEFT)
		cam.rotate_y(-dead(JOY_AXIS_RIGHT_X)*dt)
		cam.rotate_object_local(Vector3.RIGHT,-dead(JOY_AXIS_RIGHT_Y)*dt)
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
			var state: Vector4=a[-1][j].lerp(b[-1][j],fmod(play,1.))
			car.animate_aero(state,dt,r.trail_color if j==0 else car.accent,opt,Vector4.ZERO,play*.1)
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
			var order=r.standings()
			assert(order.size()==6 and order[r.place-1].you)
			for i in range(1,6): assert(is_finite(order[i].time) and order[i].time>=order[i-1].time-.02)
			game.snapshot("res://captures/results.png")
		if frame==28: press("Replay")
		if frame==30: tap(Vector2.ZERO,1,false)
		if frame==64:
			assert(page=="Replay" and r.distance>0 and r.distance<13000)
			game.snapshot("res://captures/replay.png")
		if frame==66:
			back()
			assert(page=="Results")
			r.offer=true
			r.earned=100
		if frame==69: press("Raise")
		if frame==72:
			assert(not r.offer and r.level==2)
			press("Bank")
		if frame==74:
			assert(r.earned==0)
			playback_test=false
			await r.sound.shutdown()
			get_tree().quit()
func dead(a) -> float:
	var v:float=pad.axis(a)
	return v if absf(v)>.15 else 0.
# The left stick moves focus like the d-pad, repeating while held.
func stick(dt):
	var v=Vector2(pad.axis(JOY_AXIS_LEFT_X),pad.axis(JOY_AXIS_LEFT_Y))
	if v.length()<.55:
		stick_wait=0.
		return
	var first=stick_wait==0.
	stick_wait-=dt
	if not first and stick_wait>0.: return
	stick_wait=.4 if first else .13
	var e=InputEventJoypadButton.new()
	e.button_index=(JOY_BUTTON_DPAD_RIGHT if v.x>0 else JOY_BUTTON_DPAD_LEFT) if absf(v.x)>absf(v.y) else (JOY_BUTTON_DPAD_DOWN if v.y>0 else JOY_BUTTON_DPAD_UP)
	e.pressed=true
	_input(e)
func tap(pos,id,down=true):
	var e=InputEventScreenTouch.new()
	e.position=get_viewport().get_final_transform()*(pos*k)
	e.index=id
	e.pressed=down
	Input.parse_input_event(e)
func click(p,id):
	tap(p,id)
	tap(p,id,false)
func press(a):
	for h in hits:
		if h[1]==a: return click(h[0].get_center()/k,1)
func drag(p,id):
	var e=InputEventScreenDrag.new()
	e.position=get_viewport().get_final_transform()*(p*k)
	e.index=id
	Input.parse_input_event(e)
func test_ui():
	if frame==1:
		var units=opt.Units
		opt.Units=0
		assert(pad.speed(100.)==360 and pad.far(13000.)=="13.00 KM" and pad.near(94.)=="100 M")
		opt.Units=1
		assert(pad.speed(100.)==224 and pad.far(13000.)=="8.08 MI" and pad.near(94.)=="110 YD")
		opt.Units=units
	frame+=1
	var press_position=Vector2(240,677)
	match frame:
		30:
			if forward: game.snapshot("res://captures/title.png")
		32:
			for hit in hits:
				if hit[1]=="Settings":
					click(hit[0].get_center()/k,0)
					break
		36: click(Vector2(300,425),0)
		42:
			assert(page=="Display")
			if forward: game.snapshot("res://captures/settings.png")
		43: scroll=3*91.
		44:
			if forward: game.snapshot("res://captures/aa-settings.png")
		45: open("Title"); activate("Race"); pad.touch=true
		50: tap(press_position,1); tap(pad.center("Gas"),2)
		51:
			if forward: game.snapshot("res://captures/mobile.png")
		52: drag(press_position+Vector2(5,0),1)
		54:
			assert(is_zero_approx(pad.steer()))
			drag(press_position-Vector2(72,0),1)
		62:
			assert(pad.steer()<-.4 and pad.steer()>-.7 and pad.gas()>.9)
			game.snapshot("res://captures/touch.png" if forward else "/tmp/strata-mobile.png")
			drag(pad.center("Brake"),2)
			drag(press_position-Vector2(170,0),1)
		64:
			assert(pad.brake() and not pad.gas() and is_equal_approx(pad.steer(),-1.))
			drag(Vector2(w*.5,500),2)
		66:
			assert(not pad.brake() and is_equal_approx(pad.steer(),-1.))
			tap(Vector2.ZERO,1,false); tap(Vector2.ZERO,2,false)
		80:
			assert(pad.wheel_id==-1 and absf(pad.steer())<1.)
			pad.tick(.18)
			assert(is_zero_approx(pad.steer()))
			opt.Steering=1
		84:
			if forward: game.snapshot("res://captures/paddles.png")
			opt.Steering=2
			opt["Auto accelerate"]=1
		88:
			if forward: game.snapshot("res://captures/tilt.png")
			assert(not "Gas" in pad.layout)
			opt.Steering=0
			opt["Auto accelerate"]=0
			opt["Left handed"]=1
		91:
			assert(pad.center("Gas").x<w/3 and pad.center("Wheel").x>w*.67)
			opt["Left handed"]=0
			open("Pause")
			activate("Customise layout")
		95:
			if forward: game.snapshot("res://captures/layout.png")
			tap(pad.center("Gas"),1)
		97: drag(pad.center("Gas")-Vector2(32,0),1)
		99:
			tap(Vector2.ZERO,1,false)
			assert(pad.custom.Gas.x<0)
			activate("Larger")
			save()
			var file="user://layout-test.cfg"
			assert(config.save(file)==OK)
			var check=ConfigFile.new()
			assert(check.load(file)==OK and check.get_value("touch","layout")==pad.custom)
			DirAccess.remove_absolute(file)
			pad.custom.clear()
			open("Pause")
			activate("Photo")
		105:
			if forward: game.snapshot("res://captures/photo.png")
			back()
			open("Title")
			activate("Time Trial")
			assert(r.trial and not r.opponents[0].visible)
			open("Pause")
			activate("Settings")
			activate("Driving")
		107:
			if forward: game.snapshot("res://captures/driving.png")
		108: click(Vector2(550,248),0)
		111:
			assert(opt["Auto accelerate"]==1)
			open("Title")
			activate("Garage")
		114: click(Vector2(500,241),0)
		115: click(Vector2(500,241),0)
		116: click(Vector2(500,241),0)
		117: click(Vector2(500,332),0)
		119:
			assert(page=="Garage" and r.body_selection==3 and r.selection==2)
			if forward: game.snapshot("res://captures/garage.png")
			back()
			open("Pause")
		121:
			if forward: game.snapshot("res://captures/pause.png")
		122: click(Vector2(300,242),1)
		125:
			assert(page=="")
			var event=InputEventJoypadButton.new()
			event.button_index=JOY_BUTTON_START
			event.pressed=true
			Input.parse_input_event(event)
		128:
			assert(not pad.touch and page=="Pause")
			open("Driving")
		131: tap(Vector2(410,608),4)
		133: drag(Vector2(664,608),4)
		135:
			tap(Vector2.ZERO,4,false)
			assert(opt.Size==10)
			open("")
			pad.touch=true
		138:
			tap(pad.center("Brake"),3)
		141:
			assert(pad.brake())
			_notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
			assert(not pad.brake() and pad.fingers.is_empty())
			for viewport in [Rect2(65,12,1810,852),Rect2(0,0,1380,1035),Rect2(0,0,1600,900)]:
				for mode in 3:
					opt.Steering=mode
					for mirror in 2:
						opt["Left handed"]=mirror
						pad.arrange(viewport,1.)
						for a in pad.layout:
							var center=pad.center(a)
							var rad=pad.layout[a].z
							assert(viewport.grow(-rad+.01).has_point(center))
							if a not in ["Camera","Pause"]: assert(center.y-rad>=viewport.position.y+254.)
			print("Touch checks complete")
			set_process(false)
			await r.sound.shutdown()
			get_tree().quit()
