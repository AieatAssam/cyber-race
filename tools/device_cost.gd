extends SceneTree
# GPU cost of the phone and tablet graphics setups on this Mac, at iPhone and iPad screen sizes, one demo race per location:
#   godot --path . --audio-driver Dummy --fixed-fps 30 -s tools/device_cost.gd -- --demo --balanced --uncapped --stage=hekla
# The numbers behind Console.device_profile. Scale them by chip: this Mac's chip is the reference.
const SIZES={"ipad":Vector2i(2752,2064),"iphone":Vector2i(2622,1206)}
const SETUPS={
	"mobile45":[5,{"Resolution":0}],
	"mobile55":[5,{"Resolution":1}],
	"mobile75":[5,{"Resolution":3}],
	"detail55":[5,{"Resolution":1,"Probes":1,"Detail":1,"MSAA":0}],
	"reflect55":[5,{"Resolution":1,"Probes":1,"Detail":1,"SSR":1,"MSAA":0}],
	"medium62":[1,{"Resolution":2,"Planar":1}],
	"high62":[2,{"Resolution":2}]}
var c
func _initialize():
	change_scene_to_file("res://main.tscn")
	run.call_deferred()
func frames(n):
	for i in n: await process_frame
func run():
	root.borderless=true
	while not current_scene or current_scene.console==null or current_scene.warming: await process_frame
	var g=current_scene
	c=g.console
	var vp=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp,true)
	var gpu={}
	var cpu={}
	for metres in [700,2600,6300,9800]:
		root.size=Vector2i(960,540)
		Engine.time_scale=1.
		while g.race.distance<metres and not g.race.finished: await process_frame
		Engine.time_scale=.001
		for size in SIZES:
			root.size=SIZES[size]
			var best={}
			# Twice through, keeping the lower reading: other apps and the GPU's own clock only ever add time.
			for s in SETUPS.keys()+SETUPS.keys():
				c.preset(SETUPS[s][0])
				for a in SETUPS[s][1]: c.opt[a]=SETUPS[s][1][a]
				c.opt.Upscaler=0
				c.opt.VSync=0
				c.opt["FPS limit"]=0
				c.apply()
				await frames(10)
				if root.size!=SIZES[size]: push_error("Window came out at %s"%root.size)
				var a=[]
				var b=[]
				for i in 11:
					await process_frame
					a.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
					b.append(RenderingServer.viewport_get_measured_render_time_cpu(vp)+RenderingServer.get_frame_setup_time_cpu())
				a.sort(); b.sort()
				best[s]=Vector2(a[5],b[5]).min(best.get(s,Vector2(999,999)))
			for s in best:
				gpu.get_or_add(size+" "+s,[]).append(best[s].x)
				cpu.get_or_add(size+" "+s,[]).append(best[s].y)
	for k in gpu:
		print("COST ",g.stage," ",k," gpu mean ",snappedf(gpu[k].reduce(func(x,y): return x+y)/gpu[k].size(),.01)," worst ",snappedf(gpu[k].max(),.01)," cpu ",snappedf(cpu[k].max(),.01))
	Engine.time_scale=1.
	await g.race.sound.shutdown()
	quit()
