extends Node3D
## HEKLA DEEP. Fire and ice in seven realities: a polar-night tundra highway under the
## aurora, a crevasse dive into blue glacier caves, the breakthrough (a glowing membrane
## of ice and a wall of steam) into a volcanic foundry over a magma lake, a tight magma
## tube, a magnetic launch rail up the vent on the back of an eruption, and the caldera
## rim road above the clouds to the observatory.
## Stands in for city.gd under the node name "City" with the same interface as ocean.gd:
## track, mats, models, road_material, glass_deck, set_tier(), configure_bounce(), mist(),
## atmosphere(), zone() and SHOTS. Kit objects come from hekla/hekla_kit.glb by name.
const SHOTS=[60,400,800,1040,1150,1600,2100,2330,2420,2500,2750,2880,3000,3300,3320,3480,3700,3870,4100,4500,4700,4820,4900,5010,5100,5180,5215,5260,5400,5680,5800,5890,5980,6200,6300,6400,6460,6620,6700,7100,7600,8000,8300,8700,9200,9700,9950,10200,10300,10450,10560,10640,10720,10800,10900,11100,11500,12000,12500,12900]   # ascending: main.gd takes them in order
const ZONES=[[-400,"AURORA TUNDRA"],[2300,"CREVASSE DROP"],[2900,"GLACIER INTERIOR"],[4660,"MELTWATER INTAKE"],[4920,"THERMAL LOCK"],[5200,"THE FOUNDRY"],[6240,"BROKEN VIADUCT"],[6520,"THE FOUNDRY"],[8200,"MAGMA TUBE"],[9880,"LAUNCH RAIL"],[9990,"VENT CLIMB"],[10600,"ERUPTION"],[10950,"CALDERA RIM"]]
const KIT_RANGE={
	"BasaltShelf":[520.,false],"IceWell":[340.,true],"SteamTurbine":[600.,true],"FluxCapacitor":[400.,true],
	"Exchanger":[470.,true],"Guard":[420.,false],"MarkerPole":[500.,false],"IceSpire_A":[520.,false],"IceSpire_B":[520.,false],"Icicles":[300.,false],"Crystal_A":[300.,false],"Crystal_B":[260.,false],"Viaduct":[700.,true],"ViaductPier":[900.,false],"Conduit":[600.,false],"Stalactite":[260.,false],"RailGuide":[400.,false],"Boulder_A":[700.,false],"Boulder_B":[700.,false],"SteamVent":[500.,false],"TubeRib":[500.,false],"IceRib":[500.,false],"RailRing":[700.,false]}
const CELL=192.
const MOUTH=2900.      # the crevasse closes over the road
const WELLS=[3130.,3350.,3510.,3740.,3900.,4070.,4340.,4510.]
const TUBE=8200.       # foundry narrows into the magma tube
const RAIL=9880.       # launch rail begins
const LAKE_DROP=11.5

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
var _last_s=0.
var _sky:ShaderMaterial
var _lake_y=0.
var _lamps_ice=[]      # [s, side] of light buried in the ice
var _halls=[]          # s of the widest glacier halls
var _falls=[]          # [Vector3 foot, height]
var _lights=[]         # [OmniLight3D, s]
var _up:DirectionalLight3D
var _haze:ColorRect
var _haze_mat:ShaderMaterial
var _membrane:ShaderMaterial
var _snow=[]
var _embers:CPUParticles3D
var _fall:CPUParticles3D
var _impellers=[]
var _arms=[]          # [node, gantry transform, phase]
var _ladles=[]        # [node, from, to, phase]
var _drips:CPUParticles3D
var _shards:CPUParticles3D
var _bombs=[]
var _bomb_t=-1.
var _bolts=[]
var _bolt_light:OmniLight3D
var _flash=0.
var _headlamps=[]
var _steam_wall=[]
var _rock:ShaderMaterial
var _ice:ShaderMaterial
var _thunder_ok:=true

func zone(s:float)->String:
	var zone_name=ZONES[0][1]
	for z in ZONES:
		if s>=z[0]: zone_name=z[1]
	return zone_name

# ---- assets -----------------------------------------------------------------
func load_assets():
	var path="res://hekla/hekla_kit.glb"
	if ResourceLoader.exists(path):
		var root=load(path).instantiate()
		for item in root.find_children("*","MeshInstance3D",true,false):
			if not item.mesh: continue
			_adopt(item.mesh)
			_split(str(item.name),item.mesh)
		root.free()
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

# Glass and clear ice go into "<id>_glass", which casts no shadow.
func _split(id:String,m:Mesh):
	var solid=ArrayMesh.new()
	var glass=ArrayMesh.new()
	for i in m.get_surface_count():
		var mat=m.surface_get_material(i)
		var is_glass:bool=mat and (mat.resource_name.begins_with("glass_") or mat.resource_name=="ice_clear")
		var into=glass if is_glass else solid
		into.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,m.surface_get_arrays(i))
		into.surface_set_material(into.get_surface_count()-1,mat)
	models[id]=solid if solid.get_surface_count() else m
	if glass.get_surface_count() and solid.get_surface_count(): models[id+"_glass"]=glass

var _swap={}
func _adopt(m:Mesh):
	for i in m.get_surface_count():
		var src=m.surface_get_material(i)
		if not src is BaseMaterial3D: continue
		var id:String=src.resource_name
		if id=="ice_frost":
			if not _swap.has(id):
				var ice=ShaderMaterial.new()
				ice.shader=load("res://hekla_ice.gdshader")
				ice.set_shader_parameter("slab",true)
				ice.set_shader_parameter("rock_a",load("res://surfaces/nature/rock_albedo.png"))
				_swap[id]=ice
			m.surface_set_material(i,_swap[id])
		elif id=="ice_clear" or id=="lava_flow":
			if not _swap.has(id):
				var g=ShaderMaterial.new()
				g.resource_name=id
				g.shader=load("res://hekla_clear.gdshader" if id=="ice_clear" else "res://hekla_lava.gdshader")
				if id=="lava_flow":
					g.set_shader_parameter("scale",.3)
					g.set_shader_parameter("speed",16.)
					g.set_shader_parameter("crusted",.2)
				_swap[id]=g
			m.surface_set_material(i,_swap[id])
		elif id.begins_with("glass_"):
			src.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
			src.albedo_color.a=minf(src.albedo_color.a,.25)
			src.roughness=.04
			src.cull_mode=BaseMaterial3D.CULL_DISABLED
		elif id.begins_with("emit_"):
			src.cull_mode=BaseMaterial3D.CULL_DISABLED
			src.emission_enabled=true
			if src.emission==Color.BLACK: src.emission=src.albedo_color
			src.emission_energy_multiplier=2.2 if id=="emit_plasma" else maxf(src.emission_energy_multiplier,5.)

func mesh(id:String)->Mesh:
	if not models.has(id):
		print("Hekla missing mesh ",id)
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
	return track.airborne(s)

# True if a thing of radius r at world point p stays out of the racing corridor near s.
func clear(s:float,p:Vector3,r:float)->bool:
	for k in range(-60,61,6):
		var o:Vector3=track.frame(s+k).origin
		if Vector2(p.x-o.x,p.z-o.z).length()<12.5+r: return false
	return true

func n1(x:float)->float: return _noise.get_noise_2d(x,91.7)
func n2(x:float,y:float)->float: return _noise.get_noise_2d(x,y)

# ---- shapes of the seven realities ------------------------------------------------
# Open ground. World-X offset d from the road centre at course distance s (rows are sheared
# along world X, never perpendicular, so the ribbon cannot fold on the inside of a bend).
func tundra_h(s:float,d:float)->Array:
	var a=absf(d)
	# Past the lip the road is gone: the crevasse floor lies at the landing level.
	var road_height:float=track._altitude(2540. if s>2300. and s<2540. else s)
	# ...and under the flight the chasm falls away another 70 m into the dark.
	var pit:float=sqrt(sin(PI*(s-2300.)/240.)) if s>2300. and s<2540. else 0.
	road_height-=70.*pit
	var hills=maxf(0.,n2(s*.25+300.,d*.25))*smoothstep(170.,480.,a)
	var plateau=119.+4.*n2(s*.5,d*.5)*smoothstep(16.,110.,a)+1.2*n2(s*3.,d*3.)*smoothstep(13.,40.,a)+150.*hills
	var depth=maxf(0.,plateau-road_height)
	var k=smoothstep(13.,13.+lerpf(12.,7.,smoothstep(2.,20.,depth)),a)
	var ice=smoothstep(3.,14.,depth)*smoothstep(.02,.5,k)*(1.-smoothstep(.97,1.,k)*.6)
	var h:float=lerpf(road_height-1.,plateau,k)
	return [h,Color(smoothstep(.2,.45,hills),maxf(ice,pit),0.,1.-.93*minf(pit*2.,1.)*smoothstep(plateau-18.,plateau-75.,h))]

func summit_h(s:float,d:float)->Array:
	var a=absf(d)
	var road_height:float=track._altitude(s)
	var n=n2(s*.8,d*.8)
	var bowl=smoothstep(10590.,10680.,s)*(1.-smoothstep(10880.,10952.,s))
	var out=maxf(0.,a-15.)
	var h:float
	if d>0.: h=road_height-1.-out*(.5+.25*n)-8.*absf(n2(s*2.,d*2.))*smoothstep(0.,30.,out)
	else: h=maxf(road_height-1.-out*(1.05+.3*n)-6.*absf(n2(s*2.,d*2.))*smoothstep(0.,20.,out),road_height-320.+4.*n)
	# The observatory terrace by the finish.
	var pad=smoothstep(12760.,12860.,s)*smoothstep(10.,24.,d)*(1.-smoothstep(120.,170.,d))
	h=lerpf(h,road_height-1.,pad)
	h=lerpf(h,road_height-104.+6.*n,bowl*(1.-smoothstep(90.,200.,a)*.6))
	# Crater walls: broken terraces and crags instead of a smooth slope.
	h+=bowl*smoothstep(20.,60.,a)*(16.*absf(n2(s*1.6+40.,d*1.6))+floorf(n2(s*.7,d*.7)*4.)*5.)
	var floor_heat=bowl*smoothstep(road_height-70.,road_height-92.,h) if d<0. else 0.
	var rock=clampf(.25+smoothstep(.1,.5,absf(n))+smoothstep(20.,90.,out)*.3+bowl-pad*.5,0.,1.)
	return [h,Color(rock,0.,.15*maxf(floor_heat,bowl*smoothstep(road_height-40.,road_height-68.,h)))]

# Glacier cave radius at angle a (0 right, PI/2 up).
func ice_hall(s:float)->float:
	return smoothstep(.05,.3,n1(s*.55))*smoothstep(MOUTH+150.,MOUTH+300.,s)*(1.-smoothstep(4850.,5000.,s))
func well_bay(s:float)->float:
	for at in WELLS:
		if absf(s-at)<48.: return 1.-smoothstep(7.,48.,absf(s-at))
	return 0.

func ice_r(s:float,a:float)->float:
	var r:=19.5+18.*ice_hall(s)+2.6*n2(s*2.2+cos(a)*40.,sin(a)*60.)+1.5*n2(s*9.,a*40.)
	# A bored chamber leaves room for the auger heads and pipe elbows.
	return lerpf(r,26.5+.25*n2(s,a*10.),well_bay(s))
func ice_point(s:float,a:float)->Vector3:
	var r=ice_r(s,a)
	return Vector3(cos(a)*r,maxf(sin(a)*r*.86+4.,-1.4-.5*absf(n2(s*5.,cos(a)*50.))),0.)

func tube_w(s:float)->float: return smoothstep(TUBE,TUBE+60.,s)
func tube_point(s:float,a:float)->Vector3:
	# Magma tube, then the vent widening toward the crater.
	var vent=smoothstep(RAIL,RAIL+200.,s)
	var r=17.+2.4*n2(s*2.6+cos(a)*50.,sin(a)*70.)+1.2*n2(s*11.,a*40.)+9.*vent+16.*smoothstep(10480.,10600.,s)
	var chan=1.-vent
	var x=cos(a)*r+3.6*chan
	var floor_y=-1.5 if x<12.6 or chan<.5 else -7.5
	return Vector3(x,maxf(sin(a)*r*lerpf(.92,1.,vent)+lerpf(3.,3.4,vent),floor_y-.4*absf(n2(s*5.,x*4.))),0.)

# Foundry cavern: centre line smoothed over half a kilometre so wide walls never fold.
func axis(s:float)->Vector3:
	var p=Vector3.ZERO
	for k in range(-5,6): p+=track.frame(clampf(s+k*50.,track.HEKLA_BREACH,TUBE)).origin
	return p/11.
func cavern(s:float)->Array:
	var e=smoothstep(0.,220.,s-track.HEKLA_BREACH)*smoothstep(0.,220.,TUBE-s)
	var o:Vector3=track.frame(s).origin
	var c=o.lerp(axis(s),e)
	var w=lerpf(21.,maxf(170.+60.*n1(s*.4),absf(o.x-c.x)+90.),e)
	var h=lerpf(21.,135.+40.*n1(s*.3+50.),e)
	c.y=lerpf(o.y+3.5,_lake_y+h*.25,e)
	return [c,w,h,e]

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
	road_material.set_shader_parameter("guide_light", Vector3(1.,.24,.055))
	var noise=FastNoiseLite.new()
	noise.frequency=.085
	var tex=NoiseTexture2D.new()
	tex.noise=noise
	tex.seamless=true
	road_material.set_shader_parameter("grain",tex)
	road_material.set_shader_parameter("micro",load("res://surfaces/asphalt.png"))
	road_material.set_shader_parameter("weather",1.)
	road_material.set_shader_parameter("alpine",1.)
	n.material_override=road_material
	add_child(n)
	var body=StaticBody3D.new()
	var shape=CollisionShape3D.new()
	shape.shape=n.mesh.create_trimesh_shape()
	body.add_child(shape)
	add_child(body)

# ---- kit placement (scanned by tools/clearance.gd) -----------------------------
func _plan():
	_lake_y=track._altitude(5250.)-LAKE_DROP   # the deck dips to within 2 m of the melt in the troughs
	_halls.clear()
	_lamps_ice.clear()
	var best=0.
	for s in range(int(MOUTH)+200,4950,20):
		var h=ice_hall(s)
		if h>.9 and s-best>170.:
			best=s
			_halls.append(float(s))
	for i in 17:
		_lamps_ice.append([MOUTH+90.+i*132.+40.*n1(i*77.),1 if i%2==0 else -1])

func structures():
	_plan()
	var rng=RandomNumberGenerator.new()
	rng.seed=hash([track.course_seed,"hekla"])
	var breach:float=track.HEKLA_BREACH
	# Tundra highway: heated barriers, marker poles, the collider beamline, geothermal stations.
	for s in range(-240,int(MOUTH)-12,12):
		if s+12<=2300 or s>=2540: place("Guard",track.frame(s+6.))
		if s%48==0 and s<2280:
			for side in [-1,1]: place("MarkerPole",upright(s,Vector3(side*14.6,-.6,0)))
	place("FinishArch",track.frame(0.))
	place("ColliderGate",upright(1150.))
	for i in 5:
		var s=[420.,900.,1500.,1900.,2250.][i]
		var d=[190.,-240.,260.,-170.,210.][i]
		var t=upright(s,Vector3(d,0,0))
		t.origin.y=tundra_h(s,t.origin.x-track.frame(s).origin.x)[0]-.5
		place("GeoStation",t.rotated_local(Vector3.UP,[.4,2.6,-.5,3.3,.2][i]))
	for i in 4:
		var s=300.+i*560.
		var t=upright(s,Vector3([-120.,150.,-200.,110.][i],0,0))
		t.origin.y=tundra_h(s,t.origin.x-track.frame(s).origin.x)[0]-.5
		place("RadioMast",t)
	for i in 420:
		var s=rng.randf_range(-200,MOUTH-20.)
		var d=rng.randf_range(24,330)*(1 if rng.randf()<.5 else -1)
		var o:Vector3=track.frame(s).origin
		var g=tundra_h(s,d)
		if g[1].g>.05: continue
		var t=Transform3D(Basis(Vector3.UP,rng.randf()*TAU),Vector3(o.x+d,g[0]-.4,o.z))
		var sc=rng.randf_range(.7,2.2)
		if not clear(s,t.origin,12.*sc): continue
		place(["IceSpire_A","IceSpire_B","Boulder_A"][rng.randi_range(0,2)],t.scaled_local(Vector3.ONE*sc))
	# Glacier interior.
	for s in range(int(MOUTH)+60,int(breach)-520,120): place("IceRib",track.frame(s))
	for s in _halls:
		if s<track.HEKLA_INTAKE: place("IceBridge",track.frame(s))
	for i in 150:
		var s=rng.randf_range(MOUTH+20.,breach-40.)
		var a=rng.randf_range(.3,.7)*PI
		if s<breach-380.: place("Icicles",(track.frame(s)*Transform3D(Basis(Vector3.UP,rng.randf()*TAU),ice_point(s,a)-Vector3(0,.4,0))).scaled_local(Vector3.ONE*rng.randf_range(.7,1.5)))
	for i in 260:
		var s=rng.randf_range(MOUTH+20.,breach-30.)
		var side=1 if rng.randf()<.5 else -1
		var wall=absf(ice_point(s,0. if side>0 else PI).x)
		if wall<23.5 or well_bay(s)>.6 or s>track.HEKLA_INTAKE: continue
		var x=side*rng.randf_range(20.,wall-2.5)
		var big=rng.randf()<.45
		place("Crystal_A" if big else "Crystal_B",(track.frame(s)*Transform3D(Basis(Vector3.UP,rng.randf()*TAU),Vector3(x,-1.6,0))).scaled_local(Vector3.ONE*rng.randf_range(.8,1.7 if big else 2.2)))
	for i in 12:
		var s=MOUTH+160.+i*178.+rng.randf_range(-30,30)
		var side=1 if i%2==0 else -1
		var wall=absf(ice_point(s,0. if side>0 else PI).x)
		if wall<19.: continue
		if s<breach-420. and well_bay(s)<.4: place("FrozenFall",(track.frame(s)*Transform3D(Basis(Vector3.UP,-side*PI*.5),Vector3(side*(wall+3.5),-1.8,0))).scaled_local(Vector3.ONE*maxf(1.,wall/26.)))
	for l in _lamps_ice:
		var wall=absf(ice_point(l[0],0. if l[1]>0 else PI).x)
		if l[0]<track.HEKLA_INTAKE and well_bay(l[0])<.6: place("ResearchPod",track.frame(l[0])*Transform3D(Basis(Vector3.UP,PI if l[1]>0 else 0.),Vector3(l[1]*(wall-.6),5.5,0)))
	# Melt bores are anchored in the cave floor with their headers entering the wall.
	for i in WELLS.size():
		var at:float=WELLS[i]
		var side:=1 if i%2==0 else -1
		var bore:Transform3D=track.frame(at).translated_local(Vector3(side*18.4,-1.3,0))
		_glow(bore*Vector3(-side*4.,9.,6.),Color("a6ecff"),28.,8.,at)
		place("IceWell",bore.rotated_local(Vector3.UP,PI if side<0 else 0.))
	# Paired condenser banks flank a clear 26 m bore. Cold feed, then hot return.
	for i in 9:
		var at:float=track.HEKLA_INTAKE+24.+60.*i
		var heat:float=track.hekla_heat(at)
		var frame:Transform3D=track.frame(at)
		place("IceRib" if i<4 else "TubeRib",frame)
		for side in [-1,1]:
			for dz in [-12.,0.,12.]:
				var bank:Transform3D=track.frame(at+dz).translated_local(Vector3(side*15.7,0,0))
				place("Exchanger",bank.rotated_local(Vector3.UP,PI if side<0 else 0.))
		_glow(frame*Vector3(0,10,0),Color("70eaff").lerp(Color("ff8835"),heat),41.,5.,at)
	place("BreachGate",track.frame(breach-1.))
	# The foundry: heat-shielded viaduct over the magma lake.
	for s in range(int(breach)+4,int(TUBE)-6,12):
		var e:float=cavern(s)[3]
		if e>.12 and not track.airborne(s+6.) and (s+6<6356 or s+6>6524):
			place("Viaduct",track.frame(s+6.))
			if (s-int(breach))%48==4:
				var top=upright(s)
				var pier_length=top.origin.y-2.4-_lake_y+6.
				place("ViaductPier",Transform3D(top.basis.scaled(Vector3(1,pier_length/10.,1)),Vector3(top.origin.x,_lake_y-6.,top.origin.z)))
		if (s-int(breach))%24==4 and e>.5:
			for side in [-1,1]: place("Conduit",track.frame(s)*Transform3D(Basis.IDENTITY,Vector3(side*31.,-3.2,0)))
	var k:=0
	for s in range(int(breach)+330,int(TUBE)-260,210):
		k+=1
		var side=1 if k%2==0 else -1
		var cv=cavern(s)
		var room:float=cv[1]-absf(track.frame(s).origin.x-cv[0].x)
		var t=upright(s,Vector3(side*minf(rng.randf_range(58,84),room-30.),0,0))
		t.origin.y=_lake_y-1.
		place("Crucible",t.rotated_local(Vector3.UP,PI*.5-side*PI*.5+rng.randf_range(-.3,.3)))
		var t2=upright(s+105.,Vector3(-side*minf(rng.randf_range(100,135),room-45.),0,0))
		t2.origin.y=_lake_y-6.
		place("Smelter",t2.rotated_local(Vector3.UP,(PI*.5 if side>0 else -PI*.5)+rng.randf_range(-.4,.4)).scaled_local(Vector3.ONE*rng.randf_range(.9,1.25)))
		if k%3==1: place("Gantry",track.frame(s+60.))
	# Closed-loop steam drives the launch grid. Face the intakes towards oncoming traffic.
	for i in 8:
		var at:=5450.+i*344.
		var side:=1 if i%2==0 else -1
		var turbine:=upright(at,Vector3(side*49.,11.,0))
		place("SteamTurbine",turbine.rotated_local(Vector3.UP,-side*.62))
	# Mark each extra Flux takeoff and landing with paired storage stacks.
	for span in track.flux_spans:
		for at in [span[0]-18.,span[1]+18.]:
			for side in [-1,1]:
				place("FluxCapacitor",upright(at,Vector3(side*21.,-1.,0)))
	# Cooled crust breaks into columnar shelves above the melt.
	for i in 17:
		var at:=5520.+i*149.
		var side:=1 if i%2==0 else -1
		var shelf:=upright(at,Vector3(side*(40.+i%4*7.),0,0))
		shelf.origin.y=_lake_y-2.
		place("BasaltShelf",shelf.rotated_local(Vector3.UP,1.1+.33*sin(i)).scaled_local(Vector3(1.,.7+.3*cos(i*2.),1.)))
	# The broken span: torn deck ends either side, the fallen pieces half sunk in the lake.
	place("ViaductBreak",track.frame(6362.))
	place("ViaductBreak",track.frame(6518.)*Transform3D(Basis(Vector3.UP,PI),Vector3.ZERO))
	for i in 3:
		var ft=upright(6400.+i*42.,Vector3([-9.,14.,-4.][i],0,0))
		ft.origin.y=_lake_y-1.+i*.6
		place("Viaduct",ft*Transform3D(Basis.from_euler(Vector3([.32,-.2,.5][i],[.5,-.9,.2][i],[.22,-.4,.12][i])),Vector3.ZERO))
	for i in 4:
		var bt=upright(6385.+i*36.,Vector3([12.,-15.,5.,-8.][i],0,0))
		bt.origin.y=_lake_y+[1.5,.5,2.,.8][i]
		place("ViaductBreak",bt*Transform3D(Basis.from_euler(Vector3([-.5,.7,-.3,.9][i],i*1.9,[.3,-.25,.5,-.4][i])),Vector3.ZERO))
		var pt=upright(6392.+i*34.,Vector3([-3.,6.,-10.,9.][i],0,0))
		pt.origin.y=_lake_y-4.
		place("ViaductPier",pt*Transform3D(Basis.from_euler(Vector3([.25,-.4,.15,.5][i],0,[-.3,.2,.45,-.15][i])).scaled(Vector3(1,[1.1,.7,1.4,.9][i],1)),Vector3.ZERO))
	# Lamps and ice far down the crevasse, to give the fall its depth.
	for i in 5:
		var cs:float=2335.+i*44.
		var ct=upright(cs,Vector3([-6.,7.,-3.,8.,-7.][i],0,0))
		ct.origin.y=tundra_h(cs,0.)[0]
		place("Crystal_A",ct.scaled_local(Vector3.ONE*2.6))
	# Cold work lights over the deck, a lit steel hall between the few real heat sources.
	for s in range(int(breach)+300,int(TUBE)-150,150):
		_glow(track.frame(s)*Vector3(17. if s%300<150 else -17.,16.,0),Color(.7,.86,1.),75.,7.,s)
	for pair in [[6350.,95.],[7450.,-100.]]:
		var t=upright(pair[0],Vector3(pair[1],0,0))
		t.origin.y=_lake_y-1.
		place("FusionCore",t.scaled_local(Vector3.ONE*1.3))
	# Magma tube ribs and stalactites; the launch rail up the vent.
	for s in range(int(TUBE)+40,int(RAIL)-20,48): place("TubeRib",track.frame(s))
	for i in 110:
		var s=rng.randf_range(TUBE+30.,RAIL+60.)
		var a=rng.randf_range(.3,.7)*PI
		place("Stalactite",(track.frame(s)*Transform3D(Basis(Vector3.UP,rng.randf()*TAU),tube_point(s,a)-Vector3(0,.5,0))).scaled_local(Vector3.ONE*rng.randf_range(.8,1.6)))
	for s in range(int(RAIL)-4,int(track.GAP_START)-6,12):
		place("RailGuide",track.frame(s+6.))
		if (s-int(RAIL))%(96 if s>9990 and s<10360 else 24)==8: place("RailRing",track.frame(s))  # sparse on the climb so strata, cables and sky show
	# Caldera rim: barriers, fumaroles, boulders, the observatory at the line.
	for s in range(int(track.GAP_END)+10,13300,12):
		place("Guard",track.frame(s+6.))
		if (s-int(track.GAP_END))%48==10:
			for side in [-1,1]: place("MarkerPole",upright(s,Vector3(side*14.6,-.6,0)))
	for i in 300:
		var s=rng.randf_range(track.GAP_END-40.,13300.)
		var d=rng.randf_range(17,150)*(1 if rng.randf()<.6 else -1)
		if d<0.: d=maxf(d,-60.)
		var o:Vector3=track.frame(s).origin
		var vent=i<46
		if vent: d=clampf(d,-34.,70.)
		if s>12740. and d>8. and d<170.: continue
		var t=Transform3D(Basis(Vector3.UP,rng.randf()*TAU),Vector3(o.x+d,summit_h(s,d)[0]-(0. if vent else .5),o.z))
		var bs:float=rng.randf_range(.8,1.6) if vent else rng.randf_range(.6,2.6)
		if not clear(s,t.origin,3.6*bs): continue
		place("SteamVent" if vent else ("Boulder_A" if i%2==0 else "Boulder_B"),t.scaled_local(Vector3.ONE*bs))
	# Crags round the crater: boulders the size of houses, half buried in the walls.
	for i in 70:
		var s=rng.randf_range(track.GAP_START-20.,track.GAP_END+10.)
		var d=rng.randf_range(30,260)*(1 if rng.randf()<.5 else -1)
		var o:Vector3=track.frame(s).origin
		var sc=rng.randf_range(4.,11.)
		var ct=Transform3D(Basis.from_euler(Vector3(rng.randf_range(-.4,.4),rng.randf()*TAU,rng.randf_range(-.4,.4))),Vector3(o.x+d,summit_h(s,d)[0]-sc*.6,o.z))
		if ct.origin.y<track._altitude(10770.)-90.: ct.origin.y=track._altitude(10770.)-88.
		if not clear(s,ct.origin,4.*sc): continue
		place("Boulder_A" if i%2==0 else "Boulder_B",ct.scaled_local(Vector3(sc,sc*rng.randf_range(1.,1.8),sc)))
	var ot=upright(12930.,Vector3(78.,0,0))
	ot.origin.y=track._altitude(12930.)-1.2
	place("Observatory",ot.rotated_local(Vector3.UP,-.9))
	for i in 3:
		var dt=upright(12790.+i*50.,Vector3(38.+i*26.,0,0))
		dt.origin.y=track._altitude(12790.+i*50.)-1.2
		place("Dish",dt.rotated_local(Vector3.UP,2.2+i*.5).scaled_local(Vector3.ONE*(1.+i*.3)))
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
	print("Hekla instances ",instances)

# ---- surfaces -------------------------------------------------------------------
# rows: Array of Array of [Vector3, Color]. Committed in 32-row chunks for culling.
func _skin(rows:Array,mat:Material,closed:bool,inward:bool,shadow:=false):
	var n:int=rows[0].size()
	var j0:=0
	while j0<rows.size()-1:
		var st=SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for j in range(j0,mini(j0+32,rows.size()-1)):
			for i in (n if closed else n-1):
				var q=[rows[j][i],rows[j][(i+1)%n],rows[j+1][(i+1)%n],rows[j+1][i]]
				for k in ([0,1,2,0,2,3] if inward else [0,2,1,0,3,2]):
					st.set_color(q[k][1])
					st.add_vertex(q[k][0])
		st.generate_normals()
		var node=MeshInstance3D.new()
		node.mesh=st.commit()
		node.material_override=mat
		node.gi_mode=GeometryInstance3D.GI_MODE_STATIC
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		j0+=32

const LAT=[-620.,-470.,-350.,-260.,-195.,-145.,-105.,-76.,-56.,-42.,-33.,-27.,-23.,-20.,-17.5,-15.5,-14.,-13.,0.,13.,14.,15.5,17.5,20.,23.,27.,33.,42.,56.,76.,105.,145.,195.,260.,350.,470.,620.]
func _ground(s0:int,s1:int,fn:Callable,mat:Material):
	var rows=[]
	for s in range(s0,s1+1,8):
		var o:Vector3=track.frame(s).origin
		var row=[]
		for d in LAT:
			var g=fn.call(float(s),d)
			row.append([Vector3(o.x+d,g[0],o.z),g[1]])
		rows.append(row)
	_skin(rows,mat,false,false)

func _tex(m:ShaderMaterial):
	for k in ["snow","rock"]:
		m.set_shader_parameter(k+"_a",load("res://surfaces/nature/"+k+"_albedo.png"))
		m.set_shader_parameter(k+"_n",load("res://surfaces/nature/"+k+"_normal.png"))

func terrain():
	var snow=ShaderMaterial.new()
	snow.shader=load("res://hekla_snow.gdshader")
	_tex(snow)
	mats.snow=snow
	_ground(-240,int(MOUTH)+8,tundra_h,snow)
	_ground(int(track.GAP_START)-40,13304,summit_h,snow)
	_ice=ShaderMaterial.new()
	_ice.shader=load("res://hekla_ice.gdshader")
	_ice.set_shader_parameter("rock_a",load("res://surfaces/nature/rock_albedo.png"))
	_rock=ShaderMaterial.new()
	_rock.shader=load("res://hekla_rock.gdshader")
	var shelf=_rock.duplicate()
	_tex(shelf)
	shelf.set_shader_parameter("shelf",true)
	mesh("BasaltShelf").surface_set_material(0,shelf)
	_tex(_rock)
	var breach:float=track.HEKLA_BREACH
	# Glacier cave: rings square to the road. Buried lamps, aurora through the thin roof near
	# the mouth and in the high halls, furnace light in the last 250 m.
	var rows=[]
	const N=40
	for s in range(int(MOUTH)-6,int(breach)+1,3):
		var f:Transform3D=track.frame(s)
		var row=[]
		for i in N:
			var a=TAU*i/N
			var p=ice_point(s,a)
			var lamp:=0.
			for l in _lamps_ice:
				lamp=maxf(lamp,exp(-pow((s-l[0])/26.,2.))*smoothstep(-.2,.6,cos(a)*l[1])*(1.-smoothstep(0.,1.,sin(a))*.5))
			var roof=smoothstep(.3,.95,sin(a))
			var sky=roof*maxf(1.-smoothstep(MOUTH,MOUTH+260.,s),.8*ice_hall(s)*smoothstep(.2,.6,n1(s*1.7+30.)))
			var heat=smoothstep(track.HEKLA_INTAKE,breach-70.,s)
			var frost=smoothstep(-.2,-.75,sin(a))
			row.append([f*p,Color(heat,lamp,frost,sky)])
		rows.append(row)
	_skin(rows,_ice,true,false)
	# Headwall round the cave mouth, closing the trench.
	var f0:Transform3D=track.frame(MOUTH-6.)
	var wall=[[],[]]
	for i in N+1:
		var a=TAU*i/N
		var p=ice_point(MOUTH-6.,a)
		wall[0].append([f0*p,Color(0,0,.3,.15)])
		# Stop at the plateau: left free it stood 100 m over the tundra as a dome.
		var top:Vector3=f0*(p+Vector3(cos(a),maxf(sin(a),-.05),0)*130.)
		top.y=minf(top.y,116.)
		wall[1].append([top,Color(0,0,.6,.15)])
	_skin(wall,_ice,false,true)
	# Foundry cavern: arches in world X-Y about the smoothed axis.
	rows=[]
	const M=N
	for s in range(int(breach),int(TUBE)+1,12):
		var cv=cavern(s)
		var c:Vector3=cv[0]
		var row=[]
		for i in M:
			var a=TAU*i/M
			var bump=1.+lerpf(.02,.22,cv[3])*n2(s*1.3+cos(a)*90.,sin(a)*120.)+lerpf(0.,.07,cv[3])*n2(s*6.,a*60.)
			var p=c+Vector3(cos(a)*cv[1]*bump,sin(a)*cv[2]*bump,0.)
			if cv[3]<.2: p.y=maxf(p.y,track.frame(s).origin.y-1.6)
			if s==breach: p=track.frame(s)*ice_point(s,a)
			var low=1.-smoothstep(_lake_y,_lake_y+90.,p.y)
			row.append([p,Color(.75*low*low,.12+.6*low*low,0.)])
		rows.append(row)
	_skin(rows,_rock,true,false)
	# Magma tube and vent.
	rows=[]
	for s in range(int(TUBE),int(track.GAP_START)+7,6):
		var f:Transform3D=track.frame(s)
		var row=[]
		for i in N:
			var a=TAU*i/N
			var p=tube_point(s,a)
			var rise=smoothstep(RAIL,track.GAP_START,s)
			row.append([f*p,Color(lerpf(.75+.25*n2(s*2.,a*25.),.5,rise),.5+.5*smoothstep(4.,-6.,p.y),smoothstep(10540.,10600.,s)*.5)])
		rows.append(row)
	_skin(rows,_rock,true,false)

func _lava(world:bool,uv_scale:float,speed:float,crusted:float)->ShaderMaterial:
	var m=ShaderMaterial.new()
	m.shader=load("res://hekla_lava.gdshader")
	m.set_shader_parameter("world",world)
	m.set_shader_parameter("scale",uv_scale)
	m.set_shader_parameter("speed",speed)
	m.set_shader_parameter("crusted",crusted)
	return m

func lava():
	var breach:float=track.HEKLA_BREACH
	var rng=RandomNumberGenerator.new()
	rng.seed=hash([track.course_seed,"lava"])
	# The magma lake fills the cavern floor.
	var lake=_lava(true,.032,1.,.62)
	lake.set_shader_parameter("heat",.5)
	var rows=[]
	for s in range(int(breach)+40,int(TUBE)-39,24):
		var cv=cavern(s)
		var row=[]
		for k in 9:
			var x=lerpf(-1.25,1.25,k/8.)*cv[1]
			row.append([Vector3(cv[0].x+x,_lake_y,cv[0].z),Color.WHITE])
		rows.append(row)
	_skin(rows,lake,false,false)
	# Lava falls down the cavern walls, each with its glow.
	var fall=_lava(false,.11,22.,.12)
	fall.set_shader_parameter("edge_fade",true)
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 14:
		var s=breach+300.+i*190.+rng.randf_range(-40,40)
		var side=1 if i%2==0 else -1
		var cv=cavern(s)
		var top:float=cv[2]*rng.randf_range(.45,.7)
		var a=asin(clampf(top/cv[2],0.,.95))
		var x:float=cv[1]*cos(a)*.93
		var w=rng.randf_range(9,20)
		var foot=Vector3(cv[0].x+side*(x+10.),_lake_y-.5,cv[0].z)
		var lip=Vector3(cv[0].x+side*(x+16.),cv[0].y+top,cv[0].z)
		var path:=Curve3D.new()
		path.add_point(lip+Vector3(side*9,4,0),Vector3.ZERO,Vector3(-side*5,1,0))
		path.add_point(lip.lerp(foot,.14)+Vector3(-side*4,0,0),Vector3(side*2,14,0),Vector3(0,-14,0))
		path.add_point(foot+Vector3(-side*3,0,0))
		var run:=path.get_baked_length()
		# A main tongue and two thin runnels, pinched at the lip, wandering and spreading as they drop.
		for strand in [[0.,w],[w*1.15,w*.2],[-w*.9,w*.13]]:
			for j in 16:
				for c in 8:
					var q=[]
					for jj in [j,j+1]:
						var at:float=jj/16.
						var span:float=strand[1]*lerpf(.42,1.2,at)*(1.+.07*sin(jj*1.1+i)+.06*sin(jj*2.9+i*2.))
						var p:Vector3=path.sample_baked(at*run)+Vector3(0,0,strand[0]*(.55+.45*at)+strand[1]*.08*sin(jj*.55+i*3.+strand[0]))
						for cc in [c,c+1]:
							var u:float=cc/8.
							q.append([p+Vector3(-side*span*.5*sin(PI*u),0,(u-.5)*2.*span),Vector2(u*2.*strand[1]+strand[0],at*run),Vector2(u,0)])
					for k2 in [0,1,3,0,3,2]:
						st.set_uv(q[k2][1])
						st.set_uv2(q[k2][2])
						st.add_vertex(q[k2][0])
		_falls.append([foot,cv[0].y+top-_lake_y])
		_glow(foot+Vector3(-side*14,22,0),Color(1.,.38,.08),260.,26.,s)
	st.generate_normals()
	var fm=MeshInstance3D.new()
	fm.mesh=st.commit()
	fm.material_override=fall
	fm.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fm)
	# The channel beside the road in the magma tube, rising toward the deck.
	var chan=_lava(false,.16,9.,.32)
	st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in range(int(TUBE)+20,int(RAIL)+60,6):
		var q=[]
		for ss in [s,s+6]:
			var y=lerpf(-6.,-.9,smoothstep(TUBE+60.,RAIL-80.,ss))-5.*smoothstep(RAIL-10.,RAIL+60.,ss)
			var f:Transform3D=track.frame(ss)
			q.append([f*Vector3(12.6,y,0),Vector2(0,ss)])
			q.append([f*Vector3(24.,y,0),Vector2(11.4,ss)])
		for k2 in [0,2,1,1,2,3]:
			st.set_uv(q[k2][1])
			st.add_vertex(q[k2][0])
	st.generate_normals()
	var cm=MeshInstance3D.new()
	cm.mesh=st.commit()
	cm.material_override=chan
	cm.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(cm)
	# Crater floor under the eruption jump.
	var pool=MeshInstance3D.new()
	pool.mesh=PlaneMesh.new()
	pool.mesh.size=Vector2(520,520)
	pool.material_override=_lava(true,.035,1.4,.62)
	var mid:Vector3=track.frame(10770.).origin
	pool.position=Vector3(mid.x-60.,track._altitude(10770.)-86.,mid.z)
	pool.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pool)

func _glow(at:Vector3,c:Color,range_m:float,energy:float,s:float):
	var l=OmniLight3D.new()
	l.light_color=c
	l.omni_range=range_m
	l.light_energy=energy
	l.omni_attenuation=1.4
	l.shadow_enabled=false
	l.position=at
	l.visible=false
	add_child(l)
	_lights.append([l,s])

# ---- steam, fog and ash as noise sheets -----------------------------------------------
func _sheets(items:Array,size:Vector2,range_end:float,p:Dictionary)->ShaderMaterial:
	var m=ShaderMaterial.new()
	m.shader=load("res://hekla_steam.gdshader")
	for k in p: m.set_shader_parameter(k,p[k])
	var q=QuadMesh.new()
	q.size=size
	q.center_offset=Vector3(0,size.y*.5,0) if p.get("column",true) else Vector3.ZERO
	q.material=m
	var cells={}
	for it in items:
		var key=Vector2i(floori(it[0].origin.x/CELL),floori(it[0].origin.z/CELL))
		if not cells.has(key): cells[key]=[]
		cells[key].append(it)
	for key in cells:
		var mm=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_colors=true
		mm.mesh=q
		mm.instance_count=cells[key].size()
		for i in mm.instance_count:
			mm.set_instance_transform(i,cells[key][i][0])
			mm.set_instance_color(i,cells[key][i][1])
		var node=MultiMeshInstance3D.new()
		node.multimesh=mm
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.extra_cull_margin=maxf(size.x,size.y)*3.
		node.visibility_range_end=range_end
		add_child(node)
	return m

func vapour():
	var rng=RandomNumberGenerator.new()
	rng.seed=hash([track.course_seed,"vapour"])
	var plumes=[]
	var vents=[]
	for key in _placed:
		var id:String=key.get_slice("|",0)
		for t in _placed[key]:
			if id=="SteamTurbine":
				plumes.append([t.translated_local(Vector3(0,10,-5)),Color(.76,.65,.54,.48)])
			elif id=="GeoStation":
				for x in [34.,60.]: plumes.append([Transform3D(Basis.IDENTITY.scaled(Vector3(1.4,1.,1.)),t*Vector3(x,29.,-4.)),Color(.62,.78,.8,.75)])
			elif id=="SteamVent":
				var sc:float=t.basis.get_scale().x
				vents.append([Transform3D(Basis.IDENTITY.scaled(Vector3(sc*.5,sc*rng.randf_range(.3,.6),1.)),t.origin+Vector3(0,1.2,0)),Color(.6,.72,.74,.6)])
	_sheets(plumes,Vector2(46,150),1400.,{"billboard":true,"rise":.12,"scale":2.2})
	_sheets(vents,Vector2(22,70),600.,{"billboard":true,"rise":.3,"scale":2.6})
	# Ice fog lying in banks across the snowfield and the rim.
	var banks=[]
	for i in 150:
		var summit=i>=100
		var s=rng.randf_range(10980.,13200.) if summit else rng.randf_range(-100.,MOUTH-250.)
		var d=rng.randf_range(20,260)*(1 if rng.randf()<.5 else -1)
		var o:Vector3=track.frame(s).origin
		var y:float=(summit_h(s,d) if summit else tundra_h(s,d))[0]
		banks.append([Transform3D(Basis.IDENTITY.scaled(Vector3(rng.randf_range(.7,1.8),rng.randf_range(.6,1.3),1.)),Vector3(o.x+d,y+3.,o.z)),Color(.35,.55,.55,.3)])
	_sheets(banks,Vector2(120,14),700.,{"billboard":true,"column":false,"rise":.05,"scale":1.6})
	# The steam wall behind the membrane: sheets across the road that the car tears through.
	var breach:float=track.HEKLA_BREACH
	var jets=[]
	for i in 9:
		var at:float=track.HEKLA_INTAKE+24.+60.*i
		for side in [-1,1]:
			jets.append([track.frame(at).translated_local(Vector3(side*13.8,1.,6.)),Color(.66,.8,.86,.28+.04*i)])
	_sheets(jets,Vector2(6,16),360.,{"billboard":true,"rise":.42,"scale":2.4})
	var wall=[]
	for i in 7:
		var s=breach+3.+i*i*2.2
		wall.append([track.frame(s)*Transform3D(Basis.IDENTITY.scaled(Vector3(1.+i*.5,1.+i*.35,1.)),Vector3(0,9.+i*2.,0)),Color(.8-.07*i,.55-.055*i,.38-.045*i,.27-.026*i)])
	_steam_wall.append(_sheets(wall,Vector2(64,46),500.,{"column":false,"rise":.5,"scale":3.4,"lit":Color(1.,1.,1.)}))
	# Cloud tops standing round the summit: dark billows whose crests stay under the rim road, in front of
	# the sky's cloud sea, so the aurora and the far volcano stay in view.
	var puffs=[]
	for i in 44:
		var ps=rng.randf_range(10500.,13250.)
		var pd=rng.randf_range(260,820)*(1 if rng.randf()<.5 else -1)
		var po:Vector3=track.frame(ps).origin
		var glow:float=1.-smoothstep(200.,900.,absf(ps-10780.))
		var high:=rng.randf_range(.5,1.1)
		puffs.append([Transform3D(Basis.IDENTITY.scaled(Vector3(rng.randf_range(.7,1.6),high,1.)),Vector3(po.x+pd,track._altitude(ps)-30.-110.*high-rng.randf()*60.,po.z)),Color(.13+.3*glow,.2+.03*glow,.25-.1*glow,.8)])
	_sheets(puffs,Vector2(420,220),1800.,{"billboard":true,"column":false,"rise":.02,"scale":4.2,"near":120.})
	# Ash: curtains across the upper vent and the column standing over the crater.
	var ash=[]
	for s in [10330.,10410.,10480.,10540.,10585.]:
		ash.append([track.frame(s)*Transform3D(Basis.IDENTITY,Vector3(0,8,0)),Color(.16,.12,.11,.6)])
	_sheets(ash,Vector2(90,70),500.,{"column":false,"rise":.9,"scale":3.4,"near":45.})
	var col=[]
	var mouth:Vector3=track.frame(track.GAP_START).origin
	var fwd:Vector3=-track.frame(track.GAP_START).basis.z
	var rgt:Vector3=track.frame(track.GAP_START).basis.x
	for i in 6:
		var p=mouth+fwd*(150.+i*75.)-rgt*(210.+(i%3)*110.)*(1. if i%2==0 else -1.15)
		p.y=mouth.y-190.
		col.append([Transform3D(Basis.IDENTITY.scaled(Vector3(rng.randf_range(.8,1.5),rng.randf_range(.8,1.3),1.)),p),Color(.09,.07,.07,1.)])
	_sheets(col,Vector2(330,560),1800.,{"billboard":true,"rise":.16,"scale":8.,"near":90.,"core":Color(.9,.2,.03)})

# ---- particles and events ---------------------------------------------------------------
func _soft()->Texture2D:
	var g=GradientTexture2D.new()
	g.fill=GradientTexture2D.FILL_RADIAL
	g.fill_from=Vector2(.5,.5)
	g.fill_to=Vector2(1.,.5)
	g.gradient=Gradient.new()
	g.gradient.colors=PackedColorArray([Color(1,1,1,1),Color(1,1,1,0)])
	g.width=32
	g.height=32
	return g

# Small bright things only: snow grains, embers, drips, ice shards. Stretched along their motion.
func _motes(amount:int,life:float,box:Vector3,dir:Vector3,v0:float,v1:float,size:Vector2,c:Color,add:bool,grav:=Vector3.ZERO,streak:=true)->CPUParticles3D:
	var p=CPUParticles3D.new()
	p.local_coords=true
	p.amount=amount
	p.lifetime=life
	p.emission_shape=CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents=box
	p.direction=dir
	p.spread=9.
	p.initial_velocity_min=v0
	p.initial_velocity_max=v1
	p.gravity=grav
	p.particle_flag_align_y=streak
	var q=QuadMesh.new()
	q.size=size
	var m=StandardMaterial3D.new()
	m.albedo_color=c
	m.albedo_texture=_soft()
	m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode=BaseMaterial3D.BILLBOARD_FIXED_Y if streak else BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale=true
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	if add: m.blend_mode=BaseMaterial3D.BLEND_MODE_ADD
	q.material=m
	p.mesh=q
	p.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.emitting=false
	add_child(p)
	return p

func effects():
	# Blowing snow: a fine near layer and long far streaks, driven across the road.
	_snow.append(_motes(2600,.5,Vector3(16,7,22),Vector3(1,-.12,.25),26.,40.,Vector2(.07,.07),Color(.9,.97,1.,.85),false,Vector3.ZERO,false))
	_snow.append(_motes(1800,.9,Vector3(60,14,80),Vector3(1,-.08,.2),30.,46.,Vector2(.16,.16),Color(.8,.92,.95,.5),false,Vector3.ZERO,false))
	_embers=_motes(900,1.6,Vector3(26,10,40),Vector3(.15,1,0),3.,11.,Vector2(.06,.3),Color(4.,1.3,.25,1.),true)
	_embers.spread=40.
	_drips=_motes(140,1.1,Vector3(15,.3,60),Vector3(0,-1,0),6.,10.,Vector2(.09,.9),Color(5.,1.6,.3,1.),true,Vector3(0,-22,0))
	_shards=_motes(260,1.1,Vector3(13,9,2),Vector3(0,.12,-1),80.,200.,Vector2(.15,.26),Color(.8,.95,1.,.8),false,Vector3(0,-9,0),false)
	_fall=_motes(520,1.3,Vector3(15,10,70),Vector3(0,0,1),20.,50.,Vector2(.1,2.4),Color(5.,1.5,.25,1.),true)
	_shards.local_coords=false
	_shards.one_shot=true
	_shards.explosiveness=.95
	_shards.spread=22.
	# The membrane.
	var breach:float=track.HEKLA_BREACH
	_membrane=ShaderMaterial.new()
	_membrane.shader=load("res://hekla_membrane.gdshader")
	_membrane.set_shader_parameter("radius",15.2)
	var mq=MeshInstance3D.new()
	mq.mesh=QuadMesh.new()
	mq.mesh.size=Vector2(52,52)
	mq.material_override=_membrane
	mq.transform=track.frame(breach).translated_local(Vector3(0,1,0))
	mq.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mq)
	_glow(track.frame(breach-14.)*Vector3(0,6,0),Color(1.,.42,.1),170.,14.,breach-40.)
	# Cold lamps at the research pods, furnace light at the crucibles and the core.
	for l in _lamps_ice:
		_glow(track.frame(l[0])*Vector3(l[1]*9.,7,0),Color(.45,.85,1.),70.,5.,l[0])
	for i in 5:
		var cs:float=2335.+i*44.
		var cp:Vector3=upright(cs,Vector3([-6.,7.,-3.,8.,-7.][i],0,0)).origin
		_glow(Vector3(cp.x,tundra_h(cs,0.)[0]+9.,cp.z),Color(.35,.85,1.),75.,9.,cs)
	for key in _placed:
		var id:String=key.get_slice("|",0)
		if id in ["Crucible","FusionCore"]:
			for t in _placed[key]:
				var hot:bool=id=="Crucible"
				_glow(t*Vector3(0,52. if hot else 22.,0),Color(1.,.5,.15) if hot else Color(.4,.9,1.),220.,22. if hot else 16.,-1.)
				_lights[-1][0].set_meta("at",t.origin)
	# Heat on the lens.
	var cl=CanvasLayer.new()
	cl.layer=-1
	_haze=ColorRect.new()
	_haze.set_anchors_preset(Control.PRESET_FULL_RECT)
	_haze.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_haze_mat=ShaderMaterial.new()
	_haze_mat.shader=load("res://hekla_haze.gdshader")
	_haze.material=_haze_mat
	_haze.visible=false
	cl.add_child(_haze)
	add_child(cl)
	# Lava bombs: molten blocks thrown up the vent with the car, each trailing fire.
	var bm=StandardMaterial3D.new()
	bm.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.albedo_color=Color(6.,1.6,.25)
	var tm=StandardMaterial3D.new()
	tm.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.blend_mode=BaseMaterial3D.BLEND_MODE_ADD
	tm.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	tm.cull_mode=BaseMaterial3D.CULL_DISABLED
	tm.albedo_color=Color(3.,.7,.1,.8)
	var tg=GradientTexture2D.new()
	tg.gradient=Gradient.new()
	tg.gradient.colors=PackedColorArray([Color(1,1,1,0),Color(1,1,1,1)])
	tg.fill_from=Vector2(.5,0)
	tg.fill_to=Vector2(.5,1)
	tg.width=8
	tm.albedo_texture=tg
	var rng=RandomNumberGenerator.new()
	rng.seed=5
	var f:Transform3D=track.frame(10470.)
	for i in 22:
		var b=MeshInstance3D.new()
		var sm=SphereMesh.new()
		sm.radius=rng.randf_range(.5,1.6)
		sm.height=sm.radius*1.7
		sm.radial_segments=7
		sm.rings=4
		sm.material=bm
		b.mesh=sm
		b.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for r in 2:
			var trail=MeshInstance3D.new()
			trail.mesh=QuadMesh.new()
			trail.mesh.size=Vector2(sm.radius*1.8,rng.randf_range(16,34))
			trail.mesh.center_offset=Vector3(0,trail.mesh.size.y*.5,0)
			trail.mesh.material=tm
			trail.rotation=Vector3(PI*.5,0,r*PI*.5)
			trail.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			b.add_child(trail)
		b.visible=false
		add_child(b)
		var side=1 if i%2==0 else -1
		var start=f*Vector3(side*rng.randf_range(15,30),rng.randf_range(-20,6),-rng.randf_range(20,520))
		var vel=-f.basis.z*rng.randf_range(95,150)+Vector3.UP*rng.randf_range(48,80)+f.basis.x*side*rng.randf_range(1,12)
		_bombs.append([b,start,vel,rng.randf_range(0.,1.4)])
	# Volcanic lightning in the ash.
	for k in 3:
		var st=SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var p0=Vector3(0,260,0)
		while p0.y>0.:
			var p1=p0+Vector3(rng.randf_range(-26,26),-rng.randf_range(14,34),rng.randf_range(-12,12))
			var w=Vector3(1.1,0,0)
			for v in [p0-w,p0+w,p1+w,p0-w,p1+w,p1-w]: st.add_vertex(v)
			if rng.randf()<.3:
				var p2=p0+Vector3(rng.randf_range(-50,50),-rng.randf_range(20,50),rng.randf_range(-20,20))
				for v in [p0-w*.5,p0+w*.5,p2,p0-w*.5,p2,p2]: st.add_vertex(v)
			p0=p1
		var bolt=MeshInstance3D.new()
		bolt.mesh=st.commit()
		var m=StandardMaterial3D.new()
		m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color=Color(.85,.75,1.)*9.
		m.cull_mode=BaseMaterial3D.CULL_DISABLED
		bolt.material_override=m
		bolt.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bolt.visible=false
		add_child(bolt)
		_bolts.append(bolt)
	_bolt_light=OmniLight3D.new()
	_bolt_light.light_color=Color(.8,.7,1.)
	_bolt_light.omni_range=700.
	_bolt_light.omni_attenuation=.7
	_bolt_light.shadow_enabled=false
	_bolt_light.visible=false
	add_child(_bolt_light)
	_up=DirectionalLight3D.new()
	_up.shadow_enabled=false
	_up.light_color=Color(1.,.36,.08)
	_up.light_energy=0.
	_up.rotation=Vector3(deg_to_rad(62.),.4,0)
	_up.light_specular=.3
	add_child(_up)
	# The vent: plumb cables with lamps hanging from the far wall, and the mouth far above.
	var cst=SurfaceTool.new()
	cst.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lst=SurfaceTool.new()
	lst.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 46:
		var cf:Transform3D=track.frame(10030.+i*9.)
		var top:Vector3=cf*Vector3(rng.randf_range(-15,15),rng.randf_range(20,26),0)
		var ln:=rng.randf_range(30,55)
		for ax in [Vector3(.22,0,0),Vector3(0,0,.22)]:
			for v in [top-ax,top+ax,top+ax+Vector3(0,-ln,0),top-ax,top+ax+Vector3(0,-ln,0),top-ax+Vector3(0,-ln,0)]: cst.add_vertex(v)
		for y in range(6,int(ln),9):
			for ax in [Vector3(.5,0,0),Vector3(0,0,.5)]:
				for v in [top-ax+Vector3(0,-y,0),top+ax+Vector3(0,-y,0),top+ax+Vector3(0,-y-1.2,0),top-ax+Vector3(0,-y,0),top+ax+Vector3(0,-y-1.2,0),top-ax+Vector3(0,-y-1.2,0)]: lst.add_vertex(v)
	var cm=StandardMaterial3D.new()
	cm.albedo_color=Color(.02,.02,.025)
	cm.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	cm.cull_mode=BaseMaterial3D.CULL_DISABLED
	var lm=StandardMaterial3D.new()
	lm.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.albedo_color=Color(4.,2.2,.5)
	lm.cull_mode=BaseMaterial3D.CULL_DISABLED
	for pair in [[cst,cm],[lst,lm]]:
		var cn=MeshInstance3D.new()
		cn.mesh=pair[0].commit()
		cn.material_override=pair[1]
		cn.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(cn)
	var hole=MeshInstance3D.new()
	hole.mesh=QuadMesh.new()
	hole.mesh.size=Vector2(56,56)
	var hm=ShaderMaterial.new()
	hm.shader=load("res://hekla_skyhole.gdshader")
	hole.material_override=hm
	var hf:Transform3D=track.frame(10325.)
	hole.transform=Transform3D(hf.basis,hf*Vector3(0,13,-78))
	hole.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(hole)
	# Machinery that moves: gantry arms working along their trusses, ladle cars crossing the cavern.
	for key in _placed:
		if key.get_slice("|",0)=="SteamTurbine":
			for t in _placed[key]:
				var rotor=MeshInstance3D.new()
				rotor.mesh=mesh("Impeller")
				rotor.transform=t.translated_local(Vector3(0,0,2))
				rotor.visibility_range_end=600.
				add_child(rotor)
				_impellers.append(rotor)
		if key.get_slice("|",0)!="Gantry": continue
		for t in _placed[key]:
			var arm=MeshInstance3D.new()
			arm.mesh=mesh("GantryArm")
			arm.visibility_range_end=900.
			add_child(arm)
			_arms.append([arm,t,t.origin.z*.01])
	var dark=StandardMaterial3D.new()
	dark.albedo_color=Color(.03,.03,.035)
	for i in 7:
		var ls:float=track.HEKLA_BREACH+420.+i*370.
		var cv=cavern(ls)
		var y:float=track._altitude(ls)+34.+(i%3)*9.
		var a:Vector3=Vector3(cv[0].x-cv[1]*.75,y,cv[0].z+(i%2)*40.-20.)
		var b:Vector3=Vector3(cv[0].x+cv[1]*.75,y,cv[0].z-(i%2)*40.+20.)
		var car=MeshInstance3D.new()
		car.mesh=mesh("LadleCar")
		car.visibility_range_end=900.
		add_child(car)
		_ladles.append([car,a,b,i*1.7])
		var rail=MeshInstance3D.new()
		rail.mesh=BoxMesh.new()
		rail.mesh.size=Vector3(1.4,1.4,a.distance_to(b))
		rail.material_override=dark
		rail.transform=Transform3D(Basis.looking_at(b-a),(a+b)*.5+Vector3(0,16.8,0))
		rail.visibility_range_end=900.
		add_child(rail)

func signs():
	var markers=[
		[2250.,"VATNA ICE CAP  //  DESCEND"],
		[3090.,"GLACIAL MELT WELLS"],
		[4250.,"GLACIER FEED  //  FOUNDRY COOLING"],
		[track.HEKLA_INTAKE,"MELTWATER INTAKE"],
		[4920.,"BASALT LOCK  //  SHIELD ON"],
		[5500.,"STEAM TURBINES  //  GRID ONLINE"],
		[7790.,"VENT RAIL  //  POWER STORED"],
		[TUBE-60.,"MAGMA TUBE  //  LAVA RISING"],
		[RAIL-90.,"LAUNCH RAIL  //  VENT CLEAR"],
		[11200.,"CALDERA RIM  //  2 KM TO OBSERVATORY"],
	]
	if not track.flux_spans.is_empty():
		markers.append([track.flux_spans[0][0]-180.,"FLUX CAPACITORS  //  CHARGED"])
	for pair in markers:
		var l=Label3D.new()
		l.text=pair[1]
		l.font_size=96
		l.pixel_size=.02
		l.modulate=Color(.6,1.,.85) if pair[0]<5000. or pair[0]>11000. else Color(1.,.75,.35)
		l.outline_size=12
		l.shaded=false
		l.transform=track.frame(pair[0]).translated_local(Vector3(0,7.6,0))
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
	_sky.shader=load("res://sky_hekla.gdshader")
	# The second volcano stands ahead of the rim road.
	var rim:Vector3=track.frame(12400.).origin
	var ahead:Vector3=(track.frame(13000.).origin-track.frame(11800.).origin).slide(Vector3.UP).normalized().rotated(Vector3.UP,.2)
	var peak:Vector3=rim+ahead*5200.
	peak.y=track._altitude(12000.)-190.
	_sky.set_shader_parameter("peak",peak)
	_sky.set_shader_parameter("face_dir",Vector2(-ahead.x,-ahead.z))
	var c:Vector3=track.frame(1200.).origin
	_sky.set_shader_parameter("ring_c",Vector2(c.x+1700.,c.z-2600.))
	_sky.set_shader_parameter("ring_r",3100.)
	game.env.sky.sky_material=_sky
	game.env.sky.radiance_size=Sky.RADIANCE_SIZE_256
	game.env.sky.process_mode=Sky.PROCESS_MODE_REALTIME
	var started=Time.get_ticks_msec()
	road()
	structures()
	terrain()
	lava()
	vapour()
	effects()
	signs()
	_assemble()
	print("Hekla built ms ",Time.get_ticks_msec()-started)
	process_priority=100
	set_process(true)

func set_tier(level):
	tier=level

func configure_bounce(_source:Environment):
	pass

func mist(_t,_size,_density):
	pass

# ---- atmosphere: every transition is a function of s ---------------------------
func atmosphere(game,s:float):
	if not _sky: return
	var env:Environment=game.env
	var breach:float=track.HEKLA_BREACH
	var gap:float=track.GAP_START
	var cave:float=smoothstep(MOUTH-80.,MOUTH+40.,s)
	var fire:float=track.hekla_heat(s)
	var out:float=smoothstep(gap-12.,gap+6.,s)
	var ice:float=cave*(1.-fire)
	var tube:float=smoothstep(TUBE-60.,TUBE+80.,s)*(1.-out)
	var vent:float=smoothstep(RAIL,RAIL+160.,s)*(1.-out)
	var hot:float=fire*(1.-out)
	var open:float=1.-cave+out
	var near:float=smoothstep(track.HEKLA_INTAKE,breach-120.,s)*(1.-fire)
	var cam=get_viewport().get_camera_3d()
	if cam: _sky.set_shader_parameter("cam",cam.global_position)
	_sky.set_shader_parameter("plain_y",lerpf(112.,track._altitude(12000.)-190.,out))
	_sky.set_shader_parameter("cloud",out)
	_sky.set_shader_parameter("ember",out*(1.-smoothstep(gap+300.,gap+1400.,s))*.5)
	# Volcanic lightning: fixed course distances in the ash, a double flicker each.
	var flash:=0.
	var which:=0
	for i in 6:
		var at:float=[10240.,10370.,10480.,10575.,10680.,10800.][i]
		var k:=s-at
		var f:=(1.-smoothstep(0.,9.,absf(k-5.)))+.7*(1.-smoothstep(0.,6.,absf(k-24.)))
		if f>flash:
			flash=f
			which=i
	if flash>.3 and _flash<=.3 and _thunder_ok:
		_thunder_ok=false
		var snd=game.race.sound if game.race else null
		if snd and snd.has_method("hekla_thunder"): snd.hekla_thunder()
	if flash<.05: _thunder_ok=true
	_flash=flash
	for i in _bolts.size(): _bolts[i].visible=flash>.25 and which%3==i
	_bolt_light.visible=flash>.05
	if flash>.05:
		var bf:Transform3D=track.frame([10240.,10370.,10480.,10575.,10680.,10800.][which]+140.)
		var bp:Vector3=bf*Vector3([-16.,18.,-12.,150.,-170.,120.][which],-60. if which<4 else -160.,0)
		for b in _bolts: b.global_position=bp
		_bolt_light.global_position=bp+Vector3(0,120,0)
		_bolt_light.light_energy=flash*60.
	# Fog and light.
	env.fog_enabled=true
	env.fog_mode=Environment.FOG_MODE_EXPONENTIAL
	var cold:=Color(.035,.075,.1).lerp(Color(.012,.07,.13),cave)
	var warm:=Color(.27,.095,.035).lerp(Color(.6,.16,.02),tube).lerp(Color(.95,.36,.07),vent*vent)
	var sky_color:=Color(.03,.06,.085)
	env.fog_light_color=cold.lerp(Color(.5,.2,.06),near*.7).lerp(warm,hot).lerp(sky_color,out)
	var dens:=lerpf(.0034,.0075,cave)
	dens=lerpf(dens,lerpf(lerpf(.0034,.006,tube),.0055,vent),hot)
	env.fog_density=lerpf(dens,.00045,out)
	env.fog_sky_affect=lerpf(.35,.08,out)
	env.fog_aerial_perspective=0.
	env.fog_sun_scatter=0.
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source=Environment.REFLECTION_SOURCE_SKY if open>.5 else Environment.REFLECTION_SOURCE_DISABLED
	var amb:=Color(.1,.34,.3).lerp(Color(.06,.22,.4),cave).lerp(Color(.34,.42,.52).lerp(Color(.8,.42,.25),tube),hot).lerp(Color(.12,.36,.34),out)
	env.ambient_light_color=amb
	env.ambient_light_energy=lerpf(lerpf(.62,.34,cave),lerpf(.3,.36,tube),hot)*(1.-out)+out*.7+flash*1.5
	# Moonlight outside, a cold glow from above in the ice, furnace glare in the foundry.
	var el:=deg_to_rad(lerpf(lerpf(24.,70.,cave),lerpf(58.,80.,tube),hot)*(1.-out)+out*30.)
	var az:=deg_to_rad(lerpf(-40.,30.,out))
	game.sun.look_at_from_position(Vector3.ZERO,-Vector3(sin(az)*cos(el),sin(el),-cos(az)*cos(el)))
	game.sun.light_color=Color(.55,.72,1.).lerp(Color(.3,.75,1.),cave).lerp(Color(.74,.86,1.).lerp(Color(1.,.5,.18),tube),hot).lerp(Color(.6,.8,1.),out)
	game.sun.light_energy=lerpf(lerpf(.75,.22,cave),lerpf(1.5,.5,tube),hot)*(1.-out)+out*1.05
	_up.light_energy=hot*lerpf(1.3,1.6,tube)
	# The breakthrough: a white-hot spike that settles into the furnace grade.
	var blast:=smoothstep(breach-3.,breach+1.,s)*(1.-smoothstep(breach+6.,breach+190.,s))
	var burst:=smoothstep(gap-8.,gap+4.,s)*(1.-smoothstep(gap+10.,gap+120.,s))
	env.tonemap_exposure=lerpf(lerpf(1.35,1.25,cave),lerpf(.92,1.,tube),hot)*(1.-out)+out*1.3+blast*.1+burst*.2+flash*.5-vent*.15
	env.glow_hdr_threshold=lerpf(1.,.85,hot)
	env.adjustment_saturation=lerpf(1.05,lerpf(.95,1.1,tube),hot)
	env.adjustment_contrast=lerpf(1.04,1.1,hot)
	_haze.visible=hot>0. or blast>0. or near>.2 or out>0. and s<gap+260.
	_haze_mat.set_shader_parameter("heat",maxf(hot*lerpf(.55,1.,maxf(tube,blast)),near*.5))
	_haze_mat.set_shader_parameter("blast",blast*blast*.42)
	_haze_mat.set_shader_parameter("ash",maxf(smoothstep(10250.,10560.,s)*(1.-out),0.)*.8)
	_membrane.set_shader_parameter("crack",1. if s>=breach-1. else smoothstep(breach-420.,breach-12.,s)*.85)
	_ice.set_shader_parameter("lamp",1.+flash)
	_rock.set_shader_parameter("surge",1.+.8*vent+2.*flash)
	_rock.set_shader_parameter("strata",vent)
	if mats.has("snow"): mats.snow.set_shader_parameter("sheen",1.+.5*out)
	for l in _lights:
		if l[1]<0.:
			var at:Vector3=l[0].get_meta("at")
			l[0].visible=hot>0. and cam!=null and at.distance_to(cam.global_position)<700.
		else: l[0].visible=absf(l[1]-s)<520.
	# Headlights in the dark: the glacier and the magma tube.
	if game.race and is_instance_valid(game.race.player):
		if _headlamps.is_empty(): _headlamps=game.race.enable_headlights(true,tier)
		var lv:=clampf(maxf(ice*.6*(1.-near*.6),tube*.55*(1.-vent)),0.,1.)
		for h in _headlamps:
			if is_instance_valid(h): h.level=lv
	if game.verify and game.race and game.race.countdown<=0.:
		var here=zone(s) if not game.race.finished else "finish"
		var vp=get_viewport().get_viewport_rid()
		if _fps[0]=="": _fps=[here,0,Time.get_ticks_usec(),0.,0.]
		if here!=_fps[0]:
			if _fps[1]>30: print("Hekla zone ",_fps[0]," fps ",snappedf(_fps[1]*1e6/(Time.get_ticks_usec()-_fps[2]),.1)," gpu_ms ",snappedf(_fps[3]/_fps[1],.01)," cpu_ms ",snappedf(_fps[4]/_fps[1],.01))
			_fps=[here,0,Time.get_ticks_usec(),0.,0.]
		_fps[1]+=1
		_fps[3]+=RenderingServer.viewport_get_measured_render_time_gpu(vp)
		_fps[4]+=RenderingServer.viewport_get_measured_render_time_cpu(vp)+RenderingServer.get_frame_setup_time_cpu()

func _process(dt):
	var game=get_parent()
	if not game.race or not is_instance_valid(game.race.player): return
	var race=game.race
	var s:float=race.distance
	_time+=dt
	var parts:bool=race.controls.options.get("Particles",1)>0
	var f:Transform3D=track.frame(s)
	var breach:float=track.HEKLA_BREACH
	var open:bool=s<MOUTH-40. or s>track.GAP_START+20.
	for i in _snow.size():
		_snow[i].emitting=parts and open
		_snow[i].transform=Transform3D(f.basis,f.origin).translated_local(Vector3(-10. if i==0 else -40.,4. if i==0 else 9.,-18. if i==0 else -50.))
	var hot:bool=s>breach and s<track.GAP_START+60.
	_embers.emitting=parts and hot
	_embers.transform=Transform3D(f.basis,f.origin).translated_local(Vector3(0,3,-30))
	_embers.initial_velocity_max=11.+60.*smoothstep(RAIL,RAIL+300.,s)
	# In the vent everything loose falls along true gravity, 76 degrees off the road.
	var climbing:bool=s>RAIL+40. and s<track.GAP_START-120.
	_fall.emitting=parts and climbing
	_fall.transform=Transform3D(f.basis,f.origin).translated_local(Vector3(0,11,-95))
	_fall.direction=f.basis.inverse()*Vector3.DOWN
	_fall.gravity=f.basis.inverse()*Vector3(0,-40,0)
	_embers.direction=f.basis.inverse()*Vector3.DOWN if climbing else Vector3(.15,1,0)
	_drips.emitting=parts and s>TUBE+40. and s<track.GAP_START-80.
	# On the climb, molten drips fall with real gravity: down the shaft, past the car.
	_drips.gravity=f.basis.inverse()*Vector3(0,-60,0) if s>RAIL else Vector3(0,-22,0)
	_drips.transform=Transform3D(f.basis,f.origin).translated_local(Vector3(0,13,-70))
	if _last_s<breach-8. and s>=breach-8.:
		_shards.global_transform=track.frame(breach)*Transform3D(Basis.IDENTITY,Vector3(0,4,0))
		if parts: _shards.restart()
	# Lava bombs fly from the moment the car is two thirds up the vent.
	if _last_s<10440. and s>=10440.: _bomb_t=0.
	if s<10300.: _bomb_t=-1.
	if _bomb_t>=0.:
		_bomb_t+=dt
		for b in _bombs:
			var t:float=_bomb_t-b[3]
			b[0].visible=t>0. and t<9.
			if b[0].visible:
				var vel:Vector3=b[2]+Vector3(0,-9.8*t,0)
				b[0].global_position=b[1]+b[2]*t+Vector3(0,-4.9*t*t,0)
				b[0].global_basis=Basis.looking_at(vel.normalized(),Vector3.RIGHT)
	_last_s=s
	if hot:
		if race.controls.options.get("Animation",1):
			for rotor in _impellers: rotor.rotate_object_local(Vector3.BACK,dt*2.4)
		for m in _arms: m[0].global_transform=m[1]*Transform3D(Basis.IDENTITY,Vector3(26.+9.*sin(_time*.55+m[2]),0,0))
		for m in _ladles:
			var u:float=.5+.5*sin(_time*.13+m[3])
			m[0].global_transform=Transform3D(Basis.looking_at(m[2]-m[1]),m[1].lerp(m[2],u))
	# Capture-only framing: look back and down at the eruption from the top of the leap.
	var cam=get_viewport().get_camera_3d()
	if game.capture and cam and s>=10792. and s<=10812.: cam.rotate_object_local(Vector3.RIGHT,-.28)
