extends Node3D
## THE DROWNED COAST. A sea-wall highway above a storm ocean, a plunge through a
## pressure curtain into seabed glass tubes (kelp, glow reef, the drowned old-world
## city, the abyssal trench), a launch shaft up the water column and a breach jump
## out of the sea onto the sunlit floating arcology of Halcyon.
## Stands in for city.gd under the node name "City" with the same interface as
## moon.gd: track, mats, models, road_material, glass_deck, set_tier(),
## configure_bounce(), mist(), atmosphere(), zone() and SHOTS.
## Every object comes from ocean/ocean_kit.glb by name; a missing one is a box.
const SHOTS=[60,400,900,1500,1960,2040,2200,2900,3400,3560,3590,3610,3690,3700,3735,4100,4480,4580,4600,4680,5100,5600,5640,6100,6700,7100,7500,7900,8400,8800,9200,9500,9700,9880,9930,9990,10100,10300,10380,10420,10500,10700,11000,11500,12000,12500,12900]
const ZONES=[[-400,"STORM WALL"],[1800,"TIDAL ARRAY"],[3450,"PRESSURE CURTAIN"],[3750,"KELP FOREST"],[5300,"GLOW REEF"],[6600,"DROWNED CITY"],[8250,"ABYSSAL TRENCH"],[9550,"LAUNCH SHAFT"],[10350,"HALCYON"]]
const KIT_RANGE={"Kelp_A":[260.,false],"Kelp_B":[260.,false],"Coral_Branch":[220.,false],"Coral_Fan":[220.,false],"Coral_Brain":[220.,false],"Coral_Table":[220.,false],"Coral_Tube":[220.,false],"Anemone":[160.,false],"ReefRock":[320.,false],"WaveBuoy":[900.,false],"WallLamp":[600.,false],"TubeSaddle":[400.,false],"Tube":[600.,false],"LiftRing":[900.,false],"VentChimney":[400.,false],"Fish":[200.,false]}
const CELL=192.
const DEEP_START=3450.
const DEEP_END=10420.

var track
var mats={}
var models={}
var road_material:ShaderMaterial
var glass_deck=ShaderMaterial.new()
var tier=1
var _noise=FastNoiseLite.new()
var _placed={}
var _fps=["",0,0]
var _time=0.
var _sea:MeshInstance3D
var _sea_mat:ShaderMaterial
var _sea_fog:Shader
var _sea_nofog:Shader
var _sky:ShaderMaterial
var _sky_state=Vector3(-1,-1,-1)
var _rain=[]
var _snow:CPUParticles3D
var _spray=[]
var _spray_t=0.
var _spray_i=0
var _rotors=[]
var _whales=[]
var _towers=[]
var _lamps=[]
var _schools=[]
# Halcyon traffic: [node, s0, lateral, speed m/s, height]; hydrofoils on the water, air taxis.
var _movers=[]
var _curtain_mat:ShaderMaterial
var _bolt:MeshInstance3D
var _bolt_mat:StandardMaterial3D
var _breach:CPUParticles3D
var _plunge:CPUParticles3D
var _breach_fx=[]
var _lens:ColorRect
var _lens_plain:Shader
var _lens_mip:Shader
var _lens_mat:ShaderMaterial
var _lens_w=-1.
var _caustic:Decal
var _caustic_vp:SubViewport
var _caustic_frames=[]
const CAUSTIC_FRAMES=16
var _spray_mats=[]
# Big wave strikes: a breaking sheet over the parapet every few seconds in the storm.
var _wave:MeshInstance3D
var _wave_mat:ShaderMaterial
var _wave_body:ShaderMaterial
var _lip_spray:CPUParticles3D
var _shaft_fx:=[]
var _wave_gap:=false
var _wave_t:=4.
var _wave_p:=-1.
var _wave_s:=0.
var _wave_hit:=false
var _strike_wet:=0.
var _wash:MeshInstance3D
var _wash_t:=1.
var _rays_mat:ShaderMaterial
var _overlay:=ShaderMaterial.new()
var _overlay_car:=ShaderMaterial.new()
var _overlaid:=false
var _overlay_nodes=[]
var _overlay_on:=false
const CAUSTIC_SIZE=96.
var _last_s=0.
var _flash=0.
var _thunder_ok:=true
var _thunder_t:=-9.

static func curve(points:Array,s:float)->float:
	if s<=points[0][0]: return points[0][1]
	for i in range(1,points.size()):
		if s<points[i][0]:
			return lerpf(points[i-1][1],points[i][1],smoothstep(points[i-1][0],points[i][0],s))
	return points[-1][1]

func zone(s:float)->String:
	var zone_name=ZONES[0][1]
	for z in ZONES:
		if s>=z[0]: zone_name=z[1]
	return zone_name

# ---- assets -----------------------------------------------------------------
func load_assets():
	var path="res://ocean/ocean_kit.glb"
	if ResourceLoader.exists(path):
		var root=load(path).instantiate()
		for item in root.find_children("*","MeshInstance3D",true,false):
			if not item.mesh: continue
			_adopt(item.mesh)
			_split(str(item.name),item.mesh)
		root.free()
		# Dark tubes: ceiling strips off, faint guide lines at the road edge.
		if models.has("Tube"):
			var tm:Mesh=models["Tube"].duplicate()
			var lines=ShaderMaterial.new(); lines.shader=load("res://tube_lines.gdshader")
			for i in tm.get_surface_count():
				var sm=tm.surface_get_material(i)
				if sm and sm.resource_name=="emit_cyan": tm.surface_set_material(i,lines)
			models["Tube"]=tm
	var kit=load("res://kits.glb").instantiate()
	var cabin={"carbon":_panel("262d39","carbon"),"alloy":_panel("8798a8","panel"),"dark":_panel("283344","cladding"),"ice":ShaderMaterial.new()}
	cabin.carbon.set_shader_parameter("carbon",true)
	cabin.ice.shader=load("res://inset.gdshader")
	cabin.ice.set_shader_parameter("tint",Color("46e3ff"))
	cabin.ice.set_shader_parameter("power",2.76)
	for key in ["Cabin","Yoke"]:
		var part=kit.get_node_or_null(key)
		if not part: continue
		var m=part.mesh.duplicate()
		for i in m.get_surface_count(): m.surface_set_material(i,cabin.get(m.surface_get_material(i).resource_name,cabin.dark))
		models[key]=m
	kit.free()

func _panel(hex,surface):
	var m=ShaderMaterial.new()
	m.shader=load("res://cladding_solid.gdshader")
	m.set_shader_parameter("metal_color",Color(hex))
	m.set_shader_parameter("micro",load("res://surfaces/"+surface+".png"))
	return m

# Glass goes into "<id>_glass" that casts no shadow, as on the moon.
func _split(id:String,m:Mesh):
	var solid=ArrayMesh.new()
	var glass=ArrayMesh.new()
	for i in m.get_surface_count():
		var mat=m.surface_get_material(i)
		var into=glass if mat and mat.resource_name.begins_with("glass_") else solid
		into.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,m.surface_get_arrays(i))
		into.surface_set_material(into.get_surface_count()-1,mat)
	models[id]=solid if solid.get_surface_count() else m
	if glass.get_surface_count() and solid.get_surface_count(): models[id+"_glass"]=glass

var _bio_cache={}
func _adopt(m:Mesh):
	for i in m.get_surface_count():
		var src=m.surface_get_material(i)
		if not src is BaseMaterial3D: continue
		var id:String=src.resource_name
		if id=="glass_tube":
			if not _bio_cache.has(id):
				var g=ShaderMaterial.new()
				g.shader=load("res://tube_glass.gdshader")
				_bio_cache[id]=g
			m.surface_set_material(i,_bio_cache[id])
			continue
		if id.begins_with("glass_"):
			src.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
			src.albedo_color.a=minf(src.albedo_color.a,.1 if id=="glass_tube" else .22)
			src.roughness=.04
			src.metallic_specular=.4
			src.cull_mode=BaseMaterial3D.CULL_DISABLED
		elif id.begins_with("emit_"):
			src.cull_mode=BaseMaterial3D.CULL_DISABLED
			src.emission_enabled=true
			if src.emission==Color.BLACK: src.emission=src.albedo_color
			src.emission_energy_multiplier=maxf(src.emission_energy_multiplier,5.)
		elif id.begins_with("bio_") or id.begins_with("kelp_"):
			# Living surfaces: pulsing glow, kelp sways with the current.
			if not _bio_cache.has(id):
				var b=ShaderMaterial.new()
				b.shader=load("res://bio.gdshader")
				b.set_shader_parameter("base",src.albedo_color)
				if src.albedo_texture:
					b.set_shader_parameter("tex",src.albedo_texture)
					b.set_shader_parameter("use_tex",true)
				var kelp=id.begins_with("kelp_")
				b.set_shader_parameter("sway",kelp)
				b.set_shader_parameter("cut",kelp)
				b.set_shader_parameter("glow",.35 if kelp else (6. if id=="bio_glow" else 1.6))
				if kelp: b.render_priority=0
				_bio_cache[id]=b
			m.surface_set_material(i,_bio_cache[id])
			continue
		if id=="ruin_facade": src.cull_mode=BaseMaterial3D.CULL_DISABLED
		if id.begins_with("leaf_") or id.begins_with("card_"):
			src.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			src.cull_mode=BaseMaterial3D.CULL_DISABLED

func mesh(id:String)->Mesh:
	if not models.has(id):
		var b=BoxMesh.new()
		b.size=Vector3(4,4,4)
		models[id]=b
	return models[id]

# ---- placement ----------------------------------------------------------------
func place(id:String,t:Transform3D):
	var key=id+"|"+str(floori(t.origin.x/CELL))+"|"+str(floori(t.origin.z/CELL))
	if not _placed.has(key): _placed[key]=[]
	_placed[key].append(t)

func upright(s:float,offset:=Vector3.ZERO)->Transform3D:
	var f:Transform3D=track.frame(s)
	var forward=(-f.basis.z*Vector3(1,0,1)).normalized()
	return Transform3D(Basis.looking_at(forward),f.origin).translated_local(offset)

func in_gap(s)->bool:
	for h in track.HOPS:
		if s>=h[0] and s<h[1]: return true
	return s>=track.GAP_START-30 and s<track.GAP_END

func deep(s:float)->bool:
	return s>=DEEP_START and s<DEEP_END

# Zone weights along the course.
func w_trench(s:float)->float: return smoothstep(8150.,8450.,s)*(1.-smoothstep(9500.,9700.,s))
func w_reef(s:float)->float: return smoothstep(5150.,5450.,s)*(1.-smoothstep(6450.,6750.,s))
func w_city(s:float)->float: return smoothstep(6450.,6750.,s)*(1.-smoothstep(8100.,8350.,s))
func w_kelp(s:float)->float: return smoothstep(3650.,3850.,s)*(1.-smoothstep(5200.,5500.,s))

# Seabed height at course distance s and d metres right of the centreline.
func floor_y(s:float)->float:
	return track._altitude(minf(s,9550.))-6.
func seabed(s:float,d:float)->float:
	var a=absf(d)
	var y=floor_y(s)
	var n=_noise.get_noise_2d(s*.6,d*.6)
	y+=(4.+22.*smoothstep(25.,220.,a))*n*(1.-.6*w_city(s))
	y-=1.5*smoothstep(14.,6.,a)
	var trench_weight=w_trench(s)
	y+=trench_weight*(150.*smoothstep(42.,120.,a)+30.*n*smoothstep(40.,90.,a))
	# The shaft rises from the trench floor through open water.
	return y

# ---- road ---------------------------------------------------------------------
func road():
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in range(-240,13600,4):
		if in_gap(s): continue
		var a=track.frame(s)
		var b=track.frame(s+4)
		for j in [0,2,1,2,3,1]:
			var t=a if j<2 else b
			var x=-11.4 if j%2==0 else 11.4
			st.set_uv(Vector2(x,s if j<2 else s+4))
			st.set_normal(t.basis.y)
			st.add_vertex(t*Vector3(x,0,0))
	st.generate_tangents()
	var n=MeshInstance3D.new()
	n.mesh=st.commit()
	n.layers=4
	road_material=ShaderMaterial.new()
	var shader=Shader.new()
	shader.code=load("res://road.gdshader").code.replace("edge_aa(7490.,s)*edge_aa(s,8460.)","0.")
	road_material.shader=shader
	road_material.set_shader_parameter("guide_light", Vector3(.04,.72,1.0))
	var noise=FastNoiseLite.new()
	noise.frequency=.085
	var tex=NoiseTexture2D.new()
	tex.noise=noise
	tex.seamless=true
	road_material.set_shader_parameter("grain",tex)
	road_material.set_shader_parameter("micro",load("res://surfaces/asphalt.png"))
	road_material.set_shader_parameter("storm_coast",1.)
	n.material_override=road_material
	_overlay.shader=load("res://caustic_overlay.gdshader")
	_overlay_nodes.append([n,_overlay])
	_overlay_car.shader=_overlay.shader
	_overlay_car.set_shader_parameter("ride",1.)
	_overlay_car.set_shader_parameter("tile",20.)

	add_child(n)
	var body=StaticBody3D.new()
	var shape=CollisionShape3D.new()
	shape.shape=n.mesh.create_trimesh_shape()
	body.add_child(shape)
	add_child(body)

# ---- kit placement (scanned by tools/clearance.gd) -----------------------------
func structures():
	var rng=RandomNumberGenerator.new()
	rng.seed=hash([track.course_seed,"ocean"])
	# Sea wall: the highway rides its crest until it dives at the curtain.
	var hop:Array=track.HOPS[0]
	for s in range(-240,int(track.OCEAN_CURTAIN)-30,12):
		if track.HOPS.any(func(h): return s+12>h[0] and s<h[1]): continue
		# Open stretches: the seaward glass gives way to posts and rails so the sea shows.
		place("SeaWallRail" if posmod(int(s/12.),9)<4 else "SeaWall",track.frame(s+6.))
		if s%48==0:
			for side in [-1,1]:
				place("WallLamp",track.frame(s).translated_local(Vector3(side*13.2,0,0)).rotated_local(Vector3.UP,0. if side>0 else PI))
	for h in track.flux_spans:
		place("WallBreach",track.frame(h[0]))
		place("WallBreach",track.frame(h[1]).rotated_local(Vector3.UP,PI))
	place("WallBreach",track.frame(hop[0]))
	place("WallBreach",track.frame(hop[1]).rotated_local(Vector3.UP,PI))
	# Tidal array and wave farm out in the storm.
	for i in 14:
		var s=300.+i*240.+rng.randf_range(-40,40)
		var d=(1 if i%2==0 else -1)*rng.randf_range(140,420)
		var t=upright(s,Vector3(d,0,0))
		t.origin.y=-2.
		place("TidalTurbine",t.rotated_local(Vector3.UP,rng.randf_range(-.3,.3)))
	for i in 160:
		var s=rng.randf_range(0,3500)
		var d=(1 if rng.randf()<.5 else -1)*rng.randf_range(40,600)
		var t=upright(s,Vector3(d,0,0))
		t.origin.y=-.6
		place("WaveBuoy",t.rotated_local(Vector3.UP,rng.randf()*TAU))
	# Pressure curtain gate where the road meets the sea.
	place("CurtainGate",track.frame(track.OCEAN_CURTAIN))
	# Glass tube from the curtain to the breach; saddles down to the seabed.
	for s in range(int(track.OCEAN_CURTAIN)+6,int(track.GAP_START)-12,12):
		var f=track.frame(s+6.)
		var ck:Array=track.OCEAN_CORKSCREW
		if s+12>ck[0]-12 and s<ck[1]+12:
			# Corkscrew: full-round glass so the road can roll; collars where it meets the arch.
			place("TubeRing",f)
			if s<=ck[0]-12 or s+12>=ck[1]+12: place("TubeCollar",track.frame(ck[0]-12. if s<ck[0] else ck[1]+12.))
			continue
		place("Tube",f)
		var k:=int((s-int(track.OCEAN_CURTAIN)-6)/12.)
		if s>=9550:
			if k%2==0: place("LiftRing",f)
		elif k%3==0:
			var top=upright(s)
			var g=seabed(s,0.)
			var y0=top.origin.y-1.2
			var length=y0-g+1.
			if length>1.5:
				place("TubeSaddle",Transform3D(top.basis.scaled(Vector3(1,length/10.,1)),Vector3(top.origin.x,g-.5,top.origin.z)))
	# The deep: kelp, reef, drowned city, trench vents.
	for s in range(3700,9550,4):
		var tries=3+int(4.*(w_kelp(s)+w_reef(s)))
		for k in tries:
			var d=rng.randf_range(16,180)*(1 if rng.randf()<.5 else -1)
			var ss=s+rng.randf_range(-3,3)
			var t=upright(ss,Vector3(d,0,0))
			t.origin.y=seabed(ss,d)-.3
			t=t.rotated_local(Vector3.UP,rng.randf()*TAU)
			var kelp=w_kelp(ss)
			var reef=w_reef(ss)
			var city=w_city(ss)
			var r=rng.randf()
			if r<kelp*.9:
				var sc=rng.randf_range(.8,1.6)
				place("Kelp_A" if rng.randf()<.5 else "Kelp_B",t.translated(upright(ss).basis.x*signf(d)*3.5).scaled_local(Vector3(sc,sc*rng.randf_range(.8,1.4),sc)))
			elif r<kelp*.9+reef*.95 or (r<.25 and kelp>.5):
				var pick=["Coral_Branch","Coral_Fan","Coral_Brain","Anemone","ReefRock","Coral_Table","Coral_Tube","Coral_Table"][rng.randi_range(0,7)]
				var sc2=rng.randf_range(1.4,3.6)
				# Big pieces step back from the tube by their own size.
				t.origin+=upright(ss).basis.x*signf(d)*sc2*3.5
				t.origin.y=seabed(ss,d+signf(d)*sc2*3.5)-.3
				place(pick,t.scaled_local(Vector3.ONE*sc2))
			elif r<.35 and city>.5:
				place("ReefRock",t.translated(upright(ss).basis.x*signf(d)*10.).scaled_local(Vector3.ONE*rng.randf_range(.5,1.4)))
				if rng.randf()<.3: place("Kelp_B",t.translated_local(Vector3(2,0,1)).scaled_local(Vector3.ONE*.7))
			elif r<.2 and kelp<.1 and reef<.1 and city<.1 and w_trench(ss)<.5:
				place("ReefRock",t.translated(upright(ss).basis.x*signf(d)*10.).scaled_local(Vector3.ONE*rng.randf_range(.5,1.4)))
	# Drowned old-world city: tilted towers half in the silt, a broken highway.
	for s in range(6650,8200,28):
		for side in [-1,1]:
			if rng.randf()<.1: continue
			var far=rng.randf()<.35
			var d=side*(rng.randf_range(190,330) if far else rng.randf_range(74,175))
			var t=upright(s+rng.randf_range(-14,14),Vector3(d,0,0))
			t.origin.y=seabed(s,d)-rng.randf_range(3,12)
			t=t.rotated_local(Vector3.UP,rng.randf()*TAU)
			# A third of them lean hard, as if the silt gave way under one corner.
			var lean=rng.randf_range(.12,.3) if rng.randf()<.33 else rng.randf_range(0.,.06)
			t=t.rotated_local(Vector3.RIGHT,lean*(1 if rng.randf()<.5 else -1)).rotated_local(Vector3.BACK,rng.randf_range(-.08,.08))
			var pick:String
			if far: pick=["Ruin_D","Ruin_E","Ruin_C","Ruin_D"][rng.randi_range(0,3)]
			else: pick=["Ruin_A","Ruin_B","Ruin_C","Ruin_E","Ruin_D"][rng.randi_range(0,4)]
			var sc=rng.randf_range(.7,.95) if pick=="Ruin_D" else rng.randf_range(1.,1.5)
			place(pick,t.scaled_local(Vector3.ONE*sc))
			if not far: _towers.append([s,t.origin+Vector3(0,30,0)])
	# The old coast highway: long spans, some dropped at one end into the silt.
	for k in 9:
		var s=6750.+k*170.
		var side=-1 if k%2==0 else 1
		var d=side*rng.randf_range(62,90)
		var t=upright(s,Vector3(d,0,0))
		t.origin.y=seabed(s,d)+rng.randf_range(-1.,2.)
		t=t.rotated_local(Vector3.UP,rng.randf_range(-.12,.12))
		if k%3==1: t=t.rotated_local(Vector3.RIGHT,.18)
		place("RuinHighway",t)
	# Hydrothermal vents in the trench.
	for i in 40:
		var s=rng.randf_range(8500,9500)
		var d=rng.randf_range(16,48)*(1 if rng.randf()<.5 else -1)
		var t=upright(s,Vector3(d,0,0))
		t.origin.y=seabed(s,d)-1.
		place("VentChimney",t.rotated_local(Vector3.UP,rng.randf()*TAU).scaled_local(Vector3.ONE*rng.randf_range(.7,1.6)))
	# Halcyon: ring road on pylons, terraces, spires and solar sails on calm water.
	for s in range(int(track.GAP_END)+20,13300,36):
		var top=upright(s)
		var h=top.origin.y+12.-2.2
		place("RingPylon",Transform3D(top.basis.scaled(Vector3(1,h/30.,1)),Vector3(top.origin.x,-12.,top.origin.z)))
	for s in range(int(track.GAP_END)+30,13300,12):
		place("RingRail",track.frame(s+6.))
	for i in 34:
		var s=rng.randf_range(10300,13400)
		var side=1 if i%2==0 else -1
		var d=side*rng.randf_range(90,560)
		var t=upright(s,Vector3(d,0,0))
		t.origin.y=0.
		t=t.rotated_local(Vector3.UP,rng.randf()*TAU)
		var pick=["Arcology_T","Arcology_T","Arcology_Spire","SolarSail","FloatGarden"][rng.randi_range(0,4)]
		place(pick,t.scaled_local(Vector3.ONE*rng.randf_range(.8,1.3)))
	# A dense near band so the city fills the view from the breach.
	for i in 44:
		var s=rng.randf_range(10500,12900)
		var side=1 if i%2==0 else -1
		var d=side*rng.randf_range(70,240)
		var t=upright(s,Vector3(d,0,0))
		t.origin.y=0.
		t=t.rotated_local(Vector3.UP,rng.randf()*TAU)
		var pick=["FloatGarden","FloatGarden","SolarSail","SolarSail","Arcology_T","Arcology_Spire"][rng.randi_range(0,5)]
		if pick.begins_with("Arcology"): t.origin+=upright(s).basis.x*signf(d)*60.
		place(pick,t.scaled_local(Vector3.ONE*rng.randf_range(.9,1.4)))
	for i in 5:
		var t=upright([10800.,10900.,11300.,12100.,12950.][i],Vector3([330.,-360.,-260.,280.,-270.][i],0,0))
		t.origin.y=0.
		place("Arcology_Crown",t)
	place("FinishArch",track.frame(13000.))

func _node(id:String,items:Array,range_end:float,shadow:bool)->MultiMeshInstance3D:
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=mesh(id)
	mm.instance_count=items.size()
	for i in items.size(): mm.set_instance_transform(i,items[i])
	var node=MultiMeshInstance3D.new()
	node.multimesh=mm
	node.gi_mode=GeometryInstance3D.GI_MODE_STATIC if shadow else GeometryInstance3D.GI_MODE_DISABLED
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end=range_end
	if RenderingServer.get_current_rendering_method()=="forward_plus":
		node.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		node.visibility_range_end_margin=minf(100.,range_end*.25)
	add_child(node)
	return node

func _assemble():
	var instances=0
	for key in _placed:
		var id:String=key.get_slice("|",0)
		var cfg=KIT_RANGE.get(id,[1600.,true])
		_node(id,_placed[key],cfg[0],cfg[1])
		if models.has(id+"_glass"): _node(id+"_glass",_placed[key],cfg[0],false)
		instances+=_placed[key].size()
	_placed.clear()
	print("Ocean instances ",instances)

# ---- seabed ribbon ------------------------------------------------------------
const LAT=[-260.,-190.,-140.,-105.,-80.,-62.,-48.,-38.,-30.,-22.,-15.,-9.,-4.,0.,4.,9.,15.,22.,30.,38.,48.,62.,80.,105.,140.,190.,260.]
func seabed_mesh():
	var mat=ShaderMaterial.new()
	mat.shader=load("res://seabed.gdshader")
	mats.seabed=mat
	var s0=int(DEEP_START)
	while s0<int(DEEP_END)+200:
		var st=SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rows=[]
		for s in range(s0,s0+264,8):
			var row=[]
			var f=upright(s)
			for d in LAT:
				var p=f*Vector3(d,0,0)
				p.y=seabed(s,d)
				row.append([p,Color(w_trench(s)*smoothstep(30.,60.,absf(d))+w_trench(s)*.6,w_reef(s),w_city(s))])
			rows.append(row)
		for j in rows.size()-1:
			for i in LAT.size()-1:
				var q=[rows[j][i],rows[j][i+1],rows[j+1][i+1],rows[j+1][i]]
				for k in [0,2,1,0,3,2]:
					st.set_color(q[k][1])
					st.add_vertex(q[k][0])
		st.generate_normals()
		var n=MeshInstance3D.new()
		n.mesh=st.commit()
		n.material_override=mat
		n.gi_mode=GeometryInstance3D.GI_MODE_STATIC
		n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(n)
		s0+=256

# ---- sea, curtain, life ---------------------------------------------------------
func sea():
	_sea_mat=ShaderMaterial.new()
	_sea_mat.shader=load("res://ocean_sea.gdshader")
	# Seen from below, the surface does its own distance fade to deep teal (no pale scene fog).
	_sea_fog=_sea_mat.shader
	_sea_nofog=Shader.new()
	_sea_nofog.code=_sea_fog.code.replace("render_mode cull_disabled;","render_mode cull_disabled,fog_disabled;")
	# The tube dives under the surface past the curtain: cut the sea out over it (straight there).
	var a=track.frame(track.OCEAN_CURTAIN-2.).origin
	var b=track.frame(track.OCEAN_CURTAIN+50.).origin
	_sea_mat.set_shader_parameter("cut_a",Vector2(a.x,a.z))
	_sea_mat.set_shader_parameter("cut_b",Vector2(b.x,b.z))
	var p=PlaneMesh.new()
	p.size=Vector2(1800,1800)
	p.subdivide_width=220
	p.subdivide_depth=220
	_sea=MeshInstance3D.new()
	_sea.mesh=p
	_sea.material_override=_sea_mat
	_sea.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sea.extra_cull_margin=40.
	add_child(_sea)
	# Far ring: flat sea to the horizon round the swell patch.
	var far=PlaneMesh.new()
	far.size=Vector2(9000,9000)
	var fm=MeshInstance3D.new()
	fm.mesh=far
	fm.material_override=_sea_mat
	fm.position.y=-1.5
	fm.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sea.add_child(fm)

func curtain():
	var f=track.frame(track.OCEAN_CURTAIN)
	_curtain_mat=ShaderMaterial.new()
	_curtain_mat.shader=load("res://curtain.gdshader")
	var q=QuadMesh.new()
	q.size=Vector2(120,70)
	var n=MeshInstance3D.new()
	n.mesh=q
	n.material_override=_curtain_mat
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var up=upright(track.OCEAN_CURTAIN)
	n.transform=Transform3D(up.basis,Vector3(f.origin.x,24.,f.origin.z))
	add_child(n)
	_curtain_mat.set_shader_parameter("size_x",60.)
	# The splash: white water thrown out of the membrane as the car breaks it.
	_plunge=_burst(Color(.85,.95,1.,.45),90,1.6,Vector3(0,.4,1),18.,34.,Vector3(10,4,2),3.5)
	_plunge.transform=Transform3D(up.basis,f.origin+Vector3(0,2,0))
	add_child(_plunge)
	var bf=track.frame(track.SUBMERGED[0][1])
	# The breach: a fine droplet fan, tall water sheets torn up round the car, low mist.
	_breach=_burst(Color(.95,1.,1.,.4),24,1.4,Vector3(0,1,.25),8.,16.,Vector3(18,1,14),4.)
	var drops=_burst(Color(1.,1.,1.,.95),1400,1.8,Vector3(0,1,.3),18.,48.,Vector3(12,1,10),.28)
	drops.spread=55.
	var sheets=_burst(Color(.9,.98,1.,.75),90,1.5,Vector3(0,1,.15),20.,34.,Vector3(14,1,8),1.)
	sheets.particle_flag_align_y=true
	sheets.spread=38.
	sheets.mesh.size=Vector2(3.2,16.)
	sheets.mesh.material.billboard_mode=BaseMaterial3D.BILLBOARD_DISABLED
	sheets.mesh.material.cull_mode=BaseMaterial3D.CULL_DISABLED
	for p in [_breach,drops,sheets]:
		p.position=Vector3(bf.origin.x,0.,bf.origin.z)
		add_child(p)
		_breach_fx.append(p)
	# Water on the lens after the plunge and the breach, under the HUD.
	var cl=CanvasLayer.new()
	cl.layer=-1
	_lens=ColorRect.new()
	_lens.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lens.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_lens_mat=ShaderMaterial.new()
	_lens_mat.shader=load("res://lens.gdshader")
	_lens_plain=Shader.new()
	_lens_plain.code=_lens_mat.shader.code.replace("filter_linear_mipmap","filter_linear").replace("textureLod(screen,q,blur*2.*wet*optics)","textureLod(screen,q,0.)")
	_lens_mip=_lens_mat.shader
	_lens_mat.shader=_lens_plain
	_lens.material=_lens_mat
	_lens.visible=false
	cl.add_child(_lens)
	add_child(cl)

func _soft()->Texture2D:
	var g=GradientTexture2D.new()
	g.fill=GradientTexture2D.FILL_RADIAL
	g.fill_from=Vector2(.5,.5)
	g.fill_to=Vector2(1.,.5)
	g.gradient=Gradient.new()
	g.gradient.colors=PackedColorArray([Color(1,1,1,1),Color(1,1,1,0)])
	g.width=64
	g.height=64
	return g

func _burst(c:Color,amount:int,lifetime:float,dir:Vector3,v0:float,v1:float,box:Vector3,size:float)->CPUParticles3D:
	var p=CPUParticles3D.new()
	p.local_coords=false
	p.one_shot=true
	p.emitting=false
	p.explosiveness=.85
	p.amount=amount
	p.lifetime=lifetime
	p.direction=dir
	p.spread=28.
	p.initial_velocity_min=v0
	p.initial_velocity_max=v1
	p.gravity=Vector3(0,-9.8,0)
	p.damping_min=2.
	p.damping_max=5.
	p.emission_shape=CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents=box
	p.scale_amount_min=.6
	p.scale_amount_max=1.8
	var curve_s=Curve.new()
	curve_s.add_point(Vector2(0,.4))
	curve_s.add_point(Vector2(1,1.6))
	p.scale_amount_curve=curve_s
	var q=QuadMesh.new()
	q.size=Vector2(size,size)
	var m=StandardMaterial3D.new()
	m.albedo_color=c
	m.albedo_texture=_soft()
	m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode=BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo=true
	m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	q.material=m
	p.mesh=q
	var ramp=Gradient.new()
	ramp.colors=PackedColorArray([Color(1,1,1,.95),Color(1,1,1,0)])
	p.color_ramp=ramp
	p.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p

func weather():
	# Rain: a fine fast near layer and a long far layer for depth, storm only.
	for i in 2:
		var p=CPUParticles3D.new()
		p.local_coords=true
		p.amount=[5000,3600][i]
		p.lifetime=[.26,.42][i]
		p.emission_shape=CPUParticles3D.EMISSION_SHAPE_BOX
		p.emission_box_extents=[Vector3(14,.1,20),Vector3(70,.1,110)][i]
		p.direction=Vector3(.28,-1,.18)
		p.initial_velocity_min=[68.,90.][i]
		p.initial_velocity_max=p.initial_velocity_min*1.2
		p.spread=2.
		p.mesh=QuadMesh.new()
		p.mesh.size=[Vector2(.01,.38),Vector2(.016,1.2)][i]
		var rm=StandardMaterial3D.new()
		rm.albedo_color=[Color(.88,.92,1.,.45),Color(.78,.85,.92,.2)][i]
		rm.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		rm.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		rm.billboard_mode=BaseMaterial3D.BILLBOARD_FIXED_Y
		rm.billboard_keep_scale=true
		p.mesh.material=rm
		p.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p)
		_rain.append(p)
	# Wave crashes: spray thrown over the parapet ahead of the car.
	for i in 4:
		var s=_burst(Color(.9,.95,1.,.8),320,.8,Vector3(-.9,1,0),18.,34.,Vector3(3,2,24),.9)
		var sh=_burst(Color(.9,.95,1.,.55),80,.7,Vector3(-1,.7,0),20.,32.,Vector3(2,2,22),1.)
		sh.particle_flag_align_y=true
		sh.mesh.size=Vector2(3.,10.)
		# Droplets as velocity-stretched streaks, not round puffs.
		s.particle_flag_align_y=true
		s.mesh.size=Vector2(.22,1.8)
		s.scale_amount_curve=null
		s.scale_amount_max=1.2
		s.mesh.material.billboard_mode=BaseMaterial3D.BILLBOARD_FIXED_Y
		s.mesh.material.cull_mode=BaseMaterial3D.CULL_DISABLED
		sh.mesh.material.billboard_mode=BaseMaterial3D.BILLBOARD_DISABLED
		sh.mesh.material.cull_mode=BaseMaterial3D.CULL_DISABLED
		_spray_mats.append(s.mesh.material)
		_spray_mats.append(sh.mesh.material)
		s.add_child(sh)
		sh.local_coords=false
		add_child(s)
		_spray.append(s)
	# The breaker (kit mesh): shaded body with streaked face, eroded foam ribbon on the lip,
	# and spray torn off the lip by the wind while it stands.
	_wave=MeshInstance3D.new()
	_wave.mesh=mesh("Breaker")
	var body=ShaderMaterial.new()
	body.shader=load("res://breaker.gdshader")
	var foam=ShaderMaterial.new()
	foam.shader=body.shader
	foam.set_shader_parameter("foam",true)
	_wave_mat=foam
	_wave_body=body
	for i in _wave.mesh.get_surface_count():
		var wave_material=_wave.mesh.surface_get_material(i)
		_wave.set_surface_override_material(i,foam if wave_material and wave_material.resource_name=="metal_white" else body)
	_lip_spray=_burst(Color(.9,.95,1.,.4),420,1.1,Vector3(1,.35,0),9.,18.,Vector3(2.5,1.,24.),.5)
	_lip_spray.particle_flag_align_y=true
	_lip_spray.mesh.size=Vector2(.18,1.4)
	_lip_spray.one_shot=false
	_lip_spray.explosiveness=0.
	_lip_spray.gravity=Vector3(0,-3.,0)
	_lip_spray.position=Vector3(0,11.5,0)
	_wave.add_child(_lip_spray)
	_wave.extra_cull_margin=30.
	_wave.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wave.visible=false
	add_child(_wave)
	# Foam wash on the deck: 60 m along, 26 m across (seaward +x to landward).
	var fw=PlaneMesh.new()
	fw.size=Vector2(60,26)
	_wash=MeshInstance3D.new()
	_wash.mesh=fw
	_wash.material_override=ShaderMaterial.new()
	_wash.material_override.shader=load("res://foam_wash.gdshader")
	_wash.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wash.visible=false
	add_child(_wash)
	# Marine snow round the car in the deep.
	_snow=CPUParticles3D.new()
	_snow.local_coords=false
	_snow.amount=500
	_snow.lifetime=6.
	_snow.emission_shape=CPUParticles3D.EMISSION_SHAPE_BOX
	_snow.emission_box_extents=Vector3(30,14,50)
	_snow.gravity=Vector3(0,-.15,0)
	_snow.initial_velocity_min=0.
	_snow.initial_velocity_max=.4
	var sq=QuadMesh.new()
	sq.size=Vector2(.07,.07)
	var sm=StandardMaterial3D.new()
	sm.albedo_color=Color(.7,.95,.9,.55)
	sm.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode=BaseMaterial3D.BILLBOARD_PARTICLES
	sq.material=sm
	_snow.mesh=sq
	_snow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_snow.emitting=false
	add_child(_snow)
	# Lightning: one jagged bolt far over the sea, lit only during a strike.
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng=RandomNumberGenerator.new()
	rng.seed=77
	var p0=Vector3(0,420,0)
	while p0.y>0.:
		var p1=p0+Vector3(rng.randf_range(-30,30),-rng.randf_range(25,50),rng.randf_range(-10,10))
		var w=Vector3(2.2,0,0)
		for v in [p0-w,p0+w,p1+w,p0-w,p1+w,p1-w]: st.add_vertex(v)
		p0=p1
	_bolt=MeshInstance3D.new()
	_bolt.mesh=st.commit()
	_bolt_mat=StandardMaterial3D.new()
	_bolt_mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	_bolt_mat.albedo_color=Color(.8,.9,1.)*6.
	_bolt_mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	_bolt.material_override=_bolt_mat
	_bolt.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bolt.visible=false
	add_child(_bolt)

func life():
	var rng=RandomNumberGenerator.new()
	rng.seed=hash([track.course_seed,"life"])
	# Turbine rotors spin as their own nodes.
	for key in _placed:
		if key.get_slice("|",0)!="TidalTurbine": continue
		for t in _placed[key]:
			var r=MeshInstance3D.new()
			r.mesh=mesh("TurbineRotor")
			r.transform=t.translated_local(Vector3(0,58,2.6))
			r.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(r)
			_rotors.append(r)
	# Halcyon: foam round every floating footing, banners on the ring-road verge,
	# hydrofoils running the channels and air taxis between the towers.
	var foam_items=[]
	for key in _placed:
		var id:String=key.get_slice("|",0)
		if not id in ["Arcology_T","Arcology_Spire","FloatGarden","Arcology_Crown"]: continue
		var bb:AABB=mesh(id).get_aabb()
		var rad:=maxf(bb.size.x,bb.size.z)*.5
		for t in _placed[key]:
			var sc:float=t.basis.get_scale().x
			foam_items.append(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*rad*sc*2.),Vector3(t.origin.x,.15,t.origin.z)))
	if foam_items.size():
		var fq=PlaneMesh.new()
		fq.size=Vector2(1,1)
		var fmat=ShaderMaterial.new()
		fmat.shader=load("res://foam_ring.gdshader")
		fq.material=fmat
		_node_mesh(fq,foam_items,1400.).name="HalcyonFoam"
	var banners=[]
	for i in 26:
		var s=track.GAP_END+20.+i*72.
		var side=1. if i%2==0 else -1.
		banners.append(upright(s,Vector3(side*14.,0,0)))
	_node_mesh(mesh("Banner"),banners,900.).name="Banners"
	for i in 22:
		var air:=i>=12
		var m=MeshInstance3D.new()
		m.mesh=mesh("SkyCraft" if air else "Hydrofoil")
		m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.visible=false
		add_child(m)
		var side=1. if i%2==0 else -1.
		_movers.append([m,rng.randf_range(10800,12900),side*(rng.randf_range(32,90) if not air else rng.randf_range(6,30)),rng.randf_range(-35,45) if not air else rng.randf_range(-60,60),rng.randf_range(16,30) if air else 0.])
	# Light shafts from the surface over the shallow zones.
	var rays=[]
	for i in 120:
		var s=rng.randf_range(3700,8200)
		var d=rng.randf_range(-120,120)
		var t=upright(s,Vector3(d,0,0))
		var top=-1.
		var bot=seabed(s,d)
		var h=top-bot
		t.origin.y=(top+bot)*.5
		t=t.rotated_local(Vector3.UP,rng.randf()*TAU).rotated_local(Vector3.BACK,rng.randf_range(.15,.35))
		var wdt=rng.randf_range(6,16)
		# Not over the corkscrew: seen from the rolled camera a shaft there is a bright flat wedge.
		if s>track.OCEAN_CORKSCREW[0]-200. and s<track.OCEAN_CORKSCREW[1]+120. and absf(d)<40.: continue
		rays.append(t.scaled_local(Vector3(wdt,h,1)))
	var q=QuadMesh.new()
	q.size=Vector2(1,1)
	var gm=ShaderMaterial.new()
	gm.shader=load("res://godray.gdshader")
	q.material=gm
	var n=_node_mesh(q,rays,260.)
	n.name="GodRays"
	_rays_mat=gm
	# Whales: two great shapes drift over the tube in the kelp and reef.
	for i in 4:
		var w=MeshInstance3D.new()
		w.mesh=mesh("Whale")
		w.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(w)
		_whales.append([w,[4600.,6000.,5450.,7050.][i],[22.,-18.,-26.,24.][i]])
	# Fish schools orbit fixed points beside the road.
	for i in 30:
		var s=rng.randf_range(3800,8100)
		var c=upright(s,Vector3(rng.randf_range(-40,40),0,0))
		c.origin.y=track.frame(s).origin.y+rng.randf_range(4,16)
		var items=[]
		for k in 110:
			var a=rng.randf()*TAU
			var r=rng.randf_range(4,10)
			var tf=Transform3D(Basis(Vector3.UP,a+PI*.5),Vector3(cos(a)*r,rng.randf_range(-2.5,2.5),sin(a)*r))
			items.append(tf.scaled_local(Vector3.ONE*rng.randf_range(.6,1.2)))
		var node=_node_mesh(mesh("Fish"),items,240.)
		node.position=c.origin
		_schools.append([node,rng.randf_range(.25,.5)*(1 if rng.randf()<.5 else -1)])
	# Jellyfish drifting in the trench dark.
	var jelly=SphereMesh.new()
	jelly.radius=1.2
	jelly.height=1.4
	jelly.is_hemisphere=true
	var jm=StandardMaterial3D.new()
	jm.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	jm.blend_mode=BaseMaterial3D.BLEND_MODE_ADD
	jm.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	jm.cull_mode=BaseMaterial3D.CULL_DISABLED
	jm.vertex_color_use_as_albedo=true
	jm.albedo_color=Color(1,1,1,.8)
	jelly.material=jm
	var js=[]
	for i in 160:
		var s=rng.randf_range(8300,9740) # not in the launch shaft: the steep climb put them in shot as flat blobs
		var d=rng.randf_range(-45,45)
		if absf(d)<17.: d=signf(d)*17.+d
		var t=upright(s,Vector3(d,0,0))
		t.origin.y=track.frame(s).origin.y+rng.randf_range(-6,24)
		js.append(t.scaled_local(Vector3.ONE*rng.randf_range(.8,2.4)))
	_node_mesh(jelly,js,220.)
	for c in get_children():
		if c is MultiMeshInstance3D and c.multimesh.mesh==jelly:
			c.multimesh=_colored(c.multimesh,[Color(.05,.75,1.)*1.4,Color(1.,.15,.7)*1.4])
	# Vent plumes: shimmering columns over each chimney.
	var plume=CylinderMesh.new()
	plume.top_radius=1.6
	plume.bottom_radius=.4
	plume.height=24.
	var pm=ShaderMaterial.new()
	pm.shader=load("res://vent.gdshader")
	pm.set_shader_parameter("tint",Color(1.,.45,.15))
	pm.set_shader_parameter("intensity",.22)
	pm.set_shader_parameter("speed",3.)
	plume.material=pm
	var ps=[]
	for key in _placed:
		if key.get_slice("|",0)!="VentChimney": continue
		for t in _placed[key]: ps.append(t.translated_local(Vector3(0,7.+12.,0)))
	_node_mesh(plume,ps,300.)

func _colored(src:MultiMesh,palette:Array)->MultiMesh:
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_colors=true
	mm.mesh=src.mesh
	mm.instance_count=src.instance_count
	for i in mm.instance_count:
		mm.set_instance_transform(i,src.get_instance_transform(i))
		mm.set_instance_color(i,palette[i%palette.size()])
	return mm

# World-spread items are bucketed by cell so each node's visibility range is local.
func _node_mesh(m:Mesh,items:Array,range_end:float)->MultiMeshInstance3D:
	var cells={}
	for t in items:
		var key=Vector2i(floori(t.origin.x/CELL),floori(t.origin.z/CELL))
		if not cells.has(key): cells[key]=[]
		cells[key].append(t)
	var last:MultiMeshInstance3D
	for key in cells: last=_node_one(m,cells[key],range_end)
	return last

func _node_one(m:Mesh,items:Array,range_end:float)->MultiMeshInstance3D:
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=m
	mm.instance_count=items.size()
	for i in items.size(): mm.set_instance_transform(i,items[i])
	var node=MultiMeshInstance3D.new()
	node.multimesh=mm
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
	node.visibility_range_end=range_end
	add_child(node)
	return node

func shaft_cues():
	# The launch shaft climbs at up to 60 degrees inside a tube that pitches with the road, so
	# give the eye true vertical: plumb cables with lit bobs hanging from the vault, bubble
	# columns rising straight up from the floor vents, and the bright surface far overhead.
	var cable=CylinderMesh.new()
	cable.top_radius=.09
	cable.bottom_radius=.09
	cable.height=1.
	cable.radial_segments=6
	cable.rings=1
	var cm=StandardMaterial3D.new()
	cm.albedo_color=Color(.5,.6,.62)
	cm.metallic=.5
	cm.roughness=.35
	cm.emission_enabled=true
	cm.emission=Color(.2,.55,.6)
	cm.emission_energy_multiplier=1.5
	cable.material=cm
	var bob=SphereMesh.new()
	bob.radius=.22
	bob.height=.44
	var bm=StandardMaterial3D.new()
	bm.albedo_color=Color(.3,1.,.9)
	bm.emission_enabled=true
	bm.emission=Color(.3,1.,.9)
	bm.emission_energy_multiplier=6.
	bob.material=bm
	for s in range(9790,10070,10):
		var f:Transform3D=track.frame(float(s))
		var n:Vector3=f.basis.y
		if n.dot(Vector3.UP)>.97: continue
		for x in [-6.5,6.5]:
			var top:Vector3=f*Vector3(x,9.2,0)
			var drop:float=(top-f.origin).dot(n)/maxf(n.dot(Vector3.UP),.2)*.7
			var c=MeshInstance3D.new()
			c.mesh=cable
			c.transform=Transform3D(Basis.IDENTITY.scaled(Vector3(1,drop,1)),top-Vector3(0,drop*.5,0))
			c.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(c)
			var b=MeshInstance3D.new()
			b.mesh=bob
			b.position=top-Vector3(0,drop,0)
			add_child(b)
	if true:
		var bq=QuadMesh.new()
		bq.size=Vector2(.5,.5)
		var qm=StandardMaterial3D.new()
		qm.albedo_texture=_soft()
		qm.albedo_color=Color(.75,.95,1.,.7)
		qm.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		qm.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		qm.billboard_mode=BaseMaterial3D.BILLBOARD_PARTICLES
		bq.material=qm
		for s in range(9800,10060,22):
			for x in [-9.,9.]:
				var p=CPUParticles3D.new()
				p.amount=70
				p.lifetime=2.6
				p.emission_shape=CPUParticles3D.EMISSION_SHAPE_BOX
				p.emission_box_extents=Vector3(.6,.2,.6)
				p.direction=Vector3.UP
				p.spread=3.
				p.initial_velocity_min=2.
				p.initial_velocity_max=3.5
				p.gravity=Vector3(0,2.2,0)
				p.scale_amount_min=.5
				p.scale_amount_max=1.4
				p.mesh=bq
				p.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				p.emitting=false
				add_child(p)
				p.global_transform=Transform3D(Basis.IDENTITY,track.frame(float(s))*Vector3(x,.2,0))
				_shaft_fx.append(p)
	# The surface light over the shaft exit: a soft bright disc, world-level, high above.
	var disc=MeshInstance3D.new()
	var pm=PlaneMesh.new()
	pm.size=Vector2(220,220)
	var dm=StandardMaterial3D.new()
	dm.albedo_texture=_soft()
	dm.albedo_color=Color(.75,.97,1.,.9)
	dm.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.cull_mode=BaseMaterial3D.CULL_DISABLED
	dm.disable_fog=true
	dm.albedo_color=Color(1.6,1.9,2.,.9)
	pm.material=dm
	disc.mesh=pm
	disc.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(disc)
	disc.global_position=track.frame(10150.).origin+Vector3(0,30,0)

func signs():
	for pair in [[track.OCEAN_CURTAIN-120.,"PRESSURE CURTAIN  //  DIVE"],[6650.,"DROWNED CITY  //  OLD COAST 2031"],[8300.,"ABYSSAL TRENCH  //  -170 M"],[9600.,"LAUNCH SHAFT  //  SURFACE 800 M"],[10900.,"HALCYON  //  FLOATING ARCOLOGY"]]:
		var l=Label3D.new()
		l.text=pair[1]
		l.font_size=96
		l.pixel_size=.02
		l.modulate=Color(.6,1.,.95)
		l.outline_size=0
		l.shaded=false
		l.transform=track.frame(pair[0]).translated_local(Vector3(0,7.2,0))
		add_child(l)

# ---- build ----------------------------------------------------------------------
func build(route_node):
	track=route_node
	_noise.seed=track.course_seed
	_noise.frequency=.012
	_noise.fractal_octaves=4
	if DisplayServer.get_name()=="headless":
		set_process(false)
		road()
		return
	load_assets()
	var game=get_parent()
	_sky=ShaderMaterial.new()
	_sky.shader=load("res://sky_ocean.gdshader")
	game.env.sky.sky_material=_sky
	game.env.sky.process_mode=Sky.PROCESS_MODE_QUALITY
	var started=Time.get_ticks_msec()
	road()
	structures()
	seabed_mesh()
	sea()
	curtain()
	weather()
	life()
	shaft_cues()
	signs()
	caustics()
	_assemble()
	print("Ocean built ms ",Time.get_ticks_msec()-started)
	process_priority=100
	set_process(true)

func set_tier(level):
	tier=level

# Caustics: an animated tileable pattern rendered into a SubViewport and projected straight
# down by a Decal that follows the camera (snapped to the pattern period so it stays world
# locked). Decals reach every opaque surface: road, ribs, seabed, ruins, the cars.
func caustics():
	_caustic_vp=SubViewport.new()
	_caustic_vp.size=Vector2i(1024,1024)
	_caustic_vp.disable_3d=true
	_caustic_vp.transparent_bg=false
	_caustic_vp.render_target_update_mode=SubViewport.UPDATE_DISABLED
	var r=ColorRect.new()
	r.name="Pattern"
	r.size=Vector2(1024,1024)
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	var m=ShaderMaterial.new()
	m.shader=load("res://caustic_tex.gdshader")
	m.set_shader_parameter("cells",12.)
	r.material=m
	_caustic_vp.add_child(r)
	add_child(_caustic_vp)
	_caustic=Decal.new()
	_caustic.size=Vector3(CAUSTIC_SIZE,140.,CAUSTIC_SIZE)
	_caustic.emission_energy=0.
	_caustic.albedo_mix=0.
	_caustic.modulate=Color(.75,1.,.95)
	_caustic.normal_fade=.5
	_caustic.upper_fade=0.
	_caustic.lower_fade=0.
	_caustic.distance_fade_enabled=false
	_caustic.visible=false
	add_child(_caustic)
	_bake_caustics.call_deferred()

# Decals cannot sample a ViewportTexture, so bake a seamless flipbook once: the pattern
# drifts one whole tile per loop (tileable) while its phase rocks gently.
func _bake_caustics():
	var mat:ShaderMaterial=_caustic_vp.get_node("Pattern").material
	for k in CAUSTIC_FRAMES:
		var f:=float(k)/CAUSTIC_FRAMES
		mat.set_shader_parameter("drift",Vector2(f,f*-1.))
		mat.set_shader_parameter("phase",23.+.9*sin(TAU*f))
		_caustic_vp.render_target_update_mode=SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var img=_caustic_vp.get_texture().get_image()
		_caustic_frames.append(ImageTexture.create_from_image(img))
	var probe:Image=_caustic_frames[0].get_image()
	print("Ocean caustics baked ",_caustic_frames.size()," ",probe.get_size())
	_caustic_vp.queue_free()
	_caustic_vp=null

func configure_bounce(_source:Environment):
	pass

func mist(_t,_size,_density):
	pass

# ---- atmosphere: every transition is a function of s ---------------------------
# What the tracking headlight may pick out ahead: whales, then near drowned towers.
func _lamp_targets(s:float)->Array:
	var out=[]
	for item in _whales:
		if is_instance_valid(item[0]): out.append([item[1],item[0].global_position])
	for t in _towers:
		if t[0]>s and t[0]<s+300.: out.append(t)
	return out

func atmosphere(game,s:float):
	if not _sky: return
	var env:Environment=game.env
	var cur:float=track.OCEAN_CURTAIN
	var breach:float=track.SUBMERGED[0][1]
	var under:float=smoothstep(cur-4.,cur+20.,s)*(1.-smoothstep(breach-2.,breach+1.,s))
	var storm:float=1.-smoothstep(cur-10.,cur+10.,s)
	var sunny:float=smoothstep(breach-2.,breach+1.,s)
	var trench:float=w_trench(s)
	var rise:float=smoothstep(9600.,breach,s)
	var q=Vector3(snappedf(storm,.05),snappedf(under,.05),snappedf(sunny,.05))
	if q!=_sky_state:
		_sky_state=q
		_sky.set_shader_parameter("storm",q.x)
		_sky.set_shader_parameter("under",q.y)
		_sky.set_shader_parameter("sunny",q.z)
	if _sea_mat: _sea_mat.set_shader_parameter("storm",lerpf(.12,1.,storm))
	# Lightning: strikes at fixed course distances, a double flicker each.
	var flash:=0.
	if storm>0.:
		var k:=fposmod(s+130.,410.)
		flash=(1.-smoothstep(0.,7.,absf(k-6.)))+.7*(1.-smoothstep(0.,5.,absf(k-22.)))
		flash*=storm
	if flash>.3 and _flash<=.3 and _thunder_ok and _time-_thunder_t>1.5:
		_thunder_ok=false
		_thunder_t=_time
		var snd=game.race.sound if game.race else null
		if snd and snd.has_method("thunder"): snd.thunder()
	if flash<.05: _thunder_ok=true
	_flash=flash
	if _sea_mat: _sea_mat.set_shader_parameter("flash",flash)
	if _sea_mat:
		_sea_mat.set_shader_parameter("sunny",sunny)
		var sc=get_viewport().get_camera_3d()
		var nf:Shader=_sea_nofog if sc and sc.global_position.y<-1. else _sea_fog
		if _sea_mat.shader!=nf: _sea_mat.shader=nf
	for sm in _spray_mats: sm.albedo_color=Color(Color(.92,.96,1.)*(1.+flash*1.2),sm.albedo_color.a)
	# Caustics: strongest in the shallows, fading with depth, none in the trench.
	if _rays_mat:
		var cc=get_viewport().get_camera_3d()
		_rays_mat.set_shader_parameter("strength",1.+3.5*clampf(1.+(cc.global_position.y if cc else -60.)/45.,0.,1.))
	if _caustic:
		var cam=get_viewport().get_camera_3d()
		var cy:float=cam.global_position.y if cam else 0.
		var ce:float=under*clampf(1.-(-cy-4.)/42.,0.,1.)*(1.-trench)
		ce=ce*2.2
		_caustic.visible=ce>.02 and _caustic_frames.size()==CAUSTIC_FRAMES
		if _caustic.visible and cam:
			var per:float=CAUSTIC_SIZE/12.
			var cp=cam.global_position
			# Slow non-periodic drift on top of the 2 s morph loop hides the loop.
			var dr:=Vector2(_time*.83,_time*.51)
			_caustic.global_position=Vector3(snappedf(cp.x-dr.x,per)+dr.x,cp.y+20.,snappedf(cp.z-dr.y,per)+dr.y)
			_overlay.set_shader_parameter("off",dr)
			_overlay_car.set_shader_parameter("off",dr)
			_caustic.emission_energy=ce
			if _caustic_frames.size()==CAUSTIC_FRAMES:
				# Decal emission only renders when an albedo texture is set too (albedo_mix 0).
				_caustic.texture_emission=_caustic_frames[int(_time*8.)%CAUSTIC_FRAMES]
				_caustic.texture_albedo=_caustic.texture_emission
				_overlay.set_shader_parameter("tex",_caustic.texture_emission)
				_sea_mat.set_shader_parameter("cau",_caustic.texture_emission)
		_overlay.set_shader_parameter("strength",ce*1.6 if _caustic.visible else 0.)
		_overlay_car.set_shader_parameter("strength",ce*2. if _caustic.visible else 0.)
		if _caustic.visible: _overlay_car.set_shader_parameter("tex",_caustic.texture_emission)
		if not _overlaid and game.race and is_instance_valid(game.race.player):
			_overlaid=true
			for car in [game.race.player]+game.race.opponents:
				for mi in car.find_children("*","MeshInstance3D",true,false):
					if mi.material_overlay==null: _overlay_nodes.append([mi,_overlay_car,car])
			_overlay_on=not _caustic.visible
		if _overlay_on:
			for it in _overlay_nodes:
				if it.size()>2 and is_instance_valid(it[0]) and is_instance_valid(it[2]):
					it[0].set_instance_shader_parameter("root",it[2].global_position)
		# Overlay pass only while it shows.
		if _caustic.visible!=_overlay_on:
			_overlay_on=_caustic.visible
			for it in _overlay_nodes:
				if is_instance_valid(it[0]): it[0].material_overlay=it[1] if _overlay_on else null
	# Camera-side water: submerged view, the waterline sweeping over the lens near the
	# plunge and the breach (near plane treated as 0.7 m tall so the meniscus lasts a few frames).
	if _lens:
		var cam2=get_viewport().get_camera_3d()
		var lv:=-9.
		var bu:=1.
		var uw:=under
		if cam2 and (absf(s-cur-15.)<40. or absf(s-breach)<30.):
			var b=cam2.global_basis
			var h:=.35
			var dy:float=cam2.global_position.y-.2*sin(_time*2.)
			var upy:float=b.y.y
			if absf(upy)>.05:
				var v:=-dy/(upy*h)
				if absf(v)<1.:
					lv=.5-v*.5
					bu=1. if upy>0. else -1.
				else:
					uw=1. if dy<0. else 0.
		_lens.visible=uw>0. or _lens_w>0. or lv>-5.
		_lens_mat.set_shader_parameter("under",uw)
		_lens_mat.set_shader_parameter("line_v",lv)
		_lens_mat.set_shader_parameter("below_up",bu)
	if _bolt:
		_bolt.visible=flash>.2
		if _bolt.visible:
			var f=upright(s+floorf((s+130.)/410.)*0.+520.,Vector3(fposmod(floorf((s+130.)/410.)*173.,500.)-250.,0,0))
			_bolt.global_position=Vector3(f.origin.x,0.,f.origin.z)
	var dark:float=lerpf(1.,.06,trench)*lerpf(1.,.5,w_reef(s))
	# Fog: storm haze, then thick sea water that blackens in the trench and brightens as
	# the shaft nears the surface, then almost none in the sunlit city.
	env.fog_enabled=true
	env.fog_mode=Environment.FOG_MODE_EXPONENTIAL
	var sea_col:=Color(.02,.2,.24).lerp(Color(.0,.012,.02),trench).lerp(Color(.12,.55,.6),rise*rise)
	sea_col=sea_col.lerp(Color(.0,.07,.1),w_reef(s)*.6)
	# Dark tubes: the deep haze is dim; headlights, life and windows carry the light.
	sea_col=sea_col*lerpf(.5,1.,rise*rise)
	env.fog_light_color=Color(.15,.19,.2).lerp(sea_col,under).lerp(Color(.45,.72,.92),sunny)
	env.fog_density=lerpf(lerpf(.0019,.019-.006*rise-.009*w_city(s),under),.00006,sunny)
	env.fog_sky_affect=lerpf(.6,1.,under)*(1.-sunny*.97)
	env.fog_aerial_perspective=0.
	env.fog_sun_scatter=.0
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	var amb:=Color(.42,.48,.55).lerp(Color(.15,.55,.6)*dark*(1.+.5*w_city(s)),under).lerp(Color(.75,.85,.95),sunny)
	env.ambient_light_color=amb
	env.ambient_light_energy=lerpf(.55+flash*2.,.3*dark+.03,under)*(1.-sunny)+sunny*.9
	# Projector headlights wherever it is dark: full in the tubes, part-on in the storm.
	if game.race and is_instance_valid(game.race.player):
		if _lamps.is_empty(): _lamps=game.race.enable_headlights(true,tier)
		var lv2:=clampf(maxf(under,.45*storm),0.,1.)*(1.-sunny)
		for h in _lamps:
			if is_instance_valid(h):
				h.level=lv2
				if h.player: h.targets=_lamp_targets(s)
	# The breach: a blinding white-out that settles to noon.
	var burst:=smoothstep(breach-6.,breach+1.,s)*(1.-smoothstep(breach+4.,breach+80.,s))
	var wet:=maxf(.65*(1.-smoothstep(cur+10.,cur+150.,s))*smoothstep(cur-2.,cur,s),(1.-smoothstep(breach+20.,breach+420.,s))*smoothstep(breach-4.,breach,s))
	wet=snappedf(maxf(wet,.8*_strike_wet),.02)
	if _lens and wet!=_lens_w:
		_lens_w=wet
		_lens_mat.set_shader_parameter("wet",wet)
		_lens_mat.shader=_lens_mip if wet>0. else _lens_plain
	var plunge:=smoothstep(cur-6.,cur,s)*(1.-smoothstep(cur+2.,cur+50.,s))
	env.tonemap_exposure=lerpf(lerpf(1.+flash*.8,1.15+.5*trench,under),.8,sunny)+burst*.55+plunge*1.2
	env.glow_hdr_threshold=lerpf(lerpf(1.1,.9,under),1.4,sunny)
	env.adjustment_saturation=lerpf(1.,1.4,sunny)
	env.adjustment_contrast=lerpf(1.,1.12,sunny)
	var el:=deg_to_rad(lerpf(lerpf(30.,72.,under),48.,sunny))
	var az:=deg_to_rad(lerpf(-20.,35.,sunny))
	game.sun.look_at_from_position(Vector3.ZERO,-Vector3(sin(az)*cos(el),sin(el),-cos(az)*cos(el)))
	game.sun.light_color=Color(.7,.78,.88).lerp(Color(.5,.9,.95),under).lerp(Color(1.,.96,.88),sunny)
	game.sun.light_energy=lerpf(lerpf(.4+flash*5.,.6*dark*(1.-trench),under),3.,sunny)
	if mats.has("seabed"): mats.seabed.set_shader_parameter("caustic",1.-trench)
	if _curtain_mat:
		_curtain_mat.set_shader_parameter("flash",clampf(1.-absf(s-cur)/40.,0.,1.) if s>cur-4. else 0.)
	if game.verify and game.race and game.race.countdown<=0.:
		var here=zone(s) if not game.race.finished else "finish"
		# Frame rate plus renderer GPU/CPU ms per zone (main.gd turns the measuring on).
		var vp=get_viewport().get_viewport_rid()
		if _fps[0]=="": _fps=[here,0,Time.get_ticks_usec(),0.,0.]
		if here!=_fps[0]:
			if _fps[1]>30: print("Ocean zone ",_fps[0]," fps ",snappedf(_fps[1]*1e6/(Time.get_ticks_usec()-_fps[2]),.1)," gpu_ms ",snappedf(_fps[3]/_fps[1],.01)," cpu_ms ",snappedf(_fps[4]/_fps[1],.01))
			_fps=[here,0,Time.get_ticks_usec(),0.,0.]
		_fps[1]+=1
		_fps[3]+=RenderingServer.viewport_get_measured_render_time_gpu(vp)
		_fps[4]+=RenderingServer.viewport_get_measured_render_time_cpu(vp)+RenderingServer.get_frame_setup_time_cpu()

# Compile the under-water shader variants during the countdown (tiny quads in front of the
# camera) so the plunge does not hitch: sea without fog, caustic overlays, both lens shaders.
var _warm:Array=[]
var _warm_t:=0.
func _prewarm(cam):
	if _warm_t<0.: return
	_warm_t+=get_process_delta_time()
	if _warm.is_empty() and cam:
		var warm_materials=[_overlay,_overlay_car]
		var sm=ShaderMaterial.new(); sm.shader=_sea_nofog; warm_materials.append(sm)
		for m in warm_materials:
			var q=MeshInstance3D.new(); q.mesh=QuadMesh.new(); q.mesh.size=Vector2(.02,.02)
			q.material_override=m; cam.add_child(q); q.position=Vector3(0,0,-.5); _warm.append(q)
		for sh in [_lens_plain,_lens_mip]:
			var r=ColorRect.new(); r.size=Vector2(2,2); r.material=ShaderMaterial.new(); r.material.shader=sh
			_lens.get_parent().add_child(r); _warm.append(r)
	if _warm_t>1.5:
		for w in _warm: w.queue_free()
		_warm.clear(); _warm_t=-1.

func _process(dt):
	var game=get_parent()
	if not game.race or not is_instance_valid(game.race.player): return
	var race=game.race
	var s:float=race.distance
	_time+=dt
	var cam=get_viewport().get_camera_3d()
	_prewarm(cam)
	if _sea and cam:
		# Storm surge: the sea stands 3 m higher against the wall (crests capped in the shader).
		_sea.global_position=Vector3(snappedf(cam.global_position.x,8.),3.*(1.-smoothstep(3300.,3560.,s)),snappedf(cam.global_position.z,8.))
		_sea.visible=cam.global_position.y>-75.
	var opt=race.controls.options
	var parts:bool=opt.get("Particles",1)>0
	var in_shaft:=parts and s>9550. and s<10150.
	for p in _shaft_fx:
		if p.emitting!=in_shaft: p.emitting=in_shaft
	var stormy:bool=s<track.OCEAN_CURTAIN-4.
	var f=track.frame(s)
	for p in _rain:
		p.visible=parts and stormy
	if _rain.size():
		var rt=Transform3D(f.basis,f.origin)
		_rain[0].transform=rt.translated_local(Vector3(0,11,-24))
		_rain[1].transform=rt.translated_local(Vector3(0,34,-60))
	if _snow:
		_snow.emitting=parts and track.submerged(s)>0. and s<10300.
		_snow.mesh.material.albedo_color=Color(.7,.95,.9,.55).lerp(Color(.3,1.,.9,.9)*2.,w_trench(s))
		_snow.global_position=f*Vector3(0,3,-25)
	# Wave crashes over the parapet ahead, storm only.
	_spray_t-=dt
	if stormy and parts and _spray_t<=0. and race.countdown<=0. and s>60.:
		_spray_t=randf_range(.45,1.2)
		var sp:CPUParticles3D=_spray[_spray_i%_spray.size()]
		_spray_i+=1
		var at=track.frame(s+randf_range(28.,75.))
		sp.global_transform=Transform3D(at.basis,at*Vector3(14.,-2.,0.))
		sp.restart()
		sp.get_child(0).restart()
	# Big wave strike: set it far enough ahead that it rears and breaks as the car arrives.
	_wave_t-=dt
	_strike_wet=maxf(_strike_wet-dt*.35,0.)
	# Captures time one to rear up in the storm-wall frames.
	var due:bool=_wave_t<=0.
	if game.capture: due=(_last_s<1380. and s>=1380.) or (_last_s<2080. and s>=2080.)
	# The wall breach: a breaker runs through the gap as the cars jump it.
	var hop:Array=track.HOPS[0] if track.HOPS.size() else [-1e6,-1e6]
	var gap_due:bool=_last_s<hop[0]-180. and s>=hop[0]-180.
	if gap_due: _wave_p=-1.
	if stormy and _wave_p<0. and (due or gap_due) and race.countdown<=0. and s>200. and s<track.OCEAN_CURTAIN-260.:
		_wave_p=0.
		_wave_gap=gap_due
		_wave_s=(hop[0]+hop[1])*.5 if gap_due else s+maxf(race.speed,60.)*1.05
		_wave_hit=false
		_wave.visible=true
	if _wave_p>=0.:
		_wave_p+=dt/1.7
		# Rolls in from the sea (+x), rears to full height, throws its lip over and collapses.
		var pr:=_wave_p
		var hgt:=lerpf(.25,1.,smoothstep(0.,.35,pr))*(1.-.75*smoothstep(.55,1.,pr))
		var wx:=lerpf(30.,-8.,smoothstep(0.,.8,pr))
		var base:Transform3D=track.frame(_wave_s)
		var sc:=1.15 if _wave_gap else 1.
		_wave.global_transform=base*Transform3D(Basis.IDENTITY.scaled(Vector3(sc,hgt*sc,1.)),Vector3(wx+(10. if _wave_gap else 0.),(-15. if _wave_gap else 0.)-5.*smoothstep(.55,1.,pr),0.))
		_wave_mat.set_shader_parameter("flash",_flash)
		_wave_body.set_shader_parameter("flash",_flash)
		_lip_spray.emitting=parts and pr>.15 and pr<.7
		if _wave_p>.22 and _wave_p-dt/1.7<=.22 and parts and not _wave_gap:
			# Spray tearing off the top as it rears over the parapet.
			var sp0:CPUParticles3D=_spray[_spray_i%_spray.size()]
			sp0.global_transform=Transform3D(track.frame(_wave_s).basis,track.frame(_wave_s)*Vector3(13.,4.,0.))
			sp0.restart()
			sp0.get_child(0).restart()
			_spray_i+=1
		if not _wave_hit and _wave_p>.55:
			_wave_hit=true
			if not _wave_gap: _wash_t=0.
			_wash.global_transform=track.frame(_wave_s).translated_local(Vector3(0,.06,0)).rotated_local(Vector3.UP,-PI*.5)
			if parts and not _wave_gap:
				for k in 2:
					var sp:CPUParticles3D=_spray[(_spray_i+k)%_spray.size()]
					sp.global_transform=Transform3D(track.frame(_wave_s).basis,track.frame(_wave_s+(k*2-1)*12.)*Vector3(4.,6.,0.))
					sp.restart()
					sp.get_child(0).restart()
				_spray_i+=2
			if absf(s-_wave_s)<70. and not _wave_gap:
				_strike_wet=1.
				if race.sound and race.sound.has_method("wave_strike"): race.sound.wave_strike()
		if _wave_p>=1.:
			_wave_p=-1.
			_wave.visible=false
			_lip_spray.emitting=false
			_wave_t=randf_range(4.,7.)
	if _wash_t<1.:
		_wash_t+=dt/2.2
		_wash.visible=_wash_t<1.
		_wash.material_override.set_shader_parameter("t",_wash_t)
	if _last_s<track.OCEAN_CURTAIN-2. and s>=track.OCEAN_CURTAIN-2. and parts: _plunge.restart()
	var breach:float=track.SUBMERGED[0][1]
	if _last_s<breach-30. and s>=breach-30. and parts:
		for p in _breach_fx: p.restart()
	_last_s=s
	# Capture-only framings: look up at the surface from the shallows, and a low close
	# chase that shows the caustics running over the car body.
	if game.capture and cam:
		if s>=3672. and s<=3693.: cam.rotate_object_local(Vector3.RIGHT,1.0)
		elif s>=3717. and s<=3738.: cam.global_position=cam.global_position.lerp(race.player.global_position+Vector3(0,1.2,0),.45)
	for r in _rotors: r.rotate_object_local(Vector3.BACK,dt*.9)
	var halcyon:=s>10200.
	for mv in _movers:
		var m:MeshInstance3D=mv[0]
		m.visible=halcyon
		if not halcyon: continue
		var ms:float=mv[1]+_time*mv[3]
		ms=10400.+fposmod(ms-10400.,2600.)
		var t=upright(ms,Vector3(mv[2],0,0))
		var fw:Vector3=t.basis.z*(-1. if mv[3]>0. else 1.)
		var y:float=mv[4]+(1.2*sin(_time*.7+mv[2]) if mv[4]>0. else .1*sin(_time*3.+mv[2]))
		m.global_transform=Transform3D(Basis.looking_at(fw).scaled(Vector3.ONE*2.),Vector3(t.origin.x,y+(track.frame(ms).origin.y if mv[4]>0. else 0.),t.origin.z))
	for item in _whales:
		var w:MeshInstance3D=item[0]
		var ws:float=item[1]-_time*6.
		var t=upright(ws,Vector3(item[2],0,0))
		w.global_transform=Transform3D(t.basis.rotated(Vector3.UP,PI).scaled(Vector3.ONE*1.7),Vector3(t.origin.x,track.frame(ws).origin.y+22.+3.*sin(_time*.3),t.origin.z))
		w.visible=absf(ws-s)<500.
	for item in _schools:
		item[0].rotate_y(item[1]*dt)
