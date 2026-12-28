extends "res://audio.gd"
# Stand-in radio for copilot_timing.gd: keeps the queue, times lines by the race clock and logs them.
var said := []   # [id, start s, start metre, end s, end metre]
var asked := {}
var quiet_at := -1.

func _talking() -> bool: return race.elapsed < quiet_at

func speak(id: String, subtitle: String, priority: int = 1, cooldown: float = 6.0, lifetime := 3.5) -> void:
	if not asked.has(_local(id)): asked[_local(id)] = race.distance
	super(id, subtitle, priority, cooldown, lifetime)

func _say(id: String, callout: Array, recorded: bool):
	if not said.is_empty() and _talking(): # cut short by a safety call
		said[-1][3] = race.elapsed
		said[-1][4] = race.distance
	elif not said.is_empty() and said[-1][4] < 0.: said[-1][4] = race.distance
	super(id, callout, recorded)
	var span: float = voice_clips[id].get_length() if recorded else 0.
	quiet_at = race.elapsed + span
	said.append([id, race.elapsed, race.distance, quiet_at, -1.])

func _process(delta):
	super(delta)
	if not said.is_empty() and said[-1][4] < 0. and race.elapsed >= quiet_at: said[-1][4] = race.distance
