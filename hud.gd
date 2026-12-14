extends Control
## Reference canvas is 1600 × 900. Keep the vanishing point free for driving.
const WHITE := Color("f3fbff")
const ICE := Color("77f5ff")
const VOLT := Color("dcff41")
const RED := Color("ff615b")
const MINT := Color("6affbe")
const SOFT := Color("c6d7e5")
const LINE := Color("d6f6ff", .34)
const BLACK := Color("030914", .85)
const CENTER := HORIZONTAL_ALIGNMENT_CENTER
const RIGHT := HORIZONTAL_ALIGNMENT_RIGHT
const TURBO := [ICE, Color("4aafff"), Color("ffa143"), Color("f47aff")]

var race
var body := SystemFont.new()
var display := SystemFont.new()
var width := 1600.0
var height := 900.0
var music := true
var toast := 0.0
var daily := false

func _ready():
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for f in [body, display]:
		f.font_names = PackedStringArray(["Avenir Next", "Helvetica Neue", "Arial"])
		f.font_weight = 800 if f == display else 600
		f.font_italic = f == display
	daily = race.track.course_seed == Time.get_date_string_from_system().hash()

func _process(dt):
	if race == null: return
	toast = maxf(0, toast-dt)
	if race.sound and music != race.sound.music_enabled:
		music = race.sound.music_enabled
		toast = 1.7
	queue_redraw()

func label(text:String, x:float, y:float, px:int, color:=WHITE, align:=HORIZONTAL_ALIGNMENT_LEFT, heavy:=false):
	var f := display if heavy else body
	var pos := Vector2(x,y)
	if align != HORIZONTAL_ALIGNMENT_LEFT:
		pos.x -= f.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x * (.5 if align == CENTER else 1.)
	draw_string_outline(f,pos,text,HORIZONTAL_ALIGNMENT_LEFT,-1,px,3,Color(BLACK,.65*color.a))
	draw_string(f,pos,text,HORIZONTAL_ALIGNMENT_LEFT,-1,px,color)

func slash(x:float,y:float,w:float,h:float,c:Color):
	if w < .1: return
	var dx := h*.37
	draw_colored_polygon(PackedVector2Array([Vector2(x+dx,y),Vector2(x+dx+w,y),Vector2(x+w,y+h),Vector2(x,y+h)]),c)

func clock(seconds:float)->String:
	var cs := roundi(seconds*100)
	return "%02d:%02d.%02d" % [floori(cs/6000.),floori(cs%6000/100.),cs%100]

func _draw():
	if not race or size.x < 300 or size.y < 200: return
	var k := minf(size.x/1600.,size.y/900.)
	width = size.x/k
	height = size.y/k
	if (race.controls.touch or race.finished) and race.get_parent().console:
		var ui=race.get_parent().console
		k=ui.k
		width=ui.area.size.x
		height=ui.area.size.y
		draw_set_transform(ui.area.position*k,0,Vector2.ONE*k)
	else: draw_set_transform(Vector2.ZERO,0,Vector2.ONE*k)
	if race.paused:
		return
	elif race.finished:
		if race.result_time < .6:
			label("FINISH",width*.5,height*.3,64,VOLT,CENTER,true)
		else: results()
	else:
		telemetry()
		progress()
		if race.bonnet: windscreen(k)
		elif not race.controls.touch: radar()
		power()
		if race.countdown > 0 or race.elapsed < .48: grid()
		elif race.launch_hint != "":
			label(race.launch_hint,width*.5,206,25,VOLT,CENTER,true)
	if toast > 0:
		label("MUSIC   /   "+("ON" if music else "OFF"),width-48,height-212,17,ICE,RIGHT)

func logo(x:float,y:float):
	draw_texture_rect(preload("res://brand/strata.png"),Rect2(x,y-26,224,32),false)

func telemetry():
	if race.controls.touch:
		var ui=race.get_parent().console
		for x0 in [144,width-378]:
			ui.card(self,Rect2(x0,29,234,120),Color("03112493"),31,Color.TRANSPARENT)
		label("%02d" % race.place,158,96,65,VOLT,HORIZONTAL_ALIGNMENT_LEFT,true)
		label("TRIAL" if race.trial else "/ 06",253,94,22)
		label(clock(race.elapsed),161,133,24)
		label("%03d" % roundi(race.speed*3.6),width-155,96,69,ICE if race.boosting else WHITE,RIGHT,true)
		label("KM/H",width-298,94,17,SOFT,RIGHT)
		label("%.2f KM   /   %03d%%" % [(race.track.length_m-race.distance)/1000.,race.boost*100],width-156,133,20,ICE,RIGHT)
		if race.skill_timer>0: label("%s   ×%d"%[race.skill_name.to_upper(),race.multiplier],width-155,181,23,VOLT,RIGHT,true)
		return
	logo(48,57)
	label("%02d" % race.place,44,135,72,VOLT,HORIZONTAL_ALIGNMENT_LEFT,true)
	label("TIME TRIAL" if race.trial else "/ 06",150,134,23,WHITE,HORIZONTAL_ALIGNMENT_LEFT,true)
	label(clock(race.elapsed),48,179,27)
	if race.pb > 0:
		label("PB    "+clock(race.pb),48,207,17,ICE)
	if race.nemesis != "":
		label("NEMESIS   /   %s   %+.0f M" % [race.nemesis,race.gap],48,245,18,RED)
	var x := width-48
	var tier := 2 if race.distance >= race.track.HIGH else (1 if race.distance >= race.track.MID else 0)
	label(["01   /   UNDERCITY","02   /   AEROPORT","03   /   SKYLINE"][tier],x,57,20,VOLT,RIGHT,true)
	label("%.2f KM   /   %04d M ALT" % [(race.track.length_m-race.distance)/1000.,race.player.global_position.y],x,85,16,WHITE,RIGHT)
	if race.skill_timer > 0:
		var punch := 1.-smoothstep(2.76,3.,race.skill_timer)
		label(race.skill_name.to_upper(),x,152,roundi(36.-punch*8.),WHITE,RIGHT,true)
		label("%d   ×%d" % [race.combo_score,race.multiplier],x,188,26,VOLT,RIGHT,true)
		slash(x-157,201,155,4,LINE)
		slash(x-2.-155.*race.skill_timer/3.,201,155.*race.skill_timer/3.,4,VOLT)
	if race.score > 0: label("%d PTS" % race.score,x,235,16,SOFT,RIGHT)

func progress():
	var cx := width*.5
	var p := clampf(race.distance/race.track.length_m,0.,1.)
	var n: int = race.track.SECTORS
	var stride := 420./n
	for i in n:
		var x := cx-210+i*stride
		slash(x,45,stride-2.,5,LINE)
		var fill := clampf(p*n-i,0.,1.)
		if fill > 0.: slash(x,45,(stride-2.)*fill,5,VOLT)
	var mx := cx-210+420*p
	draw_line(Vector2(mx,40),Vector2(mx,55),WHITE,3.)
	if race.split_timer > 0:
		var delta_text:String = "%+.2f S" % race.split if race.pb > 0 else clock(race.splits.back())
		var tint := (MINT if race.split<=0 else RED) if race.pb > 0 else WHITE
		label("CP %02d    /    %s" % [race.checkpoint,delta_text],cx,99,26,tint,CENTER,true)
	elif race.countdown>0:
		label(("DAILY" if daily else "SPRINT")+"    /    "+race.objective.to_upper(),cx,88,17,WHITE,CENTER)

# Plot actual route samples in the driver's heading frame. Fit on tight bends.
func radar():
	var origin := Vector2(155,height-50 if race.controls.touch else height-90)
	var frame:Transform3D = race.track.frame(race.distance)
	var forward := -frame.basis.z
	forward.y = 0
	forward = forward.normalized()
	var right := forward.cross(Vector3.UP)
	var path := PackedVector2Array()
	var extent := 240.
	for i in range(-6,31):
		var p:Vector3 = race.track.frame(minf(race.track.length_m,race.distance+i*8)).origin-frame.origin
		path.append(Vector2(p.dot(right),-p.dot(forward)))
		extent = maxf(extent,absf(p.dot(right))*1.6)
		if race.distance+i*8 >= race.track.length_m: break
	var scale_m := (116. if race.controls.touch else 167.)/extent
	for i in path.size(): path[i]=origin+path[i]*scale_m
	draw_polyline(path,BLACK,14,true)
	draw_polyline(path,Color(WHITE,.75),6,true)
	for i in (0 if race.trial else race._ai_s.size()):
		var gap:float = race._ai_s[i]-race.distance
		if gap < -48 or gap > 240: continue
		var point:Vector3 = race.track.frame(race._ai_s[i]).origin-frame.origin
		var pos := origin+Vector2(point.dot(right)+race._ai_lane[i],-point.dot(forward))*scale_m
		draw_circle(pos,6,BLACK,true,-1,true)
		draw_circle(pos,4,RED,true,-1,true)
	var o := origin+Vector2(race._lateral*scale_m,0)
	draw_colored_polygon(PackedVector2Array([o+Vector2(0,-13),o+Vector2(10,10),o+Vector2(0,6),o+Vector2(-10,10)]),VOLT)

func windscreen(k:float):
	var camera:Camera3D = race._chase_camera
	for car in race.opponents:
		var p:Vector3 = car.global_position+car.global_basis.y*1.8
		if camera.is_position_behind(p): continue
		var d := camera.global_position.distance_to(p)
		if d > 105: continue
		var pt := camera.unproject_position(p)/k
		var tint := Color(ICE,1.-smoothstep(70.,105.,d))
		label("%.0f M" % d,pt.x,pt.y-15,15,tint,CENTER)
		draw_polyline(PackedVector2Array([pt+Vector2(-9,-6),pt,pt+Vector2(9,-6)]),tint,2,true)
	for side in [-1,1]:
		var pt := Vector2(width*.5+side*190,height*.69)
		for j in 7:
			var off := Vector2(side*j*6,-j*9)
			draw_line(pt+off,pt+off+Vector2(side*(20 if j%3==0 else 10),0),Color(ICE,.7),2)
	label("AR   /   "+str(roundi(race.speed*3.6))+" KM/H",width*.5,height*.71,19,ICE,CENTER,true)
	if race.drafting:
		label("DRAFT   %02d%%" % roundi(100.*minf(1.,race.draft_time)),width*.5,height*.745,16,VOLT,CENTER)

func power():
	if race.controls.touch: return
	var x := width-50
	var y := height-47
	var tint := ICE if race.boosting else VOLT
	label("%03d" % roundi(race.speed*3.6),x-4,y-64,86,ICE if race.boosting else WHITE,RIGHT,true)
	label("KM/H",x-185,y-67,17,SOFT,RIGHT)
	var mode := "OVERBOOST" if race.boosting else "BOOST"
	if race.drafting: mode = "DRAFT   %d%%" % roundi(100.*minf(1.,race.draft_time))
	if race.sling > 0.: mode = "SLINGSHOT"
	if race.boost_chain>1: mode += "   ×%d" % race.boost_chain
	label(mode,x-237,y-14,17,tint)
	label("%03d%%" % roundi(race.boost*100),x,y-14,17,WHITE,RIGHT)
	var bw:float = 240./race.segments
	for i in race.segments:
		slash(x-240+bw*i,y,bw-5,11,LINE)
		var f := clampf(race.boost-i,0.,1.)
		if f>0: slash(x-240+bw*i,y,(bw-5)*f,11,tint)
	if race.distance >= race.track.GAP_START and race.distance < race.track.GAP_END:
		label("AIR   /   %.2f S" % race.airtime,width*.5,y-22,22,ICE,CENTER,true)
	elif race.landing_timer > 0.:
		label("AIR   %.2f S    /    +%d PTS" % [race.airtime,race.air_bonus],width*.5,y-22,22,VOLT,CENTER,true)
	elif race.distance >= race.track.WALL_START and race.distance < race.track.WALL_END:
		label("ELECTRO-ADHESION",width*.5,y-22,19,ICE,CENTER,true)
	elif race.drift_charge>0:
		var c:Color = TURBO[race.drift_tier]
		label("DRIFT   /   %d" % race.drift_tier,width*.5,y-22,21,c,CENTER,true)
		var stages := [0.,.9,1.9,3.]
		for i in 3:
			var sx := width*.5-107+i*72
			slash(sx,y-9,67,6,LINE)
			var fill := clampf(inverse_lerp(stages[i],stages[i+1],race.drift_charge),0.,1.)
			if fill>0: slash(sx,y-9,67*fill,6,c)

func grid():
	var cx := width*.5
	var y := height*.33
	var go:bool = race.countdown <= 0
	label("GO" if go else str(ceili(race.countdown)),cx,y,94,VOLT,CENTER,true)
	if not go:
		label("THROTTLE AT GO",cx,y+36,16,WHITE,CENTER)
		if race.controls.touch: return
		label("WASD   DRIVE       SPACE   DRIFT       SHIFT   BOOST       E   HOP       C   VIEW       ESC   MENU",cx,height-54,16,WHITE,CENTER)

func results():
	draw_rect(Rect2(0,0,width,height),Color(BLACK,.60))
	var x := width*.5-500
	var y := height*.5-280
	race.get_parent().console.card(self,Rect2(x-40,y-44,1080,747),Color(BLACK,.86),34)
	logo(x,y)
	var course := "DAILY" if daily else "SPRINT"
	label("%s    /    %d      ·      RIVALS   %02d" % [course,race.track.course_seed,race.level],x+1000,y,18,SOFT,RIGHT)
	draw_line(Vector2(x,y+26),Vector2(x+1000,y+26),LINE,2)
	label("P%02d    /    FINISH" % race.place,x,y+84,24,VOLT,HORIZONTAL_ALIGNMENT_LEFT,true)
	var tick := 1.-pow(1.-smoothstep(.6,1.4,race.result_time),3.)
	label(clock(race.elapsed*tick),x-4,y+168,61,WHITE,HORIZONTAL_ALIGNMENT_LEFT,true)
	if race.result_time >= 1.4:
		var stamp := 1.-smoothstep(1.4,1.62,race.result_time)
		var color:Color = {"AUTHOR":ICE,"GOLD":Color("ffce52"),"SILVER":WHITE,"BRONZE":Color("ff9c59")}.get(race.medal.to_upper(),SOFT)
		label(race.medal.to_upper(),x+456,y+153,roundi((23+6*stamp) if race.medal.length()>6 else (27+8*stamp)),color,RIGHT,true)
		label(race.goal,x,y+212,21,SOFT)
	if race.new_pb: label("PERSONAL BEST",x+456,y+84,17,MINT,RIGHT)
	draw_line(Vector2(x+500,y+61),Vector2(x+500,y+407),LINE,1)
	for i in 4:
		var star := PackedVector2Array()
		for j in 10:
			star.append(Vector2(x+16+i*44,y+288)+Vector2.UP.rotated(j*PI*.2)*(18 if j%2==0 else 8))
		draw_colored_polygon(star,VOLT if i<race.stars else LINE)
	label("%d PTS" % race.score,x+456,y+296,24,ICE,RIGHT,true)
	label("BONUS    /    "+race.objective.to_upper(),x,y+355,17,SOFT)
	if race.offer: label("Raise rival level?   +10% credits",x,y+401,20,VOLT)
	var rx := x+544
	label("HEAT   ×%.1f" % race.heat,rx,y+84,21,ICE,HORIZONTAL_ALIGNMENT_LEFT,true)
	label("%d CR" % (race.earned if race.earned > 0 else race.credits),rx,y+146,46,WHITE,HORIZONTAL_ALIGNMENT_LEFT,true)
	label("UNBANKED" if race.earned>0 else "BANKED",x+1000,y+141,19,VOLT,RIGHT)
	label("BALANCE    /    %d CR" % race.credits if race.earned>0 else "AVAILABLE BALANCE",rx,y+195,18,SOFT)
	slash(rx,y+262,26,22,Color(race.LIVERY[race.selection]))
	slash(rx+34,y+262,9,22,Color(race.TRAIL[race.selection]))
	label("‹    "+race.cosmetic.to_upper()+"    ›",rx+62,y+283,24,WHITE,HORIZONTAL_ALIGNMENT_LEFT,true)
	var action := "EQUIPPED" if race.equipped else "X    EQUIP"
	if race.price > 0: action = "X    BUY   /   %d CR" % race.price
	label(action,rx,y+325,18,VOLT if race.credits>=race.price else SOFT)
	slash(rx,y+349,452,7,LINE)
	var fill := clampf(float(race.credits)/maxf(1.,race.price),0.,1.) if race.price>0 else 1.
	if fill>0: slash(rx,y+349,452*fill,7,ICE)
	label("GARAGE    /    BROWSE LIVERIES",rx,y+397,16,SOFT)
	draw_line(Vector2(x,y+446),Vector2(x+1000,y+446),LINE,2)
