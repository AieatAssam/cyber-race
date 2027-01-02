extends Node
## Four stereo stems share a 16-bar clock. Mutes never restart the transport.
static var music_enabled := true
var mixer: AudioStreamPlaybackPolyphonic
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
var _vo_pending := {}
var _vo_gap := 0.0
var _vo_priority := 0
var _fx: AudioStreamPlayer
# Moon only: vacuum envelopes (0 = pressurised) and the beds and cues that go with them.
var orbital := false
var orbit_cues := {}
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

var was_airborne := false
const PANS := 7

# Damped suspension stroke and a shorter, higher chassis resonance at 32 kHz.
func _touchdown() -> AudioStreamWAV:
	var pcm := PackedByteArray()
	pcm.resize(19200)
	for i in 9600:
		var t := i / 32000.0
		var body := sin(TAU * (53. * t + .84 * (1. - exp(-68. * t))))
		var ring := .28 * sin(TAU * 187. * t) * exp(-22. * t)
		pcm.encode_s16(i * 2, int(clampf((body + ring) * (1. - exp(-850. * t)) * exp(-21. * t) * .72, -1., 1.) * 32767.))
	return _wav(pcm, false)

func _wav(data: PackedByteArray, stereo: bool) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 32000
	wav.stereo = stereo
	wav.data = data
	return wav

# Clean ElevenLabs commentary on the grid. The in-race copilot has its own
# player, radio processing and priorities.
const INTRO={
	"city": "Welcome to Strata City. Those towers went up after the blackout of twenty forty-nine.",
	"preserve": "You're racing through the Preserve. Thirty years ago, this whole valley was ash.",
	"ocean": "The Drowned Coast. That road beneath the waves was still open in twenty fifty-two.",
	"hekla": "Welcome to Hekla Deep. Beneath this glacier, a volcanic foundry turns ice and fire into power.",
	"moon": "Mare Tranquillitatis. For one night, the lunar freight line belongs to the racers.",
	"orbit": "Orbital Relay. Clear the launch tower, and your next stop is low Earth orbit."
}
var intro_line := ""
var announcer := AudioStreamPlayer.new()
var _intro_pending := false

func prepare_intro() -> float:
	intro_line=INTRO[race.track.stage]
	_intro_pending=true
	# Leave space for the last syllable and the start signal.
	return maxf(3.,announcer.stream.get_length()+.45)

func update_intro():
	if intro_line.is_empty(): return
	if not race.controls.options.get("Race intro",1):
		end_intro()
		return
	if _intro_pending and mixer!=null and not race.paused:
		_intro_pending=false
		announcer.play()

func pause_intro(value:bool):
	if not intro_line.is_empty(): announcer.stream_paused=value

func end_intro():
	announcer.stop()
	announcer.stream_paused=false
	_intro_pending=false
	intro_line=""

func _ready():
	clips["touchdown"] = _touchdown()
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
		11950: ["finish", 12], 12520: ["skill", 12],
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
	# Catch simultaneous crashes and environmental transients before they
	# push the master limiter down over the copilot and score.
	var sfx := AudioServer.get_bus_index("SFX")
	if AudioServer.get_bus_effect_count(sfx) == 0:
		var peaks_limiter := AudioEffectHardLimiter.new()
		peaks_limiter.ceiling_db = -1.
		AudioServer.add_bus_effect(sfx, peaks_limiter)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Engine"), -7.)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("SFX"), -3.)
	music_bus = AudioServer.get_bus_index("Music")
	AudioServer.set_bus_volume_db(music_bus, -10.)
	metering = "--audio-meter" in OS.get_cmdline_user_args()
	get_tree().auto_accept_quit = false
	for id in ["impact", "tier", "skill", "pass", "go", "tick", "finish", "surge"]:
		clips[id]=_read(id,false)
	# Rival flybys: the baked stereo sweep removed, then panned into PANS lanes (.707 headroom, restored by the play gain).
	var source: AudioStreamWAV = clips["pass"]
	var data := source.data
	var stride := 4 if source.stereo else 2
	var count := data.size() / stride
	var mono := PackedFloat32Array()
	mono.resize(count)
	for i in count:
		mono[i] = (data.decode_s16(i*stride) + data.decode_s16(i*stride+stride-2)) * .5
	for p in PANS:
		var pan := lerpf(-.85, .85, p/float(PANS-1))
		var left := sqrt((1.-pan)*.5)
		var right := sqrt((1.+pan)*.5)
		var out := PackedByteArray()
		out.resize(count*4)
		for i in count:
			out.encode_s16(i*4, int(mono[i]*left))
			out.encode_s16(i*4+2, int(mono[i]*right))
		clips["rival%d" % p] = _wav(out, true)
	orbital = track.stage == "orbit"
	if orbital:
		# Two mechanical latches, rising coil pulses and the release transient.
		moments = {1100:["pass",-6],1340:["touchdown",6],1390:["touchdown",0],
			1640:["tier",-3],1850:["surge",-6],2120:["pass",-3],2360:["pass",0],
			2560:["pass",3],2720:["pass",6],2840:["pass",9],2940:["pass",12],
			3020:["pass",15],3090:["pass",18],3200:["surge",4],4100:["tier",7],
			9150:["skill",0],11100:["surge",-7],11600:["tier",5]}
	moon = track.stage == "moon"
	preserve = track.stage == "preserve"
	ocean = track.stage == "ocean"
	hekla = track.stage == "hekla"
	_moon_buses()
	announcer.bus="Voice"
	announcer.stream=_read("intro_"+track.stage,false)
	add_child(announcer)
	# Underwater muffle: one low-pass on the Music bus, enabled only on the ocean.
	if AudioServer.get_bus_effect_count(music_bus) == 0:
		AudioServer.add_bus_effect(music_bus, AudioEffectLowPassFilter.new())
	music_lp = AudioServer.get_bus_effect(music_bus, 0)
	music_lp.cutoff_hz = 19000.
	AudioServer.set_bus_effect_enabled(music_bus, 0, ocean or hekla)
	# Share cutoff automation, but let the SFX slider control weather impacts.
	if (ocean or hekla) and AudioServer.get_bus_index("Weather") < 0:
		AudioServer.add_bus()
		var weather_bus := AudioServer.bus_count - 1
		AudioServer.set_bus_name(weather_bus, "Weather")
		AudioServer.set_bus_send(weather_bus, "SFX")
		AudioServer.add_bus_effect(weather_bus, music_lp)
		AudioServer.set_bus_volume_db(weather_bus, -3.)
	for id in ["pad", "pulse", "lead", "dawn", "drive", "air", "road", "scrub", "plasma"]:
		var player := AudioStreamPlayer.new()
		player.bus = "Music" if id in ["pad","pulse","lead","dawn"] else "Engine"
		var stem: String = {"orbit":"moon", "moon": "moon", "preserve": "preserve", "ocean": ("preserve" if id == "dawn" else "moon"), "hekla": ("preserve" if id == "dawn" else "moon")}.get(track.stage, "")
		player.stream = _read((stem + "_" + id) if stem != "" and id in ["pad","pulse","lead","dawn"] else id, true)
		player.volume_db = -65
		add_child(player)
		loops[id] = player
	var fx=AudioStreamPlayer.new()
	fx.bus="SFX"
	fx.stream=AudioStreamPolyphonic.new()
	fx.stream.polyphony=24
	add_child(fx)
	_fx=fx
	for id in ["vo_online", "vo_turn_left", "vo_turn_right", "vo_boost_pad", "vo_boost_ready", "vo_wall_engage", "vo_wall_release", "vo_jump", "vo_hull_warn", "vo_final_km", "vo_pr_online", "vo_pr_old_growth", "vo_pr_wetlands", "vo_pr_meadow", "vo_pr_overpass", "vo_pr_canyon", "vo_pr_seed_vault", "vo_pr_jump", "vo_pr_glacier", "vo_mn_online", "vo_mn_airlock", "vo_mn_vacuum", "vo_mn_pressure", "vo_mn_low_g", "vo_mn_crater", "vo_mn_mass_driver", "vo_mn_dust", "vo_mn_jump", "vo_mn_breach", "vo_oc_online", "vo_oc_storm", "vo_oc_dive", "vo_oc_deep", "vo_oc_drowned", "vo_oc_trench", "vo_oc_ascent", "vo_oc_jump", "vo_oc_city", "vo_oc_wall_gap", "vo_oc_corkscrew", "vo_pr_falls_drop", "vo_pr_headwall", "vo_mn_rilles", "vo_mn_crater_wall", "vo_hk_online", "vo_hk_jump", "vo_hk_tundra", "vo_hk_crevasse", "vo_hk_glacier", "vo_hk_breach", "vo_hk_foundry", "vo_hk_tube", "vo_hk_rail", "vo_hk_summit", "vo_hk_hop", "vo_or_jump", "vo_jump_ahead"]:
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
		# Wave crashes, the tunnel seal and the breach whoosh, from the existing SFX.
		for pair in [["crash", "sfx_mn_landing"], ["splash", "sfx_pr_underpass"], ["seal", "sfx_mn_airlock_in"], ["breach", "sfx_mn_mass_driver"], ["tick", "sfx_mn_tube_pass"]]:
			var cue_player := AudioStreamPlayer.new()
			cue_player.bus = "SFX"
			cue_player.stream = _read(pair[1], false)
			cue_player.max_polyphony = 3
			add_child(cue_player)
			oc_cues[pair[0]] = cue_player
		# Thunder follows the underwater low-pass.
		for id in ["sfx_oc_thunder_crack", "sfx_oc_thunder_mid", "sfx_oc_thunder_roll"]:
			var th := AudioStreamPlayer.new()
			th.bus = "Weather"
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
			# Ice cracks and thunder follow the cave filter.
			cue_player.bus = "Weather" if id in ["sfx_hk_ice_crack", "sfx_hk_volcanic_thunder"] else "SFX"
			cue_player.stream = _read(id, false)
			cue_player.max_polyphony = 3
			add_child(cue_player)
			hk_cues[id] = cue_player
	if orbital:
		for id in ["sfx_mn_vacuum_cabin","sfx_mn_tunnel_hum","sfx_mn_airlock_in","sfx_hk_rail_launch","sfx_mn_mass_driver"]:
			var bed:bool = id in ["sfx_mn_vacuum_cabin","sfx_mn_tunnel_hum"]
			var player := AudioStreamPlayer.new()
			player.stream = _read(id,bed)
			player.bus = "Cabin" if bed else "SFX"
			player.volume_db = -80. if bed else -6.
			add_child(player)
			if bed: loops[id] = player
			else: orbit_cues[id] = player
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
# process and is reported as leaked at exit. Godot also puts the driver to sleep after three
# seconds with nothing playing, as in a slow load, and only a new sound wakes it: so one goes first.
func _start_voices():
	if mixer != null or stopping: return
	if not _fx.playing: _fx.play()
	if AudioServer.get_time_since_last_mix() > .5: return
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

# The stage's own recording of a shared callout, where there is one.
func _local(id: String) -> String:
	var pre: String = {"preserve": "vo_pr_", "moon": "vo_mn_", "ocean": "vo_oc_", "hekla": "vo_hk_", "orbit": "vo_or_"}.get(race.track.stage, "")
	if pre != "" and id in ["vo_online", "vo_jump"] and voice_clips.has(pre + id.substr(3)): return pre + id.substr(3)
	if moon and id == "vo_hull_warn" and voice_clips.has("vo_mn_breach"): return "vo_mn_breach"
	return id

func line_length(id: String) -> float:
	id = _local(id)
	return voice_clips[id].get_length() if _recorded(id) else 2.

# The city recording of the jump call says "tower gap", so elsewhere it is a subtitle only.
func _recorded(id: String) -> bool:
	return voice_clips.has(id) and (id != "vo_jump" or race.track.stage == "city")

func said_lately(id: String) -> bool: return _vo_cooldowns.has(_local(id))

# A line waits its turn for `lifetime` seconds, then is dropped as stale.
func speak(id: String, subtitle: String, priority: int = 1, cooldown: float = 6.0, lifetime := 3.5) -> void:
	if stopping or race == null or race._demo or race.calibrating or race.paused: return
	if not race.controls.options.get("Copilot", 1): return
	id = _local(id)
	if race.track.stage != "city" and id in ["vo_wall_engage","vo_wall_release"]: return
	if _vo_cooldowns.has(id) or _vo_pending.has(id): return
	if id in ["vo_boost_ready","vo_mn_pressure"]: lifetime = 1.6
	if id == "vo_final_km": lifetime = 4.5
	if id in HULL: lifetime = 12.
	if id.ends_with("_online"): priority = 2
	_vo_pending[id] = [priority, race.elapsed + lifetime, subtitle, cooldown]
	_dispatch_radio()

# Hull alarms cut into routine lines but let a road warning finish first.
const HULL = ["vo_hull_warn", "vo_mn_breach"]

func _dispatch_radio():
	if _vo_pending.is_empty() or race.paused or stopping: return
	var next_id := ""
	var priority := -1
	for id in _vo_pending.keys():
		var request: Array = _vo_pending[id]
		if race.elapsed > request[1] or race.finished:
			_vo_pending.erase(id)
		elif id in HULL and race.health >= .5:
			_vo_pending.erase(id) # repaired while it waited
		elif (request[0] < 3 or id in HULL) and race.copilot.in_the_way(line_length(id), id in HULL):
			continue # keep the radio clear for a warning that is about to be due
		elif request[0] > priority:
			next_id = id
			priority = request[0]
	if next_id.is_empty() or mixer == null: return
	var recorded: bool = _recorded(next_id)
	# Safety calls may interrupt routine speech. Otherwise let the line finish.
	if _talking():
		if priority < 3 or priority <= _vo_priority: return
		if recorded: voice_player.stop()
	elif _vo_gap > 0. and priority < 3:
		return
	_say(next_id, _vo_pending[next_id], recorded)

# tools/copilot_timing.gd overrides these two to run a race faster than the recordings play.
func _talking() -> bool: return voice_player.playing

func _say(next_id: String, callout: Array, recorded: bool):
	var priority: int = callout[0]
	_vo_pending.erase(next_id)
	_vo_cooldowns[next_id] = callout[3]
	_vo_priority = priority
	copilot_line = callout[2]
	if not recorded:
		copilot_timer = 3.
		_vo_gap = 1.5
		return
	voice_player.stream = voice_clips[next_id]
	voice_player.play()
	copilot_timer = voice_player.stream.get_length() + .4
	_vo_gap = .25

func _update_radio(delta: float):
	if not race.controls.options.get("Copilot",1):
		if voice_player.playing: voice_player.stop()
		_vo_pending.clear()
		copilot_line = ""
		copilot_timer = 0.
		_vo_gap = 0.
		return
	if voice_player.stream_paused != race.paused: voice_player.stream_paused = race.paused
	if race.paused: return
	if not _talking():
		_vo_gap = maxf(0., _vo_gap-delta)
	copilot_timer = maxf(0.,copilot_timer-delta)
	if copilot_timer <= 0.: copilot_line = ""
	for id in _vo_cooldowns.keys():
		_vo_cooldowns[id] -= delta
		if _vo_cooldowns[id] <= 0.: _vo_cooldowns.erase(id)
	_dispatch_radio()

func _shot(id: String, gain: float, pitch: float):
	if mixer != null and not stopping: mixer.play_stream(clips[id], 0., linear_to_db(gain), pitch, AudioServer.PLAYBACK_TYPE_DEFAULT, "SFX")

# Menu feedback plays while the race is paused, from the recorded cues.
func ui(id: String, pitch := 1., gain := .3):
	_shot(id, gain, pitch)

func cue(id: String, level: int = 1):
	if not clips.has(id) or race.paused: return
	# Vacuum is silent: no boost, pad, impact or score tones. Only the copilot radio and the chassis rumble remain.
	if moon and vac_out > .5: return
	if id in ["go","tick","finish","tier"]:
		duck_time = maxf(duck_time, 1.1 if id=="finish" else .35)
	var pitch=pow(2., (level-1)*(.25 if id=="tier" else .125))
	_shot(id, .45 if id in ["skill","pass"] else .7, pitch)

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
		if mixer != null:
			_fx.stop()
			_fx.play()
			mixer = _fx.get_stream_playback()
		if voice_player: voice_player.stop()
		copilot_line = ""
		copilot_timer = 0.0
		_vo_cooldowns.clear()
		_vo_pending.clear()
		_vo_gap = 0.0
		_vo_priority = 0
		last_count = 4
		last_gaps.clear()
		last_pass = -1.
		lift_time = 0.
		space_time = 0.
		duck_time = 0.
	_update_radio(delta)
	if racing and not race.paused and not (moon and vac_out > .5):
		for marker in moments:
			if last_distance < marker and s >= marker:
				var accent = moments[marker]
				_shot(accent[0], .52, pow(2.,accent[1]/12.))
				space_time = 1.2
				duck_time = maxf(duck_time,.34)
				lift_time = 2.4
	_mix_events(s, power, racing)
	var ducked: bool = voice_player.playing or duck_time > 0. or race.countdown > 0.
	var music_db := AudioServer.get_bus_volume_db(music_bus)
	AudioServer.set_bus_volume_db(music_bus, lerpf(music_db,-10. if ducked else -3.,1.-exp(-delta*(75. if ducked else 4.))))
	duck_time = maxf(0.,duck_time-delta)
	lift_time = maxf(0.,lift_time-delta)
	space_time = maxf(0.,space_time-delta)
	var fade := 1. - exp(-delta*5.)
	if moon: _moon_mix(delta, s, v, racing)
	var stem := music * (1. - vac_music)
	var lead := .73 if racing and (power > 0 or lift_time > 0 or s > track.length_m*.8) else 0.
	if moon and not race.finished and track.habitat(s) > .5: lead = maxf(lead,.6)
	_mix("pad",stem*(.44 if race.finished else .74),1.,fade)
	_mix("pulse",stem*(.87 if racing else 0.),1.,fade)
	_mix("lead",stem*lead,1.,fade)
	_mix("dawn",music*(.95 if race.finished else .5*vac_music),1.,fade)
	if preserve: _preserve_mix(delta, s, v, racing)
	if ocean: _ocean_mix(delta, s, v, racing)
	if hekla: _hekla_mix(delta, s, v, racing)
	if race.paused: drive = 0.
	var orbit := smoothstep(2900.,4030.,s) if orbital else 0.
	if orbital:
		var coil := smoothstep(1450.,2000.,s)*(1.-smoothstep(3150.,3290.,s))
		_mix("sfx_mn_tunnel_hum",drive*.85*coil,.48+smoothstep(1700.,3200.,s)*1.38,k)
		_mix("sfx_mn_vacuum_cabin",drive*(.61+.36*exp(-pow((s-3550.)/270.,2.)))*orbit,.70+.22*v+.14*orbit,k)
		if racing and not race.paused:
			if last_distance<1390. and s>=1390.: _play(orbit_cues.sfx_mn_airlock_in)
			if last_distance<1850. and s>=1850.:
				_play(orbit_cues.sfx_hk_rail_launch)
			if last_distance<3200. and s>=3200.: _play(orbit_cues.sfx_mn_mass_driver)
	# Apply attenuation to targets once, independent of rendering frame rate.
	if voice_player.playing or announcer.playing: drive *= .4
	var cabin := drive * lerpf(1., .4, vac_out)
	drive *= 1. - vac_out
	var airborne: bool = track.airborne(s) or race.hop_height > .05
	# Hekla and the main lunar leap have dedicated landing recordings.
	var custom_landing: bool = (moon or hekla) and last_distance < track.GAP_END and s >= track.GAP_END
	if hekla and was_airborne and not airborne:
		for hop in track.HOPS:
			if last_distance < hop[1] and s >= hop[1]: custom_landing = true
	if orbit==0. and was_airborne and not airborne and not custom_landing and racing and not race.paused and vac_out < .5:
		_shot("touchdown", .26+.24*v, .88+.2*v)
	was_airborne = airborne and racing
	last_distance = s
	var load_pitch := .14*power - (.12 if race.braking else 0.)
	_mix("drive",cabin*(.33+.35*v)*(1.-.45*orbit),.49+v*1.83+load_pitch+.33*orbit,k)
	var wind := v*v*(.46 if race.drafting else .82)
	_mix("air",drive*(1.-orbit)*(wind + (.28 if race.braking else 0.)),.71+v*.49+(.34 if race.braking else 0.),k)
	_mix("road",0. if airborne else cabin*sqrt(v)*.64*(1.-orbit),.64+v*.68,k)
	_mix("scrub",drive*.82*(1.-orbit) if race._drifting and not airborne else (cabin*.9*v if race.scraping>.2 else 0.),(.84 if race._drifting else .56)+v*.31,k)
	var wall_hum: float = race.wall_adhesion * 0.45 * drive
	_mix("plasma",maxf(power*drive*.87, wall_hum)+.15*orbit*drive,lerpf(.86+.32*v+.14*maxi(race.boost_chain-1,0), 1.24, race.wall_adhesion if power <= 0. else 0.),k)
	var urban: bool = track.stage == "city"
	var inside := urban and s >= 2170 and s <= 2380
	for start in track.RINGS:
		if s >= start and s <= start+254: inside = true
	if moon: inside = inside or vac_out > .5
	var deep: bool = (ocean and track.submerged(s) > 0.) or (hekla and s > 2900. and s < track.HEKLA_BREACH)
	lowpass.cutoff_hz = lerpf(lowpass.cutoff_hz,(120. if moon and vac_out > .5 else 3100.) if inside else (1400. if deep else 19000.),k)
	var reflected: bool = (urban and s >= 3000 and s <= 4000) or (s >= track.WALL_START and s < track.WALL_END)
	var wet := .46 if inside else (.36 if reflected else .21*space_time)
	chamber.wet = lerpf(chamber.wet,wet,k)

# Biome beds crossfade by distance (tools/audio_assets/README.md, Stage SFX).
func _preserve_mix(delta: float, s: float, v: float, racing: bool):
	var track = race.track
	var biome: Array = preload("res://preserve.gd").BIOME
	var w := func(region: int) -> float: return preload("res://preserve.gd").curve(biome[region], s)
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

# Storm beds on the wall; in the dive tunnel everything outside muffles to a deep hum;
# the breach throws it all open again with a whoosh and the music swelling back.
func _ocean_mix(delta: float, s: float, v: float, racing: bool):
	var track = race.track
	var under: float = float(s > track.OCEAN_PORTAL + 20. and s < track.SUBMERGED[0][1])
	var storm := 1. - smoothstep(track.OCEAN_PORTAL - 20., track.OCEAN_PORTAL + 70., s)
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
		if oc_last_s < track.OCEAN_PORTAL and s >= track.OCEAN_PORTAL:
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
	var heat: float = track.hekla_heat(s)
	var cave := smoothstep(2820., 2940., s) * (1. - heat)
	var fire := heat * (1. - smoothstep(gap - 10., gap + 30., s))
	var tube := smoothstep(8150., 8300., s) * (1. - smoothstep(9880., 10100., s))
	var open := (1. - smoothstep(2700., 2940., s)) + smoothstep(gap, gap + 60., s)
	var calm := (1. if not race.paused else .5)
	var k := 1. - exp(-delta / .3)
	_mix("sfx_hk_tundra_wind", open * 1.1 * calm, .85 + .3 * v, k)
	_mix("sfx_hk_ice_cave", cave * 1.3 * calm, 1., k)
	_mix("sfx_hk_foundry", fire * (1. - .7 * tube) * 1.25 * calm, 1. + .12 * smoothstep(9880., gap, s), k)
	_mix("sfx_hk_magma_tube", maxf(tube, smoothstep(9880., 10200., s) * fire) * 1.3 * calm, 1., k)
	music_lp.cutoff_hz = lerpf(music_lp.cutoff_hz, lerpf(19000., 900., cave), 1. - exp(-delta / (.25 if cave > .5 else .05)))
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
func _moon_mix(delta: float, s: float, v: float, racing: bool):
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
			speak("vo_mn_vacuum", "OUTER DOOR OPEN  //  VACUUM  //  EXTERNAL AUDIO OFF", 2, 15.)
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
	_fx.volume_linear = 1. if race.paused else 1. - vac_out # menus stay audible in vacuum
	var dawn: AudioStreamPlayer = loops["dawn"]
	var in_tube := 1. - vac_out
	var dunes: bool = (s > 300. and s < 1900.) or (s > 4400. and s < 6800.)
	# Colony domes: open air, birdsong and insects from the gardens, the lead stem on, a warm room.
	var hab: float = track.habitat(s)
	moon_beds["sfx_mn_tunnel_hum"].volume_linear = .8 * in_tube * (1. if racing else .5) * (1. - .8 * hab)
	moon_beds["sfx_pr_meadow"].volume_linear = .9 * hab
	if hab > .5 and not race.finished:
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
	road_bed.volume_linear = 0. if track.airborne(s) or race.hop_height > .05 else .5 * vac_cabin * clampf(v * 1.5, 0., 1.)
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
	var count := clampi(ceili(race.countdown),0,4)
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
		if racing and vac_out < .5 and (gap < 0.) != (last_gaps[i] < 0.) and race.elapsed-last_pass > .16:
			var lane: float = race._ai_lane[i] - race._lateral
			var pan := clampf(lane*.24,-.85,.85)
			var gain := .58 / (1. + .09*absf(lane))
			var relative := absf(race._ai_v[i] - race.speed)
			var pitch := clampf(.78 + relative*.006,.78,1.42)
			_shot("rival%d" % roundi((pan+.85)/1.7*(PANS-1)), gain*1.414, pitch)
			last_pass = race.elapsed
		last_gaps[i] = gap
	for gate in [72, race.track.MID, 5710, race.track.HIGH, race.track.length_m]:
		if last_distance < gate and s >= gate: flyby = true
	if orbital:
		if s>3200. and floori(s/320.)>floori(last_distance/320.): flyby=true
	elif floori((s-120.)/164.) > floori((last_distance-120.)/164.): flyby = true
	if flyby and racing and race.elapsed-last_pass > .32:
		if vac_out < .5: _shot("pass", .28, .76+.0025*race.speed)
		last_pass = race.elapsed

func _notification(what):
	if what == NOTIFICATION_WM_CLOSE_REQUEST and not stopping:
		await shutdown()
		get_tree().quit()

func shutdown():
	end_intro()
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
