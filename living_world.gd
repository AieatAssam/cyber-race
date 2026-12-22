extends Node3D
## Shared two-sided ribbon meshes. UV2 holds lateral flex and pulse offset.
var surface: SurfaceTool
var library := {}
var solids := []
var particles := []
var animated := true
var traffic:=preload("res://stage_traffic.gd").new()
var material := ShaderMaterial.new()
var landmark := ShaderMaterial.new()
var rng := RandomNumberGenerator.new()

func strip(rows: Array, color: Color, offset := 0.0):
	for i in range(1,rows.size()):
		for k in [0,1,2,2,1,3]:
			var j: int = i-1+(k>>1)
			var row: Array = rows[j]
			surface.set_color(color)
			surface.set_uv(Vector2(k&1,float(j)/(rows.size()-1)))
			surface.set_uv2(Vector2(row[2],offset))
			surface.add_vertex(row[k&1])

const LIGHT = Color(1,.94,.74,1)

# Pollen, plankton and incandescent cinders share a single mesh per course.
# Two crossed diamonds keep the sparks visible when the course banks.
func swarm():
	var scatter := RandomNumberGenerator.new()
	scatter.seed=42
	for i in 180:
		var p := Vector3(scatter.randf_range(-4.,4.),scatter.randf_range(-5.,7.),scatter.randf_range(-42.,42.))
		p.y+=2.*sin(.21*p.z)
		var r := scatter.randf_range(.015,.05)
		for axis in [Vector3.RIGHT,Vector3.BACK]:
			var tip := Vector3.UP*r*1.6
			strip([[p-tip,p-tip,1.],[p-axis*r,p+axis*r,1.],[p+tip,p+tip,1.]],LIGHT,i*2.4)

func model(kind: String):
	if not library.has(kind):
		surface=SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		match kind:
			"bell":
				library[kind]=preload("res://jellyfish.gd").mesh(5.5)
				return library[kind]
			"swarm": swarm()
			"glider","ray":
				var made: ArrayMesh=preload("res://flyer.gd").new().call("manta" if kind=="ray" else "crane")
				var skin := ShaderMaterial.new()
				skin.shader=preload("res://flyer.gdshader")
				skin.set_shader_parameter("wet",float(kind=="ray"))
				made.surface_set_material(0,skin)
				library[kind]=made
				return made
			"probe":
				library[kind]=probe()
				return library[kind]
			"dish","wheel","canopy":
				# Built by tools/landmarks.py.
				landmark.shader=preload("res://landmark.gdshader")
				landmark.set_shader_parameter("stone",load("res://surfaces/concrete.png"))
				var kit:=preload("res://landmarks.glb").instantiate()
				for item in kit.find_children("*","MeshInstance3D",true,false):
					item.mesh.surface_set_material(0,landmark)
					library[str(item.name)]=item.mesh
				kit.free()
				return library[kind]
		surface.generate_normals()
		surface.set_material(material)
		library[kind]=surface.commit()
	return library[kind]

func build(route):
	material.shader=preload("res://living_world.gdshader")
	rng.seed=2062
	add_crossings(route)
	add_child(traffic)
	traffic.build(route,get_parent())
	for s in range(160,12900,320):
		var side := rng.randi_range(0,1)*2-1
		var kind := ""
		var tint := Color.WHITE
		var height := 0.
		var distance := 32.
		match route.stage:
			"preserve":
				kind="canopy"
				tint=Color("b98f86") if s<4300 else Color("b3a37c") if s<8700 else Color("8fa7a4")
			"ocean":
				if s>3400 and s<3800 or s>9500 and s<10700: continue
				if s<3400 or s>10700:
					kind="dish"
					tint=Color("ff9940")
					height=12.
				else:
					kind="bell"
					height=rng.randf_range(3.,16.)
					tint=Color("3afffa") if s<5300 else Color("ff49bf") if s<8200 else Color("777aff")
			"hekla":
				if s>route.HEKLA_INTAKE and s<11000: continue
				kind="ice_dust"
				tint=Color("45deff") if s<route.HEKLA_INTAKE else Color("bf83ff")
			"moon":
				if s%960!=160 or s>route.GAP_START-60 and s<route.GAP_END or route.HABITATS.any(func(c): return absf(s-c[0])<c[1]+120.): continue
				kind="dish"
				distance=70.
				height=10.
				tint=Color("ff952a") if s<6500 else Color("50dbff")
			"orbit":
				if s<3200 or s%640==160: continue
				kind="wheel"
				height=13.
				distance=64.
				tint=Color("4deaff") if s<8500 else Color("ff8443")
			_: return
		if kind in ["canopy","bell","ice_dust"]:
			for bank in [-1,1]:
				var dust := MeshInstance3D.new()
				dust.mesh=model("swarm")
				dust.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
				dust.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				dust.visibility_range_end=185.
				dust.visibility_range_end_margin=45.
				dust.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
				dust.extra_cull_margin=4.
				dust.transform=route.frame(s+bank*45.).translated_local(Vector3(bank*16.,3.,0))
				particles.append(dust)
				add_child(dust)
				dust.set_instance_shader_parameter("tint",Color("ffbd41") if kind=="canopy" else tint)
				dust.set_instance_shader_parameter("phase",float(s+bank))
				dust.set_instance_shader_parameter("drift",1.5)
		if kind=="ice_dust": continue
		if kind=="canopy":
			if s%960==160: canopies(route,s,side,tint)
			continue
		for j in (1 if kind=="wheel" else rng.randi_range(2,4)):
			var f: Transform3D=route.frame(s+j*26.)
			var obj := MeshInstance3D.new()
			obj.mesh=model(kind)
			obj.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			obj.visibility_range_end=650.
			obj.visibility_range_end_margin=90.
			obj.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			obj.extra_cull_margin=5.
			var size := rng.randf_range(.55,.95) if j else 1.18
			if kind=="wheel": size=rng.randf_range(.8,1.75)
			var yaw := -side*.65 if kind=="dish" else rng.randf_range(-.55,.55)
			obj.transform=f.translated_local(Vector3(side*(distance+j*5.),height+rng.randf_range(-3.,3.),0)).rotated_local(Vector3.UP,yaw).scaled_local(Vector3.ONE*size)
			solids.append(obj)
			add_child(obj)
			obj.set_instance_shader_parameter("tint",tint)
			obj.set_instance_shader_parameter("phase",rng.randf_range(0.,TAU))
			if kind=="wheel": obj.set_instance_shader_parameter("spin",side*.26)
			if kind=="bell": obj.set_instance_shader_parameter("drift",2.)

# Canopy towers stand on their own footings, in ones and twos, wherever the ground beside the road will carry them.
func canopies(route,s: int,side: int,tint: Color):
	var land=get_parent()
	landmark.set_shader_parameter("snowline",455.)
	var up := 0
	for j in 12:
		if up==1+s%3%2: return
		var at: float=s+j*31.+rng.randf_range(-8.,8.)
		if land.no_canopy(at): continue
		var size := rng.randf_range(.78,1.12)
		for k in 8:
			var d: float=side*(30.+k*6.+rng.randf()*4.)
			var p: Vector3=land.upright(at,Vector3(d,0,0)).origin
			p.y=land.height(p.x,p.z)
			var l: Vector2=land.locate(p.x,p.z)
			var rim: float=p.y+28.*size-route.frame(at).origin.y
			var fall: float=maxf(absf(land.height(p.x+5.,p.z)-p.y),absf(land.height(p.x,p.z+5.)-p.y))
			if absf(l.y)<15.+10.*size or fall>2.4 or rim<9. or rim>34. or p.y<land.WATER[0][2]-2.: continue
			var obj := MeshInstance3D.new()
			obj.mesh=model("canopy")
			obj.visibility_range_end=650.
			obj.visibility_range_end_margin=90.
			obj.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			obj.transform=Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*size),p)
			solids.append(obj)
			add_child(obj)
			obj.set_instance_shader_parameter("tint",tint)
			obj.set_instance_shader_parameter("phase",rng.randf_range(0.,TAU))
			up+=1
			break

# Crossings are keyed to route distance so the lead animal or craft passes
# overhead just before the player. Each formation shares one animated mesh.
const CROSSINGS = {
	"preserve": [650,1740,3120,4300,5700,6690,8380,9690,12340],
	"ocean": [530,1460,2800,4270,5700,6320,7340,8620,11240,12600],
	"hekla": [550,1340,2050,11400,12450],
	"moon": [610,1720,2850,4330,5690,7460,9220,10440,12700],
	"orbit": [4240,5080,5720,7470,8460,10200,11860]
}
var crossings := []
var game

func probe() -> Mesh:
	var fleet:=preload("res://fleet.glb").instantiate()
	var mesh:Mesh=fleet.find_child("Probe").mesh
	fleet.free()
	return mesh

func add_crossings(route):
	game=get_parent().get_parent()
	for s in CROSSINGS[route.stage]:
		var kind := "probe"
		if route.stage=="preserve" or (route.stage=="ocean" and (s<3450 or s>10420)):
			kind="glider"
		elif route.stage=="ocean": kind="ray"
		var group := Node3D.new()
		add_child(group)
		var side := 1 if crossings.size()%2 else -1
		var altitude := 24. if kind=="probe" else 18. if kind=="ray" else 13.
		group.transform=route.frame(s).translated_local(Vector3.UP*altitude).rotated_local(Vector3.UP,-side*1.35)
		crossings.append([s,group,group.transform])
		for j in (3 if kind=="probe" else 7):
			var body := MeshInstance3D.new()
			body.mesh=model(kind)
			body.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
			body.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			body.extra_cull_margin=4.
			var rank := (j+1)>>1
			body.position=Vector3(rank*(6. if kind=="glider" else 9.)*(1. if j%2 else -1.),sin(float(j)*4.)*2.,rank*11.+sin(j)*3.)
			body.rotation.z=.42*sin(j+1.)
			body.rotation.x=.26 if j%2 else -.24
			body.scale=Vector3.ONE*(1.35 if j==0 else .93)*(1.7 if kind=="glider" else 1.)
			group.add_child(body)
			body.set_instance_shader_parameter("phase",float(j)*2.4)
			if kind=="probe": body.set_instance_shader_parameter("tint",Color("5de3ff"))
			body.set_instance_shader_parameter("drift",1.7)
			body.set_instance_shader_parameter("flap",1.9 if kind=="ray" else 11. if kind=="glider" else 0.)

func configure(detail: bool, shadows: bool, motes: bool, motion: bool):
	animated=motion
	traffic.visible=motion
	traffic.detailed=detail
	material.set_shader_parameter("motion",float(motion))
	landmark.set_shader_parameter("motion",float(motion))
	for kind in ["glider","ray"]:
		if library.has(kind): library[kind].surface_get_material(0).set_shader_parameter("motion",float(motion))
	for obj in solids:
		obj.visibility_range_end=650. if detail else 320.
		obj.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED if shadows and detail else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for dust in particles: dust.visible=motes
	for item in crossings: item[1].visible=false

func _process(_dt):
	if not animated: return
	if not game.race: return
	traffic.update(game.race.distance,game.race.elapsed)
	for item in crossings:
		var d: float=item[0]-game.race.distance
		var group: Node3D=item[1]
		group.visible=d > -120. and d<850.
		if group.visible:
			var base: Transform3D=item[2]
			group.transform=base.translated_local(Vector3.BACK*(d-85.)*.29)
