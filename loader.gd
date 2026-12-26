extends Control
# The loading screen: a short gate run to steer through while main.gd builds the location behind it.
# Flat drawing only, so it needs no 3D shaders of its own and keeps moving while they compile.
const INK=Color("030610")
const WHITE=Color("f3fbff")
const RED=Color("ff615b")
const TINT={"city":Color("4ff5fc"),"preserve":Color("7dff9e"),"moon":Color("cfe0ff"),"ocean":Color("43c8ff"),"hekla":Color("ff9a4d"),"orbit":Color("ffc24f")}
const SECTORS={"city":"UNDERCITY  /  AEROPORT  /  SKYLINE","preserve":"OLD GROWTH  /  REWILD  /  ALPINE","moon":"TRANQUILITY  /  DUNE SEA  /  HIGHLANDS","ocean":"STORM WALL  /  THE DEEP  /  ABYSS + ASCENT","hekla":"AURORA + ICE  /  THE FOUNDRY  /  VENT + SUMMIT","orbit":"SKYHOOK  /  RELIC BELT  /  HIGH ORBIT"}
const RECORD="user://warmup.cfg"
const AHEAD=130. # metres of road drawn
const REACH=5.2 # metres from the middle to the edge of the road

var stage:="city"
var place:=""
var continues:="START RACE"
var text:="LOADING COURSE"
var part:=0. # how much is done
var shown:=0. # the bar eases towards it
var first:=true # this location has not been prepared on this device by this version
var tint:=TINT.city
var face:=SystemFont.new()
var heavy:=SystemFont.new()
var brand: Texture2D=preload("res://brand/strata.png")
var record:=ConfigFile.new()
var version: String=ProjectSettings.get_setting("application/config/version","")

var car:=0. # metres right of the middle
var slide:=0. # sideways speed
var travelled:=0.
var pace:=34.
var gates:=[] # {at, x, wall, done}
var next_gate:=60.
var count:=0
var chain:=0
var best:=0
var flash:=0.
var bump:=0.
var finger:=-1
var grip:=Vector2.ZERO
var pull:=0.
var played:=false
var ready_to_go:=false
var button:=Rect2()
signal go

func _ready():
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter=MOUSE_FILTER_IGNORE
	process_mode=PROCESS_MODE_ALWAYS
	tint=TINT.get(stage,TINT.city)
	for f in [face,heavy]:
		f.font_names=PackedStringArray(["Avenir Next","Helvetica Neue","Arial"])
		f.font_weight=800 if f==heavy else 600
	record.load(RECORD)
	best=record.get_value("run","best",0)
	first=record.get_value("ready",stage,"")!=version

func step(label: String,done: float):
	text=label
	part=maxf(part,done)
	queue_redraw()

# Everything is ready. Whoever is steering finishes on their own terms; everyone else goes straight on.
func finish(wait: bool):
	part=1.
	record.load(RECORD)
	record.set_value("ready",stage,version)
	record.set_value("run","best",best)
	record.save(RECORD)
	if not wait or not played: return
	ready_to_go=true
	await go
	record.set_value("run","best",best)
	record.save(RECORD)

func _input(event):
	if modulate.a<1. or not is_visible_in_tree(): return
	if event is InputEventScreenTouch:
		if event.pressed and not event.canceled:
			if ready_to_go and button.has_point(event.position): go.emit()
			elif finger<0:
				finger=event.index
				grip=event.position
				pull=0.
		elif event.index==finger: release()
	elif event is InputEventScreenDrag:
		if event.index==finger: tug(event.position)
	elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.device!=InputEvent.DEVICE_ID_EMULATION:
		if event.pressed:
			if ready_to_go and button.has_point(event.position): go.emit()
			else:
				finger=99
				grip=event.position
		else: release()
	elif event is InputEventMouseMotion:
		if finger==99: tug(event.position)
	elif ready_to_go and event.is_pressed() and not event.is_echo():
		if (event is InputEventKey and event.keycode in [KEY_ENTER,KEY_KP_ENTER]) or (event is InputEventJoypadButton and event.button_index in [JOY_BUTTON_A,JOY_BUTTON_START]): go.emit()
	get_viewport().set_input_as_handled()

func tug(at: Vector2):
	# The grip follows a long drag, so turning back answers at once.
	var span:=size.x*.09
	pull=clampf((at.x-grip.x)/span,-1.,1.)
	if absf(at.x-grip.x)>span: grip.x=at.x-signf(at.x-grip.x)*span
	if absf(pull)>.15: played=true

func release():
	finger=-1
	pull=0.

func _notification(what):
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_APPLICATION_PAUSED]: release()

func steer()->float:
	var keys:=float(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT))-float(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT))
	var stick:=0.
	for id in Input.get_connected_joypads():
		var v:=Input.get_joy_axis(id,JOY_AXIS_LEFT_X)
		if absf(v)>maxf(.15,absf(stick)): stick=v
	if keys or absf(stick)>.3: played=true
	return clampf(pull+keys+stick,-1.,1.)

func _process(delta):
	delta=minf(delta,.05) # a slow frame must not throw the car past a gate
	shown=lerpf(shown,part,1.-exp(-delta*3.))
	run(delta)
	queue_redraw()

func run(delta: float):
	slide=lerpf(slide,steer()*9.5,1.-exp(-delta*9.))
	car=clampf(car+slide*delta,-REACH+.9,REACH-.9)
	travelled+=pace*delta
	pace=move_toward(pace,minf(58.,34.+chain*1.1),delta*8.)
	flash=maxf(0.,flash-delta*2.4)
	bump=maxf(0.,bump-delta*2.)
	while next_gate<travelled+AHEAD:
		var before: float=gates[-1].x if gates else 0.
		# Always within reach of the last one, with a wall instead now and then once the run is going.
		gates.append({"at":next_gate,"x":clampf(before+randf_range(-4.2,4.2),-3.6,3.6),"wall":count>=8 and randf()<.3,"done":false})
		next_gate+=30.+pace*.25
	for g in gates:
		if g.done or g.at>travelled+5.6: continue # level with the car
		g.done=true
		var off:=absf(car-g.x)
		if g.wall:
			if off<1.75:
				bump=1.
				chain=0
				pace=24.
		elif off<1.55:
			count+=1
			chain+=1
			best=maxi(best,chain)
			flash=1.
		elif played: chain=0
	while gates and gates[0].at<travelled-2.: gates.pop_front()

# A point on the road: metres right of the middle, metres up, metres ahead of the camera.
func at(x: float,y: float,ahead: float)->Vector2:
	var z:=maxf(ahead,1.2)
	var bend:=sin((travelled+z)*.011)*z*z*.0032-sin(travelled*.011)*z*z*.0032
	var f:=size.y*.92/z
	return Vector2(size.x*.5+(x-car*.72+bend)*f,size.y*.36+(3.1-y)*f)

func label(words: String,pos: Vector2,px: float,color: Color,align:=HORIZONTAL_ALIGNMENT_LEFT,bold:=false):
	var font: Font=heavy if bold else face
	var wide:=font.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,int(px)).x
	pos.x-={HORIZONTAL_ALIGNMENT_LEFT:0.,HORIZONTAL_ALIGNMENT_CENTER:wide*.5,HORIZONTAL_ALIGNMENT_RIGHT:wide}[align]
	draw_string(font,pos,words,HORIZONTAL_ALIGNMENT_LEFT,-1,int(px),color)

func _draw():
	draw_rect(Rect2(Vector2.ZERO,size),INK)
	var horizon:=size.y*.36
	for i in 9: draw_rect(Rect2(0,horizon-size.y*.03*(9-i),size.x,size.y*.27+size.y*.03*(9-i)*.2),Color(tint,.010))
	draw_road()
	draw_gates()
	draw_car()
	# Dark edges keep the words readable over the road.
	for i in 8:
		var h:=size.y*.026*(8-i)
		draw_rect(Rect2(0,0,size.x,h),Color(INK,.16))
		draw_rect(Rect2(0,size.y-h,size.x,h),Color(INK,.2))
	draw_words()

func draw_road():
	for i in range(26,-1,-1):
		var a:=i*5.-fposmod(travelled,5.)+1.
		if a+5.<1.4: continue
		var b:=a+2.5
		var fade:=clampf(1.-a/AHEAD,0.,1.)
		draw_line(at(-REACH,0,a),at(REACH,0,a),Color(tint,.16*fade),1.5)
		for side in [-1.,1.]:
			draw_line(at(REACH*side,0,a),at(REACH*side,0,a+5.),Color(tint,.95*fade),clampf(60./a,1.5,9.),true)
			draw_line(at(REACH*side,1.1,a),at(REACH*side,1.1,a+5.),Color(tint,.3*fade),clampf(24./a,1.,4.),true)
			draw_line(at(REACH*side*.33,0,a),at(REACH*side*.33,0,b),Color(WHITE,.22*fade),clampf(20./a,1.,4.),true)
	draw_line(Vector2(0,size.y*.36),Vector2(size.x,size.y*.36),Color(tint,.22),1.5)

func draw_gates():
	for i in range(gates.size()-1,-1,-1):
		var g: Dictionary=gates[i]
		var z: float=g.at-travelled+1.
		if z<2.2: continue
		var fade:=clampf(1.25-z/AHEAD,0.,1.)
		var wide:=clampf(70./z,1.5,12.)
		if g.wall:
			var quad:=PackedVector2Array([at(g.x-1.3,0,z),at(g.x+1.3,0,z),at(g.x+1.3,1.5,z),at(g.x-1.3,1.5,z)])
			draw_colored_polygon(quad,Color(RED,.35*fade))
			quad.append(quad[0])
			draw_polyline(quad,Color(RED,fade),wide*.6,true)
		else:
			var color:=tint.lerp(WHITE,.45)
			var posts:=PackedVector2Array([at(g.x-1.7,0,z),at(g.x-1.7,2.3,z),at(g.x-1.2,2.8,z),at(g.x+1.2,2.8,z),at(g.x+1.7,2.3,z),at(g.x+1.7,0,z)])
			draw_polyline(posts,Color(color,.18*fade),wide*2.6,true)
			draw_polyline(posts,Color(color,fade),wide,true)

func draw_car():
	var z:=6.6
	var lean:=slide*.028
	var shake:=sin(travelled*3.)*bump*.12
	var p:=func(x: float,y: float,ahead:=0.)->Vector2: return at(car+shake+x,y+.42-x*lean,z+ahead)
	var glow:=.55+.2*sin(travelled*.8)
	for r in 4: draw_colored_polygon(PackedVector2Array([p.call(-1.-r*.1,-.34),p.call(1.+r*.1,-.34),p.call(.8,-.34,1.6),p.call(-.8,-.34,1.6)]),Color(tint,.09))
	draw_colored_polygon(PackedVector2Array([p.call(-.92,-.12),p.call(.92,-.12),p.call(.34,.1,2.6),p.call(-.34,.1,2.6)]),Color("2c4468"))
	draw_colored_polygon(PackedVector2Array([p.call(-.92,-.12),p.call(-.78,.2),p.call(.78,.2),p.call(.92,-.12)]),Color("14233c"))
	draw_colored_polygon(PackedVector2Array([p.call(-.36,.2),p.call(-.24,.5,.5),p.call(.24,.5,.5),p.call(.36,.2)]),Color("5479a6"))
	draw_polyline(PackedVector2Array([p.call(-.98,.44),p.call(-.92,.36),p.call(.92,.36),p.call(.98,.44)]),tint,4.,true)
	for x in [-.55,.55]:
		draw_line(p.call(x-.24,.04),p.call(x+.24,.04),Color(tint,glow),9.,true)
		draw_line(p.call(x-.2,.04),p.call(x+.2,.04),WHITE,3.5,true)
	if flash>0.: draw_arc(p.call(0.,.3),size.y*(.12+.2*(1.-flash)),0.,TAU,48,Color(tint,flash*.7),5.,true)
	if bump>0.: draw_rect(Rect2(Vector2.ZERO,size),Color(RED,bump*.10))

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
	label(place,Vector2(left,top+128.*k),46.*k,WHITE,HORIZONTAL_ALIGNMENT_LEFT,true)
	label(SECTORS.get(stage,""),Vector2(left,top+162.*k),21.*k,tint)
	if count>0:
		label(str(chain),Vector2(right,top+66.*k),84.*k,WHITE.lerp(tint,flash),HORIZONTAL_ALIGNMENT_RIGHT,true)
		label("GATES IN A ROW",Vector2(right,top+100.*k),21.*k,tint,HORIZONTAL_ALIGNMENT_RIGHT)
		label("BEST %d"%best,Vector2(right,top+130.*k),21.*k,Color(WHITE,.75),HORIZONTAL_ALIGNMENT_RIGHT)
	var foot:=area.end.y-40.*k
	if ready_to_go:
		var pulse:=.5+.5*sin(Time.get_ticks_msec()*.005)
		button=Rect2(right-380.*k,foot-92.*k,380.*k,96.*k)
		draw_rect(button,Color(tint,.85+.15*pulse))
		label(continues,button.get_center()+Vector2(0,12.*k),34.*k,INK,HORIZONTAL_ALIGNMENT_CENTER,true)
		return
	if not played:
		var touch:=DisplayServer.is_touchscreen_available()
		label("DRAG LEFT OR RIGHT TO STEER THROUGH THE GATES" if touch else "STEER THROUGH THE GATES WITH THE ARROW KEYS OR STICK",Vector2(size.x*.5,size.y*.28),27.*k,WHITE,HORIZONTAL_ALIGNMENT_CENTER,true)
	label(text,Vector2(left,foot-22.*k),21.*k,WHITE)
	label("%d%%"%roundi(shown*100.),Vector2(right,foot-22.*k),21.*k,WHITE,HORIZONTAL_ALIGNMENT_RIGHT)
	if first: label("First visit takes longer. Next time is quicker.",Vector2(size.x*.5,foot-22.*k),21.*k,Color(WHITE,.75),HORIZONTAL_ALIGNMENT_CENTER)
	draw_rect(Rect2(left,foot-6.*k,right-left,6.*k),Color(tint,.18))
	draw_rect(Rect2(left,foot-6.*k,(right-left)*clampf(shown,0.,1.),6.*k),tint)
