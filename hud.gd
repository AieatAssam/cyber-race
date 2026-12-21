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
var daily := false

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
	daily = race.track.course_seed == Time.get_date_string_from_system().hash()

func _process(dt):
	if race == null: return
	toast = maxf(0, toast-dt)
	assist_toast = maxf(0, assist_toast-dt)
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
		if race.result_time < .6:
			label("FINISH",width*.5,height*.3,64,VOLT,CENTER,true)
		else: results()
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
			draw_keycap_pill(self, Vector2(48, height - 214), "V / C", "COCKPIT" if not race.bonnet else "CHASE")
		if race.sound != null and race.sound.copilot_timer > 0.0:
			var cp_text: String = "COPILOT  //  " + race.sound.copilot_line
			var cp_w := body.get_string_size(cp_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 48.0
			var cp_rect := Rect2(width * 0.5 - cp_w * 0.5, 112.0, cp_w, 30.0)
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
			ui.card(self,Rect2(x0,29,234,120),Color("03112493"),31,Color.TRANSPARENT)
		label("%02d" % race.place,158,96,65,VOLT,HORIZONTAL_ALIGNMENT_LEFT,true)
		label("TRIAL" if race.trial else "/ 06",253,94,22)
		label(clock(race.elapsed),161,133,24)
		label("%03d" % roundi(race.speed*3.6),width-155,96,69,ICE if race.boosting else WHITE,RIGHT,true)
		label("KM/H",width-298,94,17,SOFT,RIGHT)
		label("%.2f KM   /   %03d%% %s" % [(race.track.length_m-race.distance)/1000.,race.boost*100,"RDY" if race.boost_ready else ""],width-156,133,20,VOLT if race.boost_ready else SOFT,RIGHT)
		if race.health < 0.99:
			label("HULL %03d%%" % roundi(race.health*100.),width-156,157,16,MINT if race.health>=0.7 else (Color("ffa143") if race.health>=0.35 else RED),RIGHT)
		if race.skill_timer>0: label("%s   ×%d"%[race.skill_name.to_upper(),race.multiplier],width-155,184,23,VOLT,RIGHT,true)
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
	label(SECTOR_NAMES[race.track.stage][tier],x,57,20,VOLT,RIGHT,true)
	if race.track.stage == "orbit":
		var altitude := 100.*smoothstep(1820.,3650.,race.distance)+310.*smoothstep(3650.,4520.,race.distance)
		if race.distance>=3200.:
			var hint := "RELAY LINKS   %d / %d" % [race.relay_hits,race.track.RELAYS.size()]
			if race.distance<4470.:
				var key := "HOP" if race.controls.touch else ("X" if Input.get_connected_joypads().size() else OS.get_keycode_string(race.controls.keys.Hop))
				hint = "HOLD %s TO CLIMB   /   RELEASE TO DIVE" % key
			label(hint,width*.5,120,17,VOLT,CENTER,true)
		label("%.2f KM   /   %03d KM ALT" % [(race.track.length_m-race.distance)/1000.,altitude],x,85,16,WHITE,RIGHT)
		label(race.get_parent().get_node("City").zone(race.distance),x,108,16,ICE,RIGHT,true)
	else:
		label("%.2f KM   /   %04d M ALT" % [(race.track.length_m-race.distance)/1000.,race.player.global_position.y],x,85,16,WHITE,RIGHT)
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

func progress():
	var cx := width*.5
	var p := clampf(race.distance/race.track.length_m,0.,1.)
	var n: int = race.track.SECTORS
	var flux: bool = race.track.course_seed == race.track.FLUX_SEED
	var hints: bool = flux or race.controls.touch
	if hints:
		race.get_parent().console.card(self,Rect2(cx-234,25,468,84),Color("031124b8"),26,Color.TRANSPARENT)
	var stride := 420./n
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
				next_lane = "    %s  %d M" % [("◀" if pad[1]<0 else "▶" if pad[1]>0 else "▲"),ceili(gap/10.)*10]
			break
	if flux:
		for span in race.track.flux_spans:
			if race.distance>=span[0]-125. and race.distance<span[1]:
				var title: String=preload("res://flux_span.gd").THEMES[race.track.stage][0]
				var gap: float=span[0]-race.distance
				var cue: String="  /  %d M"%(ceili(gap/10.)*10) if gap>0. else "  /  AIR"
				label(title+cue,cx,90,23,VOLT,CENTER,true)
				return
	if race.split_timer > 0 and next_lane.is_empty() and race.pad_flash<=0.:
		var delta_text:String = "%+.2f S" % race.split if race.pb > 0 else clock(race.splits.back())
		var tint := (MINT if race.split<=0 else RED) if race.pb > 0 else WHITE
		label("CP %02d    /    %s" % [race.checkpoint,delta_text],cx,99,26,tint,CENTER,true)
	elif race.countdown>0:
		var mode := "FLUX TOUR" if flux else ("CAMPAIGN" if race.get_parent().tour_index>=0 else "DAILY" if daily else "SPRINT")
		label(mode+"    /    "+("4 PADS = 50 CR" if flux else race.objective.to_upper()),cx,88,19,WHITE,CENTER)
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
	label("%03d" % roundi(race.speed*3.6),x-4,y-106,86,ICE if race.boosting else WHITE,RIGHT,true)
	label("KM/H",x-185,y-109,17,SOFT,RIGHT)
	# Boost availability badge
	var boost_key := OS.get_keycode_string(race.controls.keys.get("Boost", KEY_SHIFT)).to_upper()
	if race.boost_just_ready > 0.0 and not race.boosting:
		var flash_a := clampf(race.boost_just_ready, 0.0, 1.0) * 0.32
		slash(x-242, y-94, 242, 26, Color(ICE, flash_a))
	if race.wreck_timer>0.:
		label("TURBO OFFLINE",x-237,y-74,15,ICE)
	elif race.boosting:
		label("OVERBOOST  //  4.5 MW", x-237, y-74, 15, ICE, HORIZONTAL_ALIGNMENT_LEFT, true)
	elif race.boost_ready:
		var b_lbl: String = ("FULL BOOST  [%s]" if race.boost >= 0.99 else "BOOST READY  [%s]") % boost_key
		label(b_lbl, x-237, y-74, 15, VOLT.lerp(ICE, ready_pulse if race.boost >= 0.99 else 0.35), HORIZONTAL_ALIGNMENT_LEFT, true)
	else:
		label("CHARGING  //  MIN 25%", x-237, y-74, 14, SOFT)

	var mode := "OVERBOOST" if race.boosting else ("BOOST" if race.boost_ready else "CHARGING")
	if race.drafting: mode = "DRAFT   %d%%" % roundi(100.*minf(1.,race.draft_time))
	if race.sling > 0.: mode = "SLINGSHOT"
	if race.boost_chain>1: mode += "   ×%d" % race.boost_chain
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
	var aero_short: String = {"HIGH DOWNFORCE":"DOWNFORCE","DRS LOW-DRAG":"DRS","WALL CLAMP":"WALL LOCK","SLIPSTREAM":"DRAFT"}.get(race.aero_mode, race.aero_mode)
	label("AERO // " + aero_short, x-237, y-12, 13, aero_col)
	var df_frac := clampf(race.aero_downforce / 1.4, 0.0, 1.0)
	slash(x-84, y-20, 84, 6, LINE)
	if df_frac > 0.0: slash(x-84, y-20, 84.0 * df_frac, 6, aero_col)

	var hull_col: Color = MINT if race.health >= 0.70 else (Color("ffa143") if race.health >= 0.35 else (RED if sin(race.elapsed * 18.0) > 0.0 else Color(RED, 0.45)))
	if race.damage_flash > 0.0: hull_col = RED
	if race.wreck_timer > 0.: hull_col = ICE
	label("HULL  %03d%%" % roundi(race.health * 100.0), x-237, y+8, 13, hull_col)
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
		label("DRIFT   /   %d" % race.drift_tier,width*.5,y-22,21,c,CENTER,true)
		var stages := [0.,.9,1.9,3.]
		for i in 3:
			var sx := width*.5-107+i*72
			slash(sx,y-9,67,6,LINE)
			var fill := clampf(inverse_lerp(stages[i],stages[i+1],race.drift_charge),0.,1.)
			if fill>0: slash(sx,y-9,67*fill,6,c)

func _key_name(k_code: int, fallback: String) -> String:
	var s := OS.get_keycode_string(k_code).to_upper()
	return fallback if s.is_empty() else s

func _control_pairs() -> Array:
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
		[_key_name(keys.get("Drift", KEY_SPACE), "SPACE"), "Drift"],
		[_key_name(keys.get("Hop", KEY_E), "E"), "Hop"],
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
	canvas.draw_string(display, Vector2(rect.position.x + 30.0, rect.position.y + 44.0), "CONTROLS  //  HOTKEYS", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, ICE)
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
		[_key_name(keys.get("Drift", KEY_SPACE), "SPACE"), "Drift & Charge Turbo"],
		[_key_name(keys.get("Hop", KEY_E), "E"), "Air Hop"],
		["V / C / TAB", "Switch Chase / Cockpit View"],
		["R / M", "Quick Restart / Toggle Music"],
		["T / LB", "Cycle Steering Assist"],
		["F11", "Toggle Fullscreen"],
		["ESC", "Pause / Resume"],
	]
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

func results():
	draw_rect(Rect2(0,0,width,height),Color(BLACK,.60))
	var x := width*.5-500
	var y := height*.5-280
	race.get_parent().console.card(self,Rect2(x-40,y-44,1080,747),Color(BLACK,.86),34)
	logo(x,y)
	var course := "DAILY" if daily else "SPRINT"
	var game=race.get_parent()
	if game.tour_index>=0:
		var last:bool=game.tour_index==game.TOUR.size()-1
		var tour := "FLUX" if race.track.course_seed==race.track.FLUX_SEED else "CAMPAIGN"
		course=tour+(" COMPLETE" if last else "   %02d / %02d"%[game.tour_index+1,game.TOUR.size()])
		var summary: String="%s    /    %d PTS"%[clock(game.tour_time+race.elapsed),game.tour_points+race.score]
		if last:
			summary+="      BEST   /   "+clock(race.tour_best(race.track.course_seed))
		else:
			summary+="      NEXT   /   "+game.LOCATIONS[game.TOUR[game.tour_index+1]]
			if game.console.advance_in>0.: summary+="   %ds"%ceili(game.console.advance_in)
		label(summary,width*.5,y-68,21,ICE,CENTER,true)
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
	var hits: int = race._pads_hit.size()
	var record := "NEW BEST" if hits>race.pad_best else "BEST %02d"%race.pad_best
	var bonus := "" if race.trial else "    /    +%d CR"%race.pad_bonus
	label("PADS  %02d    /    %s%s"%[hits,record,bonus],x,y+332,18,ICE)
	label("BONUS    /    "+race.objective.to_upper(),x,y+363,17,SOFT)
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
