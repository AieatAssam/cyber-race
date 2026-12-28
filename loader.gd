extends Control
# The loading screen: distant views of the location and the history of each part of its course, to read while main.gd builds it.
# Flat drawing only, so it needs no 3D shaders of its own. The pictures come from tools/loading_views.gd.
const INK=Color("030610")
const WHITE=Color("f3fbff")
const TINT={"city":Color("4ff5fc"),"preserve":Color("7dff9e"),"moon":Color("cfe0ff"),"ocean":Color("43c8ff"),"hekla":Color("ff9a4d"),"orbit":Color("ffc24f")}
# One chapter for each part of the course, in driving order: name, date, history. Dates up to 2026 are real events.
const HISTORY={
	"city":[
		["UNDERCITY","2049","A blackout in 2049 left these streets without power for most of a year. Strata City was then rebuilt on top of them. The old roads are still in use down here, where rain drips through from the levels above."],
		["AEROPORT","2054","By 2054 there were too many drones and air taxis for the rooftops, so the city gave them a level of their own. Its vertical wall uses electroadhesion to park freight on its side, and it holds a racing car just as well."],
		["SKYLINE","2058","Finished in 2058, these towers reach above the weather beside the tether of the orbital lift. Two rival firms built the halves of Skyline and never joined them. Racers have to jump the 200 metre gap."]],
	"preserve":[
		["OLD GROWTH","2032","Fires burned this valley to ash in 2032. One stand of giant trees by the lake survived, and every seedling planted here since has come from it."],
		["REWILD","2041","In 2041, farmland that had not recovered from the fires was given back to wildlife. Rangers opened up the river, sowed meadows and built bridges so herds could cross the road. The seed vault in the canyon stores seed from all of it."],
		["ALPINE","2055","Little of the glacier was left when cooling arrays went up along its edge in 2055. It has grown every winter since. The road up the headwall was built to service the arrays, which is why it is so steep."]],
	"moon":[
		["TRANQUILITY","1969","Apollo 11 landed on this plain on 20 July 1969 and stayed less than a day. A colony now lives here under glass. There is no wind outside the airlock, so wheel tracks in the dust stay where they were made."],
		["DUNE SEA","2047","Mining began on these plains in 2047. Oxygen and metal are taken from the soil, and what is left over is heaped into long ridges. This road is the lunar freight line that serves the mass driver. For one night it belongs to the racers."],
		["HIGHLANDS","2056","The pale rock here is part of the Moon's first crust, more than four billion years old. Farmers built the Highland Dome in 2056. The course runs on from the dome to a long jump at Copernicus crater."]],
	"ocean":[
		["STORM WALL","2044","This wall was built in 2044 to hold back the sea for a century. It failed after eight years. The tidal turbines behind it still run, and racers jump the section that was never repaired."],
		["THE DEEP","2052","This town stood on the coast in 2031. The sea took it in 2052, and the last cars left by the coast road as the water rose. A glass tunnel now follows that road through the kelp growing in the streets."],
		["ABYSS + ASCENT","2059","A cable survey of the trench found warm vents crowded with life. Many families from the flooded coast chose to stay on the water, and by 2059 they had built Halcyon, a floating city."]],
	"hekla":[
		["AURORA + ICE","1104","Hekla's eruption of 1104 buried the farms around it, and medieval writers called the volcano a gateway to hell. The ice here holds ash from its later eruptions. The road drops through it by way of a crevasse."],
		["THE FOUNDRY","2046","Drillers looking for heat in 2046 broke into a cavern holding a lake of magma, and the foundry was built around it. Meltwater from the glacier cools the works, and their steam powers towns across Iceland."],
		["VENT + SUMMIT","2057","The launch rail was built in 2057 to get crews up the vent ahead of rising lava. The observatory can now forecast eruptions, so crews leave in good time. Race organisers use the same forecast to start a race just before one."]],
	"orbit":[
		["SKYHOOK","2051","Since the skyhook opened in 2051, most freight from this coast has gone up through its rings, though rockets still fly. The rings can throw a car clear of the atmosphere. Once a season they are cleared for six racers."],
		["RELIC BELT","1957","Sputnik, the first satellite, was launched on 4 October 1957. The museum up here has a replica of it, along with spent rocket stages, the Hubble telescope and the space station where people first lived in 2000."],
		["HIGH ORBIT","2060","The relay rings were put up in 2060 to pass solar sails from one orbit to the next. Racers fly through them for charge and thrust. The terminal at the end of the course is the league's newest port."]]}
const RECORD="user://warmup.cfg"
const DWELL=14. # seconds on each chapter while nobody touches the screen

var stage:="city"
var place:=""
var continues:="START RACE"
var text:="LOADING COURSE"
var still:=false # Reduced motion
var part:=0. # how much is done
var shown:=0. # the bar eases towards it
var first:=true # this location has not been prepared on this device by this version
var tint:=TINT.city
var face:=SystemFont.new()
var heavy:=SystemFont.new()
var brand: Texture2D=preload("res://brand/strata.png")
var record:=ConfigFile.new()
var version: String=ProjectSettings.get_setting("application/config/version","")

var views:=[null,null,null]
var chapter:=0
var last:=0 # the chapter fading out
var since:=0. # seconds on this chapter
var blend:=1.
var clock:=0.
var reading:=false # someone has turned a page, so the race waits for them
var ready_to_go:=false
var button:=Rect2()
var tabs:=[Rect2(),Rect2(),Rect2()]
var finger:=-1
var grip:=Vector2.ZERO
var shade:=GradientTexture2D.new()
signal go

func _ready():
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter=MOUSE_FILTER_IGNORE
	process_mode=PROCESS_MODE_ALWAYS
	tint=TINT.get(stage,TINT.city)
	for f in [face,heavy]:
		f.font_names=PackedStringArray(["Avenir Next","Helvetica Neue","Arial"])
		f.font_weight=800 if f==heavy else 600
	shade.gradient=Gradient.new()
	shade.gradient.colors=PackedColorArray([Color(INK,0.),Color(INK,.93)])
	shade.fill_to=Vector2(0,1)
	shade.width=4
	shade.height=256
	for i in 3:
		if not ResourceLoader.exists(picture(i)): continue # tools/loading_views.gd has yet to draw it
		if i==0: views[0]=load(picture(0))
		else: ResourceLoader.load_threaded_request(picture(i))
	record.load(RECORD)
	first=record.get_value("ready",stage,"")!=version

func picture(i: int)->String:
	return "res://views/%s-%d.webp"%[stage,i+1]

func step(label: String,done: float):
	text=label
	part=maxf(part,done)
	queue_redraw()

# Everything is ready. Whoever is reading starts on their own terms; everyone else goes straight on.
func finish(wait: bool):
	part=1.
	record.load(RECORD)
	record.set_value("ready",stage,version)
	record.save(RECORD)
	if not wait or not reading: return
	ready_to_go=true
	await go

func turn(to: int):
	to=posmod(to,3)
	if to==chapter: return
	last=chapter
	chapter=to
	since=0.
	blend=0.

func press(at: Vector2):
	if ready_to_go and button.has_point(at):
		go.emit()
		return
	reading=true
	for i in 3:
		if tabs[i].has_point(at):
			turn(i)
			return
	turn(chapter+(-1 if at.x<size.x*.3 else 1))

func lift(at: Vector2):
	# A swipe turns the page its own way; anything shorter is a tap.
	var pulled:=at.x-grip.x
	if absf(pulled)>size.x*.05:
		reading=true
		turn(chapter-int(signf(pulled)))
	else: press(grip)

func _input(event):
	if modulate.a<1. or not is_visible_in_tree(): return
	if event is InputEventScreenTouch:
		if event.pressed and finger<0 and not event.canceled:
			finger=event.index
			grip=event.position
		elif not event.pressed and event.index==finger:
			finger=-1
			if not event.canceled: lift(event.position)
	elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.device!=InputEvent.DEVICE_ID_EMULATION:
		if event.pressed: grip=event.position
		else: lift(event.position)
	elif event.is_pressed() and not event.is_echo():
		var by:=0
		if event is InputEventKey: by=int(event.keycode in [KEY_RIGHT,KEY_D,KEY_SPACE])-int(event.keycode in [KEY_LEFT,KEY_A])
		elif event is InputEventJoypadButton: by=int(event.button_index in [JOY_BUTTON_DPAD_RIGHT,JOY_BUTTON_RIGHT_SHOULDER])-int(event.button_index in [JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_LEFT_SHOULDER])
		if by:
			reading=true
			turn(chapter+by)
		elif ready_to_go and ((event is InputEventKey and event.keycode in [KEY_ENTER,KEY_KP_ENTER]) or (event is InputEventJoypadButton and event.button_index in [JOY_BUTTON_A,JOY_BUTTON_START])): go.emit()
	get_viewport().set_input_as_handled()

func _process(delta):
	delta=minf(delta,.1) # a slow frame must not skip a page
	shown=lerpf(shown,part,1.-exp(-delta*3.))
	clock+=delta
	since+=delta
	blend=minf(1.,blend+delta*1.6)
	for i in 3:
		if i>0 and views[i]==null and ResourceLoader.load_threaded_get_status(picture(i))==ResourceLoader.THREAD_LOAD_LOADED: views[i]=ResourceLoader.load_threaded_get(picture(i))
	if not reading and since>DWELL: turn(chapter+1)
	queue_redraw()

func label(words: String,pos: Vector2,px: float,color: Color,align:=HORIZONTAL_ALIGNMENT_LEFT,bold:=false)->float:
	var font: Font=heavy if bold else face
	var wide:=font.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,int(px)).x
	pos.x-={HORIZONTAL_ALIGNMENT_LEFT:0.,HORIZONTAL_ALIGNMENT_CENTER:wide*.5,HORIZONTAL_ALIGNMENT_RIGHT:wide}[align]
	draw_string(font,pos,words,HORIZONTAL_ALIGNMENT_LEFT,-1,int(px),color)
	return wide

# Fills the screen with a picture that drifts slowly sideways, as if seen from something flying past far away.
func scene(i: int,alpha: float):
	var tex: Texture2D=views[i]
	if tex==null or alpha<=0.: return
	var grow:=maxf(size.x/tex.get_width(),size.y/tex.get_height())*1.09
	var full:=Vector2(tex.get_size())*grow
	var spare:=full-size
	var drift:=0. if still else sin(clock*.055+i*2.1)
	draw_texture_rect(tex,Rect2(-spare*Vector2(.5+.5*minf(1.,size.x*.045/maxf(1.,spare.x*.5))*drift,.4),full),false,Color(1,1,1,alpha))

func _draw():
	draw_rect(Rect2(Vector2.ZERO,size),INK)
	if blend<1.: scene(last,1.)
	scene(chapter,1. if views[last]==null else smoothstep(0.,1.,blend))
	draw_texture_rect(shade,Rect2(0,size.y*.36,size.x,size.y*.64),false)
	draw_texture_rect(shade,Rect2(0,0,size.x,-size.y*.3),false,Color(1,1,1,.7)) # a negative height flips it in place
	draw_words()

func draw_words():
	var k:=minf(size.y/900.,size.x/1380.)
	var area:=Rect2(Vector2.ZERO,size)
	if OS.has_feature("mobile"):
		var screen:=Vector2(DisplayServer.screen_get_size())
		var safe:=DisplayServer.get_display_safe_area()
		if safe.has_area(): area=Rect2(Vector2(safe.position)*size/screen,Vector2(safe.size)*size/screen)
	var left:=area.position.x+44.*k
	var right:=area.end.x-44.*k
	var top:=area.position.y+34.*k
	draw_texture_rect(brand,Rect2(left,top,58.*k*brand.get_width()/brand.get_height(),58.*k),false)
	label(place,Vector2(right,top+44.*k),40.*k,WHITE,HORIZONTAL_ALIGNMENT_RIGHT,true)

	var foot:=area.end.y-40.*k
	var story: Array=HISTORY.get(stage,HISTORY.city)[chapter]
	var wide:=minf(right-left,1000.*k)
	var fade:=smoothstep(.3,1.,blend)
	var px:=int(29.*k)
	var tall:=face.get_multiline_string_size(story[2],HORIZONTAL_ALIGNMENT_LEFT,wide,px).y
	var body:=foot-104.*k-tall
	var x:=left
	for i in 3:
		# The three parts of the course, in order; press one to read about it.
		var on: bool=i==chapter
		var name: String=HISTORY.get(stage,HISTORY.city)[i][0]
		var size_x:=label(name,Vector2(x,body-112.*k),23.*k,tint if on else Color(WHITE,.72),HORIZONTAL_ALIGNMENT_LEFT,true)
		draw_rect(Rect2(x,body-100.*k,size_x,4.*k),tint if on else Color(WHITE,.25))
		tabs[i]=Rect2(x-20.*k,body-160.*k,size_x+40.*k,92.*k)
		x+=size_x+44.*k
	label(story[1],Vector2(left,body-24.*k),58.*k,Color(WHITE,fade),HORIZONTAL_ALIGNMENT_LEFT,true)
	draw_multiline_string(face,Vector2(left,body+face.get_ascent(px)),story[2],HORIZONTAL_ALIGNMENT_LEFT,wide,px,-1,Color(WHITE,fade))

	if ready_to_go:
		var pulse:=.5+.5*sin(clock*5.)
		button=Rect2(right-380.*k,foot-92.*k,380.*k,96.*k)
		draw_rect(button,Color(tint,.85+.15*pulse))
		label(continues,button.get_center()+Vector2(0,12.*k),34.*k,INK,HORIZONTAL_ALIGNMENT_CENTER,true)
		label("Ready when you are.",Vector2(left,foot-22.*k),23.*k,WHITE)
		return
	label(text,Vector2(left,foot-22.*k),21.*k,Color(WHITE,.8))
	label("%d%%"%roundi(shown*100.),Vector2(right,foot-22.*k),21.*k,WHITE,HORIZONTAL_ALIGNMENT_RIGHT)
	if first: label("First visit takes longer. Next time is quicker.",Vector2(size.x*.5,foot-22.*k),21.*k,Color(WHITE,.8),HORIZONTAL_ALIGNMENT_CENTER)
	draw_rect(Rect2(left,foot-6.*k,right-left,6.*k),Color(tint,.18))
	draw_rect(Rect2(left,foot-6.*k,(right-left)*clampf(shown,0.,1.),6.*k),tint)
