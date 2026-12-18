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
var _fx: AudioStreamPlayer
# Moon only: vacuum envelopes (0 = pressurised) and the beds and cues that go with them.
var moon := false
var vac_out := 0.0
var vac_music := 0.0
var vac_cabin := 0.0
var was_vacuum := false
var moon_beds := {}
var moon_cues := {}
var klaxon_left := 0.0
var _vac_check := -1.0
# Preserve only: biome beds on the Ambience bus, weights from preserve.gd BIOME.
var preserve := false
const PRESERVE_BEDS := ["sfx_pr_forest_dawn", "sfx_pr_wetland", "sfx_pr_meadow", "sfx_pr_river", "sfx_pr_alpine_wind", "sfx_pr_tunnel_tone", "sfx_pr_waterfall"]
var pr_cues := {}
var last_post := 0
var pr_last_s := 0.0
# Ocean only: storm beds, underwater muffle on the Music bus, splash and breach cues.
var ocean := false
const OCEAN_BEDS := ["sfx_pr_alpine_wind", "sfx_pr_waterfall", "sfx_pr_river", "sfx_mn_tunnel_hum", "sfx_pr_meadow"]
var oc_cues := {}
var oc_last_s := 0.0
var oc_crash := 2.0
# Thunder (ElevenLabs recordings): [time left, player] queued per lightning strike.
var oc_thunder := []
var music_lp: AudioEffectLowPassFilter
# Hekla only: tundra wind, ice cave, foundry and magma tube beds; crack, blast, launch, eruption and thunder cues.
var hekla := false
const HEKLA_BEDS := ["sfx_hk_tundra_wind", "sfx_hk_ice_cave", "sfx_hk_foundry", "sfx_hk_magma_tube"]
var hk_cues := {}
var hk_last_s := 0.0
var hk_creak := 5.0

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
	moon = track.stage == "moon"
	preserve = track.stage == "preserve"
	ocean = track.stage == "ocean"
	hekla = track.stage == "hekla"
	_moon_buses()
	# Underwater muffle: one low-pass on the Music bus, enabled only on the ocean.
	if AudioServer.get_bus_effect_count(music_bus) == 0:
		AudioServer.add_bus_effect(music_bus, AudioEffectLowPassFilter.new())
	music_lp = AudioServer.get_bus_effect(music_bus, 0)
	music_lp.cutoff_hz = 19000.
	AudioServer.set_bus_effect_enabled(music_bus, 0, ocean or hekla)
	for id in ["pad", "pulse", "lead", "dawn", "drive", "air", "road", "scrub", "plasma"]:
		var player := AudioStreamPlayer.new()
		player.bus = "Music" if id in ["pad","pulse","lead","dawn"] else "Engine"
		var stem: String = {"moon": "moon", "preserve": "preserve", "ocean": ("preserve" if id == "dawn" else "moon"), "hekla": ("preserve" if id == "dawn" else "moon")}.get(track.stage, "")
		player.stream = _read((stem + "_" + id) if stem != "" and id in ["pad","pulse","lead","dawn"] else id, true)
		player.volume_db = -65
		add_child(player)
		loops[id] = player
	var fx=AudioStreamPlayer.new()
	fx.bus="SFX"
	fx.stream=AudioStreamGenerator.new()
	fx.stream.mix_rate=32000
	fx.stream.buffer_length=.065
	add_child(fx)
	_fx=fx
	for id in ["vo_online", "vo_turn_left", "vo_turn_right", "vo_boost_pad", "vo_boost_ready", "vo_wall_engage", "vo_wall_release", "vo_jump", "vo_hull_warn", "vo_final_km", "vo_pr_online", "vo_pr_old_growth", "vo_pr_wetlands", "vo_pr_meadow", "vo_pr_overpass", "vo_pr_canyon", "vo_pr_seed_vault", "vo_pr_jump", "vo_pr_glacier", "vo_mn_online", "vo_mn_airlock", "vo_mn_vacuum", "vo_mn_pressure", "vo_mn_low_g", "vo_mn_crater", "vo_mn_mass_driver", "vo_mn_dust", "vo_mn_jump", "vo_mn_breach", "vo_oc_online", "vo_oc_storm", "vo_oc_curtain", "vo_oc_deep", "vo_oc_drowned", "vo_oc_trench", "vo_oc_ascent", "vo_oc_jump", "vo_oc_city", "vo_oc_wall_gap", "vo_oc_corkscrew", "vo_pr_falls_drop", "vo_pr_headwall", "vo_mn_rilles", "vo_mn_crater_wall", "vo_hk_online", "vo_hk_jump", "vo_hk_tundra", "vo_hk_crevasse", "vo_hk_glacier", "vo_hk_breach", "vo_hk_foundry", "vo_hk_tube", "vo_hk_rail", "vo_hk_summit", "vo_hk_hop"]:
		var vo_path := "res://tools/audio_assets/%s.wav" % id
		if FileAccess.file_exists(vo_path) or ResourceLoader.exists(vo_path):
			voice_clips[id] = _read(id, false)
	voice_player = AudioStreamPlayer.new()
	# The copilot is a cockpit radio: its own unfiltered bus, well above the engine.
	voice_player.bus = "Voice"
	voice_player.volume_db = 5.
	add_child(voice_player)
	if preserve:
		for id in PRESERVE_BEDS:
			var bed := AudioStreamPlayer.new()
			bed.bus = "Ambience"
			bed.stream = _read(id, true)
			bed.volume_db = -80
			add_child(bed)
			loops[id] = bed
		for id in ["sfx_pr_baffle_pass", "sfx_pr_underpass"]:
			var cue_player := AudioStreamPlayer.new()
			cue_player.bus = "SFX"
			cue_player.stream = _read(id, false)
			cue_player.max_polyphony = 3
			add_child(cue_player)
			pr_cues[id] = cue_player
		# Far launch rumble: the mass-driver cue an octave down, quiet on the Ambience bus.
		var rumble := AudioStreamPlayer.new()
		rumble.bus = "Ambience"
		rumble.stream = _read("sfx_mn_mass_driver", false)
		rumble.pitch_scale = .45
		rumble.volume_db = -9.
		add_child(rumble)
		pr_cues["launch_rumble"] = rumble
	if ocean:
		for id in OCEAN_BEDS:
			var bed := AudioStreamPlayer.new()
			bed.bus = "Ambience"
			bed.stream = _read(id, true)
			bed.volume_db = -80
			add_child(bed)
			loops[id] = bed
		# Wave crashes, the curtain splash and the breach whoosh, from the existing SFX.
		for pair in [["crash", "sfx_mn_landing"], ["splash", "sfx_pr_underpass"], ["seal", "sfx_mn_airlock_in"], ["breach", "sfx_mn_mass_driver"], ["tick", "sfx_mn_tube_pass"]]:
			var cue_player := AudioStreamPlayer.new()
			cue_player.bus = "SFX"
			cue_player.stream = _read(pair[1], false)
			cue_player.max_polyphony = 3
			add_child(cue_player)
			oc_cues[pair[0]] = cue_player
		# Thunder on the Music bus so the underwater low-pass muffles it with the score.
		for id in ["sfx_oc_thunder_crack", "sfx_oc_thunder_mid", "sfx_oc_thunder_roll"]:
			var th := AudioStreamPlayer.new()
			th.bus = "Music"
			th.stream = _read(id, false)
			th.max_polyphony = 2
			add_child(th)
			oc_cues[id] = th
	if hekla:
		for id in HEKLA_BEDS:
			var bed := AudioStreamPlayer.new()
			bed.bus = "Ambience"
			bed.stream = _read(id, true)
			bed.volume_db = -80
			add_child(bed)
			loops[id] = bed
		for id in ["sfx_hk_ice_crack", "sfx_hk_steam_blast", "sfx_hk_rail_launch", "sfx_hk_eruption", "sfx_hk_volcanic_thunder", "sfx_mn_landing"]:
			var cue_player := AudioStreamPlayer.new()
			# Ice cracks and thunder ride the Music bus so the cave muffle takes them too.
			cue_player.bus = "Music" if id in ["sfx_hk_ice_crack", "sfx_hk_volcanic_thunder"] else "SFX"
			cue_player.stream = _read(id, false)
			cue_player.max_polyphony = 3
			add_child(cue_player)
			hk_cues[id] = cue_player
	if moon:
		# Beds loop from the start inside `loops`; one-shot cues are separate players.
		for id in ["sfx_mn_tunnel_hum", "sfx_mn_regolith", "sfx_mn_vacuum_cabin", "sfx_mn_structure_road", "sfx_pr_meadow"]:
			var bed := AudioStreamPlayer.new()
			bed.bus = "Cabin" if id in ["sfx_mn_vacuum_cabin", "sfx_mn_structure_road"] else "Ambience"
			bed.stream = _read(id, true)
			bed.volume_db = -80
			add_child(bed)
			loops[id] = bed
			moon_beds[id] = bed
		for id in ["sfx_mn_airlock_out", "sfx_mn_airlock_in", "sfx_mn_klaxon", "sfx_mn_landing", "sfx_mn_mass_driver", "sfx_mn_tube_pass"]:
			var cue_player := AudioStreamPlayer.new()
			cue_player.bus = "Voice" if id == "sfx_mn_klaxon" else "SFX"
			cue_player.stream = _read(id, false)
			cue_player.max_polyphony = 3
			add_child(cue_player)
			moon_cues[id] = cue_player

# Voice, Cabin and Ambience buses (tools/audio_assets/README.md). Created once; the
# layout persists across reloads and the city/preserve never route to them.
func _moon_buses():
	for bus in ["Voice", "Cabin", "Ambience"]:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
		var index := AudioServer.get_bus_index(bus)
		AudioServer.set_bus_send(index, "Master")
		if bus == "Cabin" and AudioServer.get_bus_effect_count(index) == 0:
			# Structure-borne: only the low end travels through the chassis.
			var lp := AudioEffectLowPassFilter.new()
			lp.cutoff_hz = 900
			AudioServer.add_bus_effect(index, lp)
		AudioServer.set_bus_volume_db(index, -8. if bus == "Ambience" else 0.)

# Voices start once the driver has mixed. The server retires a stopped playback only on a
# mix, so one started under a driver that never mixes (no output device) outlives the
# process and is reported as leaked at exit.
func _start_voices():
	if mixer != null or stopping or AudioServer.get_time_since_last_mix() > .5: return
	_fx.play()
	mixer=_fx.get_stream_playback()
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
	# Stage-specific recordings of the shared callouts.
	var pre: String = {"preserve": "vo_pr_", "moon": "vo_mn_", "ocean": "vo_oc_", "hekla": "vo_hk_"}.get(race.track.stage, "")
	if pre != "" and id in ["vo_online", "vo_jump"] and voice_clips.has(pre + id.substr(3)):
		id = pre + id.substr(3)
	elif moon and id == "vo_hull_warn" and voice_clips.has("vo_mn_breach"):
		id = "vo_mn_breach"
	if (moon or ocean or hekla) and not voice_clips.has(id):
		# No recorded moon line: subtitle only, never a placeholder voice.
		if _vo_cooldowns.get(id, 0.0) > 0.0: return
		_vo_cooldowns[id] = cooldown
		copilot_line = subtitle
		copilot_timer = 3.0
		return
	if not voice_clips.has(id) or mixer == null: return
	# The recorded wall and tower-gap lines only fit the city. Elsewhere the jump gets its subtitle alone.
	if race.track.stage != "city" and id in ["vo_wall_engage", "vo_wall_release", "vo_jump", "vo_online"] and (id != "vo_online" or moon):
		if id == "vo_jump" or id == "vo_online":
			copilot_line = subtitle
			copilot_timer = 3.0
		return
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
	# Vacuum is silent: no boost, pad, impact or score tones. Only the copilot radio and the chassis rumble remain.
	if moon and vac_out > .5: return
	if id in ["go","tick","finish","tier"]:
		duck_time = maxf(duck_time, 1.1 if id=="finish" else .35)
	var pitch=pow(2., (level-1)*(.25 if id=="tier" else .125))
	voices.append([clips[id],0.,pitch,.45 if id in ["skill","pass"] else .7])

# Reuse one stream across retries. One-shot polyphony does not allocate new
# server playback objects for each crossing, overtake or tier change.
func _fill_sfx():
	if mixer == null: return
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
	_start_voices()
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
	if racing and not race.paused and not (moon and vac_out > .5):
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
	if moon: _moon_mix(delta, s, v, music, racing)
	if preserve: _preserve_mix(delta, s, v, racing)
	if ocean: _ocean_mix(delta, s, v, racing)
	if hekla: _hekla_mix(delta, s, v, racing)
	last_distance = s
	if race.paused: drive = 0.
	_mix("drive",drive*(.33+.35*v),.49+v*1.83,k)
	_mix("air",drive*(v*v*.82 + (.28 if race.braking else 0.)),.71+v*.49+(.34 if race.braking else 0.),k)
	var airborne: bool = s >= track.GAP_START and s < track.GAP_END
	_mix("road",0. if airborne else drive*sqrt(v)*.64,.64+v*.68,k)
	_mix("scrub",drive*.82 if race._drifting else 0.,.84+v*.31,k)
	var wall_hum: float = race.wall_adhesion * 0.45 * drive
	_mix("plasma",maxf(power*drive*.87, wall_hum),lerpf(.86+.32*v+.14*maxi(race.boost_chain-1,0), 1.24, race.wall_adhesion if power <= 0. else 0.),k)
	var urban: bool = track.stage == "city"
	var inside := urban and s >= 2170 and s <= 2380
	for start in track.RINGS:
		if s >= start and s <= start+254: inside = true
	if moon: inside = inside or vac_out > .5
	var deep: bool = (ocean and track.submerged(s) > 0.) or (hekla and s > 2900. and s < track.HEKLA_BREACH)
	lowpass.cutoff_hz = lerpf(lowpass.cutoff_hz,(120. if moon and vac_out > .5 else 3100.) if inside else (1400. if deep else 19000.),k)
	# Engine and road drop under a copilot line, as the music does.
	if voice_player and voice_player.playing:
		for id in ["drive", "air", "road", "scrub", "plasma"]: loops[id].volume_linear *= .4
	var reflected: bool = (urban and s >= 3000 and s <= 4000) or (s >= track.WALL_START and s < track.WALL_END)
	var wet := .46 if inside else (.36 if reflected else .21*space_time)
	chamber.wet = lerpf(chamber.wet,wet,k)

# Biome beds crossfade by distance (tools/audio_assets/README.md, Stage SFX).
func _preserve_mix(delta: float, s: float, v: float, racing: bool):
	var track = race.track
	var biome: Array = preload("res://preserve.gd").BIOME
	var w := func(k: int) -> float: return preload("res://preserve.gd").curve(biome[k], s)
	var tun: Array = preload("res://preserve.gd").TUNNEL
	var inside := smoothstep(tun[0] - 10., tun[0] + 30., s) * (1. - smoothstep(tun[1] - 30., tun[1] + 10., s))
	var outside := lerpf(1., .25, inside) * (1. if not race.paused else .5)
	var fall := smoothstep(track.GAP_START - 400., track.GAP_START, s) * (1. - smoothstep(track.GAP_END, track.GAP_END + 300., s))
	var k := 1. - exp(-delta / .5)
	_mix("sfx_pr_forest_dawn", w.call(0) * outside, 1., k)
	_mix("sfx_pr_wetland", w.call(1) * outside, 1., k)
	_mix("sfx_pr_meadow", w.call(2) * outside, 1., k)
	_mix("sfx_pr_river", w.call(3) * .79 * (.6 + .4 * v) * outside, 1., k)
	_mix("sfx_pr_alpine_wind", maxf(w.call(4), w.call(5) * .63) * outside, .9 + .2 * v, k)
	_mix("sfx_pr_tunnel_tone", inside * .79, 1., k)
	_mix("sfx_pr_waterfall", fall * 1.41 * outside, 1., k)
	if racing and not race.paused:
		var post := floori(s / 48.)
		var near_gap: bool = s > track.GAP_START - 24. and s < track.GAP_END + 24.
		if post != last_post and race.speed > 60. and inside <= 0. and not near_gap:
			var baffle: AudioStreamPlayer = pr_cues["sfx_pr_baffle_pass"]
			baffle.pitch_scale = randf_range(.9, 1.15)
			baffle.volume_db = -10. + 6. * (v - .5)
			_play(baffle)
		last_post = post
		var eco: float = preload("res://preserve.gd").ECO
		if pr_last_s < eco and s >= eco:
			pr_cues["sfx_pr_underpass"].volume_db = -3.
			_play(pr_cues["sfx_pr_underpass"])
		for at in preload("res://preserve.gd").LAUNCH:
			var hear: float = at + preload("res://preserve.gd").RUMBLE
			if pr_last_s < hear and s >= hear: _play(pr_cues["launch_rumble"])
	pr_last_s = s

# Storm beds on the wall; under the curtain everything outside muffles to a deep hum;
# the breach throws it all open again with a whoosh and the music swelling back.
func _ocean_mix(delta: float, s: float, v: float, racing: bool):
	var track = race.track
	var under: float = track.submerged(s)
	var storm := 1. - smoothstep(track.OCEAN_CURTAIN - 60., track.OCEAN_CURTAIN, s)
	var city := smoothstep(track.GAP_START, track.GAP_END + 200., s)
	var calm := (1. if not race.paused else .5)
	var k := 1. - exp(-delta / .35)
	_mix("sfx_pr_alpine_wind", storm * 1.2 * calm, .8 + .3 * v, k)
	_mix("sfx_pr_waterfall", storm * 1.1 * calm, .75, k)
	_mix("sfx_pr_river", (storm * .7 + city * .35) * calm, .6 if storm > .5 else 1., k)
	_mix("sfx_mn_tunnel_hum", under * .9 * calm, .55 - .12 * smoothstep(8250., 8800., s) * (1. - smoothstep(9550., 10200., s)), k)
	_mix("sfx_pr_meadow", city * .6 * calm, 1., k)
	music_lp.cutoff_hz = lerpf(music_lp.cutoff_hz, 650. if under > 0. else 19000., 1. - exp(-delta / (.12 if under > 0. else .6)))
	if racing and not race.paused:
		oc_crash -= delta
		if storm > .5 and oc_crash <= 0.:
			oc_crash = randf_range(2.2, 4.5)
			var c: AudioStreamPlayer = oc_cues["crash"]
			c.pitch_scale = randf_range(.42, .58)
			c.volume_db = randf_range(-6., -1.)
			_play(c)
		var cur: float = track.OCEAN_CURTAIN
		if oc_last_s < cur and s >= cur:
			oc_cues["splash"].pitch_scale = .7
			oc_cues["splash"].volume_db = 2.
			_play(oc_cues["splash"])
			oc_cues["seal"].pitch_scale = .55
			_play(oc_cues["seal"])
		var breach: float = track.SUBMERGED[0][1]
		if oc_last_s < breach - 20. and s >= breach - 20.:
			oc_cues["breach"].pitch_scale = 1.15
			oc_cues["breach"].volume_db = 0.
			_play(oc_cues["breach"])
			lift_time = 4.
	for t in oc_thunder.duplicate():
		t[0] -= delta
		if t[0] <= 0.:
			oc_thunder.erase(t)
			var gone := clampf(-race.player.global_position.y / 40., 0., 1.) if under > 0. else 0.
			if gone < .95:
				var p: AudioStreamPlayer = t[1]
				p.volume_db = t[2] + (-12. - 20. * gone if under > 0. else 0.)
				p.pitch_scale = t[3]
				_play(p)
	oc_last_s = s

# Hekla: wind on the tundra; inside the glacier everything is muffled and the ice creaks;
# the breakthrough opens the filters at once on a steam blast and the foundry roar; the
# magma tube closes in; the rail whines, the eruption fires the car out into cold wind.
func _hekla_mix(delta: float, s: float, v: float, racing: bool):
	var track = race.track
	var breach: float = track.HEKLA_BREACH
	var gap: float = track.GAP_START
	var cave := smoothstep(2820., 2940., s) * (1. if s < breach else 0.)
	var fire := (1. if s >= breach else 0.) * (1. - smoothstep(gap - 10., gap + 30., s))
	var tube := smoothstep(8150., 8300., s) * (1. - smoothstep(9880., 10100., s))
	var open := (1. - smoothstep(2700., 2940., s)) + smoothstep(gap, gap + 60., s)
	var calm := (1. if not race.paused else .5)
	var k := 1. - exp(-delta / .3)
	_mix("sfx_hk_tundra_wind", open * 1.1 * calm, .85 + .3 * v, k)
	_mix("sfx_hk_ice_cave", cave * 1.3 * calm, 1., k)
	_mix("sfx_hk_foundry", fire * (1. - .7 * tube) * 1.25 * calm, 1. + .12 * smoothstep(9880., gap, s), 1. if hk_last_s < breach and s >= breach else k)
	_mix("sfx_hk_magma_tube", maxf(tube, smoothstep(9880., 10200., s) * fire) * 1.3 * calm, 1., k)
	music_lp.cutoff_hz = lerpf(music_lp.cutoff_hz, 900. if cave > .5 else 19000., 1. - exp(-delta / (.25 if cave > .5 else .05)))
	if racing and not race.paused:
		hk_creak -= delta
		if cave > .5 and hk_creak <= 0.:
			hk_creak = randf_range(3.5, 7.)
			var c: AudioStreamPlayer = hk_cues["sfx_hk_ice_crack"]
			c.pitch_scale = randf_range(.7, 1.1)
			c.volume_db = randf_range(-9., -3.)
			_play(c)
		if hk_last_s < breach - 12. and s >= breach - 12.:
			hk_cues["sfx_hk_steam_blast"].volume_db = 3.
			_play(hk_cues["sfx_hk_steam_blast"])
			hk_cues["sfx_hk_ice_crack"].pitch_scale = 1.2
			hk_cues["sfx_hk_ice_crack"].volume_db = 2.
			_play(hk_cues["sfx_hk_ice_crack"])
			lift_time = 4.
		if hk_last_s < 9880. and s >= 9880.:
			hk_cues["sfx_hk_rail_launch"].volume_db = 0.
			_play(hk_cues["sfx_hk_rail_launch"])
		if hk_last_s < gap - 330. and s >= gap - 330.:
			hk_cues["sfx_hk_eruption"].volume_db = 4.
			_play(hk_cues["sfx_hk_eruption"])
			lift_time = 5.
		if hk_last_s < track.GAP_END and s >= track.GAP_END:
			_play(hk_cues["sfx_mn_landing"])
		for h in track.HOPS:
			if hk_last_s < h[1] and s >= h[1]:
				hk_cues["sfx_mn_landing"].volume_db = 4. if h[3] > 0. else -2.
				_play(hk_cues["sfx_mn_landing"])
	hk_last_s = s

# Volcanic lightning in the ash column (hekla.gd, rising edge of each flash).
func hekla_thunder():
	if not hekla or race.paused: return
	var p: AudioStreamPlayer = hk_cues["sfx_hk_volcanic_thunder"]
	p.pitch_scale = randf_range(.85, 1.1)
	p.volume_db = randf_range(-2., 3.)
	_play(p)

# A big wave breaking over the deck (ocean.gd): the landing thud pitched down and the splash.
func wave_strike():
	if not ocean or race.paused: return
	var c: AudioStreamPlayer = oc_cues["crash"]
	c.pitch_scale = randf_range(.34, .42)
	c.volume_db = 4.
	_play(c)
	oc_cues["splash"].pitch_scale = randf_range(.5, .6)
	oc_cues["splash"].volume_db = 0.
	_play(oc_cues["splash"])

# A lightning strike (ocean.gd, rising edge of the flash). Near strikes crack almost at once,
# far ones roll in seconds later; pitch and level vary per strike.
func thunder():
	if not ocean or race.paused: return
	var d := randf()
	var id := "sfx_oc_thunder_crack" if d < .35 else ("sfx_oc_thunder_mid" if d < .7 else "sfx_oc_thunder_roll")
	var delay := lerpf(.04, 3.6, d * d) + randf() * .3
	oc_thunder.append([delay, oc_cues[id], lerpf(12., 4., d) + randf_range(-2., 1.), randf_range(.85, 1.08)])

# Vacuum rule: outside sound off in 0.35 s, music to moon_dawn in 1.2 s, cabin and
# structure-borne sound up to -6 dB in 0.5 s; the reverse on re-pressurising.
func _moon_mix(delta: float, s: float, v: float, music: float, racing: bool):
	var track = race.track
	var vacuum: bool = track.vacuum(s) > 0. and racing
	if race.countdown > 0.:
		vac_out = 0.; vac_music = 0.; vac_cabin = 0.; was_vacuum = false; klaxon_left = 0.
	var out_rate := 1. / (0.35 if vacuum else 0.6)
	vac_out = move_toward(vac_out, 1. if vacuum else 0., delta * out_rate)
	vac_music = move_toward(vac_music, 1. if vacuum else 0., delta / (1.2 if vacuum else 0.6))
	vac_cabin = move_toward(vac_cabin, 1. if vacuum else 0., delta / (0.5 if vacuum else 0.6))
	if vacuum != was_vacuum and racing:
		if vacuum:
			_play(moon_cues["sfx_mn_airlock_out"])
			_play(moon_cues["sfx_mn_klaxon"])
			klaxon_left = 1.5
			speak("vo_mn_vacuum", "OUTER DOOR OPEN  //  VACUUM  //  EXTERNAL AUDIO OFF", 3, 15.)
		else:
			moon_cues["sfx_mn_airlock_in"].pitch_scale = 1.
			moon_cues["sfx_mn_airlock_in"].volume_db = 0.
			_play(moon_cues["sfx_mn_airlock_in"])
			speak("vo_mn_pressure", "INNER DOOR SEALED  //  PRESSURE RESTORED", 2, 15.)
		_vac_check = 1.
	was_vacuum = vacuum
	var critical: bool = vacuum and race.health < .35
	klaxon_left = maxf(0., klaxon_left - delta)
	var klaxon: AudioStreamPlayer = moon_cues["sfx_mn_klaxon"]
	if klaxon.playing and klaxon_left <= 0. and not critical: klaxon.stop()
	elif critical and not klaxon.playing: _play(klaxon)
	klaxon.volume_db = -12.
	var outside := 1. - vac_out
	# Engine: air, scrub and plasma are outside sounds; drive and road go through the chassis.
	for id in ["air", "scrub", "plasma"]:
		var p: AudioStreamPlayer = loops[id]
		p.volume_linear *= outside
	for id in ["drive", "road"]:
		var p: AudioStreamPlayer = loops[id]
		p.volume_linear *= lerpf(1., .4, vac_out)
	_fx.volume_db = linear_to_db(maxf(1. - vac_out, .0001))
	for id in ["pad", "pulse", "lead"]:
		var p: AudioStreamPlayer = loops[id]
		p.volume_linear *= 1. - vac_music
	var dawn: AudioStreamPlayer = loops["dawn"]
	if not race.finished: dawn.volume_linear = music * .5 * vac_music
	var in_tube := 1. - vac_out
	var dunes: bool = (s > 300. and s < 1900.) or (s > 4400. and s < 6800.)
	# Colony domes: open air, birdsong and insects from the gardens, the lead stem on, a warm room.
	var hab: float = track.habitat(s)
	moon_beds["sfx_mn_tunnel_hum"].volume_linear = .8 * in_tube * (1. if racing else .5) * (1. - .8 * hab)
	moon_beds["sfx_pr_meadow"].volume_linear = .9 * hab
	if hab > .5 and not race.finished:
		var lead: AudioStreamPlayer = loops["lead"]
		lead.volume_linear = maxf(lead.volume_linear, music * .6)
		chamber.wet = maxf(chamber.wet, .28)
	# Forcefield membranes: a pitched-up whoomp as the car punches through.
	if racing and not race.paused:
		for b in track.barriers():
			if last_distance < b and s >= b and track.vacuum(b - 12.) <= 0. and track.vacuum(b + 12.) <= 0.:
				var ff: AudioStreamPlayer = moon_cues["sfx_mn_airlock_in"]
				ff.pitch_scale = 1.7
				ff.volume_db = -4.
				_play(ff)
	moon_beds["sfx_mn_regolith"].volume_linear = (.6 * v * in_tube) if dunes and racing else 0.
	moon_beds["sfx_mn_vacuum_cabin"].volume_linear = .5 * vac_cabin
	var road_bed: AudioStreamPlayer = moon_beds["sfx_mn_structure_road"]
	road_bed.volume_linear = .5 * vac_cabin * clampf(v * 1.5, 0., 1.)
	road_bed.pitch_scale = .7 + .6 * v
	if racing and not race.paused:
		if last_distance < 7000. and s >= 7000.:
			var md: AudioStreamPlayer = moon_cues["sfx_mn_mass_driver"]
			md.bus = "Cabin" if vacuum else "SFX"
			md.volume_db = -10. if vacuum else 0.
			_play(md)
		if last_distance < track.GAP_END and s >= track.GAP_END:
			var land: AudioStreamPlayer = moon_cues["sfx_mn_landing"]
			land.bus = "Cabin" if vacuum else "SFX"
			_play(land)
	if _vac_check >= 0.:
		_vac_check -= delta
		if _vac_check < 0. and "--verify" in OS.get_cmdline_user_args():
			print("vacuum-check s=%d vacuum=%s outside=%.2f music_stems=%.2f dawn=%.2f cabin=%.2f hum=%.2f" % [s, vacuum, 1. - vac_out, 1. - vac_music, dawn.volume_linear, moon_beds["sfx_mn_vacuum_cabin"].volume_linear, moon_beds["sfx_mn_tunnel_hum"].volume_linear])

# A playback started before the driver mixes is never retired (exit leak), so wait for the mixer.
func _play(p: AudioStreamPlayer):
	if mixer != null and not stopping: p.play()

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
