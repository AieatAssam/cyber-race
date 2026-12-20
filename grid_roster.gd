extends RefCounted
# A two-race draw, shared across campaign scene reloads. Each heat gets
# one of the two homologations of every platform, in a fresh order.
static var remaining := []
static var previous := []
static var last_lanes := []
static var last_finish := {}
static var rng := RandomNumberGenerator.new()
var models := []
var paints := []
var lanes := []
# A staggered double file, a three-car front row and a diagonal stagger.
const STAGGERS=[[8.,10.,16.,18.,24.],[8.,10.,17.,19.,21.],[8.,12.,16.,20.,24.]]
static var last_pattern:=-1
var positions: Array
var camera_side := 1.
var fly_height := 0.

static func shuffle(items: Array):
	for i in range(items.size()-1,0,-1):
		var j:=rng.randi_range(0,i)
		var tmp=items[i]
		items[i]=items[j]
		items[j]=tmp

func draw(race,consume: bool):
	if remaining.is_empty():
		var platforms: Dictionary={}
		for i in race.BODIES.size():
			var base: String=race.BODIES[i].glb
			if not platforms.has(base): platforms[base]=[]
			platforms[base].append(i)
		var first := []
		var second := []
		for pair in platforms.values():
			shuffle(pair)
			first.append(pair[0])
			second.append(pair[1])
		# Don't repeat the same field across a pair boundary.
		if previous.size() and first.all(func(i): return i in previous):
			var swap=first[0]
			first[0]=second[0]
			second[0]=swap
		shuffle(first)
		shuffle(second)
		remaining=[first,second]
	models=remaining[0]
	var available=range(race.LIVERY.size())
	available.erase(int(race.profile.active))
	shuffle(available)
	paints=[]
	for id in models:
		var index:=0 if available[0]!=last_finish.get(id,-1) else 1
		paints.append(available.pop_at(index))
	lanes=race.START_LANES.duplicate()
	shuffle(lanes)
	if lanes==last_lanes: lanes.reverse()
	camera_side=-1. if lanes[0]>0. else 1.
	fly_height=rng.randf_range(3.8,5.0)
	var pattern:=posmod(last_pattern+rng.randi_range(1,STAGGERS.size()-1),STAGGERS.size())
	positions=STAGGERS[pattern]
	if consume:
		last_pattern=pattern
		previous=remaining.pop_front()
		last_lanes=lanes
		for i in models.size(): last_finish[models[i]]=paints[i]
