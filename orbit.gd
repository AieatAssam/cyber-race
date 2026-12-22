extends Node3D
## Orbital Relay. Distances are race metres, not a physical orbital simulation.
const SHOTS = [300,870,1160,1460,1870,2220,2450,2700,2950,3090,3260,3380,3560,3740,3930,4110,4300,4390,4440,4650,4950,5210,5650,6050,6360,6750,6820,6860,6880,7260,7370,7690,8030,8530,8900,8960,9010,9370,9810,10410,10800,11350,11950,12400,12840]
const PALETTE = {
	"carbon":"172337", "metal":"76859b", "porcelain":"dce3ed", "foil":"dd912d",
	"red":"e44721", "cell":"172562", "beam":"50eaff", "fire":"ff803f",
	"white":"eaffff", "sea":"255675", "ridge":"40516b"
}
var track
var road_material := ShaderMaterial.new()
var glass_deck := ShaderMaterial.new()
var mats := {}
var models := {}
var _sky := ShaderMaterial.new()
var _lane := ShaderMaterial.new()
var _batches := {}
var _geometry := {}
var _section := 0
var _dawn := -1.
var _rotors: Array[Node3D] = []
var _minor: Array[GeometryInstance3D] = []

func zone(s:float) -> String:
	if s<1000.: return "LAUNCH COMPLEX  /  06"
	if s<1390.: return "FLIGHT RIG  /  CAPTURING"
	if s<1850.: return "RIG LOCKED  /  COILS ARMED"
	if s<2500.: return "MASS DRIVER  /  FULL POWER"
	if s<3200.: return "CLOUD DECK  /  VERTICAL ASCENT"
	if s<3650.: return "STRATOSPHERE  /  STAGE SEPARATION"
	if s<3990.: return "KÁRMÁN LINE  /  ION IGNITION"
	if s<4150.: return "ION DRIVE  /  WINGS DEPLOYED"
	if s<5320.: return "1957  /  SPUTNIK REPLICA"
	if s<6700.: return "1960s  /  SPENT UPPER STAGES"
	if s<7020.: return "SOLAR SAIL  /  EXPERIMENTAL"
	if s<8000.: return "1990  /  HUBBLE"
	if s<9550.: return "ISS  /  SOLAR ARRAY FIELD"
	if s<10850.: return "21ST CENTURY  /  RELAY WRECKS"
	if s<11700.: return "FREE FLIGHT  /  RELAY GAP"
	return "ORBITAL TERMINAL  /  06"

func set_tier(level):
	for node in _minor: node.visibility_range_end=650. if level==0 else 1500.

func configure_bounce(_source:Environment):
	pass

func build(route):
	track = route
	road_material.shader = load("res://road.gdshader")
	_lane.shader = load("res://orbit_lane.gdshader")
	if DisplayServer.get_name()=="headless":
		set_process(false)
		return
	var game = get_parent()
	# Cool reflected light from the planet on the space hardware only.
	var bounce:=DirectionalLight3D.new()
	bounce.light_cull_mask=1<<6
	bounce.light_color=Color("bddfff")
	bounce.light_energy=1.55
	add_child(bounce)
	bounce.look_at(Vector3(-.48,.38,-.82))
	_sky.shader = load("res://sky_orbit.gdshader")
	_sky.set_shader_parameter("moon_rock",load("res://surfaces/moon/highland_albedo.png"))
	_sky.set_shader_parameter("earth",load("res://surfaces/orbit_earth.png"))
	_sky.set_shader_parameter("layers",load("res://surfaces/orbit_weather.png"))
	_sky.set_shader_parameter("detail",load("res://surfaces/orbit_detail.png"))
	var noise := FastNoiseLite.new()
	noise.frequency = .026
	noise.fractal_octaves = 6
	var tex := NoiseTexture2D.new()
	tex.seamless = true
	tex.noise = noise
	_sky.set_shader_parameter("weather_map",tex)
	game.env.sky.sky_material = _sky
	game.env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	game.env.ambient_light_color = Color("b2d3ff")
	game.sun.look_at(Vector3(.48,-.52,.78))
	road_material.set_shader_parameter("grain",tex)
	road_material.set_shader_parameter("micro",load("res://surfaces/asphalt.png"))
	road_material.set_shader_parameter("weather",1.)
	road_material.set_shader_parameter("guide_light",Vector3(.9,.35,.05))
	_load_cockpit()
	for key in PALETTE:
		if key in ["metal","porcelain","carbon"]:
			var shell := ShaderMaterial.new()
			shell.shader=load("res://orbit_hull.gdshader")
			shell.set_shader_parameter("paint",Color(PALETTE[key]))
			shell.set_shader_parameter("finish",load("res://surfaces/panel.png"))
			mats[key]=shell
			continue
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(PALETTE[key])
		m.metallic = .58 if key in ["metal","foil","cell","carbon"] else .13
		m.roughness = .22 if key in ["foil","cell","sea"] else .48
		if key in ["beam","fire","white"]:
			m.emission_enabled = true
			m.emission = m.albedo_color
			m.emission_energy_multiplier = 3.8 if key!="white" else 2.2
		mats[key]=m
	mats.cell=ShaderMaterial.new()
	mats.cell.shader=preload("res://orbit_solar.gdshader")
	_strip(-240,3200,road_material)
	_strip(3152,13600,_lane)
	for marker in [[990,"06    /    FLIGHT RIG"],[1660,"MAGNETIC LAUNCH"],[12980,"ORBITAL RELAY    /    06"]]:
		var label:=Label3D.new()
		label.text=marker[1]
		label.font_size=84
		label.pixel_size=.015
		label.outline_size=14
		label.transform=route.frame(marker[0]).translated_local(Vector3.UP*9.)
		label.visibility_range_end=320.
		add_child(label)
	_ship_kit(tex)
	_companion(tex)
	_cloud_decks(route)
	_spaceport()
	_corridor()
	_relics()
	_flush(self)
	_terminal()
	process_priority = 95


# Orbital hardware from tools/orbit_ship.py.
var ship := {}

func _ship_kit(grain:Texture2D):
	var finish:=ShaderMaterial.new()
	finish.shader=preload("res://orbit_ship.gdshader")
	finish.set_shader_parameter("grain",grain)
	finish.set_shader_parameter("scuff",load("res://surfaces/concrete.png"))
	var root=load("res://orbit/orbit_ship.glb").instantiate()
	for item in root.find_children("*","MeshInstance3D",true,false):
		item.mesh.surface_set_material(0,finish)
		ship[str(item.name)]=item.mesh
	root.free()

func _part(id:String,t:Transform3D,reach:=1500.,parent:Node3D=self) -> MeshInstance3D:
	var node:=MeshInstance3D.new()
	node.mesh=ship[id]
	node.transform=t
	node.layers=1<<6
	node.visibility_range_end=reach
	parent.add_child(node)
	return node

# Dawn cloud decks the climb punches through. Each deck is a stack of shells
# sharing one vertical axis, so transparent sorting always follows height.
# Fades are tied to world position, height and depth, never to camera range.
var _clouds: Node3D

func _cloud_decks(route):
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = .006
	noise.fractal_octaves = 5
	noise.domain_warp_enabled = true
	noise.domain_warp_amplitude = 22.
	var field := NoiseTexture2D.new()
	field.width = 1024
	field.height = 1024
	field.seamless = true
	field.generate_mipmaps = true
	field.noise = noise
	var centre:Vector3 = route.frame(2700.).origin
	var span := Vector2(route.frame(1830.).origin.y, route.frame(4250.).origin.y)
	_clouds = Node3D.new()
	add_child(_clouds)
	# Track distance of the deck base, thickness, shells, coverage, seed.
	for deck in [[2530.,110.,5,.58,0.],[2860.,55.,3,.44,.31],[3110.,20.,2,.32,.67]]:
		var base:float = route.frame(deck[0]).origin.y
		var shells:int = deck[2]
		for i in shells:
			var h := float(i)/float(shells-1)
			var bank := MeshInstance3D.new()
			var plane := PlaneMesh.new()
			plane.size = Vector2(18000,18000)
			bank.mesh = plane
			bank.position = Vector3(centre.x, base+h*deck[1], centre.z)
			var vapor := ShaderMaterial.new()
			vapor.shader = preload("res://orbit_clouds.gdshader")
			vapor.set_shader_parameter("field",field)
			vapor.set_shader_parameter("span",span)
			vapor.set_shader_parameter("slab",Vector2(base,base+deck[1]))
			vapor.set_shader_parameter("shell",h)
			vapor.set_shader_parameter("coverage",deck[3])
			vapor.set_shader_parameter("seed",deck[4])
			vapor.set_shader_parameter("opacity",1.-pow(.05,1./shells))
			bank.material_override = vapor
			bank.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_clouds.add_child(bank)
	get_tree().process_frame.connect(_cloud_tick)

# The planet view in the sky shader takes over once the car is above the decks.
func _cloud_tick():
	var race = get_parent().race
	if race: _clouds.visible = race.distance < 4400.

func _load_cockpit():
	var trim := {}
	for spec in [["carbon","262d39","carbon"],["alloy","8798a8","panel"],["dark","283344","cladding"]]:
		var panel := ShaderMaterial.new()
		panel.shader = preload("res://cladding_solid.gdshader")
		panel.set_shader_parameter("metal_color",Color(spec[1]))
		panel.set_shader_parameter("micro",load("res://surfaces/"+spec[2]+".png"))
		panel.set_shader_parameter("carbon",spec[0]=="carbon")
		trim[spec[0]]=panel
	trim.ice=ShaderMaterial.new()
	trim.ice.shader=preload("res://inset.gdshader")
	trim.ice.set_shader_parameter("tint",Color("46e3ff"))
	trim.ice.set_shader_parameter("power",2.76)
	var kit = load("res://kits.glb").instantiate()
	for id in ["Cabin","Yoke"]:
		var mesh:Mesh = kit.get_node(id).mesh.duplicate()
		for i in mesh.get_surface_count():
			mesh.surface_set_material(i,trim.get(mesh.surface_get_material(i).resource_name,trim.dark))
		models[id]=mesh
	kit.free()

func _strip(start:int,finish:int,material:Material):
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in range(start,finish,4):
		if track.airborne(s): continue
		for j in [0,2,1,2,3,1]:
			var at := s + (0 if j<2 else 4)
			var f:Transform3D = track.frame(at)
			var x := -11.4 if j%2==0 else 11.4
			st.set_uv(Vector2(x,at))
			st.set_normal(f.basis.y)
			st.add_vertex(f*Vector3(x,0,0))
	st.generate_tangents()
	var deck := MeshInstance3D.new()
	deck.mesh = st.commit()
	deck.material_override = material
	deck.layers = 4
	deck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(deck)
	if material==road_material:
		deck.create_trimesh_collision()

# Batch a few hundred metres at a time so distant details can be culled.
func _put(f:Transform3D,p:Vector3,size:Vector3,key:String,shape:="box",rot:=Vector3.ZERO):
	var id := "%s/%s/%d" % [shape,key,_section]
	if not _batches.has(id): _batches[id]=[]
	_batches[id].append(f*Transform3D(Basis.from_euler(rot).scaled_local(size),p))

func _mesh(shape:String) -> Mesh:
	if _geometry.has(shape): return _geometry[shape]
	var m:Mesh
	match shape:
		"baffle":
			m=_turned([Vector2(.48,-.5),Vector2(.5,-.48),Vector2(.5,.48),Vector2(.48,.5),Vector2(.43,.5),Vector2(.43,-.5),Vector2(.48,-.5)])
		"capsule":
			m=_turned([Vector2(0,-.5),Vector2(.28,-.5),Vector2(.43,-.46),Vector2(.49,-.4),Vector2(.5,-.36),Vector2(.5,.36),Vector2(.49,.4),Vector2(.43,.46),Vector2(.28,.5),Vector2(0,.5)])
		"nozzle":
			m=_turned([Vector2(.46,-.5),Vector2(.5,-.5),Vector2(.46,-.38),Vector2(.28,-.1),Vector2(.18,.2),Vector2(.2,.5),Vector2(.14,.5),Vector2(.14,.19),Vector2(.24,-.12),Vector2(.42,-.38),Vector2(.46,-.5)])
		"dish":
			m=_turned([Vector2(0,-.5),Vector2(.2,-.38),Vector2(.35,-.1),Vector2(.5,.4),Vector2(.5,.5),Vector2(.35,0),Vector2(.2,-.28),Vector2(0,-.4)])
		"ball":
			var sphere := SphereMesh.new()
			sphere.radial_segments=32
			sphere.rings=16
			m=sphere
		"tube","cone","bell":
			var tube := CylinderMesh.new()
			tube.height=1.
			tube.top_radius={"tube":.5,"cone":.02,"bell":.28}[shape]
			tube.bottom_radius=.5
			tube.radial_segments=32
			tube.rings=0
			m=tube
		_: m=_block()
	_geometry[shape]=m
	return m

# A unit box whose faces are joined by zero-width strips: orbit_hull.gdshader opens them into a
# chamfer of the same width in metres at any instance scale.
func _block() -> Mesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var face:=func(corners:Array):
		var middle:=Vector3.ZERO
		for c in corners: middle+=c[0]+c[1]
		if (corners[1][0]+corners[1][1]*.1-corners[0][0]-corners[0][1]*.1).cross(corners[2][0]+corners[2][1]*.1-corners[0][0]-corners[0][1]*.1).dot(middle)>0.: corners.reverse()
		for i in range(1,corners.size()-1):
			for c in [corners[0],corners[i],corners[i+1]]:
				var n:Vector3=c[1]
				var p:Vector3=c[0]
				st.set_normal(n)
				st.set_uv(Vector2(p.z if absf(n.x)>.5 else p.x,p.z if absf(n.y)>.5 else p.y)+Vector2(.5,.5))
				st.set_uv2(Vector2.ONE)
				st.add_vertex(p)
	for a in 3:
		var u:=Vector3.ZERO
		var v:=Vector3.ZERO
		var w:=Vector3.ZERO
		u[a]=1.
		v[(a+1)%3]=1.
		w[(a+2)%3]=1.
		for i in [-1,1]:
			face.call([[(u*i-v-w)*.5,u*i],[(u*i+v-w)*.5,u*i],[(u*i+v+w)*.5,u*i],[(u*i-v+w)*.5,u*i]])
			for j in [-1,1]: face.call([[(u*i+v*j-w)*.5,u*i],[(u*i+v*j+w)*.5,u*i],[(u*i+v*j+w)*.5,v*j],[(u*i+v*j-w)*.5,v*j]])
	for x in [-1,1]:
		for y in [-1,1]:
			for z in [-1,1]:
				var p:=Vector3(x,y,z)*.5
				face.call([[p,Vector3(x,0,0)],[p,Vector3(0,y,0)],[p,Vector3(0,0,z)]])
	st.generate_tangents()
	return st.commit()

func _flush(parent:Node3D):
	for id in _batches:
		var parts = id.split("/")
		var batch := MultiMesh.new()
		batch.transform_format=MultiMesh.TRANSFORM_3D
		batch.mesh=_mesh(parts[0])
		var items:Array = _batches[id]
		batch.instance_count=items.size()
		for i in items.size(): batch.set_instance_transform(i,items[i])
		var node := MultiMeshInstance3D.new()
		node.multimesh=batch
		node.material_override=mats[parts[1]]
		if int(parts[2])>=9: node.layers=1<<6
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if parts[1] in ["metal","carbon","porcelain","foil","cell"] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if parent==self and parts[1] not in ["sea","ridge"]:
			node.visibility_range_end=1500.
			_minor.append(node)
		parent.add_child(node)
	_batches.clear()

func _ring(f:Transform3D,r:float,depth:float,width:float,key:String,count:=32,fill:=1.):
	for i in count:
		var theta := TAU*i/count
		var g := f.rotated_local(Vector3.BACK,theta)
		_put(g,Vector3.UP*r,Vector3(2.*r*tan(PI/count)*fill,width,depth),key)

func _spaceport():
	_put(Transform3D.IDENTITY,Vector3(0,-3,-500),Vector3(5000,4,5500),"sea")
	# Layered ridgeline behind the launch platforms.
	var noise := FastNoiseLite.new()
	noise.seed=1961
	noise.frequency=.0042
	# Gullies and arêtes over the broad massif: 16 m facets, below the size of its shadows.
	var crags := FastNoiseLite.new()
	crags.seed=62
	crags.frequency=.0052
	crags.fractal_type=FastNoiseLite.FRACTAL_RIDGED
	crags.fractal_octaves=5
	var terrain := SurfaceTool.new()
	terrain.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1,1]:
		var first:int = 0 if side<0 else 238*78
		for i in 238:
			for j in 78:
				var x:=320.+16.*j
				var z:=-2600.+16.*i
				var ramp:=smoothstep(320.,1060.,x)
				var h:=ramp*(258.+noise.get_noise_2d(x*side,z)*335.)+ramp*(.3+.7*ramp)*crags.get_noise_2d(x*side,z)*105.
				terrain.add_vertex(Vector3(x*side,h-16.,z))
				if i==237 or j==77: continue
				var a:=first+i*78+j
				var quad:=[a,a+1,a+78,a+1,a+79,a+78]
				if side<0: quad.reverse()
				for k in quad: terrain.add_index(k)
	terrain.generate_normals()
	var range_mesh:=MeshInstance3D.new()
	range_mesh.mesh=terrain.commit()
	mats.ridge.cull_mode=BaseMaterial3D.CULL_DISABLED
	mats.ridge.albedo_color=Color(.62,.55,.5)
	mats.ridge.metallic=0.
	mats.ridge.roughness=.95
	mats.ridge.albedo_texture=load("res://surfaces/nature/rock_albedo.png")
	mats.ridge.normal_enabled=true
	mats.ridge.normal_texture=load("res://surfaces/nature/rock_normal.png")
	mats.ridge.uv1_triplanar=true
	mats.ridge.uv1_world_triplanar=true
	mats.ridge.uv1_scale=Vector3.ONE*.011
	range_mesh.material_override=mats.ridge
	range_mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(range_mesh)
	for s in range(-120,1850,80):
		_section = floori(s/500.)
		_put(track.frame(s),Vector3(0,-31,0),Vector3(9,60,6),"metal")
	_launch_complex()
	var walls:=[]
	for i in 24: walls.append([])
	for s in range(-160,3200,8):
		_section = floori(s/500.)
		var f:Transform3D = track.frame(s+4)
		for side in [-1,1]:
			var out:=f.translated_local(Vector3(11.7*side,0,0)).rotated_local(Vector3.UP,PI*.5*(1-side))
			walls[(s+160)/320*2+int(s<1700)].append(out)
			if s<1700 and s%48==0: _part("Lamp",out.translated_local(Vector3(.3,.3,0)),900.).layers=1
		if s>=1700 and s%24==0 and (s<2450 or s%72==0):
			var barrel:=f.translated_local(Vector3.UP*6.)
			_ring(barrel,16.,5.,2.3,"metal",24)
			_ring(barrel,14.75,1.,.36,"beam" if s<2800 else "fire",24,.92)
			_ring(barrel,18.,9.,2.,"carbon",12,.67)
			for j in 8:
				var rail:=barrel.rotated_local(Vector3.BACK,TAU*j/8.)
				_put(rail,Vector3.UP*17.,Vector3(2.5,1.9,25),"porcelain")
				_put(rail,Vector3.UP*15.95,Vector3(.45,.2,24),"white")
		elif s in [1000,1136,1360,1600]:
			_ring(f.translated_local(Vector3.UP*5.),15.,3.,1.8,"carbon")
			_ring(f.translated_local(Vector3.UP*5.),14.,.8,.35,"fire")
	for i in walls.size():
		if walls[i].is_empty(): continue
		var batch:=MultiMesh.new()
		batch.transform_format=MultiMesh.TRANSFORM_3D
		batch.mesh=ship.Barrier
		batch.instance_count=walls[i].size()
		for j in walls[i].size(): batch.set_instance_transform(j,walls[i][j])
		var node:=MultiMeshInstance3D.new()
		node.multimesh=batch
		node.set_instance_shader_parameter("amber",float(i%2))
		node.visibility_range_end=1500.
		add_child(node)

# The working launch complex from tools/orbit_kit.py: quays along both sides of the raised road carrying the
# assembly halls, tank farms, control blocks and pads. Rows are s, side, metres from the centreline, object, yaw.
const COMPLEX=[[150,1,150,"Hall",0.],[60,-1,92,"TankFarm",-PI*.5],[210,-1,88,"Control",0.],[400,-1,118,"LaunchTower",0.],[400,-1,118,"Rocket",0.],
	[360,1,92,"TankFarm",-PI*.5],[520,1,138,"Crawler",0.],[590,-1,92,"TankFarm",-PI*.5],[PAD_S,1,112,"LaunchTower",0.],[930,-1,155,"Hall",0.],[960,1,88,"Control",0.],
	[1130,1,92,"TankFarm",-PI*.5],[1240,-1,112,"LaunchTower",0.],[1240,-1,112,"Rocket",0.],[1330,1,130,"Crawler",PI*.5],[1420,-1,92,"TankFarm",-PI*.5],
	[1500,1,120,"LaunchTower",0.],[1500,1,120,"Rocket",0.],[1660,-1,150,"Hall",0.],[1700,1,92,"TankFarm",-PI*.5]]
const PAD_S=740
const QUAY_Y=6.
var _launch: Node3D
var _trail: MultiMesh
var _vents: MultiMesh
var _trucks: Array[Node3D] = []
var _clock:=0.

# A level frame on the quay, x pointing away from the road.
func _quay(s:float,side:int,d:float,yaw:=0.) -> Transform3D:
	var f:Transform3D=track.frame(s)
	var out:=Vector3(f.basis.x.x,0,f.basis.x.z).normalized()*side
	var o:=f.origin+out*d
	return Transform3D(Basis(out,Vector3.UP,out.cross(Vector3.UP))*Basis(Vector3.UP,yaw),Vector3(o.x,QUAY_Y,o.z))

func _launch_complex():
	var kit:={}
	var paint:=ShaderMaterial.new()
	paint.shader=preload("res://moon_crop.gdshader")
	paint.set_shader_parameter("stone",load("res://surfaces/concrete.png"))
	var root=load("res://orbit/orbit_kit.glb").instantiate()
	for item in root.find_children("*","MeshInstance3D",true,false):
		for i in item.mesh.get_surface_count(): item.mesh.surface_set_material(i,paint)
		kit[str(item.name)]=item.mesh
	root.free()
	kit.Hall=ship.Hall
	for row in COMPLEX:
		var up:=12. if row[3]=="Rocket" else 0.
		_kit_node(kit[row[3]],_quay(row[0],row[1],row[2],row[4]).translated_local(Vector3.UP*up),2000.)
	var n:=0
	for s in range(-150,1900,100):
		for side in [-1,1]:
			_kit_node(kit["Apron_A" if n%3 else "Apron_B"],_quay(s,side,40.,0.),1500.)
			n+=1
	for i in 10: _trucks.append(_kit_node(kit.Truck,Transform3D.IDENTITY,700.))
	_launch=_kit_node(kit.Rocket,Transform3D.IDENTITY,2600.)
	var flame:=MeshInstance3D.new()
	flame.mesh=_mesh("cone")
	flame.material_override=mats.fire.duplicate()
	flame.material_override.emission_energy_multiplier=14.
	flame.transform=Transform3D(Basis(Vector3.RIGHT,PI).scaled_local(Vector3(9,64,9)),Vector3(0,-30,0))
	flame.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_launch.add_child(flame)
	var glare:=OmniLight3D.new()
	glare.position=Vector3(0,-12,0)
	glare.light_color=Color(1.,.6,.3)
	glare.light_energy=30.
	glare.omni_range=170.
	_launch.add_child(glare)
	# Exhaust: 12 billows across the pad, then 16 up the trail; and steady boil-off from the other pads and farms.
	_trail=_steam(28,Vector2(95,80),false,1.9,.25)
	var vents:=[]
	for row in COMPLEX:
		if row[3] not in ["TankFarm","LaunchTower"]: continue
		var at:=_quay(row[0],row[1],row[2],row[4])
		vents.append(at*(Vector3(43,55,12) if row[3]=="TankFarm" else Vector3(-6,14,14)))
		vents.append(at*(Vector3(-8,30,10) if row[3]=="TankFarm" else Vector3(7,86,0)))
	_vents=_steam(vents.size(),Vector2(26,46),true,2.4,.35)
	for i in vents.size():
		_vents.set_instance_transform(i,Transform3D(Basis.IDENTITY,vents[i]))
		_vents.set_instance_color(i,Color(1.,.95,.92,.5))

func _kit_node(m:Mesh,t:Transform3D,reach:float) -> MeshInstance3D:
	var node:=MeshInstance3D.new()
	node.mesh=m
	node.transform=t
	node.visibility_range_end=reach
	add_child(node)
	return node

func _steam(count:int,size:Vector2,column:bool,scale_:float,rise:float) -> MultiMesh:
	var m:=ShaderMaterial.new()
	m.shader=preload("res://hekla_steam.gdshader")
	for p in [["billboard",true],["column",column],["scale",scale_],["rise",rise]]: m.set_shader_parameter(p[0],p[1])
	var q:=QuadMesh.new()
	q.size=size
	if column: q.center_offset=Vector3(0,size.y*.5,0)
	q.material=m
	var batch:=MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.use_colors=true
	batch.mesh=q
	batch.instance_count=count
	var node:=MultiMeshInstance3D.new()
	node.multimesh=batch
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb=AABB(Vector3(-900,-20,-2300),Vector3(1800,1500,2800))
	add_child(node)
	return batch

# A heavy lifter climbs beside the road out of the muzzle: its boosters fall away as the car leaves the barrel,
# then it pulls ahead into orbit. Driven by race distance alone, like the launch below.
var _riser: Node3D
var _straps: Array[Node3D] = []
var _plumes: Array[MeshInstance3D] = []

func _companion(grain:Texture2D):
	_riser=_part("Riser",Transform3D.IDENTITY,2200.)
	for side in [-1,1]: _straps.append(_part("Strap",Transform3D.IDENTITY,2200.))
	for spec in [[0.,150.,330.,_riser],[1.,7.,95.,_riser],[1.,4.,60.,_straps[0]],[1.,4.,60.,_straps[1]]]:
		var profile:=[]
		for i in 17:
			var v:=i/16.
			profile.append(Vector2(lerpf(.05,.5,pow(v,.55)) if spec[0]==0. else .5*sin(PI*pow(v,.6)*.96+.1),v-.5))
		var air:=ShaderMaterial.new()
		air.shader=preload("res://orbit_plume.gdshader")
		air.set_shader_parameter("grain",grain)
		air.set_shader_parameter("core",spec[0])
		var cone:=MeshInstance3D.new()
		cone.mesh=_turned(profile)
		cone.material_override=air
		cone.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cone.transform=Transform3D(Basis.from_scale(Vector3(spec[1],-spec[2],spec[1])),Vector3(0,-spec[2]*.5,0))
		spec[3].add_child(cone)
		_plumes.append(cone)

func _companion_tick(s:float):
	_riser.visible=s>2350. and s<4700.
	for strap in _straps: strap.visible=_riser.visible
	if not _riser.visible: return
	var away:=smoothstep(3500.,4700.,s)
	var road:Transform3D=track.frame(3200.)
	var climb:=(-road.basis.z).lerp(Vector3(0,.5,-.86),.5*smoothstep(3200.,4300.,s)).normalized()
	var at:Vector3=road.origin+road.basis.x*(-88.-190.*away)-road.basis.z*(235.+(s-3200.)*1.02+420.*away*away)+road.basis.y*(34.+90.*away)
	var across:=(Vector3.RIGHT-climb*climb.x).normalized()
	_riser.transform=Transform3D(Basis(across,climb,across.cross(climb)),at)
	# Separation: thrown clear sideways, falling behind and turning end over end.
	var t:=maxf(0.,s-3260.)/100.
	for i in 2:
		var side:=1. if i else -1.
		var pose:=_riser.transform.translated_local(Vector3(side*(9.4+16.*t+3.*t*t),-(5.*t+13.*t*t),0)).rotated_local(Vector3.UP,-side*PI*.5)
		_straps[i].transform=pose.translated_local(Vector3.UP*28.).rotated_local(Vector3.RIGHT,-.34*t*t-.1*t).translated_local(Vector3.UP*-28.)
		_plumes[2+i].set_instance_shader_parameter("burn",1.-smoothstep(3170.,3260.,s))
	_plumes[0].set_instance_shader_parameter("burn",smoothstep(2500.,3150.,s)*(1.-.7*away))

# The launch follows race distance, so a restart or replay shows the same climb: ignition as the pad comes
# into view, and the vehicle already high overhead when the road passes it.
func _launch_tick(s:float,dt:float):
	var live:=s<2300.
	_launch.visible=live
	var smoke:=-1 if live and get_parent().race.controls.options.get("Particles",1)>0 else 0
	_trail.visible_instance_count=smoke
	_vents.visible_instance_count=smoke
	if not live: return
	_clock+=dt
	var pad:=_quay(PAD_S,1,112.).translated_local(Vector3.UP*12.)
	var k:=maxf(0.,(s-330.)/520.)
	var h:=620.*k*k*(.35+.65*minf(k,1.6))
	_launch.transform=pad.translated_local(Vector3.UP*h)
	var burn:=smoothstep(240.,300.,s)
	for child in _launch.get_children(): child.visible=burn>0.
	for i in 28:
		var spread:=burn*(1.+.9*smoothstep(300.,900.,s))
		var p:=Vector3.UP*(4.+5.*(i%3))+Vector3(sin(i*2.4),0,cos(i*2.4))*(12.+i*4.)*spread
		var size:=.4+.5*spread
		var a:=.85*burn
		if i>=12:
			var y:=h*(i-11.)/17.
			p=Vector3(sin(i*1.7)*6.,y,cos(i*2.3)*6.)
			size=.34+.3*spread*(1.-(i-12.)/20.)
			a*=smoothstep(20.,90.,h)*.8
		_trail.set_instance_transform(i,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*maxf(size,.01)),pad*p))
		_trail.set_instance_color(i,Color(1.,.92,.86,a))
	for i in _trucks.size():
		var side:=1 if i%2 else -1
		var at:=fposmod(i*211.+_clock*(9.+i%4)*(1. if i%3 else -1.),1900.)-60.
		_trucks[i].transform=_quay(at,side,52. if i%3 else 49.2,PI if (i%3>0)==(side<0) else 0.)

func _corridor():
	for relay in track.RELAYS:
		_section=floori(relay[0]/500.)
		var hoop:Transform3D=track.frame(relay[0]).translated_local(Vector3(relay[1],7.45,0))
		_ring(hoop,4.15,.32,.20,"fire",24,.9)
		_ring(hoop,4.55,.24,.12,"white",12,.48)
	for s in range(3200,13400,40):
		if track.airborne(s): continue
		_section=floori(s/500.)
		var f:Transform3D=track.frame(s)
		for side in [-1,1]:
			_part("Beacon",f.translated_local(Vector3(side*12.,-.5,0)).rotated_local(Vector3.UP,PI*.5*(1-side)),900.)
		if s%320==0 and s>=4160:
			for j in 4:
				_part("Hoop",f.translated_local(Vector3.UP*3.).rotated_local(Vector3.BACK,j*PI*.5)).set_instance_shader_parameter("amber",float(s>=13000))
	for s in [3200,11600,13000]:
		var gate:Transform3D=track.frame(s).translated_local(Vector3.UP*4)
		for j in 24: _part("Collar",gate.rotated_local(Vector3.BACK,TAU*j/24.),2200.)

# Two wheels of pressurised modules turn against each other on bearings round the last gate. Pylons from the
# gate hold the far bearing; the docking corridor itself stays fixed.
func _terminal():
	var gate:Transform3D=track.frame(13000).translated_local(Vector3(0,4,0))
	for j in 6:
		var foot:=gate.rotated_local(Vector3.BACK,TAU*(j+.5)/6.)
		var a:=Vector3(0,27.4,-3.)
		var b:=Vector3(0,72.2,-43.)
		var y:=(b-a).normalized()
		_part("Pylon",foot*Transform3D(Basis(Vector3.RIGHT,y,Vector3.RIGHT.cross(y)).scaled_local(Vector3(1.,a.distance_to(b)/62.,1.)),a),3000.)
	for index in 2:
		var rotor:=Node3D.new()
		add_child(rotor)
		_rotors.append(rotor)
		rotor.transform=gate.translated_local(Vector3(0,0,-index*43))
		var radius:=68. if index==0 else 133.
		var bays:=24 if index==0 else 40
		var races:=24 if index==0 else 48
		for j in races: _part("RaceB" if index else "RaceA",Transform3D(Basis(Vector3.BACK,TAU*j/races)),3000.,rotor)
		for j in bays:
			var bay:=Transform3D(Basis(Vector3.BACK,TAU*j/bays))
			_part("RimB" if index else "RimA",bay,3000.,rotor)
			_part("Hab",bay.translated_local(Vector3(0,radius,2.6)),3000.,rotor)
			if j%4==0:
				_part("MastB" if index else "MastA",bay,3000.,rotor)
				if index==1: _part("Wing",bay.translated_local(Vector3(0,143.6,2.6)),3000.,rotor)

# Radial profiles run from the lower lip up the axis. Diameters are
# normalised so _put can scale both the housings and smaller service ports.
func _turned(profile:Array) -> ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in profile.size()-1:
		var a:Vector2=profile[row]
		var b:Vector2=profile[row+1]
		var tangent:Vector2=(b-a).normalized()
		for i in 40:
			for corner in [0,2,1,2,3,1]:
				var u:float=(i+(corner%2))*.025
				var p:=a if corner<2 else b
				var radial:=Vector3(sin(TAU*u),0,cos(TAU*u))
				st.set_normal(radial*tangent.y-Vector3.UP*tangent.x)
				st.set_uv(Vector2(u,p.y+.5))
				st.add_vertex(radial*p.x+Vector3.UP*p.y)
	st.index()
	st.generate_tangents()
	return st.commit()

func _strut(f:Transform3D,a:Vector3,b:Vector3,r:float,key:="porcelain"):
	var axis:=b-a
	var up:=Vector3.UP if absf(axis.normalized().y)<.98 else Vector3.RIGHT
	var orientation:=Basis.looking_at(axis,up)
	_put(f*Transform3D(orientation,(a+b)*.5),Vector3.ZERO,Vector3(r,r,axis.length()),key)

func _panel(f:Transform3D,w:float,h:float):
	_put(f,Vector3.ZERO,Vector3(w,h,.27),"cell")
	for side in [-1,1]:
		_put(f,Vector3(side*w*.5,0,0),Vector3(.24,h+.34,.45),"foil")
		_put(f,Vector3(0,side*h*.5,0),Vector3(w,.22,.46),"foil")
	_put(f,Vector3.ZERO,Vector3(.29,h,.56),"metal")

func _dish(f:Transform3D,d:float):
	_put(f,Vector3.ZERO,Vector3(d,d*.25,d),"porcelain","dish")
	for j in 3:
		var arm:=f.rotated_local(Vector3.UP,j*TAU/3.)
		_strut(arm,Vector3(.43,.11,0)*d,Vector3.UP*.42*d,.017*d,"metal")
	_put(f,Vector3.UP*.42*d,Vector3(.13,.14,.13)*d,"foil","tube")

func _lab(f:Transform3D,d:float,h:float):
	_put(f,Vector3.ZERO,Vector3(d,h,d),"porcelain","capsule")
	for side in [-1,1]:
		for t in [.21,.36]:
			_put(f,Vector3.UP*(side*h*t),Vector3(1.025*d,h*.034,1.025*d),"metal","tube")
		_put(f,Vector3.UP*(side*h*.49),Vector3(.68*d,.09*h,.68*d),"foil","tube")
		_put(f,Vector3.UP*(side*h*.54),Vector3(.51*d,.035*h,.51*d),"carbon","tube")
	for j in 6:
		var bay:=f.rotated_local(Vector3.UP,TAU*j/6.)
		_put(bay,Vector3.BACK*d*.494,Vector3(d*.23,h*.34,d*.04),"metal")
		_put(bay,Vector3.BACK*d*.519,Vector3(d*.18,h*.29,d*.025),"porcelain")

func _station():
	_section=18
	var f:Transform3D=track.frame(9160).translated_local(Vector3(0,59,0))
	f=f.rotated_local(Vector3.BACK,.23).rotated_local(Vector3.UP,-.29).rotated_local(Vector3.RIGHT,.31)
	# Open box truss. A clear gap between the chords reads at race distance.
	for side in [-1,1]:
		for z in [-3,3]:
			_put(f,Vector3(0,side*3,z),Vector3(208,.52,.52),"porcelain")
		for x in range(-104,104,8):
			var y:=3 if x%16==0 else -3
			_strut(f,Vector3(x,y,3*side),Vector3(x+8,-y,3*side),.45)
			_strut(f,Vector3(x,3*side,3),Vector3(x+8,3*side,-3),.35,"metal")
	_put(f,Vector3.ZERO,Vector3(204,1.2,1.2),"carbon")
	# Central docking hub joins the laboratories across the truss.
	_put(f,Vector3.ZERO,Vector3(7.4,13,7.4),"metal","capsule")
	_put(f,Vector3.ZERO,Vector3(8,6,8),"foil","tube")
	_put(f,Vector3.BACK*4.,Vector3(6,6,6),"porcelain","capsule",Vector3(PI*.5,0,0))
	_put(f,Vector3.BACK*7.,Vector3(3.7,.65,3.7),"carbon","tube",Vector3(PI*.5,0,0))
	# Intersecting pressurised nodes and a docked service craft.
	for pos in [Vector3(0,14,0),Vector3(0,-14,0),Vector3(0,-32,0)]:
		_lab(f.translated_local(pos),9.,18.)
	for side in [-1,1]:
		var pod:=f.translated_local(Vector3(12*side,-12,0)).rotated_local(Vector3.BACK,PI*.5)
		_lab(pod,7.,17.)
		_strut(f,Vector3(18*side,-12,0),Vector3(24*side,-3,0),.7)
		_dish(f.translated_local(Vector3(side*13,6,0)).rotated_local(Vector3.RIGHT,1.03),9.)
		for j in 7:
			_put(f,Vector3(27*side,7+j*3,1),Vector3(10,2.6,.49),"porcelain")
		_put(f,Vector3(27*side,14,1),Vector3(.55,28,.88),"metal")
		# Articulated wings, one missing blanket and a twisted outboard spar.
		for x in [43,61,83,101]:
			var pivot:=f.translated_local(Vector3(side*x,0,0))
			_put(pivot,Vector3.ZERO,Vector3(5,9,5),"metal","capsule")
			var arm:=pivot.rotated_local(Vector3.UP,side*(.28 if x<80 else .66))
			if side<0 and x==101: arm=arm.rotated_local(Vector3.BACK,-.37)
			_put(arm,Vector3.ZERO,Vector3(.82,75,.82),"foil")
			for y in [-21,21]:
				if side<0 and x==83 and y<0: continue
				_panel(arm.translated_local(Vector3.UP*y),14.8,32.)
	var craft:=f.translated_local(Vector3(0,-14,12)).rotated_local(Vector3.RIGHT,PI*.5)
	_lab(craft,6.,16.)
	for side in [-1,1]:
		_panel(craft.translated_local(Vector3(10*side,0,0)),15.,5.)
	# Bent manipulator and inspection lights on the shaded side.
	var joints:=[Vector3(-7,1,4),Vector3(-23,17,11),Vector3(-37,8,13),Vector3(-39,4,17)]
	for j in joints.size()-1:
		_strut(f,joints[j],joints[j+1],1.3)
		_put(f,joints[j],Vector3.ONE*2.5,"foil","ball")
	_put(f,joints.back(),Vector3.ONE*1.3,"white","ball")

func _solar_sail():
	_section=13
	var f:Transform3D=track.frame(6950).translated_local(Vector3(49,19,0)).rotated_local(Vector3.BACK,.34).rotated_local(Vector3.UP,-.43)
	var sheet:=SurfaceTool.new()
	sheet.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Billowing triangular membranes tensioned between four radial booms.
	for k in 4:
		var arm:=f.rotated_local(Vector3.BACK,k*PI/2.)
		_strut(arm,Vector3.ZERO,Vector3.RIGHT*32,.28,"porcelain")
		_put(arm,Vector3.RIGHT*32,Vector3.ONE*.82,"white","ball")
		for i in 16:
			for j in 16:
				var tint:=Color("ffb546").darkened(.06*(i%2)+.08*(j%2))
				for corner in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.ZERO,Vector2.ONE,Vector2.DOWN]:
					var u:float=(i+corner.x)/16.
					var v:float=(j+corner.y)/16.
					var r:=2.+29.*u
					var z:=sin(PI*v)*(4.*sin(PI*u)+.24*sin(16.*PI*v)*u)
					sheet.set_color(tint)
					sheet.add_vertex(arm.basis*Vector3(.36+r*v,.36+r*(1.-v),z))
	sheet.generate_normals()
	var gold:=StandardMaterial3D.new()
	gold.vertex_color_use_as_albedo=true
	gold.vertex_color_is_srgb=true
	gold.metallic=.48
	gold.roughness=.32
	gold.cull_mode=BaseMaterial3D.CULL_DISABLED
	var sail:=MeshInstance3D.new()
	sail.mesh=sheet.commit()
	sail.material_override=gold
	sail.position=f.origin
	sail.layers=1<<6
	sail.visibility_range_end=1250
	sail.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sail)
	_lab(f.rotated_local(Vector3.RIGHT,PI/2.),4.,5.)
	_dish(f.translated_local(Vector3.BACK*3),5.)

func _relics():
	_solar_sail()
	var rng := RandomNumberGenerator.new()
	rng.seed=1969
	# A museum-scale spherical beacon and four swept antennae.
	_section=10
	var f:Transform3D=track.frame(5050).translated_local(Vector3(28,14,0))
	_put(f,Vector3.ZERO,Vector3.ONE*12,"metal","ball")
	_put(f,Vector3.ZERO,Vector3(12.2,.42,12.2),"foil","tube")
	for j in 24:
		var band:=f.rotated_local(Vector3.UP,TAU*j/24.)
		_put(band,Vector3.BACK*6.1,Vector3(.16,.25,.13),"carbon")
	f=f.rotated_local(Vector3.BACK,.9)
	for j in 4:
		var stem:=f.rotated_local(Vector3.UP,j*PI*.5).rotated_local(Vector3.BACK,.36)
		_put(stem,Vector3(3,-5,0),Vector3(1.1,2.6,1.1),"foil","capsule")
		_put(stem,Vector3(3,-19,0),Vector3(.32,35,.32),"porcelain","tube")
	# Jettisoned boosters, open engine bells and torn interstage rings.
	for s in [5530,5820,6200,6510,10800,12100]:
		_section=floori(s/500.)
		f=track.frame(s).translated_local(Vector3(42 if s%3 else -44,rng.randf_range(-19,24),0))
		f=f.rotated_local(Vector3.FORWARD,rng.randf_range(-.84,.84)).rotated_local(Vector3.RIGHT,-.57 if s in [5820,6200,10800] else .52)
		_put(f,Vector3.ZERO,Vector3(13,42,13),"porcelain","capsule")
		for y in [-19,9,18]: _put(f,Vector3.UP*y,Vector3(13.2,3,13.2),"carbon","tube")
		for j in 24:
			var rib:=f.rotated_local(Vector3.UP,TAU*j/24.)
			_put(rib,Vector3(0,13.2,6.49),Vector3(.24,7.6,.26),"metal")
			if j%6==0:
				_put(rib,Vector3(0,-4,6.51),Vector3(.68,27,.3),"foil")
		for y in [-17.,-15.,-12.,8.,10.]:
			_put(f,Vector3.UP*y,Vector3(13.32,.46,13.32),"metal","tube")
		_put(f,Vector3.DOWN*20.8,Vector3(12,1.6,12),"metal","tube")
		for j in 5:
			var bell:=f.rotated_local(Vector3.UP,TAU*j/5.)
			_put(bell,Vector3(4,-24,0),Vector3(4.6,6,4.6),"metal","nozzle")
			_put(bell,Vector3(4,-22,0),Vector3(1.6,.15,1.6),"carbon","tube")
		var skirt:=f.translated_local(Vector3.UP*27).rotated_local(Vector3.RIGHT,.32)
		_put(skirt,Vector3.ZERO,Vector3(13.5,3.,13.5),"metal","baffle")
		for side in [-1,1]: _put(skirt,Vector3.UP*side*1.5,Vector3(14.,.34,14.),"foil","baffle")
	# Foil-wrapped telescope with an open aperture door and twin arrays.
	_section=15
	f=track.frame(7460).translated_local(Vector3(-38,10,0)).rotated_local(Vector3.BACK,-.62).rotated_local(Vector3.RIGHT,.45)
	for part in [[-8,15,16,"metal"],[4,11,10,"porcelain"],[-16,16,2,"foil"],[9.1,10,.25,"carbon"]]:
		_put(f,Vector3.UP*part[0],Vector3(part[1],part[2],part[1]),part[3],"tube")
	_put(f,Vector3.UP*11.1,Vector3(11,4.3,11),"porcelain","baffle")
	_put(f,Vector3.UP*13.2,Vector3(11.6,.65,11.6),"metal","baffle")
	_put(f,Vector3.UP*10.95,Vector3(10.6,4.,10.6),"carbon","baffle")
	for j in 4:
		_put(f,Vector3.UP*(9.8+j*.86),Vector3(9.7,.18,9.7),"metal","baffle")
	var lid:=f.translated_local(Vector3(0,18.5,-6)).rotated_local(Vector3.RIGHT,1.42)
	_put(lid,Vector3.ZERO,Vector3(11,.55,11),"metal","tube")
	_put(lid,Vector3.UP*.33,Vector3(10.7,.32,10.7),"foil","baffle")
	for j in 6:
		_put(lid.rotated_local(Vector3.UP,TAU*j/6.),Vector3(0,.45,2.4),Vector3(.19,.24,4.7),"porcelain")
	_put(f,Vector3(0,13.5,-5.35),Vector3(4.4,1.3,1.55),"foil")
	for y in [-14.,-10.,-5.,-2.,3.,10.]:
		var radius:=15.25 if y<0 else 11.3
		_put(f,Vector3.UP*y,Vector3(radius,.44,radius),"foil" if y<0 else "metal","tube")
	for j in 10:
		var bay:=f.rotated_local(Vector3.UP,TAU*j/10.)
		_put(bay,Vector3(0,-8,7.5),Vector3(3.4,5.8,.65),"porcelain")
		_put(bay,Vector3(0,-8,7.9),Vector3(2.6,4.9,.18),"metal")
	for side in [-1,1]:
		_strut(f,Vector3(side*6,-9,0),Vector3(side*14,-11,1),.5,"metal")
		_dish(f.translated_local(Vector3(side*14,-11,1)).rotated_local(Vector3.RIGHT,1.08),5.)
		for y in [2,5,8]:
			_put(f,Vector3(side*5.51,y,0),Vector3(.45,2.1,.65),"foil")
	_put(f,Vector3.ZERO,Vector3(46,.6,.6),"foil")
	for side in [-1,1]: _panel(f.translated_local(Vector3(side*19.,0,0)),20.,10.)
	_station()
	for s in range(4600,12800,80):
		_section=floori(s/500.)
		var side := -1 if rng.randi()%2 else 1
		var relic:Transform3D=track.frame(s).translated_local(Vector3(side*rng.randf_range(32,128),rng.randf_range(-60,72),0))
		relic=relic.rotated_local(Vector3.BACK,rng.randf_range(-PI,PI)).rotated_local(Vector3.UP,rng.randf_range(-1.,1.))
		if s>=9600 and s<10700 and s%240==40:
			_lab(relic,7.,8.)
			for side_panel in [-1,1]:
				_put(relic,Vector3(0,2*side_panel,0),Vector3(7.6,.7,7.6),"foil","tube")
			_put(relic,Vector3.ZERO,Vector3(31,1,1),"metal")
			for k in [-1,1]: _panel(relic.translated_local(Vector3(12*k,0,0)),14.,7.)
			_dish(relic.translated_local(Vector3.UP*4.5).rotated_local(Vector3.RIGHT,.55),12.)
		else:
			for j in 8:
				var p:=Vector3(rng.randf_range(-8,8),rng.randf_range(-9,9),rng.randf_range(-10,10))
				var size:=Vector3(rng.randf_range(.5,4),.15,rng.randf_range(.4,3))
				# Fragments of blankets, broken spars and hollow collars.
				if j==0:
					_put(relic,p,Vector3(2,.58,2),"metal","baffle",p)
				elif j%3==1:
					_put(relic,p,Vector3(.14,.16,size.x*1.7),"porcelain","box",p)
				else:
					_put(relic,p,size*.67,"metal" if j%2 else "foil","box",p)

func atmosphere(game,s:float):
	if DisplayServer.get_name()=="headless": return
	var k:=smoothstep(1830.,4480.,s)
	var env:Environment=game.env
	env.fog_enabled=k<1.
	env.fog_density=.0008*(1.-k)+.0035*exp(-pow((s-2690.)/210.,2.))
	env.fog_light_color=Color("c79a8c")
	# The haze is only at the ground: left on the sky it turned space brown.
	env.fog_sky_affect=.35*(1.-smoothstep(1830.,2900.,s))
	var release:=exp(-pow((s-3200.)/62.,2.)) if not game.race.controls.options.get("Reduced motion",0) else 0.
	env.tonemap_exposure=.96+.64*release
	env.ambient_light_energy=.72-k*.31
	game.sun.light_energy=2.3
	if _dawn!=k:
		_dawn=k
		_sky.set_shader_parameter("ascent",k)
	_sky.set_shader_parameter("longitude",-.132+maxf(0.,s-3200.)*.000044+.097*smoothstep(5200.,8100.,s))
	_sky.set_shader_parameter("tilt",.33*sin(s*.00124))
	_sky.set_shader_parameter("eclipse",smoothstep(9100.,10700.,s)*(1.-smoothstep(11700.,12900.,s)))
	_lane.set_shader_parameter("line_hint",float(game.race.controls.options.get("Racing line",0)))

func _process(_dt):
	var race=get_parent().race
	if not race or not is_instance_valid(race.player): return
	_launch_tick(race.distance,_dt)
	_companion_tick(race.distance)
	# Drive from race distance so a restart or replay restores the same view.
	for index in _rotors.size():
		var rotor:=_rotors[index]
		rotor.visible=race.distance>11000.
		if rotor.visible:
			var angle:float=(race.distance-13000.)*(.00064 if index==0 else -.00029)
			rotor.basis=track.frame(13000).basis*Basis(Vector3.BACK,angle)
