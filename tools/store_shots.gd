extends SceneTree
# Store screenshots at Apple's exact sizes, from one demo race per location:
#   godot --path . --audio-driver Dummy --fixed-fps 30 -s tools/store_shots.gd -- --demo --balanced --verify --stage=hekla --out=DIR --at=800,7600 [--garage]
# Each moment is drawn three times within about 20 m of road: with the graphics settings an iPhone and an iPad start on (at full
# render resolution, which the player can also choose) plus touch controls, and as High on a Mac.
# With --art it draws the scene alone, with no race display, at the App Store's header (21:9) and search results (3:2) sizes.
const ART={"header":Vector2i(3840,1646),"search":Vector2i(3840,2560)}
var FORMATS={"iphone":Vector2i(2868,1320),"ipad":Vector2i(2752,2064),"mac":Vector2i(2880,1800)}
var dir=""
var at=[]
var c
func _initialize():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): dir=a.get_slice("=",1)
		if a.begins_with("--at="): at=Array(a.get_slice("=",1).split(",")).map(func(v): return int(v))
	if "--art" in OS.get_cmdline_user_args(): FORMATS=ART
	change_scene_to_file("res://main.tscn")
	run.call_deferred()
func frames(n):
	for i in n: await process_frame
func dress(format):
	var size: Vector2i=FORMATS[format]
	var screen=Vector2(DisplayServer.screen_get_size())
	root.size=size
	root.position=Vector2i.ZERO
	c.phone=format=="iphone"
	# The Dynamic Island and home indicator, in the units the console expects from a device.
	if format=="iphone": c.set_meta("safe",Rect2i(Rect2(Vector2(186,0)*screen/Vector2(size),Vector2(2496,1257)*screen/Vector2(size))))
	else: c.remove_meta("safe")
	c.pad.touch=format in ["iphone","ipad"]
	c.preset(4 if format in ART else 2 if format=="mac" else 5)
	if format!="mac": c.opt.Resolution=5
	if format in ART:
		c.opt.Grain=0
		c.visibility_layer=0
		c.hud.visibility_layer=0
	if format=="ipad":
		for a in ["SSR","Probes","Detail"]: c.opt[a]=1
		c.opt.MSAA=0
	c.apply()
	c.queue_redraw()
func shoot(name):
	for format in FORMATS:
		dress(format)
		# Nearly stop time while the new size and settings settle, then two frames at speed for true motion blur.
		Engine.time_scale=.02
		await frames(30)
		Engine.time_scale=1.
		await frames(2)
		await RenderingServer.frame_post_draw
		var img=root.get_texture().get_image()
		if img.get_size()!=FORMATS[format]: push_error("%s came out at %s"%[format,img.get_size()])
		img.convert(Image.FORMAT_RGB8)
		img.save_png("%s/%s-%s.png"%[dir,format,name])
	c.set_meta("safe",Rect2i())
	root.size=Vector2i(960,540)
	c.pad.touch=false
	await frames(2)
func run():
	root.borderless=true
	while not current_scene or current_scene.console==null or current_scene.warming: await process_frame
	var g=current_scene
	c=g.console
	var r=g.race
	root.size=Vector2i(960,540)
	for metres in at:
		while r.distance<metres and not r.finished: await process_frame
		await shoot("%s-%05d"%[g.stage,metres])
	if "--garage" in OS.get_cmdline_user_args():
		c.open("Garage")
		await frames(20)
		await shoot("garage")
	await r.sound.shutdown()
	quit()
