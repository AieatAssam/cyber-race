extends SceneTree
# The distant pictures on the loading screen, views/STAGE-N.webp:
#   godot --path . --audio-driver Dummy --resolution 1920x1080 -s tools/loading_views.gd -- --demo --balanced --verify --stage=moon --out=DIR [--at=S:RIGHT:UP:AHEAD:AIM_RIGHT:AIM_UP:FOV,...]
# The camera stands RIGHT metres beside and UP metres above the course at S, and looks at a point beside and above it AHEAD metres on.
# Without --at it takes the pictures the game ships with, which are listed here.
const VIEWS={
	"city":[[2500.,220.,90.,500.,0.,20.,60.],[4500.,-220.,90.,500.,0.,20.,60.],[9400.,350.,160.,600.,0.,20.,60.]],
	"preserve":[[3000.,150.,60.,-500.,0.,10.,60.],[4500.,-220.,90.,500.,0.,20.,60.],[10500.,-220.,90.,500.,0.,20.,60.]],
	"moon":[[500.,-420.,150.,450.,0.,30.,55.],[4500.,-220.,90.,500.,0.,20.,60.],[8500.,-420.,150.,450.,0.,30.,55.]],
	"ocean":[[2500.,220.,90.,500.,0.,20.,60.],[7000.,-60.,20.,200.,0.,5.,65.],[10500.,-220.,90.,500.,0.,20.,60.]],
	"hekla":[[500.,-220.,90.,500.,0.,20.,60.],[6500.,55.,35.,400.,-30.,10.,65.],[12500.,220.,90.,500.,0.,20.,60.]],
	"orbit":[[500.,220.,90.,500.,0.,20.,60.],[8750.,90.,40.,260.,0.,0.,50.],[12500.,220.,90.,450.,0.,0.,55.]]}
# The haze is tuned for a driver near the ground. Seen from up here, across kilometres, it turns some views milky.
# How much of the distance haze each view keeps; below 1 the fog near the camera goes as well.
const HAZE={"city":[1.,1.,.25],"preserve":[.25,.25,.25],"moon":[1.,1.,0.],"orbit":[0.,1.,1.]}
func frames(n):
	for i in n: await process_frame
func _initialize():
	Engine.physics_ticks_per_second=1 # a demo gives up after 9600 of these, and loading can take a while
	change_scene_to_file("res://main.tscn")
	run.call_deferred()
func beside(track,s: float,right: float,up: float)->Vector3:
	var f: Transform3D=track.frame(s)
	var side:=f.basis.z.cross(Vector3.UP).normalized()*-1.
	return f.origin+side*right+Vector3.UP*up
func run():
	var dir:=""
	var list:=[]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): dir=a.get_slice("=",1)
		if a.begins_with("--at="):
			for v in a.get_slice("=",1).split(","): list.append(v.split_floats(":"))
	while not current_scene or current_scene.console==null or current_scene.warming: await process_frame
	while is_instance_valid(current_scene.shutter): await process_frame
	var g=current_scene
	var named: bool=list.is_empty()
	if named: list=VIEWS[g.stage]
	var c=g.console
	var r=g.race
	c.preset(int(OS.get_environment("PRESET")) if OS.has_environment("PRESET") else 4)
	for a in ["Grain","Motion blur","Focus blur"]: c.opt[a]=0
	c.apply()
	c.visibility_layer=0
	c.hud.visibility_layer=0
	g.status.visibility_layer=0
	r.set_physics_process(false)
	r.countdown=0.
	r.speed=0.
	for car in r.opponents+[r.player]: car.visible=false
	var cam: Camera3D=Camera3D.new()
	g.add_child(cam)
	cam.cull_mask=r._chase_camera.cull_mask
	cam.far=30000.
	cam.environment=r._chase_camera.environment
	cam.attributes=r._chase_camera.attributes
	for i in list.size():
		var v=list[i]
		r.distance=v[0]
		cam.global_position=beside(g.track,v[0],v[1],v[2])
		cam.look_at(beside(g.track,v[0]+v[3],v[4],v[5]))
		cam.fov=v[6]
		cam.make_current()
		await frames(int(OS.get_environment("SETTLE")) if OS.has_environment("SETTLE") else 60)
		var haze: float=HAZE[g.stage][i] if named and HAZE.has(g.stage) else 1.
		if haze<1.:
			g.set_process(false) # it sets the haze again every frame
			g.env.volumetric_fog_enabled=false
			g.env.fog_density*=haze
			g.env.fog_sun_scatter*=haze
			await frames(30)
		await RenderingServer.frame_post_draw
		var img:=root.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		if named: img.save_webp("%s/%s-%d.webp"%[dir,g.stage,i+1],true,.86)
		else: img.save_jpg("%s/%s-%05d-%d-%d.jpg"%[dir,g.stage,int(v[0]),int(v[1]),int(v[2])],.9)
		if haze<1.:
			g.env.volumetric_fog_enabled=true
			g.set_process(true)
		print("View ",g.stage," ",v)
	await r.sound.shutdown()
	quit()
