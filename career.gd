extends Node3D
## Persistent state and results. Demo laps never alter the driver's career.
const SAVE = "user://strata.json"
const ITEMS = ["Lunar", "Solar flare", "Alpine", "Rosé", "Reactor", "Ultraviolet", "Eclipse", "Afterburn", "Aurora", "Graphite", "Glacier", "Titanium", "Orchid", "Carmine", "Lagoon"]
const COST = [0,500,900,1500,2250,3200,4500,6000,8000,100,350,750,1350,2000,2600]
const LIVERY = ["eff9ff","ff822e","36baff","ff4088","d3ff42","9b68ff","323650","f54430","62ffd6","252b38","accaff","bda990","542068","8f1025","076065"]
const TRAIL = ["33bfff","ffc34e","00fcff","fc80ff","aaff41","cb59ff","f6e0ff","ff6644","35ffd4","ff5729","537aff","ffca74","ee67ff","ff9252","20ffe8"]
# box: half width, nose and tail reach in metres, measured with the aero deployed at full speed.
const BODIES = [
	{"name":"Wraith","box":[1.33,2.56,2.99],"glb":"car","cost":0,"tagline":"Balanced carbon fastback","speed":76,"accel":78,"aero":76,"boost":76,"armor":76,"speed_mult":1.00,"accel_mult":1.00,"aero_mult":1.00,"boost_mult":1.00,"armor_mult":1.00},
	{"name":"Valkyrie","box":[1.33,2.84,2.99],"glb":"Sprint","cost":1200,"tagline":"Low-drag twin-fin sprinter","speed":88,"accel":82,"aero":70,"boost":84,"armor":64,"speed_mult":1.045,"accel_mult":1.02,"aero_mult":0.95,"boost_mult":1.04,"armor_mult":0.90},
	{"name":"Aegis","box":[1.33,2.39,2.99],"glb":"Endurance","cost":1800,"tagline":"High-downforce winged GT","speed":74,"accel":76,"aero":92,"boost":74,"armor":92,"speed_mult":0.985,"accel_mult":0.98,"aero_mult":1.08,"boost_mult":0.97,"armor_mult":1.15},
	{"name":"Spectre","box":[1.39,2.73,2.95],"glb":"Spectre","cost":2800,"tagline":"Split-nose cyber interceptor","speed":84,"accel":92,"aero":82,"boost":88,"armor":72,"speed_mult":1.025,"accel_mult":1.06,"aero_mult":1.02,"boost_mult":1.05,"armor_mult":0.95},
	{"name":"Helios","box":[1.54,2.64,2.92],"glb":"Helios","cost":4200,"tagline":"Delta-wing mag-blade flagship","speed":94,"accel":90,"aero":90,"boost":92,"armor":84,"speed_mult":1.06,"accel_mult":1.04,"aero_mult":1.06,"boost_mult":1.07,"armor_mult":1.05},
	{"name":"Kestrel","box":[1.33,2.56,2.99],"glb":"car","kit":1,"cost":650,"tagline":"Swept twin stabilizers","speed":79,"accel":85,"aero":80,"boost":79,"armor":71,"speed_mult":1.012,"accel_mult":1.035,"aero_mult":1.025,"boost_mult":1.015,"armor_mult":0.96},
	{"name":"Vesper","box":[1.33,2.84,2.99],"glb":"Sprint","kit":2,"cost":1550,"tagline":"Longtail pursuit coupe","speed":90,"accel":78,"aero":76,"boost":86,"armor":67,"speed_mult":1.05,"accel_mult":1.0,"aero_mult":1.0,"boost_mult":1.045,"armor_mult":0.92},
	{"name":"Bastion","box":[1.36,2.39,2.99],"glb":"Endurance","kit":3,"cost":2250,"tagline":"Armored ground-effect GT","speed":77,"accel":74,"aero":96,"boost":79,"armor":96,"speed_mult":1.005,"accel_mult":0.975,"aero_mult":1.105,"boost_mult":1.01,"armor_mult":1.19},
	{"name":"Mantis","box":[1.39,2.73,2.95],"glb":"Spectre","kit":4,"cost":3350,"tagline":"Canard slalom specialist","speed":81,"accel":96,"aero":91,"boost":86,"armor":70,"speed_mult":1.018,"accel_mult":1.08,"aero_mult":1.075,"boost_mult":1.04,"armor_mult":0.93},
	{"name":"Zenith","box":[1.59,2.64,2.92],"glb":"Helios","kit":5,"cost":5100,"tagline":"Orbital twin-tail prototype","speed":92,"accel":87,"aero":94,"boost":98,"armor":80,"speed_mult":1.055,"accel_mult":1.03,"aero_mult":1.085,"boost_mult":1.095,"armor_mult":1.02},
]
var profile = {"credits":100,"level":1,"wins":0,"heat":1.0,"pot":0,"owned":[0],"active":0,"bodies":[0],"active_body":0,"runs":{}}
var track
var player: Node3D
var _demo := false
var trial=false
var pb := 0.0
var old_run = {}
var samples = []
var splits = []
var ghost: Node3D
var reference := 0.
var fallback = []
var medal := ""
var medal_times := [] # Time Trial targets, best first
const MEDALS = ["Platinum","Gold","Silver","Bronze",""]
var stars := 0
var _pads_hit := []
var pad_best := 0
var pad_bonus: int:
	get: return floori(_pads_hit.size()/4.)*50
var earned := 0
var won := 0 # prize money from this race and any uncollected before it
var goal_met := false
var new_pb := false
var offer := false
var objective: String:
	get: return "No barrier hits" if track.course_seed % 2 == 0 else "Reach %d %s"%[get("controls").speed(620./3.6),get("controls").speed_unit().to_lower()]
var credits: int:
	get: return int(profile.credits)
var level: int:
	get: return int(profile.level)
var heat: float:
	get: return profile.heat
var selection := 0
var body_selection := 0
var garage_mode := 0 # 0 = Chassis, 1 = Livery
var cosmetic: String:
	get: return ITEMS[selection]
var price: int:
	get: return 0 if selection in profile.owned else COST[selection]
var equipped: bool:
	get: return selection == int(profile.active)
var body_price: int:
	get: return 0 if body_selection in profile.bodies else int(BODIES[body_selection].cost)
var body_equipped: bool:
	get: return body_selection == int(profile.active_body)
var garage_item_name: String:
	get: return BODIES[body_selection].name if garage_mode == 0 else ITEMS[selection]
var garage_item_price: int:
	get: return body_price if garage_mode == 0 else price
var garage_item_equipped: bool:
	get: return body_equipped if garage_mode == 0 else equipped
var trail_color: Color:
	get: return Color(TRAIL[int(profile.active)])

func active_body_data() -> Dictionary:
	if _demo: return BODIES[0]
	return BODIES[clampi(int(profile.active_body), 0, BODIES.size() - 1)]

func selected_body_data() -> Dictionary:
	return BODIES[clampi(body_selection, 0, BODIES.size() - 1)]

func _load_profile():
	if not _demo and FileAccess.file_exists(SAVE):
		var loaded = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
		if loaded is Dictionary:
			profile.merge(loaded,true)
			for i in profile.owned.size():
				profile.owned[i] = int(profile.owned[i])
			if not profile.has("bodies") or not (profile.bodies is Array) or profile.bodies.is_empty():
				profile.bodies = [0]
			for i in profile.bodies.size():
				profile.bodies[i] = int(profile.bodies[i])
			profile.active_body = clampi(int(profile.get("active_body", 0)), 0, BODIES.size() - 1)
	selection = clampi(int(profile.active), 0, ITEMS.size() - 1)
	body_selection = 0 if _demo else clampi(int(profile.active_body), 0, BODIES.size() - 1)
	player.paint = Color(LIVERY[selection])
	if body_selection != 0 and player.has_method("set_body"):
		player.set_body(BODIES[body_selection])
	if profile.owned.size() == 1: selection = 1
	ghost = load("res://car.glb").instantiate()
	add_child(ghost)
	var material = StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(.11,.85,1.,.095)
	for part in ghost.find_children("*","MeshInstance3D",true,false):
		part.material_override = material
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _save_profile():
	if _demo: return
	var file = FileAccess.open(SAVE+".tmp",FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(profile))
		file.close()
		if DirAccess.rename_absolute(SAVE+".tmp",SAVE) != OK:
			push_warning("Unable to replace career file")

# Legacy 5.2 km records stay in the file, but are incompatible with this route.
func _run_key() -> String:
	return _stage_key("trial" if trial else "13km") % track.course_seed

# City keys stay as they were. Other stages get their own namespace.
func _stage_key(kind: String, location: String = "") -> String:
	if location.is_empty(): location = track.stage
	if location == "city": return kind + "/%s"
	return location + ("-trial" if kind == "trial" else "") + "/%s"

func _reset_recording():
	old_run = profile.runs.get(_run_key(),{})
	# Ghosts store world coordinates. Keep earned stars, but start a new
	# time and ghost on courses whose centreline changed.
	if (track.course_seed==track.FLUX_SEED and old_run.get("layout",1)<3) or (track.stage != "city" and old_run.get("layout", 1) < 2):
		old_run = {"stars":old_run.get("stars", 0)}
	pad_best = int(old_run.get("pads",0))
	pb = old_run.get("time",0.0)
	samples = []
	splits = []
	ghost.visible = false
	new_pb = false
	offer = false
	stars = 0
	medal = ""
	earned = 0
	won = 0

func _record(t: float, car: Transform3D):
	if samples.size() <= int(roundi(t*60.) / 6.):
		var q = car.basis.get_rotation_quaternion()
		samples.append([car.origin.x,car.origin.y,car.origin.z,q.x,q.y,q.z,q.w])
	var pose: Transform3D
	if pb > 0.0:
		var frames = old_run.ghost
		var i = mini(int(t*10.),frames.size()-1)
		pose = _unpack(frames[i]).interpolate_with(_unpack(frames[mini(i+1,frames.size()-1)]),fposmod(t*10.,1.))
	else:
		var i = mini(int(t*10.),fallback.size()-1)
		var a = fallback[i]
		var b = fallback[mini(i+1,fallback.size()-1)]
		var k = fposmod(t*10.,1.)
		var s := lerpf(a[0],b[0],k)
		pose = track.frame(s).translated_local(Vector3(lerpf(a[1],b[1],k),track.air_height(s),0)).rotated_local(Vector3.RIGHT,track.air_pitch(s))
	var gap_m = pose.origin.distance_to(car.origin)
	# Only a personal best gets a ghost. The first-run pace ghost traced a rival's line and read as a phantom car beside it.
	ghost.visible = pb > 0. and t < pb and gap_m > 6. and (pose.origin-car.origin).dot(car.basis.z)<2. and gap_m < 290.
	ghost.global_transform = pose.rotated_local(Vector3.UP,PI)

func _unpack(a):
	return Transform3D(Basis(Quaternion(a[3],a[4],a[5],a[6]).normalized()),Vector3(a[0],a[1],a[2]))

func tour_best(route: int) -> float:
	return profile.get("tours",{}).get(str(route),0.)

func _record_tour(total: float):
	var best := tour_best(track.course_seed)
	if best>0. and total>=best: return
	if not profile.has("tours"): profile.tours={}
	profile.tours[str(track.course_seed)]=total

func _results(time: float, rank: int, clean: bool, fastest: float, lead: float):
	var target = reference
	medal_times = [target,target*1.07,target*1.2,target*1.5]
	var index = 0
	while index < 4 and time > medal_times[index]:
		index += 1
	medal = MEDALS[index]
	goal_met = clean if track.course_seed % 2 == 0 else fastest*3.6 >= 620.
	stars = maxi(0,4-rank) + int(goal_met)
	new_pb = pb == 0. or time < pb
	if new_pb:
		profile.runs[_run_key()] = {"layout":3 if track.course_seed==track.FLUX_SEED else 2,"time":time,"ghost":samples,"splits":splits,"medal":medal}
		profile.runs[_run_key()].stars = maxi(stars,old_run.get("stars",0))
	else:
		old_run.stars = maxi(stars,old_run.stars)
	# Pad records can improve on a slower run. Never overwrite the faster ghost.
	profile.runs[_run_key()].pads = maxi(pad_best,_pads_hit.size())
	if trial:
		_save_profile()
		return
	var game=get_parent()
	if game and game.tour_index==game.TOUR.size()-1:
		_record_tour(game.tour_time+time)
	profile.wins = int(profile.wins)+1 if rank == 1 and lead > 3.0 else 0
	offer = profile.wins >= 2 and level < 6
	profile.pot += pad_bonus + roundi((100 + stars*50 + int(new_pb)*100)*(1.+(level-1)*.1))
	profile.heat = minf(3.,heat+.5) if rank < 4 else 1.
	earned = roundi(profile.pot*heat)
	won = earned
	if rank >= 4:
		_bank()
	_save_profile()

func _bank():
	profile.credits += earned
	profile.pot = 0
	profile.heat = 1.
	earned = 0

func cycle_body(dir: int):
	garage_mode = 0
	body_selection = posmod(body_selection + dir, BODIES.size())

func cycle_livery(dir: int):
	garage_mode = 1
	selection = posmod(selection + dir, ITEMS.size())

func buy_or_equip_garage():
	if garage_mode == 0:
		if credits < body_price: return
		if body_price > 0:
			profile.credits -= body_price
			profile.bodies.append(body_selection)
		profile.active_body = body_selection
		if player and player.has_method("set_body"):
			player.set_body(BODIES[body_selection])
	else:
		if credits < price: return
		if price > 0:
			profile.credits -= price
			profile.owned.append(selection)
		profile.active = selection
		if player:
			player.paint = Color(LIVERY[selection])
	_save_profile()

func _shop(key):
	match key:
		KEY_Y:
			if offer:
				profile.level += 1
				profile.wins = 0
				offer = false
		KEY_B: _bank()
		KEY_LEFT,KEY_RIGHT:
			selection = posmod(selection+(1 if key == KEY_RIGHT else -1),ITEMS.size())
			return
		KEY_X:
			if credits < price: return
			if price > 0:
				profile.credits -= price
				profile.owned.append(selection)
			profile.active = selection
			player.paint = Color(LIVERY[selection])
		_: return
	_save_profile()
