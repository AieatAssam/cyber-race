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
var assist_toast := 0.0
# Vignettes anchored on the screen edges behind the telemetry, so small text survives bright skies and snow.
var shade := GradientTexture2D.new()
var last_place := 0
var place_shift := 0
var place_flash := 0.

const SECTOR_NAMES = {
	"city":["01   /   UNDERCITY","02   /   AEROPORT","03   /   SKYLINE"],
	"moon":["01   /   TRANQUILITY","02   /   DUNE SEA","03   /   HIGHLANDS"],
	"ocean":["01   /   STORM WALL","02   /   THE DEEP","03   /   ABYSS + ASCENT"],
	"hekla":["01   /   AURORA + ICE","02   /   THE FOUNDRY","03   /   VENT + SUMMIT"],
	"preserve":["01   /   OLD GROWTH","02   /   REWILD","03   /   ALPINE"],
	"orbit":["01   /   SKYHOOK","02   /   RELIC BELT","03   /   HIGH ORBIT"]
}

func _ready():
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for f in [body, display]:
		f.font_names = PackedStringArray(["Avenir Next", "Helvetica Neue", "Arial"])
		f.font_weight = 800 if f == display else 600
		f.font_italic = f == display
	shade.gradient = Gradient.new()
	shade.gradient.offsets = PackedFloat32Array([0.,.25,.5,.75,1.])
	shade.gradient.colors = PackedColorArray([Color(BLACK,1.),Color(BLACK,.85),Color(BLACK,.5),Color(BLACK,.15),Color(BLACK,0.)])
	shade.fill = GradientTexture2D.FILL_RADIAL
	shade.fill_from = Vector2(.5,.5)
	shade.fill_to = Vector2(1.,.5)

func scrim(x:float, y:float, rx:float, ry:float, a:=.55):
	draw_texture_rect(shade,Rect2(x-rx,y-ry,rx*2,ry*2),false,Color(1,1,1,a))

# Announce a change of position: a punch on the number, the places gained or lost and a low tone on a loss.
func _track_place(dt):
	place_flash = maxf(0.,place_flash-dt)
	if race.countdown > 0 or race.finished or race.elapsed < 1.:
		last_place = race.place
		place_flash = 0.
	elif race.place != last_place and place_flash < 1.2 and not race.paused:
		place_shift = last_place-race.place
		last_place = race.place
		place_flash = 1.6
		if place_shift < 0 and race.sound: race.sound.ui("tick",.6,.35)

func _process(dt):
	if race == null: return
	toast = maxf(0, toast-dt)
	assist_toast = maxf(0, assist_toast-dt)
	if race.sound and music != race.sound.music_enabled:
		music = race.sound.music_enabled
		toast = 1.7
	_track_place(dt)
	var ui = race.get_parent().console
	self_modulate.a = smoothstep(0.,.3,ui.reveal) if ui and race.finished and ui.revealed() else 1.
	queue_redraw()

func label(text:String, x:float, y:float, px:int, color:=WHITE, align:=HORIZONTAL_ALIGNMENT_LEFT, heavy:=false):
	var f := display if heavy else body
	var pos := Vector2(x,y)
	if align != HORIZONTAL_ALIGNMENT_LEFT:
		pos.x -= f.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x * (.5 if align == CENTER else 1.)
	if px <= 30:
		# A shadow that hugs the letters: a pad behind the words shows as a smudge on a bright sky.
		for edge in [14,9,6]: draw_string_outline(f,pos+Vector2(0,1),text,HORIZONTAL_ALIGNMENT_LEFT,-1,px,edge,Color(BLACK,.13*color.a))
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
	# Phones keep the safe-area layout even when a gamepad takes over from touch, or telemetry slides under the cutout.
	if (race.controls.touch or race.finished or OS.has_feature("mobile")) and race.get_parent().console:
		var ui=race.get_parent().console
		k=ui.k
		width=ui.area.size.x
		height=ui.area.size.y
		draw_set_transform(ui.area.position*k,0,Vector2.ONE*k)
	else: draw_set_transform(Vector2.ZERO,0,Vector2.ONE*k)
	if race.paused:
		return
	elif race.finished:
		var ui=race.get_parent().console
		if ui and ui.revealed(): results(ui.reveal)
		else: honour()
	else:
		telemetry()
		progress()
		if race.bonnet: windscreen(k)
		elif not race.controls.touch: radar()
		if not race.bonnet: power()
		if race.wreck_timer > 0.:
			var cx := width*.5
			var cy := height*.245
			draw_rect(Rect2(cx-213,cy-27,426,54),Color("031124ea"))
			label("REBUILDING    /    TURBO LOCKED    %.1f s" % race.wreck_timer,cx,cy+3,19,ICE,CENTER,true)
			slash(cx-192,cy+14,384,5,LINE)
			if race.repair_progress>0.: slash(cx-192,cy+14,384*race.repair_progress,5,ICE)
		if not race.controls.touch:
			draw_keycap_pill(self, Vector2(48, height - 44), "Y" if race.controls.gamepad else "V / C", "COCKPIT" if not race.bonnet else "CHASE")
		if race.sound != null and race.sound.copilot_timer > 0.0:
			var cp_text: String = "COPILOT  //  " + race.sound.copilot_line
			var cp_w := body.get_string_size(cp_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 48.0
			var cp_rect := Rect2(width * 0.5 - cp_w * 0.5, 134.0 if race.track.stage == "orbit" and race.distance >= 3200. else 112.0, cp_w, 30.0) # below the relay count
			var cp_box := StyleBoxFlat.new()
			cp_box.bg_color = Color("06182cd9")
			cp_box.set_corner_radius_all(15)
			cp_box.set_border_width_all(1)
			cp_box.border_color = Color("4ff5fc99")
			draw_style_box(cp_box, cp_rect)
			var wave_h := 4.0 + 4.0 * absf(sin(race.elapsed * 18.0))
			draw_line(Vector2(cp_rect.position.x + 16, cp_rect.get_center().y - wave_h), Vector2(cp_rect.position.x + 16, cp_rect.get_center().y + wave_h), ICE, 2.5, true)
			draw_line(Vector2(cp_rect.position.x + 22, cp_rect.get_center().y - wave_h * 0.6), Vector2(cp_rect.position.x + 22, cp_rect.get_center().y + wave_h * 0.6), VOLT, 2.5, true)
			label(cp_text, cp_rect.position.x + 32, cp_rect.position.y + 21, 15, ICE, HORIZONTAL_ALIGNMENT_LEFT, true)
		if race.countdown > 0 or race.elapsed < .48: grid()
		elif race.launch_hint != "":
			label(race.launch_hint,width*.5,206,25,VOLT,CENTER,true)
	if toast > 0:
		label("MUSIC   /   "+("ON" if music else "OFF"),width-48,height-212,17,ICE,RIGHT)
	if assist_toast > 0 and not race.paused:
		var lvl: int = race.assist_level()
		var txt: String = "STEERING ASSIST  /  " + ["OFF","LIGHT","FULL"][lvl]
		if lvl != race.controls.options.get("Steering Assist",1): txt += "  (TOUCH MINIMUM)"
		label(txt,width*.5,height*.30,24,Color(VOLT,minf(1.,assist_toast*2.)),CENTER,true)

func logo(x:float,y:float):
	draw_texture_rect(preload("res://brand/strata.png"),Rect2(x,y-26,224,32),false)

func telemetry():
	if race.controls.touch:
		var ui=race.get_parent().console
		for x0 in [144,width-378]:
			ui.card(self,Rect2(x0,29,234,140),Color("03112493"),31,Color.TRANSPARENT)
		label("%02d" % race.place,158,96,_place_size(65),_place_tint(),HORIZONTAL_ALIGNMENT_LEFT,true)
		label("TRIAL" if race.trial else "/ 06",266 if place_flash>1.3 else 253,94,22)
		label(clock(race.elapsed),161,133,24)
		label("%03d" % race.controls.speed(race.speed),width-155,96,69,ICE if race.boosting else WHITE,RIGHT,true)
		label(race.controls.speed_unit(),width-298,94,17,SOFT,RIGHT)
		label("%s  /  %03d%%%s" % [race.controls.far(race.track.length_m-race.distance),race.boost*100," RDY" if race.boost_ready else ""],width-156,133,18,VOLT if race.boost_ready else SOFT,RIGHT)
		if race.health < 0.99:
			label("HULL %03d%%" % roundi(race.health*100.),width-156,157,16,MINT if race.health>=0.7 else (Color("ffa143") if race.health>=0.35 else RED),RIGHT)
		if race.skill_timer>0: label("%s   ×%d"%[race.skill_name.to_upper(),race.multiplier],width-155,194,23,VOLT,RIGHT,true)
		_place_cue(290,66)
		return
	scrim(0,0,640,430,.46)
	scrim(width,0,700,430,.46)
	scrim(width*.5,0,460,110,.3)
	logo(48,57)
	label("%02d" % race.place,44,135,_place_size(72),_place_tint(),HORIZONTAL_ALIGNMENT_LEFT,true)
	_place_cue(154,100)
	label("TIME TRIAL" if race.trial else "/ 06",150,134,23,WHITE,HORIZONTAL_ALIGNMENT_LEFT,true)
	label(clock(race.elapsed),48,179,27)
	if race.pb > 0:
		label("PB    "+clock(race.pb),48,207,17,ICE)
	if race.nemesis != "":
		label("NEMESIS   /   %s   %+.0f M" % [race.nemesis,race.gap],72,245,18,WHITE)
		slash(50,230,9,17,RED)
	var x := width-48
	var tier := 2 if race.distance >= race.track.HIGH else (1 if race.distance >= race.track.MID else 0)
	label(SECTOR_NAMES[race.track.stage][tier],x,57,20,VOLT,RIGHT,true)
	if race.track.stage == "orbit":
		var altitude := 100.*smoothstep(1820.,3650.,race.distance)+310.*smoothstep(3650.,4520.,race.distance)
		if race.distance>=3200.:
			var hint := "RELAY LINKS   %d / %d" % [race.relay_hits,race.track.RELAYS.size()]
			if race.distance<4470.:
				var key := "JUMP" if race.controls.touch else ("A" if race.controls.gamepad else OS.get_keycode_string(race.controls.keys.Hop))
				hint = "HOLD %s TO CLIMB   /   RELEASE TO DIVE" % key
			label(hint,width*.5,120,17,VOLT,CENTER,true)
		label("%s TO GO   /   %d %s ALT" % [race.controls.far(race.track.length_m-race.distance),roundi(altitude/1.609344) if race.controls.miles else roundi(altitude),"MI" if race.controls.miles else "KM"],x,85,16,WHITE,RIGHT)
		label(race.get_parent().get_node("City").zone(race.distance),x,108,16,ICE,RIGHT,true)
	else:
		label("%s TO GO   /   %s ALT" % [race.controls.far(race.track.length_m-race.distance),race.controls.height(race.player.global_position.y)],x,85,16,WHITE,RIGHT)
	if race.track.stage == "moon":
		var city = race.get_parent().get_node_or_null("City")
		var zone: String = city.zone(race.distance) if city and city.has_method("zone") else ""
		if race.track.vacuum(race.distance) > 0.:
			label("VACUUM   /   0.00 KPA   /   " + zone,x,108,16,RED,RIGHT,true)
		else:
			label("PRESSURISED   /   101 KPA   /   " + zone,x,108,16,ICE,RIGHT)
	elif race.track.stage == "ocean":
		var city = race.get_parent().get_node_or_null("City")
		var zone: String = city.zone(race.distance) if city and city.has_method("zone") else ""
		var depth := maxf(0., -race.player.global_position.y)
		if race.track.submerged(race.distance) > 0.:
			label("DEPTH %03d M   /   %.1f BAR   /   " % [depth, 1.+depth*.1] + zone,x,108,16,ICE,RIGHT,true)
		else:
			label("SURFACE   /   " + zone,x,108,16,WHITE,RIGHT)
	elif race.track.stage == "hekla":
		var city = race.get_parent().get_node_or_null("City")
		var zone: String = city.zone(race.distance) if city and city.has_method("zone") else ""
		var breach: float = race.track.HEKLA_BREACH
		if race.distance >= breach and race.distance < race.track.GAP_START:
			var hull := 1180. * smoothstep(breach - 60., breach + 210., race.distance)
			hull += 240. * smoothstep(8200., 10500., race.distance)
			label("HULL %04d C   /   HEAT SHIELD   /   " % roundi(hull) + zone,x,108,16,RED,RIGHT,true)
		else:
			var air := -41 if race.distance < 2900. else -56
			if race.distance >= 2900. and race.distance < breach:
				air = roundi(lerpf(-12., 125., race.track.hekla_heat(race.distance)))
			label("AIR %+03d C   /   " % air + zone,x,108,16,ICE,RIGHT)
	if race.skill_timer > 0:
		var punch := 1.-smoothstep(2.76,3.,race.skill_timer)
		label(race.skill_name.to_upper(),x,152,roundi(36.-punch*8.),WHITE,RIGHT,true)
		label("%d   ×%d" % [race.combo_score,race.multiplier],x,188,26,VOLT,RIGHT,true)
		slash(x-157,201,155,4,LINE)
		slash(x-2.-155.*race.skill_timer/3.,201,155.*race.skill_timer/3.,4,VOLT)
	if race.score > 0: label("%d PTS" % race.score,x,235,16,SOFT,RIGHT)

func _place_size(px:int) -> int:
	var still: bool = race.controls.options.get("Reduced motion",0)
	return px if still else px+roundi(22.*smoothstep(1.3,1.6,place_flash))

func _place_tint() -> Color:
	return VOLT if place_flash <= 0. else (MINT if place_shift > 0 else RED)

func _place_cue(x:float, y:float):
	if place_flash <= 0.: return
	label("%s %d" % ["▲" if place_shift > 0 else "▼",absi(place_shift)],x,y,26,Color(_place_tint(),minf(1.,place_flash*2.)),HORIZONTAL_ALIGNMENT_LEFT,true)

func progress():
	var cx := width*.5
	var p := clampf(race.distance/race.track.length_m,0.,1.)
	var n: int = race.track.SECTORS
	var flux: bool = race.track.course_seed == race.track.FLUX_SEED
	var hints: bool = flux or race.controls.touch
	if hints:
		race.get_parent().console.card(self,Rect2(cx-234,25,468,84),Color("031124b8"),26,Color.TRANSPARENT)
	var stride := 420./n
	# A dark bed keeps the bar readable when it crosses a lit sign or the sun.
	draw_rect(Rect2(cx-216,41,432,13),Color(.01,.03,.05,.78))
	for i in n:
		var x := cx-210+i*stride
		slash(x,45,stride-2.,5,LINE)
		var fill := clampf(p*n-i,0.,1.)
		if fill > 0.: slash(x,45,(stride-2.)*fill,5,VOLT)
	var mx := cx-210+420*p
	draw_line(Vector2(mx,40),Vector2(mx,55),WHITE,3.)
	var hits: int = race._pads_hit.size()
	var next_lane := ""
	if hints:
		for pad in race.track.PADS:
			var gap: float = pad[0]-race.distance
			if gap < 0.: continue
			if gap < 300.:
				next_lane = "    %s  %s" % [("◀" if pad[1]<0 else "▶" if pad[1]>0 else "▲"),race.controls.near(gap)]
			break
	if flux:
		for span in race.track.flux_spans:
			if race.distance>=span[0]-125. and race.distance<span[1]:
				var title: String=preload("res://flux_span.gd").THEMES[race.track.stage][0]
				var gap: float=span[0]-race.distance
				var cue: String="  /  "+race.controls.near(gap) if gap>0. else "  /  AIR"
				label(title+cue,cx,90,23,VOLT,CENTER,true)
				return
	if race.split_timer > 0 and next_lane.is_empty() and race.pad_flash<=0.:
		var delta_text:String = "%+.2f S" % race.split if race.pb > 0 else clock(race.splits.back())
		var tint := (MINT if race.split<=0 else RED) if race.pb > 0 else WHITE
		label("CP %02d    /    %s" % [race.checkpoint,delta_text],cx,99,26,tint,CENTER,true)
	elif race.countdown>0:
		var mode := "FLUX TOUR" if flux else ("CAMPAIGN" if race.get_parent().tour_index>=0 else "TIME TRIAL" if race.trial else "RACE")
		label(mode+"    /    "+("EVERY 4 BOOST PADS PAYS 50 CR" if flux else "BONUS STAR:  "+race.objective.to_upper()),cx,88,17,WHITE,CENTER)
	elif hints or race.pad_flash>0.:
		var tint := VOLT if race.pad_flash>0. else ICE
		label("PADS  %02d    /    BEST  %02d%s" % [hits,maxi(hits,race.pad_best),next_lane],cx,89,24,tint,CENTER,true)
		for i in 4:
			slash(cx-63+i*33,99,28,4,tint if i<hits%4 or (hits%4==0 and race.pad_flash>0.) else LINE)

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

func power():
	if race.controls.touch: return
	var x := width-50
	var y := height-47
	var ready_pulse := 0.55 + 0.45 * sin(race.elapsed * 9.0)
	var tint := ICE if race.boosting else (VOLT if race.boost_ready else Color(SOFT, 0.45))
	scrim(width,height,460,330,.4)
	label("%03d" % race.controls.speed(race.speed),x-4,y-106,86,ICE if race.boosting else WHITE,RIGHT,true)
	label(race.controls.speed_unit(),x-185,y-109,17,SOFT,RIGHT)
	# Boost availability badge
	var boost_key := "RB" if race.controls.gamepad else OS.get_keycode_string(race.controls.keys.get("Boost", KEY_SHIFT)).to_upper()
	if race.boost_just_ready > 0.0 and not race.boosting:
		var flash_a := clampf(race.boost_just_ready, 0.0, 1.0) * 0.32
		slash(x-242, y-94, 242, 26, Color(ICE, flash_a))
	if race.wreck_timer>0.:
		label("BOOST OFFLINE",x-237,y-74,15,ICE)
	elif race.boosting:
		label("OVERBOOST  //  4.5 MW", x-237, y-74, 15, ICE, HORIZONTAL_ALIGNMENT_LEFT, true)
	elif race.boost_ready:
		var b_lbl: String = ("FULL BOOST  [%s]" if race.boost >= 0.99 else "BOOST READY  [%s]") % boost_key
		label(b_lbl, x-237, y-74, 15, VOLT.lerp(ICE, ready_pulse if race.boost >= 0.99 else 0.35), HORIZONTAL_ALIGNMENT_LEFT, true)
	else:
		label("BOOST CHARGING", x-237, y-74, 15, SOFT)

	# The jump's own charge, above the speed.
	if race.track.stage != "orbit" or race.distance < 3200.:
		var full: bool = race.jump_charge >= 1.
		var jump_key := "A" if race.controls.gamepad else OS.get_keycode_string(race.controls.keys.Hop).to_upper()
		label("JUMP  [%s]" % jump_key if full else "JUMP CHARGING",x-237,y-194,15,VOLT if full else SOFT)
		slash(x-106,y-201,104,6,LINE)
		if race.jump_charge>0.: slash(x-106,y-201,104*race.jump_charge,6,VOLT if full else ICE)

	# The line above already names the boost state; this one only adds what is stacked on it.
	var mode := ""
	if race.drafting: mode = "DRAFT   %d%%" % roundi(100.*minf(1.,race.draft_time))
	if race.sling > 0.: mode = "SLINGSHOT"
	if race.boost_chain>1: mode += ("   " if mode else "CHAIN   ")+"×%d" % race.boost_chain
	label(mode,x-237,y-50,16,tint)
	label("%03d%%" % roundi(race.boost*100),x,y-50,16,WHITE if race.boost_ready else SOFT,RIGHT)
	var bw:float = 240./race.segments
	for i in race.segments:
		slash(x-240+bw*i,y-38,bw-5,11,LINE)
		var f := clampf(race.boost-i,0.,1.)
		if f>0: slash(x-240+bw*i,y-38,(bw-5)*f,11,tint)
	# Minimum ignition threshold marker at 25% of segment 0
	var min_x: float = x - 240.0 + bw * race.BOOST_MIN
	draw_line(Vector2(min_x, y-41), Vector2(min_x, y-24), Color(WHITE, 0.85), 2.0)

	# Active Aero & Hull Integrity rows neatly aligned below Boost bar
	var aero_col: Color = ICE if race.aero_mode in ["DRS LOW-DRAG","WALL CLAMP"] else (RED if race.aero_mode == "AIRBRAKE" else (VOLT if race.aero_mode == "SLIPSTREAM" else (MINT if race.aero_mode == "HIGH DOWNFORCE" else SOFT)))
	var aero_short: String = {"HIGH DOWNFORCE":"DOWNFORCE","DRS LOW-DRAG":"DRS","WALL CLAMP":"WALL LOCK","SLIPSTREAM":"DRAFT","VACUUM  /  NO AERO":"VACUUM"}.get(race.aero_mode, race.aero_mode)
	label("AERO  " + aero_short, x-237, y-12, 15, aero_col)
	var df_frac := clampf(race.aero_downforce / 1.4, 0.0, 1.0)
	slash(x-58, y-20, 58, 6, LINE)
	if df_frac > 0.0: slash(x-58, y-20, 58.0 * df_frac, 6, aero_col)

	var hull_col: Color = MINT if race.health >= 0.70 else (Color("ffa143") if race.health >= 0.35 else (RED if sin(race.elapsed * 18.0) > 0.0 else Color(RED, 0.45)))
	if race.damage_flash > 0.0: hull_col = RED
	if race.wreck_timer > 0.: hull_col = ICE
	label("HULL  %03d%%" % roundi(race.health * 100.0), x-237, y+8, 15, hull_col)
	for i in 5:
		var sx := x - 130.0 + i * 26.0
		slash(sx, y, 22.0, 6.0, LINE)
		var seg_h := clampf(race.health * 5.0 - float(i), 0.0, 1.0)
		if seg_h > 0.0: slash(sx, y, 22.0 * seg_h, 6.0, hull_col)


	if race.track.airborne(race.distance):
		label("AIR   /   %.2f S" % race.airtime,width*.5,y-22,22,ICE,CENTER,true)
	elif race.landing_timer > 0.:
		label("AIR   %.2f S    /    +%d PTS" % [race.airtime,race.air_bonus],width*.5,y-22,22,VOLT,CENTER,true)
	elif race.wall_adhesion > 0.02:
		# World-horizon artificial inclinometer conveying 90-degree wall roll
		var road: Transform3D = race.track.frame(race.distance)
		var roll_ang := atan2(road.basis.x.y, road.basis.y.y)
		var gc := Vector2(width * 0.5, y - 58.0)
		var gr := 26.0
		draw_circle(gc, gr, Color(BLACK, 0.52))
		draw_arc(gc, gr, 0.0, TAU, 36, Color(ICE, 0.65), 2.0, true)
		var h_dir := Vector2(cos(roll_ang), sin(roll_ang))
		draw_line(gc - h_dir * (gr - 4.0), gc + h_dir * (gr - 4.0), VOLT, 2.5, true)
		var up_n := Vector2(-sin(roll_ang), cos(roll_ang))
		draw_line(gc, gc - up_n * 11.0, Color(VOLT, 0.8), 2.0, true)
		draw_polyline(PackedVector2Array([gc + Vector2(-13, 0), gc + Vector2(-5, 0), gc + Vector2(0, 4), gc + Vector2(5, 0), gc + Vector2(13, 0)]), WHITE, 2.0, true)
		label(("MASS DRIVER  //  %02d° ASCENT  //  MAG-CLAMP LOCK" if race.track.stage=="orbit" else "ELECTRO-ADHESION  //  %02d° WALL  //  MAG-CLAMP LOCK") % roundi(race.wall_angle_deg), width * 0.5, y - 16, 17, ICE, CENTER, true)
	elif race.drift_charge>0:
		var c:Color = TURBO[race.drift_tier]
		label("SLIDE   /   %d" % race.drift_tier,width*.5,y-22,21,c,CENTER,true)
		var stages := [0.,.9,1.9,3.]
		for i in 3:
			var sx := width*.5-107+i*72
			slash(sx,y-9,67,6,LINE)
			var fill := clampf(inverse_lerp(stages[i],stages[i+1],race.drift_charge),0.,1.)
			if fill>0: slash(sx,y-9,67*fill,6,c)

func _key_name(k_code: int, fallback: String) -> String:
	var s := OS.get_keycode_string(k_code).to_upper()
	return fallback if s.is_empty() else s

const PAD_PAIRS := [["LS","Steer"],["RT","Throttle"],["LT","Brake"],["RB","Boost"],["A","Jump"],["Y","Cockpit"],["LB","Assist"],["START","Menu"]]

func _control_pairs() -> Array:
	if race.controls.gamepad: return PAD_PAIRS
	var keys: Dictionary = race.controls.keys
	var drive_keys := "%s%s%s%s" % [
		_key_name(keys.get("Gas", KEY_W), "W"),
		_key_name(keys.get("Left", KEY_A), "A"),
		_key_name(keys.get("Brake", KEY_S), "S"),
		_key_name(keys.get("Right", KEY_D), "D"),
	]
	return [
		[drive_keys, "Drive"],
		[_key_name(keys.get("Boost", KEY_SHIFT), "SHIFT"), "Boost"],
		[_key_name(keys.get("Hop", KEY_SPACE), "SPACE"), "Jump"],
		["V / C", "Cockpit"],
		["T", "Assist"],
		["F11", "Fullscreen"],
		["ESC", "Menu"],
	]

func draw_keycap_pill(canvas: Control, pos: Vector2, key_txt: String, desc_txt: String, px: int = 14) -> float:
	var kw := display.get_string_size(key_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 16.0
	var kh := float(px) + 10.0
	var box := StyleBoxFlat.new()
	box.bg_color = Color("092238e6")
	box.set_corner_radius_all(6)
	box.set_border_width_all(1)
	box.border_color = Color("4ff5fccc")
	canvas.draw_style_box(box, Rect2(pos.x, pos.y, kw, kh))
	canvas.draw_string(display, Vector2(pos.x + 8.0, pos.y + kh - 6.0), key_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, px, VOLT)
	var dw := body.get_string_size(desc_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	canvas.draw_string_outline(body, Vector2(pos.x + kw + 8.0, pos.y + kh - 6.0), desc_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 3, Color(BLACK, 0.72))
	canvas.draw_string(body, Vector2(pos.x + kw + 8.0, pos.y + kh - 6.0), desc_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color("eef7ff"))
	return kw + 8.0 + dw

func draw_controls_strip(canvas: Control, cx: float, y: float) -> void:
	var items := _control_pairs()
	var gap := 22.0
	var total_w := 0.0
	var widths := []
	for item in items:
		var kw := display.get_string_size(item[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 16.0
		var dw := body.get_string_size(item[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		var w_item := kw + 8.0 + dw
		widths.append(w_item)
		total_w += w_item
	total_w += gap * float(items.size() - 1)
	var cur_x := cx - total_w * 0.5
	for i in items.size():
		draw_keycap_pill(canvas, Vector2(cur_x, y - 18.0), items[i][0], items[i][1], 14)
		cur_x += widths[i] + gap

func draw_controls_card(canvas: Control, rect: Rect2) -> void:
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color("051329dc")
	panel.set_corner_radius_all(32)
	panel.corner_detail = 12
	panel.set_border_width_all(1)
	panel.border_color = Color("b6f7ff30")
	canvas.draw_style_box(panel, rect)
	canvas.draw_string(display, Vector2(rect.position.x + 30.0, rect.position.y + 44.0), "CONTROLS  //  GAMEPAD" if race.controls.gamepad else "CONTROLS  //  HOTKEYS", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, ICE)
	canvas.draw_line(Vector2(rect.position.x + 30.0, rect.position.y + 58.0), Vector2(rect.end.x - 30.0, rect.position.y + 58.0), Color("4ff5fc44"), 1.5)
	var keys: Dictionary = race.controls.keys
	var drive_keys := "%s / %s / %s / %s" % [
		_key_name(keys.get("Gas", KEY_W), "W"),
		_key_name(keys.get("Left", KEY_A), "A"),
		_key_name(keys.get("Brake", KEY_S), "S"),
		_key_name(keys.get("Right", KEY_D), "D"),
	]
	var rows := [
		[drive_keys, "Steer & Throttle / Brake"],
		[_key_name(keys.get("Boost", KEY_SHIFT), "SHIFT"), "Engage Boost / Overboost"],
		[_key_name(keys.get("Hop", KEY_SPACE), "SPACE"), "Jump & Dash"],
		["V / C / TAB", "Switch Chase / Cockpit View"],
		["R / M", "Quick Restart / Toggle Music"],
		["T / LB", "Cycle Steering Assist"],
		["F11", "Toggle Fullscreen"],
		["ESC", "Pause / Resume"],
	]
	if race.controls.gamepad: rows = PAD_PAIRS
	var badge_box := StyleBoxFlat.new()
	badge_box.bg_color = Color("092238ee")
	badge_box.set_corner_radius_all(8)
	badge_box.set_border_width_all(1)
	badge_box.border_color = Color("4ff5fcbb")
	for i in rows.size():
		var ry := rect.position.y + 82.0 + float(i) * 48.0
		var key_rect := Rect2(rect.position.x + 30.0, ry, 168.0, 32.0)
		canvas.draw_style_box(badge_box, key_rect)
		canvas.draw_string(display, Vector2(key_rect.position.x + 8.0, ry + 22.0), rows[i][0], HORIZONTAL_ALIGNMENT_CENTER, 152.0, 15, VOLT)
		canvas.draw_string(body, Vector2(rect.position.x + 216.0, ry + 22.0), rows[i][1], HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 242.0, 18, Color("eef7ff"))

func grid():
	var cx := width*.5
	var y := height*.30
	var go:bool = race.countdown <= 0
	if race.countdown>3.:
		label(race.get_parent().LOCATIONS[race.track.stage],cx,y,41,WHITE,CENTER,true)
	else:
		for side in [-1,1]:
			for i in 3:
				var lit:bool=race.countdown<=3.-i
				var shade:=MINT if go else (VOLT if lit else Color("455668"))
				var pos:=Vector2(cx+side*(95+i*39),y-32)
				draw_circle(pos,17,Color("040a17dc"),true,-1,true)
				draw_circle(pos,12,shade,true,-1,true)
				draw_circle(pos,14,Color(shade,.48),false,2,true)
		label("GO" if go else str(ceili(race.countdown)),cx,y,86,VOLT,CENTER,true)
	if not go:
		var game=race.get_parent()
		if race.sound and not race.sound.intro_line.is_empty(): intro_caption(cx)
		if game.tour_index>=0:
			label("%s   /   %02d OF %02d" % ["FLUX TOUR" if race.track.course_seed==race.track.FLUX_SEED else "CAMPAIGN",game.tour_index+1,game.TOUR.size()],cx,y-95,19,ICE,CENTER,true)
		label("AUTO ACCELERATE" if race.controls.touch and race.controls.options.get("Auto accelerate",0) else "THROTTLE AT GO",cx,y+36,18,WHITE,CENTER)
		if race.controls.touch: return
		draw_controls_strip(self, cx, height - 48.0)

# Lower-third subtitle between the radar and the speedometer, above the controls strip.
func intro_caption(cx:float):
	var caption:String=race.sound.intro_line
	var px := 24
	# Balance the lines instead of leaving a short widow under a full one.
	var flat := body.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	var measure := minf(820.,flat/ceilf(flat/820.)+60.)
	var box := body.get_multiline_string_size(caption,CENTER,measure,px)
	var base := height-(64. if race.controls.touch else 104.)
	var top := base-box.y
	# Soft translucent band: solid behind the text, fading to nothing on every side.
	var xs := [cx-box.x*.5-150.,cx-box.x*.5+40.,cx+box.x*.5-40.,cx+box.x*.5+150.]
	var ys := [top-22.,top+6.,base+2.,base+26.]
	for i in 3:
		for j in 3:
			var quad := PackedVector2Array([Vector2(xs[i],ys[j]),Vector2(xs[i+1],ys[j]),Vector2(xs[i+1],ys[j+1]),Vector2(xs[i],ys[j+1])])
			var tint := PackedColorArray()
			for corner in [[i,j],[i+1,j],[i+1,j+1],[i,j+1]]:
				tint.append(Color(BLACK,.55 if corner[0] in [1,2] and corner[1] in [1,2] else 0.))
			draw_polygon(quad,tint)
	var first := top+body.get_ascent(px)
	draw_multiline_string_outline(body,Vector2(cx-measure*.5,first),caption,CENTER,measure,px,-1,4,Color(BLACK,.8))
	draw_multiline_string(body,Vector2(cx-measure*.5,first),caption,CENTER,measure,px,-1,WHITE)

# Lap of honour: the camera circles the car under a short banner before the card arrives.
func honour():
	var t: float = race.result_time
	var cx := width*.5
	var y := height*.22
	var punch: float = 0. if race.controls.options.get("Reduced motion",0) else 1.-smoothstep(0.,.3,t)
	var a := smoothstep(.45,.75,t)
	# A full-width band, clear at its edges, rather than a pool in the middle of the sky.
	var ys := [y-150.,y-40.,y+120.,y+220.]
	for i in 3:
		draw_polygon(PackedVector2Array([Vector2(-width,ys[i]),Vector2(width*2,ys[i]),Vector2(width*2,ys[i+1]),Vector2(-width,ys[i+1])]),
			PackedColorArray([Color(BLACK,0. if i==0 else .5),Color(BLACK,0. if i==0 else .5),Color(BLACK,0. if i==2 else .5),Color(BLACK,0. if i==2 else .5)]))
	var rank := "FINISH" if race.trial else ("VICTORY" if race.place == 1 else ordinal(race.place)+" PLACE")
	label(rank,cx,y+20,roundi(84+36*punch),WHITE if race.trial else podium(race.place),CENTER,true)
	label(clock(race.elapsed),cx,y+70,34,Color(WHITE,a),CENTER,true)
	if race.new_pb: label("NEW PERSONAL BEST",cx,y+106,21,Color(MINT,a),CENTER,true)

func ordinal(n:int) -> String:
	return "%d%s" % [n,["TH","ST","ND","RD","TH","TH","TH"][n]]

func podium(n:int) -> Color:
	return [WHITE,Color("ffce52"),Color("dfe9f2"),Color("ff9c59")][n if n<4 else 0]

# A row of the strip under the standings: a plain name, the figure and what it means.
func figure(x:float,y:float,title:String,value:String,note:String,color:=WHITE,note_color:=SOFT):
	label(title,x,y,17,SOFT)
	label(value,x,y+37,30,color,HORIZONTAL_ALIGNMENT_LEFT,true)
	label(note,x,y+66,17,note_color)

func results(since:float):
	draw_rect(Rect2(-width,-height,width*3,height*3),Color(BLACK,.60)) # past the safe area, to the screen edges
	var x := width*.5-500
	var y := height*.5-280
	var game=race.get_parent()
	var tiles:=ceili(game.console.rows().size()/4.)
	game.console.card(self,Rect2(x-40,y-44,1080,747 if tiles>1 else 651),Color(BLACK,.86),34)
	logo(x,y)
	var event := "TIME TRIAL" if race.trial else "RACE"
	var notice := ""
	if race.offer: notice="Two easy wins in a row. Take on harder rivals for 10% more prize money?"
	if game.tour_index>=0:
		var last:bool=game.tour_index==game.TOUR.size()-1
		event="%s   %d OF %d"%["FLUX TOUR" if race.track.course_seed==race.track.FLUX_SEED else "CAMPAIGN",game.tour_index+1,game.TOUR.size()]
		var total: String=clock(game.tour_time+race.elapsed)
		if last: notice="Tour complete in %s.   Best %s"%[total,clock(race.tour_best(race.track.course_seed))]
		else:
			notice="Next: "+game.LOCATIONS[game.TOUR[game.tour_index+1]].capitalize()
			if game.console.advance_in>0.: notice+=" in %d s"%ceili(game.console.advance_in)
			notice+="   ·   Tour time "+total
	if notice: label(notice,width*.5,y-68,21,ICE,CENTER)
	label(game.LOCATIONS[race.track.stage]+"    ·    "+event,x+1000,y,19,SOFT,RIGHT)
	draw_line(Vector2(x,y+26),Vector2(x+1000,y+26),LINE,2)
	var still: bool = race.controls.options.get("Reduced motion",0)
	var tick := 1. if still else 1.-pow(1.-smoothstep(0.,.9,since),3.)
	var time_y := y+128
	if race.trial:
		label("YOUR TIME",x,y+66,18,SOFT)
	else:
		var punch := 0. if still else 1.-smoothstep(0.,.35,since)
		label("YOU FINISHED",x,y+66,18,SOFT)
		label(ordinal(race.place),x-5,y+172,roundi(124+40*punch),podium(race.place),HORIZONTAL_ALIGNMENT_LEFT,true)
		label("of %d"%(race.AI_COUNT+1),x+16+display.get_string_size(ordinal(race.place),HORIZONTAL_ALIGNMENT_LEFT,-1,124).x,y+172,28,SOFT)
		time_y=y+232
	label(clock(race.elapsed*tick),x-2,time_y,46 if not race.trial else 64,WHITE,HORIZONTAL_ALIGNMENT_LEFT,true)
	var ahead: float=race.pb-race.elapsed
	label("New personal best" if race.new_pb else "Your best: "+clock(race.pb),x,time_y+34,20,MINT if race.new_pb else SOFT)
	if race.new_pb and race.pb>0.: label("%.2f s faster"%ahead,x+372,time_y+34,20,MINT,RIGHT)
	draw_line(Vector2(x+410,y+52),Vector2(x+410,y+300),LINE,1)
	if race.trial: medal_table(x+440,y+66)
	else: standings_table(x+440,y+66,since,still)
	draw_line(Vector2(x,y+322),Vector2(x+1000,y+322),LINE,1)
	var sy := y+354
	var pads: int=race._pads_hit.size()
	var pads_note := "Personal best" if pads>race.pad_best else "Best: %d"%race.pad_best
	if race.trial:
		figure(x,sy,"TOP SPEED","%d %s"%[race.controls.speed(race.fastest),race.controls.speed_unit()],"")
		figure(x+440,sy,"BOOST PADS","%d"%pads,pads_note)
		figure(x+740,sy,"SKILL POINTS",str(race.score),"")
	else:
		var note: String="Balance: %d CR"%race.credits
		if race.earned>0:
			note="Collect it now, or race on: top 3 pays ×%.1f"%minf(3.,race.heat+.5) if race.heat<3. else "Maximum bonus reached. Collect it now"
		figure(x,sy,"PRIZE MONEY","%d CR"%roundi(race.won*tick),note,VOLT)
		if race.earned>0 and race.heat>1.: label("×%.1f podium bonus"%race.heat,x+372,sy+37,20,ICE,RIGHT)
		figure(x+440,sy,"CAREER STARS","",race.objective+("  ✓" if race.goal_met else "  –  missed"),WHITE,MINT if race.goal_met else SOFT)
		for i in 4:
			var star := PackedVector2Array()
			for j in 10:
				star.append(Vector2(x+454+i*36,sy+27)+Vector2.UP.rotated(j*PI*.2)*(15 if j%2==0 else 6.5))
			draw_colored_polygon(star,VOLT if i<race.stars else LINE)
		figure(x+660,sy,"BOOST PADS",str(pads),pads_note)
		figure(x+840,sy,"SKILL POINTS",str(roundi(race.score*tick)),"")
	draw_line(Vector2(x,y+446),Vector2(x+1000,y+446),LINE,2)

func standings_table(x:float,y:float,since:float,still:bool):
	label("POS",x+8,y,16,SOFT)
	label("DRIVER",x+104,y,16,SOFT)
	label("CAR",x+300,y,16,SOFT)
	label("TIME",x+548,y,16,SOFT,RIGHT)
	var rows: Array=race.standings()
	for i in rows.size():
		var row: Dictionary=rows[i]
		var a := 1. if still else smoothstep(.1+i*.07,.3+i*.07,since)
		var ry: float=y+14+i*39
		if row.you: draw_rect(Rect2(x-6,ry,566,36),Color(VOLT,.9*a))
		elif i%2==0: draw_rect(Rect2(x-6,ry,566,36),Color(1,1,1,.05*a))
		var ink := Color(Color("06121d") if row.you else WHITE,a)
		if row.you: # dark on the bright row, so without the outline that label() adds
			for cell in [[str(i+1),8],["YOU",104],[row.car,300]]: draw_string(display,Vector2(x+cell[1],ry+26),cell[0],HORIZONTAL_ALIGNMENT_LEFT,-1,22,ink)
			draw_string(display,Vector2(x+348,ry+26),clock(row.time),RIGHT,200,22,ink)
		else:
			label(str(i+1),x+8,ry+26,22,Color(podium(i+1),a),HORIZONTAL_ALIGNMENT_LEFT,true)
			label(row.name.to_upper(),x+104,ry+26,21,ink,HORIZONTAL_ALIGNMENT_LEFT,true)
			label(row.car,x+300,ry+26,20,Color(SOFT,a))
			var gap: float=row.time-rows[0].time
			label("–" if is_inf(row.time) else (clock(row.time) if i==0 else "+%.2f"%maxf(0.,gap)),x+548,ry+26,21,ink,RIGHT)
		slash(x+58,ry+8,24,20,Color(row.paint,a))

# Time Trial has no rivals: the target times take the standings' place.
func medal_table(x:float,y:float):
	label("TARGET TIMES",x+8,y,16,SOFT)
	var tints := [ICE,podium(1),podium(2),podium(3)]
	for i in race.medal_times.size():
		var ry: float=y+18+i*52
		var beaten: bool=race.elapsed<=race.medal_times[i]
		var hit: bool=race.medal==race.MEDALS[i]
		if hit: draw_rect(Rect2(x-6,ry,566,46),Color(tints[i],.22))
		draw_circle(Vector2(x+26,ry+23),11,Color(tints[i],1. if beaten else .3),true,-1,true)
		label(race.MEDALS[i].to_upper(),x+58,ry+32,23,WHITE if beaten else SOFT,HORIZONTAL_ALIGNMENT_LEFT,true)
		label(clock(race.medal_times[i]),x+330,ry+32,22,WHITE if beaten else SOFT,RIGHT)
		label("Your medal" if hit else ("" if beaten else "%.2f s to find"%(race.elapsed-race.medal_times[i])),x+548,ry+32,19,WHITE if hit else SOFT,RIGHT)
