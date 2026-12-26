extends Control
# The loading screen: distant views of the location and the history of each part of its course, to read while main.gd builds it.
# Flat drawing only, so it needs no 3D shaders of its own. The pictures come from tools/loading_views.gd.
const INK=Color("030610")
const WHITE=Color("f3fbff")
const TINT={"city":Color("4ff5fc"),"preserve":Color("7dff9e"),"moon":Color("cfe0ff"),"ocean":Color("43c8ff"),"hekla":Color("ff9a4d"),"orbit":Color("ffc24f")}
# One chapter for each part of the course, in driving order: name, date, history. Dates up to 2026 are real events.
const HISTORY={
	"city":[
		["UNDERCITY","2049","The blackout of 2049 left the old streets dark for most of a year. When power returned, Strata City was rebuilt upwards, on top of itself. The original roads are still down here, under the rain that drips from every level above."],
		["AEROPORT","2054","Drones and air taxis outgrew the rooftops within five years, so the city gave them a level of their own. The magnetic wall was built to park freight upright. Racers were caught driving along it in its first week."],
		["SKYLINE","2058","The newest towers stand above the weather, tied to the orbital lift. Skyline's two halves were built by rival firms and never joined. The 200 metre gap between them became the most famous jump in the league."]],
	"preserve":[
		["OLD GROWTH","2032","Thirty years ago this whole valley was ash. One stand of giant trees lived through the fires, sheltered by the lake. Every seedling planted here since has come from those survivors."],
		["REWILD","2041","Farmland that never recovered was handed back to the wild. Rangers opened the river, sowed the meadows and built bridges for the herds to cross the road. The seed vault in the canyon holds a copy of all of it."],
		["ALPINE","2055","The glacier had almost gone when the cooling arrays were raised along its edge. It has grown a little every winter since. The road up the headwall was laid to service them, which is why it is so steep."]],
	"moon":[
		["TRANQUILITY","1969","Apollo 11 landed on this plain on 20 July 1969, and its crew spent less than a day on the surface. Today a colony lives here under glass. With no wind to disturb it, the dust beyond the airlock keeps every track ever made."],
		["DUNE SEA","2047","Miners sifted these plains for oxygen and metal and left the spoil in long, soft ridges. The mass driver beside the road threw the cargo into orbit without a rocket. It still does, on every day except race day."],
		["HIGHLANDS","2056","This pale rock is more than four billion years old, the Moon's first crust. Farmers came for the long sunlight and built the Highland Dome. Their short cut home crosses Copernicus, a crater 93 kilometres wide."]],
	"ocean":[
		["STORM WALL","2044","The wall was meant to hold back the sea for a century. It held for eight years. The turbines behind it still turn with each tide, and the broken section was never repaired. It is now the first jump."],
		["THE DEEP","2052","The coast road was still open in 2052, when the last cars drove home through the shallows. A glass tunnel follows its route today, through kelp and reefs that have grown over the streets of the old town."],
		["ABYSS + ASCENT","2059","The trench was surveyed for cables, and the crews found warm vents crowded with life. The people who lost the coast chose to stay above it. They built Halcyon, a city that floats, so no tide can take it from them."]],
	"hekla":[
		["AURORA + ICE","1104","Hekla buried the farms around it in 1104, and medieval writers called it a gateway to hell. The ice over this road keeps a layer of ash from each eruption, so the drop into the crevasse takes you down through the centuries."],
		["THE FOUNDRY","2046","Engineers drilled for heat and broke into a cavern with a lake of magma. They built the foundry around it. Meltwater from the glacier cools the works, and the steam lights every town on the island."],
		["VENT + SUMMIT","2057","The launch rail was a safety line, made to carry crews up the vent faster than the lava could rise. Nobody has needed it since the observatory learned to predict the eruptions. Races are timed to meet one."]],
	"orbit":[
		["SKYHOOK","2051","Rockets lifted everything from this coast until the skyhook opened. Its rings throw a car hard enough to leave the air behind. Freight goes up by day, and once a season the line is cleared for six racers."],
		["RELIC BELT","1957","Sputnik, the first satellite, went up on 4 October 1957. What followed is kept here as a museum: spent rocket stages, a space telescope and a station that people first lived on in 2000. Please don't touch the exhibits."],
		["HIGH ORBIT","2060","The relay rings were hung to pass solar sails from one orbit to the next. The terminal at the end of the line is the newest port in the league, and the only one where the finish is 13 kilometres from the start and a world away."]]}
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
