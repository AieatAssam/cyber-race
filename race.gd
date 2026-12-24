extends "res://career.gd"
var speed: float = 0.0 # m/s
var distance: float = 0.0 # m
var boost: float = 1.0
var place: int = 1
var elapsed: float = 0.0
var countdown: float = 3.0
var finished: bool = false
var paused: bool = false
var controls=preload("res://controls.gd").new()
var film=[]
var opponents: Array[Node3D] = []


const AI_COUNT := 5
const START_LANES = [-6.6,3.3,-3.3,6.6,0.]
const ROAD_HALF_WIDTH := 11.0
const CAR_SCRIPT := "res://car.gd"
const BOOST_MIN := 0.25
var roster=preload("res://grid_roster.gd").new()
var home_lanes=START_LANES
var launch_grid
var intro_duration:=3.
var _player_s: float = 0.0
var _lateral: float = 0.0
var _lateral_velocity: float = 0.0
var _steer: float = 0.0
var _yaw: float = 0.0
var _slip_angle: float = 0.0
var _drifting: bool = false
var _cam_up: Vector3 = Vector3.UP
var _ai_s: Array[float] = []
var _trace := "--trace" in OS.get_cmdline_user_args()
var _ai_time := {} # rival index to finish time
var _ai_v: Array[float] = []
const PAD_KICK = 24. # m/s² while a rival is on a pad; tuned so the standard demo driver stays competitive
var _ai_roll: Array[float] = [] # metres rolled past the line after finishing
var _ai_lane: Array[float] = []
var _ai_phase: Array[float] = []
var _ai_lat: Array[float] = [] # m/s across the road
var _ai_steer: Array[float] = []
var _ai_brake: Array[float] = [] # seconds of brake light left
var _ai_burn: Array[float] = [] # seconds of boost flare left
var _over := false # flying above a rival's roof

var _chase_camera: Camera3D
var _cam_lift := 0.
var sound
var boosting := false
var _manual_boosting := false
var boost_ready := false
var boost_just_ready := 0.0
var _prev_boost_ready := false
var _prev_boost_segs := 0
var braking := false
var impact := 0.
const WALL := 9.68 # how far the middle of the car can get from the middle of the road
const EDGE := 8. # where Full steering assist holds the car
var scraping := 0. # above zero while the car is against a wall, and just after
var _grind := 0.
var _near_armed := true
var _slide := 0. # sideways push from taking a bend beyond the grip limit
var relay_hits := 0
var hop_height := 0.
var hop_time := 0.
var bonnet := false
var drift_tier := 0
var drift_charge := 0.
var boost_chain := 1
var segments := 1
var drafting := false
var draft_slot := -1
var draft_time := 0.
var aero_downforce := 0.0
var aero_mode := "NOMINAL"
var wall_adhesion := 0.0
var wall_angle_deg := 0.0
var health := 1.0
var damage_zones := Vector4.ZERO
var damage_flash := 0.0
var wreck_timer := 0.0
const REBUILD_SECONDS := 2.4
var wreck_zones := Vector4.ZERO
var repair_progress: float:
	get: return 1. - wreck_timer / REBUILD_SECONDS
var _vo_online_done := false
var _vo_wall_in_done := false
var _vo_wall_out_done := false
var _vo_jump_done := false
var _vo_final_done := false
var _vo_last_strip_idx := -1
var _vo_hull_warned := false
var sling := 0.
var turbo := 0.
var chain_used := 0.
var chain_risk := 0.
var skill_name := ""
var skill_timer := 0.
var multiplier := 1
var score := 0
var combo_score := 0
var skills := {}
var checkpoint := 0
var split := 0.
var split_timer := 0.
var nemesis := ""
var nemesis_index := -1
var gap := 0.
var result_time := 0.
var launch_hint := ""
var pressed_at := -2.
var stall := 0.
var sector_clean := true
var barriers := 0
var fastest := 0.
var kick := 0.
var zoom := 0.
var lag := 0.
var _surge := 0.
var _surge_speed := 0.
var _heave := 0.
var _heave_speed := 0.
var _aloft := false
var retry := false
var last_strip := -1
var pad_flash := 0.0
var near_cooldown := 0.
var contact := []
var passing := []
var touched := []
var last_hop := false
var airtime := 0.
var _gap_air := 0.
var air_bonus := 0
var landing_timer := 0.
const NAMES = ["Vega", "Kestrel", "Oni", "Rook", "Nova"]

func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -10 # Everything that follows the camera or the cars reads this frame's blend.
	_demo = "--demo" in OS.get_cmdline_user_args() or "--ui-test" in OS.get_cmdline_user_args()
	_make_cars()
	_load_profile()
	_make_camera()
	_calibrate()
	if Engine.has_meta("quick_trial"):
		trial = Engine.get_meta("quick_trial")
		Engine.remove_meta("quick_trial")
		for car in opponents: car.visible = not trial
	_reset_race()
	if ResourceLoader.exists("res://audio.gd"):
		sound = load("res://audio.gd").new()
		add_child(sound)

# Simulate the standard driver with the same 60 Hz model, no rendering,
# sound or career writes. Keep the fastest opponent's line as a first-run ghost.
var calibrating := false
func _calibrate():
	var old_demo = _demo
	var old_profile = profile
	profile = {"level":1,"runs":{}}
	_demo = true
	calibrating = true
	_reset_race()
	countdown = 0.
	var lines = [[],[],[],[],[]]
	for frame in 7200:
		_physics_process(1./60.)
		if frame % 6 == 0:
			for i in AI_COUNT:
				lines[i].append([_ai_s[i],_ai_lane[i]])
		if finished: break
	reference = ceilf(elapsed*100.)*.01
	_finish_margin(lines)
	fallback = lines[_ai_s.find(_ai_s.max())]
	profile = old_profile
	_demo = old_demo
	calibrating = false

func _unhandled_input(event):
	if get_parent().get("warming"): return # still behind the loading screen
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_R or (finished and event.keycode == KEY_ENTER):
			retry = true
			_reset_race()
			begin_countdown()
		elif event.keycode in [KEY_C, KEY_V, KEY_TAB]:
			bonnet = not bonnet
			get_viewport().set_input_as_handled()
		elif finished:
			_shop(event.keycode)
		elif event.keycode == KEY_ESCAPE:
			_set_paused(not paused)

# The simulation stays at a fixed 60 Hz. Between ticks the cars, ghost and camera are drawn
# part-way from the previous tick to the current one, so motion is even at any refresh rate.
# The blend only exists while a frame is drawn: every tick starts from the exact simulated state.
var _tick_poses := []
var _last_poses := []
var _tick_state := []
var _last_state := []
var _blended := false
var _snap := true

func _movers() -> Array:
	return [_chase_camera,player,ghost]+opponents

func _read_tick():
	_tick_poses = _movers().map(func(n): return n.transform)
	_tick_state = [distance,_lateral,_chase_camera.fov,_ai_s.duplicate(),_ai_lane.duplicate()]

func _write_state(state):
	distance = state[0]
	_lateral = state[1]
	_chase_camera.fov = state[2]
	_ai_s.assign(state[3])
	_ai_lane.assign(state[4])

func _restore_tick():
	if not _blended: return
	_blended = false
	var movers := _movers()
	for i in movers.size(): movers[i].transform = _tick_poses[i]
	_write_state(_tick_state)

func _process(_dt):
	if paused or not is_physics_processing(): return
	if not _blended:
		_read_tick()
		_blended = true
		if _snap or _last_poses.is_empty():
			_last_poses = _tick_poses
			_last_state = _tick_state
			_snap = false
	_draw_between(clampf(Engine.get_physics_interpolation_fraction(),0.,1.))

func _draw_between(k: float):
	var movers := _movers()
	for i in movers.size(): movers[i].transform = _last_poses[i].interpolate_with(_tick_poses[i],k)
	var state := []
	for i in 3: state.append(lerpf(_last_state[i],_tick_state[i],k))
	for i in [3,4]:
		var row := []
		for j in _tick_state[i].size(): row.append(lerpf(_last_state[i][j],_tick_state[i][j],k))
		state.append(row)
	_write_state(state)

func _physics_process(dt):
	if paused: return
	if not calibrating:
		if _blended: _restore_tick()
		else: _read_tick()
		_last_poses = _tick_poses
		_last_state = _tick_state
	var throttle_pressed = not _demo and controls.gas()>.1 and (countdown<=0 or not controls.options.get("Auto accelerate",0) or controls.held("Gas"))
	if finished:
		result_time += dt
		for i in AI_COUNT:
			if _ai_s[i] >= track.length_m: _roll_out(i,dt)
		_update_camera(dt)
		return
	if countdown > 0.:
		if sound and not calibrating: sound.update_intro()
		if not throttle_pressed:
			pressed_at = -2.
		elif pressed_at == -2.:
			pressed_at = -countdown
		countdown = maxf(0., countdown-dt)
		if countdown==0. and sound: sound.end_intro()
		_update_camera(dt)
		return
	countdown = -1.
	if elapsed < .35 and (_demo or throttle_pressed) and launch_hint.is_empty():
		# Auto accelerate has no Gas press to time, so it earns the ordinary launch, not the perfect one.
		if pressed_at == -2.: pressed_at = elapsed if _demo or not controls.options.get("Auto accelerate",0) else .2
		if pressed_at < -.35:
			stall = .5
			launch_hint = "EARLY  /  STALL"
		else:
			turbo = 1.5 if absf(pressed_at) <= .15 else .7
			launch_hint = "ROCKET START"
	elapsed += dt
	# Cross-device determinism check: `-- --demo --verify --trace` prints the race state twice a second.
	if _trace and roundi(elapsed*60.) % 30 == 0: print("TRACE %.2f d %.4f lat %.4f v %.4f boost %.3f turbo %.3f hp %.3f ai %.3f %.3f" % [elapsed,distance,_lateral,speed,boost,turbo,health,_ai_s[0],_ai_s[4]])
	if elapsed > 1.5: launch_hint = ""
	impact = maxf(0.,impact-dt)
	scraping = maxf(0.,scraping-dt)
	damage_flash = maxf(0.,damage_flash-dt)
	if wreck_timer > 0.:
		wreck_timer = maxf(0.,wreck_timer-dt)
		health = .55 * repair_progress
		damage_zones = wreck_zones * (1. - health)
		if wreck_timer == 0. and boost < BOOST_MIN and sound and not calibrating: sound.cue("tier",3)
	boost_just_ready = maxf(0.,boost_just_ready-dt)
	kick = maxf(0.,kick-dt)
	stall = maxf(0.,stall-dt)
	turbo = maxf(0.,turbo-dt)
	sling = maxf(0.,sling-dt)
	near_cooldown = maxf(0.,near_cooldown-dt)
	split_timer = maxf(0.,split_timer-dt)
	landing_timer = maxf(0.,landing_timer-dt)
	skill_timer = maxf(0.,skill_timer-dt)
	if skill_timer == 0. and combo_score: _bank_skills()
	var previous = distance
	distance_before = distance
	_drive_player(dt)
	if not trial:
		_drive_ai(dt)
		_resolve_contacts(dt)
	if not calibrating:
		_update_transforms()
		_update_camera(dt)
		if not trial: _update_place()
		else: place=1
		if elapsed*10.>=film.size():
			var sample=[distance,player.transform]
			for rival in opponents: sample.append(rival.transform)
			var aero:=PackedVector4Array([player.aero_frame])
			for rival in opponents: aero.append(rival.aero_frame)
			sample.append(aero)
			film.append(sample)
		fastest = maxf(fastest,speed)
		_record(elapsed,player.global_transform)
	var next_sector: float = track.length_m*(checkpoint+1)/track.SECTORS
	if distance >= next_sector and checkpoint < track.SECTORS:
		var stamp = elapsed - dt*(distance-next_sector)/maxf(.01,distance-previous)
		splits.append(stamp)
		if pb > 0.:
			split = stamp - old_run.splits[checkpoint]
		split_timer = 1.8
		if sector_clean: _skill("Clean Sector")
		sector_clean = true
		checkpoint += 1
	if distance >= track.length_m:
		finished = true
		distance = track.length_m # the car itself is drawn where it crossed, clear of the others
		elapsed = splits.back()
		boosting = false
		_bank_skills()
		if calibrating: return
		_results(elapsed, place, barriers == 0, fastest,0. if trial else _finish_margin())
		_update_transforms()

# Once the player crosses the line, gap correction is zero. Simulate the
# remaining unassisted drive so a 3-second win is decided by finish times.
func _finish_margin(lines = []):
	var start = elapsed
	var positions = _ai_s.duplicate()
	var speeds = _ai_v.duplicate()
	var rolls = _ai_roll.duplicate()
	var lanes = _ai_lane.duplicate()
	var lats = _ai_lat.duplicate()
	var steers = _ai_steer.duplicate()
	var old_gap = gap
	var margin := -1.
	# The first rival home decides the margin; a race runs on until the last one has a time.
	while true:
		if margin < 0. and _ai_s.max() >= track.length_m: margin = elapsed-start
		if margin >= 0. and (calibrating or _ai_s.min() >= track.length_m or elapsed-start > 60.): break
		elapsed += 1./60.
		_drive_ai(1./60.)
		if not lines.is_empty() and roundi(elapsed*60.) % 6 == 1:
			for i in AI_COUNT:
				lines[i].append([_ai_s[i],_ai_lane[i]])
	elapsed = start
	if not calibrating:
		_ai_s = positions
		_ai_v = speeds
		_ai_roll = rolls
		_ai_lane = lanes
		_ai_lat = lats
		_ai_steer = steers
		gap = old_gap
	return margin

func _make_cars() -> void:
	var car_scene = load(CAR_SCRIPT)
	if car_scene == null:
		push_error("Could not load res://car.gd")
		return
	player = car_scene.new() as Node3D
	player.name = "PlayerCar"
	player.set("paint", Color("#eff9ff"))
	add_child(player)
	opponents.clear()
	if _demo and "--verify" in OS.get_cmdline_user_args(): roster.rng.seed = track.course_seed # repeatable benchmark field
	roster.draw(self,false)
	for i in AI_COUNT:
		var rival: Node3D = car_scene.new() as Node3D
		rival.name = "Rival_%02d" % (i + 1)
		var body=BODIES[roster.models[i]]
		rival.model_name=body.glb
		rival.kit=body.get("kit",0)
		rival.paint=Color(LIVERY[roster.paints[i]])
		add_child(rival)
		rival.display_finish(rival.paint,Color(TRAIL[roster.paints[i]]))
		opponents.append(rival)


func _make_camera() -> void:
	_chase_camera = Camera3D.new()
	_chase_camera.name = "ChaseCamera"
	_chase_camera.set_cull_mask_value(4, false) # Reflection proxies only.
	_chase_camera.current = true
	_chase_camera.fov = 62.0
	_chase_camera.far = 2200.
	add_child(_chase_camera)


func _reset_race() -> void:
	if track == null:
		return
	if sound: sound.end_intro()
	film.clear()
	_ai_s.clear()
	_ai_v.clear()
	_ai_roll.clear()
	_ai_lane.clear()
	_ai_phase.clear()
	_ai_lat.clear()
	_ai_steer.clear()
	_ai_brake.clear()
	_ai_burn.clear()
	_over = false
	_player_s = 0.0
	_lateral = 0.0
	_lateral_velocity = 0.0
	_steer = 0.0
	_yaw = 0.0
	_slip_angle = 0.0
	_cam_up = track.frame(0.0).basis.y
	speed = 0.0
	boosting=false
	_manual_boosting = false
	boost_ready = true
	boost_just_ready = 0.0
	_prev_boost_ready = true
	_prev_boost_segs = 1
	player.aero=0.0
	distance = 0.0
	boost = 1.0
	aero_downforce = 0.0
	aero_mode = "NOMINAL"
	wall_adhesion = 0.0
	wall_angle_deg = 0.0
	health = 1.0
	damage_zones = Vector4.ZERO
	damage_flash = 0.0
	wreck_timer = 0.0
	wreck_zones = Vector4.ZERO
	_vo_online_done = false
	_vo_wall_in_done = false
	_vo_wall_out_done = false
	_vo_jump_done = false
	_vo_final_done = false
	_vo_last_strip_idx = -1
	_vo_hull_warned = false
	place = AI_COUNT + 1
	elapsed = 0.0
	countdown = 1.35 if retry else 3.
	_reset_recording()
	impact = 0.
	scraping = 0.
	_grind = 0.
	_slide = 0.
	_near_armed = true
	relay_hits = 0
	hop_height = 0.
	hop_time = 0.
	airtime = 0.
	air_bonus = 0
	landing_timer = 0.
	last_hop = false
	braking = false
	drift_tier = 0
	drift_charge = 0.
	boost_chain = 1
	segments = 1
	drafting = false
	draft_time = 0.
	sling = 0.
	turbo = 0.
	chain_used = 0.
	chain_risk = 0.
	skill_name = ""
	skill_timer = 0.
	multiplier = 1
	score = 0
	combo_score = 0
	skills.clear()
	checkpoint = 0
	split_timer = 0.
	nemesis = ""
	nemesis_index = -1
	result_time = 0.
	_ai_time.clear()
	launch_hint = ""
	pressed_at = -2.
	stall = 0.
	sector_clean = true
	barriers = 0
	fastest = 0.
	kick = 0.
	zoom = 0.
	lag = 0.
	last_strip = -1
	_pads_hit.clear()
	pad_flash = 0.0
	near_cooldown = 0.
	contact = [0,0,0,0,0]
	touched = [false,false,false,false,false]
	passing = [true,true,true,true,true]
	finished = false
	_drifting = false
	for i in opponents.size():
		_ai_s.append(0.0)
		_ai_v.append(0.0)
		_ai_roll.append(0.0)
		_ai_lane.append(home_lanes[i])
		_ai_phase.append(float(i) * 1.7)
		for row in [_ai_lat,_ai_steer,_ai_brake,_ai_burn]: row.append(0.0)
		_ai_s[i] = 9.0 + float(i) * 8.0
	_set_paused(false)
	_update_transforms()
	if _chase_camera != null:
		_update_camera(0.0)
	_update_place()


func assist_level() -> int:
	return controls.options.get("Steering Assist", 1)


# The extra grid time belongs only to a full spoken introduction.
# Restarts keep their short countdown and demos retain their capture timing.
func begin_countdown():
	if not _demo and not retry and controls.options.get("Race intro",1):
		countdown=sound.prepare_intro()
	intro_duration=countdown
	if not trial:
		roster.draw(self,true)
		# Keep simulation benchmarks and medal calibration on the original lanes.
		var benchmark:=_demo and "--verify" in OS.get_cmdline_user_args()
		if not benchmark: home_lanes=roster.lanes
		for i in AI_COUNT:
			var rival=opponents[i]
			rival.set_body(BODIES[roster.models[i]])
			rival.display_finish(Color(LIVERY[roster.paints[i]]),Color(TRAIL[roster.paints[i]]))
			rival._dyn_init=false
			_ai_lane[i]=home_lanes[i]
			if not benchmark: _ai_s[i]=roster.positions[i]
			rival.visible=true
	_update_transforms()
	if DisplayServer.get_name()!="headless":
		if not launch_grid:
			launch_grid=preload("res://launch_grid.gd").new()
			add_child(launch_grid)
		launch_grid.build(self)
	_update_camera(0.)

func _set_paused(value: bool) -> void:
	if value: _restore_tick()
	paused = value
	if sound: sound.pause_intro(value)
	get_tree().paused = value


func _drive_player(delta: float) -> void:
	var body := active_body_data()
	var road_now: Transform3D = track.frame(distance)
	var road_next: Transform3D = track.frame(distance + 8.0)
	var bend: float = _bend(road_now, road_next) / 8.0
	var road_ahead: Transform3D = track.frame(distance + 20.0)
	var bend_ahead: float = _bend(road_next, road_ahead) / 12.0
	# Preserve/moon mag-rail climbs: a steep crest is not a turn, so measure bends on the level.
	if track.stage in ["preserve", "moon"] and not track.CLIMBS.is_empty():
		var flat := Vector3(1., 0., 1.)
		bend = (road_now.basis.z*flat).signed_angle_to(road_next.basis.z*flat, Vector3.UP) / 8.0
		bend_ahead = (road_next.basis.z*flat).signed_angle_to(road_ahead.basis.z*flat, Vector3.UP) / 12.0
	var wall_t: float = track.adhesion(distance)
	wall_adhesion = wall_t if track.CLIMBS.is_empty() else maxf(wall_t, track.climb(distance))
	wall_angle_deg = rad_to_deg(acos(clampf(road_now.basis.y.y, -1.0, 1.0)))
	var grav_lat: float = Vector3.DOWN.dot(road_now.basis.x)

	var v_ratio := clampf(speed / 155.0, 0.0, 1.4)
	var health_aero := 1.0 - 0.16 * (1.0 - health)
	var raw_downforce := clampf(v_ratio * v_ratio, 0.0, 1.5) * float(body.aero_mult) * health_aero * (0.76 if boosting else (1.36 if braking else 1.0))
	var moon: bool = track.stage == "moon"
	var vac: bool = moon and track.vacuum(distance) > 0.
	# No air outside the tubes: no downforce, drag or slipstream.
	if vac: raw_downforce = 0.0
	aero_downforce = lerpf(aero_downforce, raw_downforce, 1.0 - exp(-delta * 10.0))
	var turn_authority := (1.32 + 0.62 * aero_downforce) * (1.32 if _drifting else 1.0) * clampf(speed / 16.0, 0.0, 1.0)

	var steer_input := 0.0
	var stick := 0.0
	var throttle := 0.0
	braking = false
	var boost_input := false
	var drift_input := false
	if _demo:
		var bend_eff := lerpf(bend, bend_ahead, 0.22)
		var desired_lat := -grav_lat * wall_t * 0.40
		var blocked_ahead := false
		var lane_pad := false
		for p_idx in track.PADS.size():
			var pad_s: float = track.PADS[p_idx][0]
			if distance > pad_s - 150.0 and distance < pad_s + track.PAD_LEN:
				# Skip a pad whose lane is occupied: a rival contact costs more than the pad gives.
				var blocked := false
				if not trial:
					for i in AI_COUNT:
						var ds_pad := _ai_s[i] - distance
						if ds_pad > -10.0 and ds_pad < 60.0 and absf(_ai_lane[i] - float(track.PADS[p_idx][1])) < 3.6:
							blocked = true
				if blocked and absf(float(track.PADS[p_idx][1])) > 0.5: continue
				desired_lat = track.PADS[p_idx][1]
				lane_pad = absf(desired_lat) > 0.5
				break
		if not trial:
			for i in AI_COUNT:
				var ds_ai := _ai_s[i] - distance
				if ds_ai > -6.0 and ds_ai < 22.0:
					var dl := _lateral - _ai_lane[i]
					if absf(dl) < 4.2:
						var push_dir := signf(dl) if absf(dl) > 0.12 else (-signf(_ai_lane[i]) if absf(_ai_lane[i]) > 0.2 else 1.0)
						desired_lat += push_dir * (4.2 - absf(dl)) * 0.95
						if ds_ai > 5. and ds_ai < 14. and absf(dl) < 2.8 and speed > _ai_v[i]: blocked_ahead = true
		# Aim inside the pad rather than at the outer shoulder. Limit yaw
		# through a lane change so the actuator has room to unwind at speed.
		desired_lat=clampf(desired_lat,-5.2,5.2)
		var target_yaw:=clampf((desired_lat-_lateral)*.044-_lateral_velocity*.009,-.16,.16)
		var ff_steer := -(bend_eff * speed + grav_lat * wall_t * 0.16) / maxf(0.55, turn_authority)
		var yaw_gain := minf(5.8, 0.42 / maxf(delta, 0.016))
		steer_input = clampf(ff_steer + (target_yaw - _yaw) * yaw_gain, -1.0, 1.0)
		throttle = 1.0
		boost_input = (boost >= (0.28 if not _manual_boosting else 0.02)) and absf(_lateral) < 8.0 and not blocked_ahead
		drift_input = not lane_pad and absf(bend_eff) > 0.0050 and speed > 102.0 and absf(_lateral) < 4.5
	else:
		stick = controls.steer()
		# The stick asks for sideways speed and the car finds the heading for it, so the answer is the same at any
		# speed and letting go straightens the car. The assist is how much of each bend it follows by itself:
		# over half on Light, all on Full. Off adds it only as far as the driver steers into the bend. Full also eases
		# off near an edge, but never pulls to the middle. A drift swings wider.
		var aid := assist_level()
		var across: float = stick * [28.,24.,20.][aid] * (1.35 if _drifting else 1.)
		if aid == 2: across = clampf(across, (-EDGE-_lateral)*2., (EDGE-_lateral)*2.) - _slide - grav_lat * wall_t * .8
		var heading := asin(clampf(across/maxf(speed,40.),-.42,.42))
		var follow: float = -(lerpf(bend,bend_ahead,.22) * speed + grav_lat * wall_t * .16)
		follow *= [.7*absf(stick) if stick*follow > 0. else 0.,.6,1.][aid]
		steer_input = clampf((follow + (heading-_yaw)*8.) / maxf(.55,turn_authority), -1., 1.)
		throttle = controls.gas()
		braking = controls.brake() or (controls.options.get("Auto brake",0) and aid < 2 and scraping <= 0. and absf(_lateral) > 7.4 and _lateral_velocity*signf(_lateral) > 3. and speed > 110.0)
		boost_input = controls.held("Boost")
		drift_input = controls.held("Drift")

	_steer = move_toward(_steer, steer_input, delta * (8.5 if _demo else 14.))
	var flying: bool = track.airborne(distance)
	_drifting = not flying and (track.stage != "orbit" or hop_height < .2) and drift_input and absf(_steer if _demo else stick) > 0.12 and speed > 12.0
	if _drifting:
		if drift_charge == 0.: _skill("Drift")
		drift_charge += delta * (1.3 if bend*_steer < 0. else 1.)
		_gain(delta*.1)
		if drift_tier < 3 and drift_charge >= [.9,1.9,3.][drift_tier]:
			drift_tier += 1
			if sound: sound.cue("tier",drift_tier)
	elif drift_charge > 0.:
		turbo = maxf(turbo,[0.,.6,1.7,2.6][drift_tier])
		drift_charge = 0.
		drift_tier = 0
	var hop = not _demo and controls.held("Hop")
	if track.stage == "orbit" and distance >= 3200.:
		# Vertical thrust replaces hopping after launch. Holding altitude
		# avoids contacts but gives up induction pads and drift charging.
		var climb:bool = hop
		if _demo:
			for relay in track.RELAYS:
				if distance >= relay[0]-180. and distance < relay[0]+8.: climb = true
		hop_height = move_toward(hop_height,6. if climb else 0.,delta*9.)
		hop_time = 0.
	else:
		if hop and not flying and not last_hop and hop_time <= 0. and speed > 12.:
			hop_time = 1.8 if track.stage == "moon" else .75
			# Hekla foundry: the updraft off the magma lake carries a hop further.
			if track.stage == "hekla" and distance > track.HEKLA_BREACH + 220. and distance < 8000.: hop_time = 1.15
			_skill("Air")
		last_hop = hop
		hop_time = maxf(0.,hop_time-delta)
		hop_height = sin(hop_time*PI/1.8)*3.0 if track.stage == "moon" else sin(hop_time*PI/.75)*1.25
		if track.stage == "hekla" and distance > track.HEKLA_BREACH + 220. and distance < 8000. and hop_time > 0.: hop_height = sin(clampf(hop_time, 0., 1.15)*PI/1.15)*2.0
		if hop_height > 0. and not flying: _gain(delta*.1)
	# Stay on the roof line until the car below has been pushed clear.
	if _over: hop_height = maxf(hop_height,ROOF)
	pad_flash = maxf(0., pad_flash - delta * 1.6)
	track.pad_flash(last_strip, pad_flash)
	for p_idx in track.PADS.size():
		var pad_s: float = track.PADS[p_idx][0]
		if distance >= pad_s and distance < pad_s + track.PAD_LEN and p_idx not in _pads_hit and absf(_lateral - track.PADS[p_idx][1]) < track.PAD_HALF and hop_height < .2:
			last_strip = p_idx
			_pads_hit.append(p_idx)
			pad_flash = 1.
			_gain(.35)
			if wreck_timer <= 0. and health < 1.:
				var lost := 1. - health
				health = minf(1.,health+.04)
				damage_zones *= (1. - health) / lost
			turbo = maxf(turbo,.65)
			_skill("Induction")
			if _pads_hit.size()%4 == 0:
				skill_name = "Flux bonus"
				combo_score += 400
				if not calibrating: _rumble(.56,.08)
	if track.stage == "orbit" and distance >= 1850. and distance < 3800.:
		turbo = maxf(turbo, .45)
	if track.stage == "ocean" and distance > 9600. and distance < track.GAP_START: turbo = maxf(turbo, .3)
	# Hekla launch rail: the stators fire the car up the vent.
	if track.stage == "hekla" and distance > 9900. and distance < track.GAP_START: turbo = maxf(turbo, .3)
	# Keep collected charge, but no timed thrust can carry out of a rebuild.
	if wreck_timer > 0.:
		turbo = 0.
		sling = 0.
	var can_ignite := boost >= BOOST_MIN or (_manual_boosting and boost > 0.001)
	var manual := wreck_timer <= 0. and not flying and boost_input and throttle > .05 and can_ignite and stall <= 0.
	_manual_boosting = manual
	if manual:
		var drain = minf(boost, delta * (0.33 / float(body.boost_mult)))
		boost -= drain
		chain_used += drain
		if chain_used >= .999:
			if chain_risk >= .07 and boost > 0.:
				boost_chain = mini(3,boost_chain+1)
			chain_used = 0.
			chain_risk = 0.
	else:
		chain_used = 0.
		chain_risk = 0.
		boost_chain = 1
		boost = minf(segments,boost+delta*.009)
	boost_ready = wreck_timer <= 0. and boost >= BOOST_MIN
	var cur_segs := floori(boost)
	if (boost_ready and not _prev_boost_ready) or (cur_segs > _prev_boost_segs and boost_ready):
		boost_just_ready = 1.1
		if sound and not calibrating:
			sound.cue("tier", 1)
			if not _demo and elapsed > 1.2:
				sound.speak("vo_boost_ready", "TURBO RECHARGED", 2, 8.5)
	_prev_boost_ready = boost_ready
	_prev_boost_segs = cur_segs

	if not calibrating and not _demo and sound != null:
		if not _vo_online_done and elapsed >= 0.45:
			_vo_online_done = true
			sound.speak("vo_online", "SYSTEMS ONLINE  //  COPILOT ACTIVE", 1, 30.0)
		if not _vo_wall_in_done and distance >= track.WALL_START - 35.0:
			_vo_wall_in_done = true
			sound.speak("vo_wall_engage", "ELECTROADHESION ENGAGED  //  VERTICAL WALL", 3, 20.0)
		elif not _vo_wall_out_done and distance >= track.WALL_END - 20.0:
			_vo_wall_out_done = true
			sound.speak("vo_wall_release", "ELECTROADHESION DISENGAGED", 2, 20.0)
		elif not _vo_jump_done and distance >= track.GAP_START - 190.0:
			_vo_jump_done = true
			sound.speak("vo_jump", ("RELAY GAP" if track.stage == "orbit" else "TOWER GAP" if track.stage == "city" else ("COPERNICUS LOW-G LEAP" if track.stage == "moon" else ("SURFACE BREACH" if track.stage == "ocean" else ("ERUPTION LAUNCH" if track.stage == "hekla" else "WATERFALL GORGE")))) + " AHEAD  //  MAGNETIC LAUNCH ARMED", 3, 20.0)
		elif not _vo_final_done and distance >= 12000.0:
			_vo_final_done = true
			sound.speak("vo_final_km", "FINAL KILOMETRE", 2, 20.0)
		elif health < 0.35 and not _vo_hull_warned:
			_vo_hull_warned = true
			sound.speak("vo_hull_warn", "WARNING  //  HULL INTEGRITY CRITICAL", 3, 14.0)
		elif health >= 0.50:
			_vo_hull_warned = false
		for s_idx in track.STRIPS.size():
			var s_strip: float = track.STRIPS[s_idx]
			if s_idx > _vo_last_strip_idx and distance >= s_strip - 175.0 and distance < s_strip - 25.0:
				_vo_last_strip_idx = s_idx
				var lanes := []
				for pad in track.PADS:
					if absf(pad[0] - s_strip) < 30.0:
						var l: String = "LEFT" if pad[1] < -1.0 else ("RIGHT" if pad[1] > 1.0 else "CENTRE")
						if l not in lanes: lanes.append(l)
				sound.speak("vo_boost_pad", "BOOST PAD AHEAD  //  " + " + ".join(lanes), 1, 11.0)
				break
		if track.stage == "moon":
			# Moon callouts (recorded vo_mn_* lines; subtitles only if a clip is missing).
			for w in track.VACUUM:
				if distance >= w[0] - 120.0 and distance < w[0] - 40.0:
					sound.speak("vo_mn_airlock", "AIRLOCK AHEAD  //  CYCLING OUTER DOOR", 2, 15.0)
			if distance >= 300.0 and distance < 420.0:
				sound.speak("vo_mn_low_g", "LUNAR GRAVITY 1.62  //  TYRE LOAD DOWN  //  BRAKE EARLY", 1, 120.0)
			for c in [3200.0, 9180.0]:
				if distance >= c and distance < c + 60.0:
					sound.speak("vo_mn_crater", "CRATER PLUNGE  //  HOLD THE LINE", 1, 45.0)
			if distance >= 4450.0 and distance < 4520.0:
				sound.speak("vo_mn_dust", "DUNE SEA  //  REGOLITH ON THE DECK", 1, 60.0)
			if distance >= 7000.0 and distance < 7060.0:
				sound.speak("vo_mn_mass_driver", "MASS DRIVER OVERHEAD", 2, 60.0)
		if track.stage == "hekla":
			# Hekla callouts, recorded as vo_hk_* (vo_hk_hop is subtitle only until recorded).
			for c in [[320.0, "vo_hk_tundra", "POLAR NIGHT  //  ICE ON THE DECK  //  GRIP DOWN"], [2200.0, "vo_hk_crevasse", "CREVASSE AHEAD  //  WE ARE GOING UNDER THE GLACIER"], [3100.0, "vo_hk_glacier", "GLACIER INTERIOR  //  LIGHTS ON"], [track.HEKLA_BREACH - 330.0, "vo_hk_breach", "THERMAL BOUNDARY  //  BRACE FOR BREAKTHROUGH"], [track.HEKLA_BREACH + 180.0, "vo_hk_foundry", "HEKLA FOUNDRY  //  HEAT SHIELD HOLDING  //  UPDRAFT ON THE VIADUCT"], [6100.0, "vo_hk_hop", "VIADUCT DOWN  //  JUMP THE MAGMA LAKE"], [8150.0, "vo_hk_tube", "MAGMA TUBE  //  LAVA RISING ON THE RIGHT"], [9820.0, "vo_hk_rail", "LAUNCH RAIL CHARGED  //  RIDE THE ERUPTION"], [11050.0, "vo_hk_summit", "CALDERA RIM  //  OBSERVATORY AT THE LINE"]]:
				if distance >= c[0] and distance < c[0] + 70.0:
					sound.speak(c[1], c[2], 2, 120.0)
		if track.stage == "ocean":
			# Ocean callouts, recorded as vo_oc_*.
			for c in [[300.0, "vo_oc_storm", "STORM SURGE ON THE SEA WALL  //  SPRAY ON THE DECK"], [track.OCEAN_PORTAL - 180.0, "vo_oc_dive", "DIVE TUNNEL AHEAD  //  GOING UNDER"], [4100.0, "vo_oc_deep", "WE ARE UNDER  //  HULL PRESSURE NOMINAL"], [6600.0, "vo_oc_drowned", "THE OLD COAST CITY  //  WHAT THE SEA TOOK"], [8250.0, "vo_oc_trench", "TRENCH DIVE  //  LIGHTS ARE ALL WE HAVE"], [1800.0, "vo_oc_wall_gap", "SEA WALL BREACHED  //  JUMP THE GAP"], [4250.0, "vo_oc_corkscrew", "CORKSCREW AHEAD  //  ADHESION LOCKED  //  ROLL WITH IT"], [9550.0, "vo_oc_ascent", "LAUNCH SHAFT  //  VERTICAL CLIMB  //  FULL POWER TO THE SURFACE"], [10900.0, "vo_oc_city", "WELCOME TO HALCYON  //  RING ROAD TO THE LINE"]]:
				if distance >= c[0] and distance < c[0] + 70.0:
					sound.speak(c[1], c[2], 2, 120.0)
		if (distance < track.WALL_START - 200.0 or distance > track.WALL_END) and (distance < track.GAP_START - 220.0 or distance > track.GAP_END):
			var f_look1: Transform3D = track.frame(minf(track.length_m, distance + 150.0))
			var f_look2: Transform3D = track.frame(minf(track.length_m, distance + 185.0))
			var ahead_bend: float = _bend(f_look1, f_look2) / 35.0
			if absf(ahead_bend) > 0.0046:
				if ahead_bend > 0.0:
					sound.speak("vo_turn_left", "SHARP LEFT AHEAD", 1, 7.5)
				else:
					sound.speak("vo_turn_right", "SHARP RIGHT AHEAD", 1, 7.5)

	var was = boosting
	boosting = manual or turbo > 0. or sling > 0.
	if boosting and not was:
		kick = .1
		_rumble(.55,.14)

	if wall_t > 0.25: aero_mode = "WALL CLAMP"
	elif braking: aero_mode = "AIRBRAKE"
	elif boosting: aero_mode = "DRS LOW-DRAG"
	elif vac: aero_mode = "VACUUM  /  NO AERO"
	elif drafting: aero_mode = "SLIPSTREAM"
	elif aero_downforce > 0.72: aero_mode = "HIGH DOWNFORCE"
	else: aero_mode = "NOMINAL"

	var health_speed := 1.0 - 0.08 * clampf((0.7 - health) / 0.7, 0.0, 1.0)
	var boost_lim := 1.15 * float(body.boost_mult) if (manual or turbo > 0.) else (1.10 if sling > 0. else (1.06 if drafting else 1.0))
	var limit := 157.0 * float(body.speed_mult) * health_speed * boost_lim * _pace(distance,speed,bend)
	if stall > 0.: throttle = 0.
	if flying:
		braking = false
	elif braking:
		var aero_brake := (34.0 if vac else 44.0 + 34.0 * pow(speed / 155.0, 2.0) * float(body.aero_mult))
		speed = maxf(0., speed - aero_brake * delta)
	elif throttle > .05 or turbo > 0. or sling > 0.:
		# Tyre traction caps low-speed acceleration, then power / (mass * velocity), plus drafting drag reduction.
		var base_power := 4550000.0 if boosting else (3550000.0 if drafting else 3200000.0)
		var power := base_power * float(body.accel_mult)
		var acceleration := minf(34.0 if boosting else 28.5, power / (950.0 * maxf(1.0, speed))) * float(body.accel_mult)
		if drafting: acceleration += 5.5
		# Over the limit only drag slows the car, so a spent boost or a crest bleeds off instead of snapping back.
		speed = move_toward(speed, limit, (acceleration * maxf(throttle, 1.0 if boosting else 0.0) if speed < limit else 14.) * delta)
	else:
		var aero_drag := 2.6 if vac else (4.0 + speed * 0.055 * (1.0 + 0.28 * aero_downforce)) * (0.72 if drafting else 1.0)
		speed = maxf(0.0, speed - aero_drag * delta)
	player.aero = clampf((speed - 75.0) / 85.0 + float(braking), 0.0, 1.0)

	# True road-relative heading & centrifugal slip physics (no automatic road following)
	if not flying:
		_yaw = clampf(_yaw + (_steer * turn_authority + bend * speed + grav_lat * wall_t * 0.16) * delta, -0.82, 0.82)
	else:
		_yaw = move_toward(_yaw, 0.0, delta * 0.6)
	var forward_s := maxf(0.0, speed * cos(_yaw * 0.85))
	_player_s += forward_s * delta
	var previous := distance
	distance = _player_s
	if track.stage == "orbit" and hop_height > 4.:
		for relay in track.RELAYS:
			if previous < relay[0] and distance >= relay[0] and absf(_lateral-relay[1]) < 3.5:
				relay_hits += 1
				_gain(.45)
				if wreck_timer <= 0.: turbo = maxf(turbo,.85)
				_skill("Relay link")
				if sound and not calibrating: sound.cue("tier",mini(3,relay_hits))
	# A magnetic launch keeps even a coasting car clear of the far rim. The
	# same path is used for AI and ghosts. Award only time actually in flight.
	for jump in track.gaps():
		if previous < jump[0] and distance >= jump[0]:
			speed = maxf(speed,135.)
			_gap_air = 0.
			_skill("Air")
		if distance >= jump[0] and previous < jump[1]:
			var dt_air: float = (minf(distance,jump[1])-maxf(previous,jump[0]))/maxf(1.,forward_s)
			airtime += dt_air
			_gap_air += dt_air
			_gain(dt_air*.1)
			if distance >= jump[1]:
				_skill("Reconnection" if track.stage == "orbit" else "Touchdown")
				air_bonus = roundi(_gap_air*500.)*multiplier
				combo_score += air_bonus
				_gap_air = 0.
				landing_timer = 2.
				kick = .15
				_rumble(.82,.18)

	var grip_limit := (105.0 + 72.0 * aero_downforce) * (1.22 if _drifting else 1.0)
	if moon: grip_limit = ((105.0 * (0.62 if vac else 0.8)) + 72.0 * aero_downforce) * (1.22 if _drifting else 1.0)
	# Hekla: ice on the deck from the start to the breakthrough costs a little mechanical grip.
	if track.stage == "hekla" and distance < track.HEKLA_BREACH: grip_limit = (105.0 * lerpf(.86, 1., smoothstep(track.HEKLA_INTAKE, track.HEKLA_BREACH, distance)) + 72.0 * aero_downforce) * (1.22 if _drifting else 1.0)
	var lat_accel_req := bend * speed * speed
	var understeer_push := signf(lat_accel_req) * maxf(0.0, absf(lat_accel_req) - grip_limit) * 0.065
	_slide = understeer_push
	var lateral_target := speed * sin(_yaw) + understeer_push
	var lat_resp := 3.8 if _drifting else (7.5 + 4.5 * clampf(aero_downforce, 0.0, 1.2))
	if vac: lat_resp *= 0.7
	_lateral_velocity = lerpf(_lateral_velocity, lateral_target * 0.25 if flying else lateral_target, 1.0 - exp(-delta * lat_resp))
	if not flying and wall_t > 0.01:
		# Real sideways gravity pull on the 90-degree electroadhesion wall
		var grav_pull := grav_lat * wall_t * (10.5 - 3.5 * clampf(speed / 160.0, 0.0, 1.0))
		_lateral_velocity += grav_pull * delta
	_lateral += _lateral_velocity * delta
	_slip_angle = clampf(_yaw - atan2(_lateral_velocity, maxf(12.0, forward_s)), -0.45, 0.45)

	# A wall holds the car, it never throws it back: the car lines up with the road and slides along, losing speed and
	# hull while it touches, and any steering away from the wall works at once.
	var wall_sign := signf(_lateral)
	var closing := _lateral_velocity * wall_sign
	if absf(_lateral) < 7.4: _near_armed = true
	if absf(_lateral) >= WALL and not flying and closing > .05: # resting beside it costs nothing
		_lateral = wall_sign * WALL
		_lateral_velocity = 0.
		if _yaw * wall_sign > 0.: _yaw = move_toward(_yaw, 0., delta * 9.)
		if scraping <= 0.:
			barriers += 1
			sector_clean = false
			if closing > 9.:
				var severity := clampf(closing / 30., .3, 1.)
				speed *= 1. - .14 * severity
				_apply_damage(severity * .1, int(wall_sign), .35)
				_crash(severity)
		scraping = .3
		speed *= 1. - .2 * delta
		_grind = minf(_grind+delta,.25)
		player.scrape = maxf(player.scrape,.08)
		player.scrape_at = Vector3(wall_sign*_box(0)[0],.45,-.4)
		# The hull wears in small steps, with a short flicker of the damage light for each.
		if _grind >= .25 and speed > 20.:
			_grind = 0.
			var flash := damage_flash
			_apply_damage(.02 * clampf(speed/140.,.3,1.2), int(wall_sign), 0.)
			damage_flash = maxf(flash,.1)
			_rumble(.3,.12)
	elif absf(_lateral) >= WALL:
		_lateral = wall_sign * WALL
		if closing > 0.: _lateral_velocity = 0.
	elif not flying and absf(_lateral)>8.25 and _near_armed and scraping <= 0. and near_cooldown <= 0. and speed > 20.:
		_near_armed = false # one for each approach, not for holding the edge
		_near()
		_rumble(.19,.12)

func _apply_damage(raw_amount: float, side: int, front_bias: float = 0.0) -> void:
	if wreck_timer > 0.: return
	var body := active_body_data()
	var dmg := raw_amount / maxf(0.5, float(body.armor_mult))
	health = maxf(0.0, health - dmg)
	damage_flash = 0.45
	if side < 0:
		damage_zones.x = minf(1.0, damage_zones.x + dmg * 2.6)
	elif side > 0:
		damage_zones.y = minf(1.0, damage_zones.y + dmg * 2.6)
	if front_bias >= 0.0:
		damage_zones.z = minf(1.0, damage_zones.z + dmg * (1.2 + front_bias))
	else:
		damage_zones.w = minf(1.0, damage_zones.w + dmg * (1.2 - front_bias))
	if health <= 0.0:
		wreck_zones = damage_zones
		wreck_timer = REBUILD_SECONDS
		speed *= .48
		turbo = 0.
		sling = 0.
		boosting = false
		_manual_boosting = false
		boost_ready = false
		boost_just_ready = 0.
		if sound and not calibrating: sound.cue("surge",-3)

func _gain(amount):
	chain_risk += minf(segments-boost,amount)
	boost = minf(segments,boost+amount)

func _near():
	near_cooldown = 1.5
	_skill("Near Miss")
	_gain(.08)

func _skill(label):
	skill_timer = 3.
	skill_name = label
	if label == "Near Miss" and skills.has("Drift"): skill_name = "Lucky Escape"
	if label == "Overtake" and skills.has("Slipstream"): skill_name = "Slingshot"
	if label == "Overtake" or (not skills.has(label) and skills.size() == 2):
		segments = mini(3,segments+1)
	skills[label] = true
	multiplier = mini(5,skills.size())
	combo_score += 100*multiplier
	if sound: sound.cue("skill",multiplier)

func _bank_skills():
	score += combo_score
	combo_score = 0
	skills.clear()
	skill_timer = 0.
	multiplier = 1

func _rumble(strength,duration):
	if controls.touch and not _demo and strength>=.55: Input.vibrate_handheld(roundi(90*strength))
	if not _demo:
		for id in Input.get_connected_joypads(): Input.start_joy_vibration(id,strength,strength*.72,duration)

func _crash(severity := 1.):
	landing_timer = 0.
	impact = lerpf(.12,.36,severity)
	sector_clean = false
	combo_score = 0
	_bank_skills()
	segments = maxi(1,segments-1)
	boost = clampf(boost-.25,0.,segments)
	chain_used = 0.
	chain_risk = 0.
	boost_chain = 1
	_rumble(lerpf(.55,1.,severity),.28)
	if sound: sound.cue("impact")

# Brake a finished rival along the run-off. Earlier finishers brake more gently and stop further on,
# so nobody parks on the line where the next car arrives. Keeps running after the player finishes.
# Signed turn of the road from frame a to frame b, measured in a's own plane.
# signed_angle_to about world up returned the whole angle, climbs included, with a sign taken from a
# near-zero term wherever the road pitched without turning. That sign was rounding noise: it differed
# between a Mac and a phone and sent the same race down different paths.
func _bend(a: Transform3D, b: Transform3D) -> float:
	var z: Vector3 = a.basis.inverse() * b.basis.z
	return atan2(z.x, z.z)

func _roll_out(i,dt):
	_ai_v[i] = maxf(0.,minf(_ai_v[i]-dt*(108.-12.*_ai_roll.count(0.)),_clear_speed(i)))
	_ai_roll[i] += _ai_v[i]*dt+.001
	_ai_brake[i] = .1

# Highest speed that does not run into the car ahead.
func _clear_speed(i: int) -> float:
	var top := INF
	var me := _box(i+1)
	for j in range(1 if finished else 0,AI_COUNT+1):
		var ds := _along(j)-_along(i+1)
		if ds < 3. or ds > 30.: continue
		var other := _box(j)
		var room: float = ds-me[1]-other[2]
		if absf(_across(j)-_ai_lane[i]) < me[0]+other[0]-.2:
			top = minf(top,(speed if j == 0 else _ai_v[j-1])+(room-.5)*1.8)
	return top

func _drive_ai(dt):
	var progress = distance/track.length_m
	for i in AI_COUNT:
		_ai_brake[i] = maxf(0.,_ai_brake[i]-dt)
		_ai_burn[i] = maxf(0.,_ai_burn[i]-dt)
		if _ai_s[i] >= track.length_m:
			_roll_out(i,dt)
			continue
		var target_gap = [0.,60.,60.,-40.,-40.][i]
		if target_gap > 0.: target_gap *= maxf(0.,1.-progress/.8)
		var error = distance+target_gap-_ai_s[i]
		var correction = clampf(error*.002,-.08,.08)*(1.-smoothstep(.8,1.,progress))
		var phase = elapsed*.83 + _ai_phase[i]
		var lane = home_lanes[i]+sin(phase)*.41+sin(elapsed*.65)*.75
		# Steer for a boost pad that is close enough to reach; the spacing rule below still keeps cars apart.
		var seeking := false
		for pad in track.PADS:
			var ahead: float = pad[0]+track.PAD_LEN-_ai_s[i]
			if ahead > 0. and ahead < 150. and absf(_ai_lane[i]-pad[1]) < 3.5:
				lane = pad[1]
				seeking = true
		# A rare, seeded error: brakes locked, off line for a second. Never right in front of the player.
		var sector := int(_ai_s[i]/MISTAKE_SPAN)
		var into: float = _ai_s[i]-sector*MISTAKE_SPAN
		var slip: bool = sector > 0 and progress < .94 and into < 170. and posmod(hash([track.course_seed,i,sector]),100) < 7 and not (_ai_s[i] > distance and _ai_s[i]-distance < 25.)
		if slip: lane += 1.8*signf(sin(sector*2.3+i))
		# The nemesis leans on a player alongside, then holds its line instead of
		# pushing the player through a barrier each tick.
		var hunting: bool = i == nemesis_index and _ai_s[i]-distance > -22. and _ai_s[i]-distance < 5. and not touched[i]
		if hunting: lane = clampf(_lateral,-5.8,5.8)
		var me := _box(i+1)
		for j in range(1 if finished else 0,AI_COUNT+1):
			if j == i+1: continue
			# Rivals give way to a player alongside or ahead, and to one closing fast from behind.
			var ds := _along(j)-_along(i+1)
			if absf(ds) > 15. or (j == 0 and (hunting or (ds < -7. and speed < _ai_v[i]+4.))): continue
			var room: float = me[0]+_box(j)[0]+.3
			var beside := _across(j)
			if _ai_lane[i] > beside:
				lane = maxf(lane,beside+room)
			else:
				lane = minf(lane,beside-room)
		lane = clampf(lane,-RIVAL_EDGE,RIVAL_EDGE)
		var rate: float = (5. if i == nemesis_index else (4. if seeking else 2.))*(1.+correction)
		_ai_lat[i] = move_toward(_ai_lat[i],clampf((lane-_ai_lane[i])*3.5,-rate,rate),dt*18.)
		_ai_lane[i] = clampf(_ai_lane[i]+_ai_lat[i]*dt,-RIVAL_EDGE,RIVAL_EDGE)
		var bend := _bend(track.frame(_ai_s[i]),track.frame(_ai_s[i]+8.))/8.
		_ai_steer[i] = lerpf(_ai_steer[i],clampf(_ai_lat[i]*.12-bend*_ai_v[i]*.55,-1.,1.),1.-exp(-dt*9.))
		var top = 159.5+(level-1)*2.6 + sin(phase)*3.
		# Last kilometre: whoever is still in the fight burns everything left.
		if _ai_s[i] > track.length_m-1000. and absf(_ai_s[i]-distance) < 150. and not finished:
			top += 2.5
			_ai_burn[i] = maxf(_ai_burn[i],.1)
		top *= _pace(_ai_s[i],_ai_v[i],bend)
		var torque = 29.0+(level-1)*.60
		# Gap control affects traction and drag equilibrium, never teleports cars.
		var force = maxf(-14.,torque*(1.+correction)*(1.-pow(_ai_v[i]/(top*(1.+correction*.52)),8.)))
		for pad in track.PADS:
			if _ai_s[i] >= pad[0] and _ai_s[i] < pad[0]+track.PAD_LEN and absf(_ai_lane[i]-pad[1]) < track.PAD_HALF:
				force += PAD_KICK
				_ai_burn[i] = .65
		if slip and into > 40.:
			force -= 26.
			_ai_brake[i] = .1
		var clear := _clear_speed(i)
		if _ai_v[i] > clear:
			force = maxf(-45.,(clear-_ai_v[i])/dt)
			if force < -12.: _ai_brake[i] = .15
		_ai_v[i] = clampf(_ai_v[i]+force*dt,0.,178.)
		_ai_s[i] += _ai_v[i]*dt
		if _ai_s[i] >= track.length_m:
			if not _ai_time.has(i): _ai_time[i] = elapsed-(_ai_s[i]-track.length_m)/maxf(1.,_ai_v[i])
			_ai_s[i] = track.length_m
	_separate()
	for i in AI_COUNT: # a shunt can carry a car over the line too
		if _ai_s[i] >= track.length_m and not _ai_time.has(i): _ai_time[i] = elapsed
	if nemesis_index >= 0: gap = _ai_s[nemesis_index]-distance

const MISTAKE_SPAN := 650.

# Share of top speed left by the grade under the car and the tyres' work in a bend.
# Climbs cost up to 6%, descents give it back, a corner at the limit of grip scrubs off 3%.
func _pace(s: float, v: float, bend: float) -> float:
	if track.airborne(s): return 1.
	var grade: float = -track.frame(s).basis.z.y
	var load_ratio := minf(absf(bend)*v*v/170.,1.)
	return 1.-.2*clampf(grade,-.3,.3)-.03*load_ratio*load_ratio

# Car 0 is the player, 1 to 5 the rivals.
const RIVAL_EDGE := 7.12
const ROOF := 1.4 # clears the tallest body, so a 1.25 m hop still makes contact
func _along(i: int) -> float: return _player_s if i == 0 else _ai_s[i-1]+_ai_roll[i-1]
func _across(i: int) -> float: return _lateral if i == 0 else _ai_lane[i-1]
func _velocity(i: int) -> Vector2: return Vector2(_lateral_velocity,speed) if i == 0 else Vector2(_ai_lat[i-1],_ai_v[i-1])
# Yaw of the drawn body, positive to the right.
func _heading() -> float: return _yaw+_steer*(.14 if _drifting else .04)
func _ai_heading(i: int) -> float: return atan2(_ai_lat[i]*2.2,maxf(_ai_v[i],70.))+_ai_steer[i]*.04

# Medal calibration must not depend on the chassis drawn for this race.
func _box(i: int) -> Array:
	if i == 0: return active_body_data().box
	return BODIES[i-1 if calibrating else roster.models[i-1]].box

# Shortest push, in car a's road plane, that takes box a out of box b. Zero when clear.
func _overlap(a: int, b: int) -> Vector2:
	var sa := _along(a)
	var sb := _along(b)
	if absf(sa-sb) > 8.: return Vector2.ZERO
	var rel: Transform3D = track.frame(sa).affine_inverse()*track.frame(sb)
	var at: Vector3 = rel*Vector3(_across(b),0.,0.)
	var ha := _heading() if a == 0 else _ai_heading(a-1)
	var hb := _ai_heading(b-1)-atan2(rel.basis.z.x,rel.basis.z.z)
	var ka := _box(a)
	var kb := _box(b)
	var fa := Vector2(sin(ha),cos(ha))
	var fb := Vector2(sin(hb),cos(hb))
	var ra := Vector2(fa.y,-fa.x)
	var rb := Vector2(fb.y,-fb.x)
	var apart: Vector2 = Vector2(_across(a),0.)+fa*(ka[1]-ka[2])*.5-Vector2(at.x,-at.z)-fb*(kb[1]-kb[2])*.5
	var pushes := [Vector2.ZERO,Vector2.ZERO] # out sideways, out along the road
	var least := [INF,INF]
	for k in 4:
		var axis: Vector2 = [ra,rb,fa,fb][k]
		var reach: float = ka[0]*absf(ra.dot(axis))+(ka[1]+ka[2])*.5*absf(fa.dot(axis))+kb[0]*absf(rb.dot(axis))+(kb[1]+kb[2])*.5*absf(fb.dot(axis))
		var d: float = apart.dot(axis)
		var depth: float = reach+.03-absf(d)
		if depth <= 0.: return Vector2.ZERO
		if depth < least[k>>1]:
			least[k>>1] = depth
			pushes[k>>1] = axis*(depth if d >= 0. else -depth)
	if least[1] <= least[0]: return pushes[1]
	if least[0] < .3: return pushes[0]
	# Deep on both: leave by the face that was crossed last.
	var closing := _velocity(b)-_velocity(a)
	var side_time: float = least[0]/maxf(1.,closing.dot(pushes[0].normalized()))
	var road_time: float = least[1]/maxf(1.,closing.dot(pushes[1].normalized()))
	return pushes[0] if side_time <= road_time else pushes[1]

func _shift(i: int, by: Vector2):
	if i == 0:
		_lateral = clampf(_lateral+by.x,-9.55,9.55)
		_player_s = maxf(distance_before,_player_s+by.y)
		distance = _player_s
	else:
		_ai_lane[i-1] = clampf(_ai_lane[i-1]+by.x,-RIVAL_EDGE,RIVAL_EDGE)
		if _ai_s[i-1] >= track.length_m: _ai_roll[i-1] = maxf(.001,_ai_roll[i-1]+by.y)
		else: _ai_s[i-1] = minf(track.length_m,_ai_s[i-1]+by.y)

# Both cars give up half of the overlap they drove into this tick and trade momentum along
# the contact normal. What follows, a slide apart or a nudge forward, plays out over the next ticks.
var distance_before := 0.
func _separate():
	var was_over := _over
	_over = false
	for pass_index in 6:
		var clear := true
		for a in range(1 if finished else 0,AI_COUNT):
			for b in range(a+1,AI_COUNT+1):
				var push := _overlap(a,b)
				if push == Vector2.ZERO: continue
				if a == 0 and hop_height >= (ROOF-.05 if was_over else ROOF):
					# Above the roof: ease the cars apart before the player can land.
					_over = true
					if pass_index == 0:
						var away := 1. if _lateral >= _ai_lane[b-1] else -1.
						_shift(0,Vector2(away*.03,0.))
						_shift(b,Vector2(-away*.03,0.))
					continue
				clear = false
				if pass_index == 0: _trade(a,b,push.normalized())
				# A car against its limit passes the whole correction to the other one.
				var from := Vector2(_across(a),_along(a))
				_shift(a,push*.5)
				var rest := Vector2(_across(a),_along(a))-from-push
				from = Vector2(_across(b),_along(b))
				_shift(b,rest)
				_shift(a,Vector2(_across(b),_along(b))-from-rest)
		if clear: break

func _trade(a: int, b: int, n: Vector2):
	var va := _velocity(a)
	var vb := _velocity(b)
	var closing := (vb-va).dot(n)
	var side := absf(n.x) > .7
	if closing > 0.:
		var kick_v := n*closing*(.62 if side else .58)
		va += kick_v
		vb -= kick_v
	if side: # Paint against paint drags the two speeds together.
		var drag := (vb.y-va.y)*.012
		va.y += drag
		vb.y -= drag
	_ai_lat[b-1] = clampf(vb.x,-7.,7.)
	_ai_v[b-1] = maxf(0.,vb.y)
	if a > 0:
		_ai_lat[a-1] = clampf(va.x,-7.,7.)
		_ai_v[a-1] = maxf(0.,va.y)
		return
	_lateral_velocity = va.x
	speed = maxf(0.,va.y)
	if side and _yaw*n.x < 0.: _yaw *= .8
	_touch(b-1,n,maxf(0.,closing),side)
	if calibrating: return
	var mine := _box(0)
	player.scrape = maxf(player.scrape,.06+.02*minf(closing,8.))
	player.scrape_at = Vector3(-signf(n.x)*mine[0],.5,-clampf((_along(b)-_player_s)*.5,-2.4,2.4)) if side else Vector3((_ai_lane[b-1]-_lateral)*.5,.45,mine[2] if n.y > 0. else -mine[1])
	if closing > 1.:
		player.jolt = signf(n.x)*minf(.012*closing,.05)
		opponents[b-1].jolt = -player.jolt*1.4

# The player and rival i meet. Rubbing costs nothing but paint; a real hit costs hull and boost,
# unless the rival ran into the back of the player.
func _touch(i: int, n: Vector2, closing: float, side: bool):
	if not touched[i]:
		touched[i] = true
		contact[i] += 1
		if contact[i] >= 2 and nemesis_index < 0:
			nemesis_index = i
			nemesis = NAMES[i]
	if closing > (3. if side else 9.) and impact <= 0. and (side or n.y < 0.):
		_apply_damage(clampf(closing*(.02 if side else .009),.05,.15), 1 if n.x < 0. else -1, .5 if n.y < 0. else -.5)
		_crash()

func _wet() -> bool:
	return [distance<4300.,false,true][controls.options.get("Weather",0)]

func _resolve_contacts(dt):
	drafting = false
	draft_slot = -1
	for i in AI_COUNT:
		var ds = _ai_s[i]-distance
		var dl = _ai_lane[i]-_lateral
		if ds > 0. and ds < 26. and absf(dl)<1.1+ds*.075 and not (track.stage == "moon" and track.vacuum(distance) > 0.):
			drafting = true
			draft_slot = i
		if ds > 7.:
			passing[i] = true
			touched[i] = false
		if ds < 0. and passing[i]:
			passing[i] = false
			if not touched[i] and impact <= 0.:
				if absf(dl)<3.86: _near()
				_skill("Overtake")
	if drafting:
		_gain(.12*dt)
		draft_time += dt
		if wreck_timer <= 0. and draft_time >= 1. and draft_time-dt < 1.:
			sling = 1.5
			_skill("Slipstream")
	else: draft_time = 0.

func _update_transforms():
	player.global_transform = _car_transform(_player_s,_lateral,-_heading()).translated_local(Vector3(0,hop_height,0)).rotated_local(Vector3.BACK,-_steer*.058)
	for i in AI_COUNT:
		opponents[i].global_transform = _car_transform(_ai_s[i]+_ai_roll[i],_ai_lane[i],-_ai_heading(i)).rotated_local(Vector3.BACK,-_ai_steer[i]*.058)

func _update_camera(dt):
	if not dt: # A cut, not motion.
		_snap = true
		_blended = false
	var road: Transform3D = track.frame(_player_s)
	var v = speed/178.
	zoom = lerpf(zoom,1. if boosting else 0.,1.-exp(-dt*13.))
	lag = lerpf(lag,_lateral,1.-exp(-dt*9.))
	var intro = smoothstep(.45,3.,countdown) if not retry and not controls.options.get("Reduced motion",0) else 0.
	var photo = smoothstep(0.,2.4,result_time)
	var amplitude = (.018*v*v + impact*.48 + kick*.48 + float(drafting)*.007)*(1-controls.options.get("Reduced motion",0))
	var shake = Vector3(sin(elapsed*57.),sin(elapsed*83.),0.)*amplitude
	var height: float = track.air_height(_player_s)+track.ramp_lift(_player_s)
	var wall_t: float = track.adhesion(_player_s)
	var reduced := float(controls.options.get("Reduced motion", 0))
	var grav_lat: float = Vector3.DOWN.dot(road.basis.x)
	# The camera rides on the chassis: it trails under thrust, closes up under braking and dips on landing.
	if dt:
		_surge = lerpf(_surge,clampf((speed-_surge_speed)/dt/30.,-1.4,1.),1.-exp(-dt*7.))
		var up: bool = track.airborne(_player_s) or hop_height > .05
		if _aloft and not up:
			_heave_speed = -2.6
			player.scrape = .16
			player.scrape_at = Vector3(0.,.12,2.2)
		_aloft = up
		_heave_speed += (-190.*_heave-15.*_heave_speed)*dt
		_heave += _heave_speed*dt
	else:
		_surge = 0.
		_heave = 0.
		_heave_speed = 0.
		_aloft = false
	_surge_speed = speed
	var ride := 1.-reduced
	var offset = Vector3(lerpf(_lateral,lag,.68),2.04+height+hop_height*.42-zoom*.25+_heave*ride,6.33+v*.63+zoom*.69+_surge*.55*ride)
	if wall_t > 0.001 and not bonnet and not finished:
		offset.x += -signf(grav_lat) * 0.95 * wall_t * (1.0 - 0.6 * reduced)
		offset.y += 0.38 * wall_t
		offset.z += 1.05 * wall_t
	if track.stage == "orbit":
		offset += Vector3(0.,.82,2.55)*smoothstep(960.,1430.,_player_s)
		if _player_s>=3200.: offset.y+=hop_height*.58
		# Clear the muzzle, then swing out to reveal the curving horizon.
		var reveal:=smoothstep(3210.,3600.,_player_s)*(1.-smoothstep(3830.,4370.,_player_s))
		offset+=Vector3(4.8,3.6,5.2)*reveal*(1.-reduced)
	if launch_grid and launch_grid.visible: launch_grid.update(self)
	var sweep:=smoothstep(3.35,maxf(3.45,intro_duration),countdown) if intro>0. and not trial else 0.
	offset+=Vector3(roster.camera_side*(3.9-6.2*sweep),roster.fly_height-1.2-1.3*sweep,5.3-20.*sweep)*intro
	var target: Vector3 = track.frame(_player_s+16.) * Vector3(_lateral*.88,1.+height*.77+hop_height*.25,0)
	if intro>0.: target=target.lerp(track.frame(6.+16.*sweep).origin,intro)
	if track.stage=="orbit" and _player_s>=3200.: target+=road.basis.y*(hop_height*.75+.75)
	var glass=smoothstep(8930.,9060.,_player_s)*(1.-smoothstep(9340.,9470.,_player_s))*float(track.GLASS_START<track.length_m)
	offset.y+=glass*2.7
	offset.z+=glass*1.12
	target-=road.basis.y*glass*3.4
	if bonnet:
		offset = Vector3(_lateral,1.15+height+hop_height,-1.32)
		target = track.frame(_player_s+21.) * Vector3(_lateral,1.15+height+hop_height+track.air_pitch(_player_s)*14.,0)
		if track.stage=="orbit":
			var lift := .84*smoothstep(3170.,3700.,_player_s)
			offset.y+=lift
			target+=road.basis.y*lift
	if finished:
		var travel = (1.-exp(-result_time*2.))*speed*.065
		road = track.frame(_player_s+travel)
		player.global_transform = _car_transform(_player_s+travel,_lateral,0.)
		for i in AI_COUNT:
			opponents[i].global_transform = _car_transform(_ai_s[i]+_ai_roll[i]+travel,_ai_lane[i],0.)
		offset = Vector3(_lateral+sin(photo*2.)*4.5,2.-photo,6.4*cos(photo*2.))
		target = road * Vector3(_lateral,.63,-(1.-photo)*9.)
		ghost.visible = false
	var target_up := road.basis.y
	if wall_t > 0.001 and not bonnet and not finished and reduced < 0.5:
		target_up = road.basis.y.lerp(Vector3.UP, 0.42 * wall_t).normalized()
	# Climbs (track.CLIMBS, every stage but the city): the camera keeps a share of world-up
	# instead of pitching with the road, pulls back and drops, so the road rears up the
	# screen and the car is seen from below. Camera only; the simulation is untouched.
	var cl := 0.
	if not bonnet and not finished:
		for w in track.CLIMBS: cl = maxf(cl, smoothstep(w[0]-110., w[0]+10., _player_s)*(1.-smoothstep(w[1]-10., w[1]+110., _player_s)))
	var cam_pos: Vector3 = road * (offset+shake)
	if cl > 0.:
		offset += Vector3(0., -.5, 2.2) * cl
		cam_pos = road * (offset+shake) + Vector3(sin(elapsed*31.), sin(elapsed*43.), 0.) * .06 * cl * (1.-reduced)
		var d: Vector3 = (target - cam_pos).normalized()
		var flat := Vector3(d.x, 0., d.z)
		if flat.length() > .01:
			var p := asin(clampf(d.y, -1., 1.))
			# Lag the road's pitch by at most 17 degrees: more and the deck fills the frame.
			var pk := p - signf(p)*minf(absf(p)*.45, .30) * cl * (1.-.5*reduced)
			d = flat.normalized()*cos(pk) + Vector3.UP*sin(pk)
			target = cam_pos + d*20.
		target_up = target_up.lerp(Vector3.UP, cl).normalized()
	if not bonnet and not finished:
		# Ramps, steep climbs and hard hits can sink the camera into the deck behind the car: ease it off a soft floor.
		var back: float = _player_s-offset.z
		for i in 2:
			var bed: Transform3D = track.frame(back)
			back -= clampf((cam_pos-bed.origin).dot(bed.basis.z),-20.,20.)
		var lift := 0.
		var deck: Transform3D = track.frame(back)
		if not track.airborne(back):
			var clear: float = (cam_pos-deck.origin).dot(deck.basis.y)-track.ramp_lift(back)
			if clear < 1.8: lift = 1.2+.6*exp((clear-1.8)/.6)-clear
		_cam_lift = lerpf(_cam_lift,lift,1.-exp(-dt*(18. if lift > _cam_lift else 5.))) if dt > 0. else lift
		cam_pos += deck.basis.y*_cam_lift
	_cam_up = _cam_up.lerp(target_up, 1.0 - exp(-dt * 4.5)).normalized() if dt > 0.0 else target_up
	_chase_camera.global_position = cam_pos
	_chase_camera.look_at(target, _cam_up)
	_chase_camera.fov = lerpf(_chase_camera.fov,52.+5.*controls.options.get("FOV",2)+(v*13.+zoom*7.+wall_t*4.+cl*8.+maxf(_surge,0.)*3.)*(1.-.85*controls.options.get("Reduced motion",0))-photo*25.,1.-exp(-dt*13.)) if dt else 62.

func _car_transform(s: float, lane: float, yaw: float) -> Transform3D:
	var road: Transform3D = track.frame(s)
	var pose := road * Transform3D(Basis(Vector3.UP, yaw)*Basis(Vector3.RIGHT,track.air_pitch(s)+atan(track.ramp_lift(s+.5)-track.ramp_lift(s-.5))), Vector3(lane, track.air_height(s)+track.ramp_lift(s), 0.0))
	if track.stage == "orbit" and s > 3170.:
		var lift := smoothstep(3170.,3700.,s)
		# A slow, shallow float: anything faster or tied to the lane reads as a fake bob.
		pose = pose.translated_local(Vector3.UP*lift*(.84+.035*sin(s*.006)))
		pose = pose.rotated_local(Vector3.BACK,clampf(yaw*1.6,-.42,.42)*lift)
		# Roll the airframe around its centre of mass, leaving the driver's
		# horizon level. Finish the roll before the next relay.
		if not controls.options.get("Reduced motion",0) and not bonnet:
			for span in track.flux_spans:
				if s>span[0] and s<span[1]:
					var spin:=TAU*smoothstep(span[0],span[1],s)*(-1. if s<6000. else 1.)
					pose=pose.translated_local(Vector3.UP*.6).rotated_local(Vector3.BACK,spin).translated_local(Vector3.DOWN*.6)
	return pose


func _update_place() -> void:
	if trial:
		place=1
		return
	var ahead := 0
	for rival_s in _ai_s:
		if rival_s > _player_s or rival_s >= track.length_m: ahead += 1
	place = ahead + 1

# The finishing order: {name, car, paint, time, you}, the winner first.
func standings() -> Array:
	var rows := []
	for i in AI_COUNT:
		rows.append({"name":NAMES[i],"car":BODIES[roster.models[i]].name,"paint":Color(LIVERY[roster.paints[i]]),"time":_ai_time.get(i,INF),"you":false})
	rows.sort_custom(func(a,b): return a.time < b.time)
	rows.insert(clampi(place-1,0,AI_COUNT),{"name":"You","car":active_body_data().name,"paint":player.paint,"time":elapsed,"you":true})
	return rows

# Adaptive projector headlights (headlights.gd) on the player and every rival. Off by
# default; a stage turns them on and sets each one's `level` (0..1 darkness) per frame.
func enable_headlights(on := true, tier := 1) -> Array:
	var out := []
	for c in [player] + opponents:
		if not is_instance_valid(c): continue
		var h = c.get_node_or_null("Headlights")
		if on and h == null:
			h = load("res://headlights.gd").new()
			h.name = "Headlights"
			h.quality = tier
			h.setup(self, c, c == player)
			c.add_child(h)
		if h:
			h.visible = on
			out.append(h)
	return out
