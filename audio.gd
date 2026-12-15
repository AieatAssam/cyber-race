extends Node
## Four stereo stems share a 16-bar clock. Mutes never restart the transport.
static var music_enabled := true
var mixer: AudioStreamGeneratorPlayback
var voices=[]
var race
var loops := {}
var clips := {}
var lowpass := AudioEffectLowPassFilter.new()
var chamber := AudioEffectReverb.new()
var last_distance := -1.0
var last_gaps := []
var last_count := 4
var was_boost := false
var was_finished := false
var last_pass := -1.0

var music_bus: int
var duck_time := 0.
var lift_time := 0.
var space_time := 0.
var moments := {}
var metering := false
var peaks := {}
var stopping := false
var voice_player: AudioStreamPlayer
var voice_clips := {}
var copilot_line := ""
var copilot_timer := 0.0
var _vo_cooldowns := {}
var _vo_gap := 0.0
var _vo_priority := 0

func _ready():
	race = get_parent()
	var track = race.track
	# Crossings lead the landmark a little. Pitch ratios are in semitones.
	moments = {
		1340: ["skill", 9], 3220: ["tier", 3], 4840: ["pass", -5],
		6350: ["surge", -15], 9920: ["impact", -11], 11620: ["skill", 11],
		300: ["skill", 7], 1630: ["pass", -19], 2170: ["impact", -8],
		2600: ["tier", -5], 3000: ["surge", -7], 3510: ["finish", 5],
		3750: ["skill", 3], track.MID: ["finish", 0], 4550: ["pass", -8],
		4600: ["tier", -12], 4720: ["skill", -5], 5050: ["surge", -12],
		5650: ["skill", 0], 6100: ["pass", -17], 6620: ["skill", 2],
		6920: ["tier", -5], 7050: ["skill", 7], 7200: ["skill", 12],
		7320: ["tier", 0], track.WALL_START: ["surge", -5],
		track.HIGH: ["finish", 7], track.GLASS_START: ["tier", 7],
		9660: ["surge", 5], 10250: ["skill", 7], track.GAP_START: ["pass", -12],
		track.GAP_END: ["impact", -5], 11950: ["finish", 12], 12520: ["skill", 12],
	}
	for i in track.RINGS.size():
		moments[track.RINGS[i]] = ["surge", [-3, 0, 4][i]]
	for bus in ["Engine", "SFX", "Music"]:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
		var index := AudioServer.get_bus_index(bus)
		# Bus layout persists across course reloads.
		if bus == "Engine":
			if AudioServer.get_bus_effect_count(index) == 0:
				AudioServer.add_bus_effect(index, lowpass)
				AudioServer.add_bus_effect(index, chamber)
			else:
				lowpass = AudioServer.get_bus_effect(index, 0)
				chamber = AudioServer.get_bus_effect(index, 1)
			lowpass.cutoff_hz = 19000
			chamber.room_size = 0.79
			chamber.wet = 0
	if AudioServer.get_bus_effect_count(0) == 0:
		var limiter := AudioEffectHardLimiter.new()
		limiter.ceiling_db = -1.
		AudioServer.add_bus_effect(0, limiter)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Engine"), -7.)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("SFX"), -3.)
	music_bus = AudioServer.get_bus_index("Music")
	AudioServer.set_bus_volume_db(music_bus, -10.)
	metering = "--audio-meter" in OS.get_cmdline_user_args()
	get_tree().auto_accept_quit = false
	for id in ["impact", "tier", "skill", "pass", "go", "tick", "finish", "surge"]:
		var wav=_read(id,false)
		var data=wav.data
		var stride=4 if wav.stereo else 2
		var pcm=PackedVector2Array()
		pcm.resize(data.size()/stride)
		for i in pcm.size():
			var left=data.decode_s16(i*stride)/32768.
			pcm[i]=Vector2(left,data.decode_s16(i*stride+2)/32768. if wav.stereo else left)
		clips[id]=pcm
	for id in ["pad", "pulse", "lead", "dawn", "drive", "air", "road", "scrub", "plasma"]:
		var player := AudioStreamPlayer.new()
		player.bus = "Music" if id in ["pad","pulse","lead","dawn"] else "Engine"
		player.stream = _read(id, true)
		player.volume_db = -65
		add_child(player)
		loops[id] = player
	var fx=AudioStreamPlayer.new()
	fx.bus="SFX"
	fx.stream=AudioStreamGenerator.new()
	fx.stream.mix_rate=32000
	fx.stream.buffer_length=.065
	add_child(fx)
	fx.play()
	mixer=fx.get_stream_playback()
	for id in ["vo_online", "vo_turn_left", "vo_turn_right", "vo_boost_pad", "vo_boost_ready", "vo_wall_engage", "vo_wall_release", "vo_jump", "vo_hull_warn", "vo_final_km"]:
		var vo_path := "res://tools/audio_assets/%s.wav" % id
		if FileAccess.file_exists(vo_path) or ResourceLoader.exists(vo_path):
			voice_clips[id] = _read(id, false)
	voice_player = AudioStreamPlayer.new()
	voice_player.bus = "SFX"
	voice_player.volume_db = -1.5
	add_child(voice_player)
	for player in loops.values():
		player.play()

func _read(id: String, loop: bool) -> AudioStreamWAV:
	var path := "res://tools/audio_assets/%s.wav" % id
	# Allow a source checkout without import caches and remapped PCK assets.
	var stream: AudioStreamWAV
	if FileAccess.file_exists(path) and not OS.has_feature("template"):
		stream = AudioStreamWAV.load_from_file(path)
	else:
		stream = load(path) as AudioStreamWAV
	if loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
	return stream

func _unhandled_key_input(event):
	if event.pressed and not event.echo and event.keycode == KEY_M:
		music_enabled = not music_enabled

func speak(id: String, subtitle: String, priority: int = 1, cooldown: float = 6.0) -> void:
	if stopping or race == null or race._demo or race.calibrating or race.paused: return
	if not race.controls.options.get("Copilot", 1): return
	if not voice_clips.has(id): return
	if _vo_cooldowns.get(id, 0.0) > 0.0: return
	if voice_player and voice_player.playing:
		if priority >= 3 and _vo_priority < priority:
			voice_player.stop()
		else:
			return
	elif _vo_gap > 0.0 and priority < 3:
		return
	var stream: AudioStreamWAV = voice_clips[id]
	voice_player.stream = stream
	voice_player.play()
	_vo_cooldowns[id] = cooldown
	_vo_priority = priority
	var clip_len := stream.get_length()
	_vo_gap = maxf(_vo_gap, clip_len + 1.2)
	duck_time = maxf(duck_time, clip_len + 0.15)
	copilot_line = subtitle
	copilot_timer = clip_len + 0.5

func cue(id: String, level: int = 1):
	if not clips.has(id) or race.paused: return
	if id in ["go","tick","finish","tier"]:
		duck_time = maxf(duck_time, 1.1 if id=="finish" else .35)
	var pitch=pow(2., (level-1)*(.25 if id=="tier" else .125))
	voices.append([clips[id],0.,pitch,.45 if id in ["skill","pass"] else .7])

# Reuse one stream across retries. One-shot polyphony does not allocate new
# server playback objects for each crossing, overtake or tier change.
func _fill_sfx():
	var count=mixer.get_frames_available()
	if count==0: return
	var out=PackedVector2Array()
	out.resize(count)
	for voice in voices:
		var data:PackedVector2Array=voice[0]
		var pos:float=voice[1]
		var step:float=voice[2]
		var gain:float=voice[3]
		for i in count:
			var j=int(pos)
			if j+1>=data.size(): break
			out[i]+=data[j].lerp(data[j+1],pos-j)*gain
			pos+=step
		voice[1]=pos
	# Several skill awards can land on the same sample. Preserve stereo pan
	# and leave ordinary cues untouched, then softly bound the sum below 1.
	if voices.size() > 1:
		for i in count:
			var peak := maxf(absf(out[i].x),absf(out[i].y))
			if peak > .72:
				out[i] *= (.72+.26*tanh((peak-.72)/.26))/peak
	for i in range(voices.size()-1,-1,-1):
		if int(voices[i][1])+1>=voices[i][0].size(): voices.remove_at(i)
	mixer.push_buffer(out)

func _mix(id: String, gain: float, pitch: float, k: float):
	var p: AudioStreamPlayer = loops[id]
	p.volume_linear = lerpf(p.volume_linear, gain, k)
	p.pitch_scale = lerpf(p.pitch_scale, pitch, k)

func _process(delta):
	if metering:
		for index in AudioServer.bus_count:
			var bus := AudioServer.get_bus_name(index)
			peaks[bus] = maxf(peaks.get(bus,-200.),maxf(AudioServer.get_bus_peak_volume_left_db(index,0),AudioServer.get_bus_peak_volume_right_db(index,0)))
	var k := 1.0 - exp(-delta*17.)
	var s: float = race.distance
	var v := clampf(race.speed / 178., 0., 1.)
	var racing: bool = not race.finished and race.countdown <= 0
	var power := 1. if race.boosting and racing else 0.
	var drive := 1. if racing else (.18 if race.finished else .36)
	var music := float(race.controls.options.get("Music",10))*.1*(0.35 if race.paused else 1.) if music_enabled else 0.
	var track = race.track
	if race.countdown > 0 and (last_count <= 0 or s < last_distance):
		voices.clear()
		if voice_player: voice_player.stop()
		copilot_line = ""
		copilot_timer = 0.0
		_vo_cooldowns.clear()
		_vo_gap = 0.0
		_vo_priority = 0
		last_count = 4
		last_gaps.clear()
		last_pass = -1.
		lift_time = 0.
		space_time = 0.
		duck_time = 0.
	copilot_timer = maxf(0.0, copilot_timer - delta)
	if copilot_timer <= 0.0 and copilot_line != "": copilot_line = ""
	_vo_gap = maxf(0.0, _vo_gap - delta)
	for k_vo in _vo_cooldowns.keys():
		var rem: float = _vo_cooldowns[k_vo] - delta
		if rem <= 0.0: _vo_cooldowns.erase(k_vo)
		else: _vo_cooldowns[k_vo] = rem
	if racing and not race.paused:
		for marker in moments:
			if last_distance < marker and s >= marker:
				var accent = moments[marker]
				voices.append([clips[accent[0]],0.,pow(2.,accent[1]/12.),.52])
				space_time = 1.2
				duck_time = .34
				lift_time = 2.4
	_mix_events(s, power, racing)
	_fill_sfx()
	var ducked: bool = duck_time > 0. or race.countdown > 0.
	var music_db := AudioServer.get_bus_volume_db(music_bus)
	AudioServer.set_bus_volume_db(music_bus, lerpf(music_db,-10. if ducked else -3.,1.-exp(-delta*(75. if ducked else 4.))))
	duck_time = maxf(0.,duck_time-delta)
	lift_time = maxf(0.,lift_time-delta)
	space_time = maxf(0.,space_time-delta)
	var fade := 1. - exp(-delta*5.)
	_mix("pad",music*(.44 if race.finished else .74),1.,fade)
	_mix("pulse",music*(.87 if racing else 0.),1.,fade)
	_mix("lead",music*(.73 if racing and (power > 0 or lift_time > 0 or s > track.length_m*.8) else 0.),1.,fade)
	_mix("dawn",music*(.95 if race.finished else 0.),1.,fade)
	if race.paused: drive = 0.
	_mix("drive",drive*(.33+.35*v),.49+v*1.83,k)
	_mix("air",drive*(v*v*.82 + (.28 if race.braking else 0.)),.71+v*.49+(.34 if race.braking else 0.),k)
	var airborne: bool = s >= track.GAP_START and s < track.GAP_END
	_mix("road",0. if airborne else drive*sqrt(v)*.64,.64+v*.68,k)
	_mix("scrub",drive*.82 if race._drifting else 0.,.84+v*.31,k)
	var wall_hum: float = race.wall_adhesion * 0.45 * drive
	_mix("plasma",maxf(power*drive*.87, wall_hum),lerpf(.86+.32*v+.14*maxi(race.boost_chain-1,0), 1.24, race.wall_adhesion if power <= 0. else 0.),k)
	var inside := s >= 2170 and s <= 2380
	for start in track.RINGS:
		if s >= start and s <= start+254: inside = true
	lowpass.cutoff_hz = lerpf(lowpass.cutoff_hz,3100. if inside else 19000.,k)
	var reflected: bool = (s >= 3000 and s <= 4000) or (s >= track.WALL_START and s < track.WALL_END)
	var wet := .46 if inside else (.36 if reflected else .21*space_time)
	chamber.wet = lerpf(chamber.wet,wet,k)

func _mix_events(s: float, power: float, racing: bool):
	if race.paused: return
	var count := maxi(0,ceili(race.countdown))
	if count < last_count: cue("go" if count == 0 else "tick")
	last_count = count
	if race.finished and not was_finished: cue("finish")
	if power and not was_boost: cue("surge")
	was_boost = power > 0
	was_finished = race.finished
	var flyby := false
	for i in race._ai_s.size():
		var gap: float = race._ai_s[i]-s
		if last_gaps.size() <= i: last_gaps.append(gap)
		if gap * last_gaps[i] <= 0 and gap != last_gaps[i]: flyby = true
		last_gaps[i] = gap
	for gate in [72, race.track.MID, 5710, race.track.HIGH, race.track.length_m]:
		if last_distance < gate and s >= gate: flyby = true
	if floori((s-120.)/164.) > floori((last_distance-120.)/164.): flyby = true
	if flyby and racing and race.elapsed-last_pass > .32:
		cue("pass")
		last_pass = race.elapsed
	last_distance = s

func _notification(what):
	if what == NOTIFICATION_WM_CLOSE_REQUEST and not stopping:
		await shutdown()
		get_tree().quit()

func shutdown():
	stopping = true
	if metering: print("Peak stereo dBFS ", peaks)
	set_process(false)
	mixer=null
	# The district owns the flybys and venue loops outside the mixer node.
	# Stop its proximity checks first so they cannot restart a retiring voice.
	var district = get_parent().get_parent().get("district")
	if is_instance_valid(district):
		district.set_process(false)
		for voice in district.sounds + district.venue_audio:
			voice.stop()
			voice.stream=null
	for p in get_children():
		p.stop()
		p.stream=null
	# AudioServer retires voices on a mix boundary, even with --fixed-fps.
	# Keep servicing frame updates while the real audio thread drains.
	var period := AudioServer.get_time_since_last_mix() + AudioServer.get_time_to_next_mix()
	var until := Time.get_ticks_msec() + clampi(ceili(period*4000.), 120, 300)
	while Time.get_ticks_msec() < until:
		OS.delay_msec(3)
		await get_tree().process_frame
