extends Node3D
## MARE TRANQUILLITATIS. Sealed glass tubes on pylons across the lunar surface,
## broken by three open-vacuum stretches behind airlocks (track.VACUUM).
## Stands in for city.gd under the node name "City" with the same interface as
## preserve.gd: track, mats, models, road_material, glass_deck, set_tier(),
## configure_bounce(), mist(), atmosphere(), zone() and SHOTS.
## Every object comes from moon/moon_kit.glb by name; a missing one is a box.
const SHOTS=[60,300,355,450,520,700,1100,1500,1990,2005,2030,2210,2300,2560,2640,2900,3150,3400,3650,3870,3900,4300,4800,5300,5800,6400,6890,7000,7100,7130,7180,7400,7700,8300,8435,8550,8700,8800,9100,9350,9700,10200,10900,11000,11180,11260,11500,11800,12100,12300,12500,12900]
const CELL=192.
const REACH=1450.
const FAR_CELL=1536.
const FAR_REACH=7000.
# Ground level of the plains by distance; craters and dunes are added on top.
const PLAIN=[[-400,28],[1800,28],[1960,40],[7600,40],[8300,122],[10300,122],[10850,40],[13800,40]]
# Dune fields: weight by distance.
const DUNES=[[-400,0],[250,0],[450,1],[1700,1],[1900,0],[4350,0],[4600,1],[6600,1],[6850,0],[13800,0]]
# Course craters crossed by the route: s, metres right, radius, depth, rim height.
const COURSE_CRATERS=[[3600,0,450,100,48],[9500,0,380,95,6],[11680,0,330,70,3]]
const ZONES=[[-400,"TRANQUILITY BASE"],[1990,"MARE SURFACE"],[2650,"SHACKLETON RIM"],[4400,"DUNE SEA"],[6890,"MASS DRIVER"],[7500,"HIGHLANDS"],[9100,"HIGHLAND CRATER"],[10940,"COPERNICUS LEAP"],[12450,"VAULT APPROACH"]]
const ROCKS=["MoonRock_A","MoonRock_B","MoonRock_C","MoonRock_D","MoonRock_E","MoonRock_F"]
const KIT_RANGE={"TubeRib":[900.,false],"Kerb":[300.,false],"Beacon":[500.,false],"TubeFloor":[700.,false],"TubeFoot":[900.,true],"LightMast":[700.,true],"MoonRock_A":[120.,false],"MoonRock_B":[180.,true],"MoonRock_C":[260.,true],"MoonRock_D":[260.,true],"MoonRock_E":[420.,true],"MoonRock_F":[520.,true],"Drone_Hopper":[500.,false]}

var track
var mats={}
var models:={}
var road_material:ShaderMaterial
var glass_deck=ShaderMaterial.new()
var tier=1
var _noise:=FastNoiseLite.new()
var _hills:=FastNoiseLite.new()
var _ridge:=FastNoiseLite.new()
var _patch:=FastNoiseLite.new()
var _n:int
var _start:=60.
var _o:=PackedVector3Array()
var _fw:=PackedVector3Array()
var _deck:=PackedFloat32Array()
var _plain:=PackedFloat32Array()
var _dune:=PackedFloat32Array()
var _vac:=PackedFloat32Array()
var _zs:=PackedInt32Array()
var _z0:float
var _craters:=[]
var _bucket={}
var _chunks=[]
var _results=[]
var _placed={}
var _fps=["",0,0]
var _vo_spots=[[2080.,"vo_mn_rilles","RILLE CHAIN  //  THREE HOPS  //  LOW-G"],[3700.,"vo_mn_crater_wall","CRATER WALL MAG-RAIL  //  ADHESION ENGAGED"]]
var _ft=[0.,0.]
var _dust=[]
var _domes=[]
var _fields=[]
var _movers=[]
var _pods=[]
var _crowd_mats=[]
var _lander
var _lander_dust
var _time=0.
var _look=[]
var dome_materials: Array[ShaderMaterial]=[]
var _look_wait=0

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
	var path="res://moon/moon_kit.glb"
	if ResourceLoader.exists(path):
		var root=load(path).instantiate()
		for item in root.find_children("*","MeshInstance3D",true,false):
			if not item.mesh: continue
			_adopt(item.mesh)
			_split(str(item.name),item.mesh)
		root.free()
	# Crops, people and dome architecture from tools/moon_farm.py, on two shaders.
	if ResourceLoader.exists("res://moon/moon_farm.glb"):
		var farm_root=load("res://moon/moon_farm.glb").instantiate()
		var crop=_smat("moon_crop.gdshader")
		crop.set_shader_parameter("stone",load("res://surfaces/concrete.png"))
		var home=crop.duplicate()
		home.set_shader_parameter("wash",.75)
		var folk=_smat("people.gdshader")
		_crowd_mats.append(folk)
		for item in farm_root.find_children("*","MeshInstance3D",true,false):
			var id:=str(item.name)
			var m:Mesh=item.mesh
			for i in m.get_surface_count(): m.surface_set_material(i,folk if id.begins_with("Person_") else home if id.begins_with("Habitat") else crop)
			models[id]=m
		farm_root.free()
	# Plants cut out of the Preserve's flora by tools/moon_flora.py; cutout cards on the same leaf shader.
	if ResourceLoader.exists("res://moon/moon_flora.glb"):
		var flora=load("res://moon/moon_flora.glb").instantiate()
		for item in flora.find_children("*","MeshInstance3D",true,false):
			var m:Mesh=item.mesh
			for i in m.get_surface_count():
				var src=m.surface_get_material(i)
				if src.resource_name.begins_with("bark_"): continue
				var leaf=_smat("flora.gdshader")
				leaf.set_shader_parameter("albedo_tex",src.albedo_texture)
				if src.normal_texture: leaf.set_shader_parameter("normal_tex",src.normal_texture)
				leaf.set_shader_parameter("tint",src.albedo_color)
				leaf.set_shader_parameter("tall",maxf(.2,m.get_aabb().end.y))
				leaf.set_shader_parameter("sway",.04)
				leaf.set_shader_parameter("cut",src.alpha_scissor_threshold)
				m.surface_set_material(i,leaf)
			models[str(item.name)]=m
		flora.free()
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

# Glass goes into its own mesh "<id>_glass" that casts no shadow, so the frames
# stripe the road with hard shadows while the panes stay clear.
func _split(id:String,m:Mesh):
	var panes=range(m.get_surface_count()).filter(func(i):
		var mat=m.surface_get_material(i)
		return mat and mat.resource_name.begins_with("glass_"))
	models[id]=m
	if panes.is_empty() or panes.size()==m.get_surface_count(): return
	# Drop surfaces from copies: building a mesh from raw arrays loses its distance levels,
	# and a shadow mesh that still counts the dropped surfaces crashes the renderer.
	var solid:ArrayMesh=m.duplicate()
	var glass:ArrayMesh=m.duplicate()
	solid.shadow_mesh=null
	glass.shadow_mesh=null
	for i in range(m.get_surface_count()-1,-1,-1): (solid if i in panes else glass).surface_remove(i)
	models[id]=solid
	models[id+"_glass"]=glass

func _adopt(m:Mesh):
	for i in m.get_surface_count():
		var src=m.surface_get_material(i)
		if not src is BaseMaterial3D: continue
		var id:String=src.resource_name
		if id.begins_with("glass_"):
			src.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
			src.albedo_color.a=minf(src.albedo_color.a,.12 if id=="glass_tube" else .22)
			src.roughness=.04
			src.metallic_specular=.35
			src.cull_mode=BaseMaterial3D.CULL_DISABLED
			src.disable_ambient_light=id=="glass_tube"
			# Clear glass takes no daylight and no shadow: only glints and edge reflections.
			if id=="glass_tube": src.albedo_color=Color(0,0,0,.1)
		elif id.begins_with("emit_") and not src.emission_enabled:
			src.emission_enabled=true
			src.emission=src.albedo_color
			src.emission_energy_multiplier=5.
		elif id.begins_with("emit_"):
			# The portal panel stays dim enough for its dark lettering.
			src.emission_energy_multiplier=1.1 if id=="emit_banner" else maxf(src.emission_energy_multiplier,5.)

func mesh(id:String)->Mesh:
	if not models.has(id):
		print("Moon missing mesh ",id)
		var b=BoxMesh.new()
		b.size=Vector3(4,4,4)
		models[id]=b
	return models[id]

# ---- terrain field ----------------------------------------------------------
func _tables():
	var frames=track.frames
	_n=frames.size()
	_start=track.START
	for i in _n:
		var s=(i-track.START)*track.STEP
		var f:Transform3D=frames[i]
		_o.append(f.origin)
		_fw.append((-f.basis.z*Vector3(1,0,1)).normalized())
		_deck.append(f.origin.y)
		_plain.append(curve(PLAIN,s))
		_dune.append(curve(DUNES,s))
		# Road on the surface: a 40 m margin round each stretch takes the airlock pads.
		var v=0.
		for w in track.VACUUM:
			v=maxf(v,smoothstep(w[0]-70.,w[0]-40.,s)*(1.-smoothstep(w[1]+40.,w[1]+70.,s)))
		if s>track.GAP_START+30 and s<track.GAP_END-30: v=0.
		_vac.append(v)
	_z0=_o[0].z
	var j=0
	for k in int((_z0-_o[_n-1].z)/8.)+1:
		while j<_n-2 and _o[j+1].z>_z0-k*8.: j+=1
		_zs.append(j)
	_noise.seed=track.course_seed
	_noise.noise_type=FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency=.006
	_noise.fractal_octaves=5
	_hills.seed=track.course_seed+1
	_hills.frequency=.0009
	_hills.fractal_octaves=4
	_ridge.seed=track.course_seed+2
	_ridge.frequency=.0011
	_ridge.fractal_type=FastNoiseLite.FRACTAL_RIDGED
	_ridge.fractal_octaves=4
	_patch.seed=track.course_seed+3
	_patch.frequency=.0035
	_patch.fractal_octaves=3
	for c in track.HABITATS:
		var o=track.frame(c[0]).origin
		_domes.append([o.x,o.z,o.y,float(c[1]),c[0]])
	for c in COURSE_CRATERS:
		var p=track.frame(c[0]).origin
		_craters.append([p.x,p.z,float(c[2]),float(c[3]),float(c[4]),true])
	var rng=RandomNumberGenerator.new()
	rng.seed=track.course_seed*31+7
	var tries=0
	while _craters.size()<170 and tries<4000:
		tries+=1
		var s=rng.randf_range(-300.,13500.)
		var side=1. if rng.randf()<.5 else -1.
		var d=side*rng.randf_range(90.,3200.)
		var r=pow(rng.randf(),2.2)*260.+14.
		if absf(d)<r+45.: continue
		var p=upright(s,Vector3(d,0,0)).origin
		_craters.append([p.x,p.z,r,r*rng.randf_range(.18,.3),r*rng.randf_range(.04,.08),false])
	for i in _craters.size():
		var c=_craters[i]
		var reach=c[2]*1.8
		for bx in range(floori((c[0]-reach)/256.),floori((c[0]+reach)/256.)+1):
			for bz in range(floori((c[1]-reach)/256.),floori((c[1]+reach)/256.)+1):
				var key=Vector2i(bx,bz)
				if not _bucket.has(key): _bucket[key]=[]
				_bucket[key].append(i)

func locate(x:float,z:float)->Vector2:
	var fi:=float(_zs[clampi(int((_z0-z)*.125),0,_zs.size()-1)])
	var top:=_n-1.001
	var from_z:=fi
	var o:Vector3
	var fw:Vector3
	for it in 3:
		var j:=int(fi)
		var f:=fi-j
		o=_o[j].lerp(_o[j+1],f)
		fw=_fw[j].lerp(_fw[j+1],f)
		if it<2: fi=clampf(fi+((x-o.x)*fw.x+(z-o.z)*fw.z)*.25,0.,top)
	var d:=(x-o.x)*-fw.z+(z-o.z)*fw.x
	return Vector2(lerpf(fi,from_z,smoothstep(260.,700.,absf(d))),d)

func height(x:float,z:float)->float:
	var l:=locate(x,z)
	return height_at(x,z,l.x,l.y)

# Everything _chunk calls runs on several threads at once. GDScript patches untyped operators in place
# the first time they run, which crashes when two threads do it together, so operands here are typed.
# Returns crater relief and a rim/ejecta weight for the shader.
func _crater(x:float,z:float)->Vector3:
	var h:=0.
	var rim:=0.
	var bowl:=0.
	for i in _bucket.get(Vector2i(floori(x/256.),floori(z/256.)),[]):
		var c:Array=_craters[i]
		var r:float=Vector2(x-float(c[0]),z-float(c[1])).length()/float(c[2])
		if r>1.8: continue
		var depth:float=c[3]
		var lip:float=c[4]
		if r<1.:
			h+=-depth+(depth+lip)*pow(r,2.4)
			bowl=maxf(bowl,1.-r)
		else:
			h+=lip*exp(-(r-1.)*4.)
		rim=maxf(rim,exp(-pow((r-1.)*4.,2.)))
	return Vector3(h,rim,bowl)

func height_at(x:float,z:float,fi:float,d:float)->float:
	var j:=int(fi)
	var f:=fi-j
	var ad:=absf(d)
	var plain:=lerpf(_plain[j],_plain[j+1],f)
	var cr:=_crater(x,z)
	var h:=plain+cr.x
	# Rolling highland swell away from the road, rising into massifs on the horizon.
	h+=28.*smoothstep(150.,1300.,ad)*(.55+.6*_hills.get_noise_2d(x,z))*(1.-cr.z)
	h+=420.*smoothstep(1700.,5200.,ad)*(.45+.7*absf(_ridge.get_noise_2d(x*.5,z*.5)))
	h+=_noise.get_noise_2d(x,z)*3.2+_noise.get_noise_2d(x*4.,z*4.)*.7
	var dune:=lerpf(_dune[j],_dune[j+1],f)
	if dune>0.:
		# Long crescent ridges, sharp crest, gentle stoss side.
		var ridge:=1.-absf(_ridge.get_noise_2d(x*2.6+z*.9,z*.55))
		h+=dune*(9.*ridge*ridge-4.)
	var deck:=lerpf(_deck[j],_deck[j+1],f)
	for dm in _domes:
		# Colony domes stand on a levelled pad, with a berm round the wall.
		var r:float=Vector2(x-float(dm[0]),z-float(dm[1])).length()
		var wall:float=dm[3]
		if r<wall+90.:
			h=lerpf(float(dm[2])-1.4+2.9*smoothstep(wall+1.,wall+9.,r)*smoothstep(16.,32.,ad),h,smoothstep(wall+6.,wall+90.,r))
			if r<wall+6.: return h
	var vac:=lerpf(_vac[j],_vac[j+1],f)
	# Pressurised: keep clear of the tube, with a bank no steeper than about 1:1.
	var lim:=deck-6.5+maxf(0.,ad-19.)*1.05
	var e:=clampf(.5+(lim-h)/8.,0.,1.)
	var capped:=lerpf(lim,h,e)-4.*e*(1.-e)
	if vac<=0.: return capped
	# Vacuum: the road lies on graded regolith with an embankment or cutting either side.
	var graded:=lerpf(deck-.3,h,smoothstep(14.,60.,ad))
	var out:=lerpf(capped,graded,vac)
	# Rilles: sinuous trenches crossing the road under each hop of the Mare chain.
	var sp:float=(fi-float(_start))*float(track.STEP)
	for hp in track.HOPS:
		var h0:float=hp[0]
		var h1:float=hp[1]
		if sp<h0-60. or sp>h1+60.: continue
		var c:float=(h0+h1)*.5+sin(d*.011+h0)*9.+sin(d*.037)*3.
		# Slumped rims: a clean curve read as a painted panel from the road.
		c+=_ridge.get_noise_2d(x*9.,z*9.)*7.+_ridge.get_noise_2d(x*31.,z*31.)*3.
		var half:float=(h1-h0)*.5-14.
		# Sloped walls (not cliffs) so the sun reaches the far face, with stepped strata terraces.
		var w:=1.-smoothstep(half-16.,half+6.,absf(sp-c))
		out-=(13.*w+1.2*sin(w*18.))*(1.-smoothstep(700.,1100.,ad))
	return out

func _plan_chunks():
	var nearest={}
	for s in range(-240,13681,64):
		var p=track.frame(s).origin
		var c=Vector2i(floori(p.x/CELL),floori(p.z/CELL))
		for dz in range(-8,9):
			for dx in range(-8,9):
				var cc=c+Vector2i(dx,dz)
				var dd=Vector2((cc.x+.5)*CELL,(cc.y+.5)*CELL).distance_to(Vector2(p.x,p.z))
				if dd<REACH: nearest[cc]=minf(nearest.get(cc,1e9),dd)
	for cc in nearest:
		var dd:float=nearest[cc]
		_chunks.append([cc.x,cc.y,4 if dd<220. else (8 if dd<620. else (16 if dd<1150. else 32)),dd,CELL])
	# A coarse far ring out to the horizon massifs, sunk under the near chunks.
	var far={}
	for s in range(-1500,15000,256):
		var p=track.frame(clampf(s,-200.,13600.)).origin+(-track.frame(clampf(s,-200.,13600.)).basis.z)*maxf(0.,s-13600.)
		var c=Vector2i(floori(p.x/FAR_CELL),floori(p.z/FAR_CELL))
		for dz in range(-6,7):
			for dx in range(-6,7):
				var cc=c+Vector2i(dx,dz)
				if Vector2((cc.x+.5)*FAR_CELL,(cc.y+.5)*FAR_CELL).distance_to(Vector2(p.x,p.z))<FAR_REACH: far[cc]=true
	for cc in far: _chunks.append([cc.x,cc.y,64,9999.,FAR_CELL])
	_results.resize(_chunks.size())

func _chunk(index:int):
	var c=_chunks[index]
	var step:int=c[2]
	var size:float=c[4]
	var is_far:=size>CELL
	var n:int=int(float(int(size))/step)
	var m:=n+3
	var x0:float=float(c[0])*size-step
	var z0:float=float(c[1])*size-step
	var hs:=PackedFloat32Array()
	var fis:=PackedFloat32Array()
	var ds:=PackedFloat32Array()
	var rims:=PackedFloat32Array()
	hs.resize(m*m)
	fis.resize(m*m)
	ds.resize(m*m)
	rims.resize(m*m)
	for iz in m:
		for ix in m:
			var x:=x0+ix*step
			var z:=z0+iz*step
			var l:=locate(x,z)
			var k:=iz*m+ix
			fis[k]=l.x
			ds[k]=l.y
			hs[k]=height_at(x,z,l.x,l.y)
			# The far ring hides under the near terrain wherever both exist.
			if is_far and absf(l.y)<REACH-250.: hs[k]-=40.
			rims[k]=_crater(x,z).y
	var verts:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var colors:=PackedColorArray()
	verts.resize(m*m)
	normals.resize(m*m)
	colors.resize(m*m)
	for iz in m:
		for ix in m:
			var k:=iz*m+ix
			var h:=hs[k]
			var nrm:=Vector3(hs[iz*m+maxi(ix-1,0)]-hs[iz*m+mini(ix+1,m-1)],2.*step,hs[maxi(iz-1,0)*m+ix]-hs[mini(iz+1,m-1)*m+ix]).normalized()
			var rim:=ix==0 or iz==0 or ix==m-1 or iz==m-1
			verts[k]=Vector3(x0+ix*step,h-(step*.6+.5 if rim else 0.),z0+iz*step)
			normals[k]=nrm
			var j:=int(fis[k])
			var ad:=absf(ds[k])
			var high:=clampf(smoothstep(70.,125.,h)+smoothstep(1200.,2600.,ad),0.,1.)
			var tracks:=_vac[j]*(1.-smoothstep(9.,26.,ad))
			var mare:=smoothstep(-.15,.35,_patch.get_noise_2d(verts[k].x*.4,verts[k].z*.4))*(1.-high)
			colors[k]=Color(high,tracks,clampf(rims[k]*1.3,0.,1.),mare)
	var indices:=PackedInt32Array()
	indices.resize((m-1)*(m-1)*6)
	var q:=0
	for iz in m-1:
		for ix in m-1:
			var a:=iz*m+ix
			indices[q]=a; indices[q+1]=a+1; indices[q+2]=a+m
			indices[q+3]=a+1; indices[q+4]=a+m+1; indices[q+5]=a+m
			q+=6
	var out={"verts":verts,"normals":normals,"colors":colors,"indices":indices,"scatter":{}}
	if not is_far and float(c[3])<900.: _scatter(c,m,step,x0,z0,hs,fis,ds,rims,out.scatter)
	_results[index]=out

func _scatter(c,m:int,step:int,x0:float,z0:float,hs:PackedFloat32Array,fis:PackedFloat32Array,ds:PackedFloat32Array,rims:PackedFloat32Array,out:Dictionary):
	var rng:=RandomNumberGenerator.new()
	rng.seed=hash([c[0],c[1],track.course_seed])
	for rule in [[ROCKS,6.,10.,240.,.35,1.6],[["MoonBoulder_A","MoonBoulder_B"],38.,24.,700.,.6,1.5],[["Ejecta_A"],30.,20.,600.,.8,2.2]]:
		var spacing:float=rule[1]
		var count:=int(CELL/spacing)
		for gz in count:
			for gx in count:
				var px:float=float(c[0])*CELL+(gx+rng.randf())*spacing
				var pz:float=float(c[1])*CELL+(gz+rng.randf())*spacing
				var roll:=rng.randf()
				var ix:=int((px-x0)/step)
				var iz:=int((pz-z0)/step)
				var k:=iz*m+ix
				var ad:=absf(ds[k])
				# Rocks keep off the road, but a crater floor far beneath it gets them too.
				if ad>float(rule[3]) or (ad<float(rule[2]) and hs[k]>_deck[int(fis[k])]-14.): continue
				var rocky:float=.25+.75*rims[k]+.3*maxf(0.,_patch.get_noise_2d(px*1.5,pz*1.5))
				if str(rule[0][0])=="Ejecta_A": rocky=rims[k]*1.4-.15
				if roll>rocky or _domed(px,pz): continue
				var id:String=rule[0][rng.randi()%int(rule[0].size())]
				var sc:=rng.randf_range(rule[4],rule[5])
				var j:=int(fis[k])
				var tall:=mesh(id).get_aabb().end.y*sc
				var reach:=mesh(id).get_aabb().size.length()*.5*sc
				if hs[k]+tall>_deck[j]-2.5 and ad<14.+reach: continue
				var orientation:=Basis(Vector3(rng.randf()-.5,2.,rng.randf()-.5).normalized(),rng.randf()*TAU).scaled_local(Vector3.ONE*sc)
				var key:=id+"|"+str(floori(px/96.))+"|"+str(floori(pz/96.))
				if not out.has(key): out[key]=[]
				out[key].append(Transform3D(orientation,Vector3(px,hs[k]-tall*.15,pz)))

# Inside (or on the footing of) a colony dome: no regolith scatter there.
func _domed(x:float,z:float)->bool:
	for dm in _domes:
		if Vector2(x-float(dm[0]),z-float(dm[1])).length()<float(dm[3])+6.: return true
	return false

# ---- assembly ---------------------------------------------------------------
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

func _tex(id:String,kind:String):
	return load("res://surfaces/moon/%s_%s.png"%[id,kind])

func _assemble():
	var ground=ShaderMaterial.new()
	ground.shader=load("res://moon_terrain.gdshader")
	for id in ["regolith_fine","regolith_tracks","regolith_rocky","mare_basalt","highland"]:
		ground.set_shader_parameter(id+"_a",_tex(id,"albedo"))
		ground.set_shader_parameter(id+"_n",_tex(id,"normal"))
	ground.set_shader_parameter("crater_n",load("res://surfaces/moon/crater_detail_normal.png"))
	var macro=NoiseTexture2D.new()
	macro.seamless=true
	macro.generate_mipmaps=true
	macro.noise=FastNoiseLite.new()
	macro.noise.frequency=.012
	macro.noise.fractal_octaves=4
	ground.set_shader_parameter("macro",macro)
	mats.terrain=ground
	var instances=0
	for i in _chunks.size():
		var r=_results[i]
		var arrays=[]
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=r.verts
		arrays[Mesh.ARRAY_NORMAL]=r.normals
		arrays[Mesh.ARRAY_COLOR]=r.colors
		arrays[Mesh.ARRAY_INDEX]=r.indices
		var land=MeshInstance3D.new()
		land.mesh=ArrayMesh.new()
		land.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		land.material_override=ground
		land.gi_mode=GeometryInstance3D.GI_MODE_STATIC
		# Long low-sun shadows need the near terrain to cast; the far ring is unlit relief only.
		land.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if _chunks[i][2]<=16 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(land)
		for key in r.scatter:
			var id:String=key.get_slice("|",0)
			var items:Array=r.scatter[key]
			instances+=items.size()
			var cfg=KIT_RANGE.get(id,[900.,true])
			_node(id,items,cfg[0],cfg[1])
	_results.clear()
	for key in _placed:
		var id:String=key.get_slice("|",0)
		var cfg=KIT_RANGE.get(id,[2600.,true])
		_node(id,_placed[key],cfg[0],cfg[1])
		if models.has(id+"_glass"): _node(id+"_glass",_placed[key],cfg[0],false)
		instances+=_placed[key].size()
	_placed.clear()
	print("Moon chunks ",_chunks.size()," instances ",instances," craters ",_craters.size())

func place(id:String,t:Transform3D):
	var key=id+"|"+str(floori(t.origin.x/CELL))+"|"+str(floori(t.origin.z/CELL))
	if not _placed.has(key): _placed[key]=[]
	_placed[key].append(t)

func upright(s:float,offset:=Vector3.ZERO)->Transform3D:
	var f:Transform3D=track.frame(s)
	var forward=(-f.basis.z*Vector3(1,0,1)).normalized()
	return Transform3D(Basis.looking_at(forward),f.origin).translated_local(offset)

# Stand a landmark on the ground beside the road.
func stand(id:String,s:float,d:float,yaw:=0.,sc:=1.,lift:=0.):
	var t=upright(s,Vector3(d,0,0))
	t.origin.y=height(t.origin.x,t.origin.z)+lift
	place(id,t.rotated_local(Vector3.UP,yaw).scaled_local(Vector3.ONE*sc))

func in_gap(s)->bool:
	for hp in track.HOPS:
		if s>=hp[0]+10. and s<hp[1]-10.: return true
	return s>=track.GAP_START-30 and s<track.GAP_END

func vacuum(s:float)->bool:
	return track.vacuum(s)>0.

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
	road_material.set_shader_parameter("guide_light", Vector3(1.0,.56,.16))
	var noise=FastNoiseLite.new()
	noise.frequency=.085
	var tex=NoiseTexture2D.new()
	tex.noise=noise
	tex.seamless=true
	road_material.set_shader_parameter("grain",tex)
	road_material.set_shader_parameter("micro",load("res://surfaces/asphalt.png"))
	road_material.set_shader_parameter("weather",1.)
	n.material_override=road_material
	add_child(n)
	var body=StaticBody3D.new()
	var shape=CollisionShape3D.new()
	shape.shape=n.mesh.create_trimesh_shape()
	body.add_child(shape)
	add_child(body)

# Is s inside a sealed tube (not vacuum, not the airlock bodies)?
func in_dome(s:float)->bool:
	for c in track.HABITATS:
		if absf(s-c[0])<c[1]-12.: return true
	return false

func sealed(s:float)->bool:
	for w in track.VACUUM:
		if s>w[0]-6. and s<w[1]+6.: return false
	return true

# Inside a dome's wall circle (by world position, not by track distance), so tubes end in the wall.
func _walled(s:float)->bool:
	var o=track.frame(s).origin
	for dm in _domes:
		if Vector2(o.x-dm[0],o.z-dm[1]).length()<dm[3]-3.: return true
	return false

func tubes():
	var shaft=mesh("TubePylonShaft").get_aabb()
	for s in range(-240,13600,12):
		var mid=s+6.
		if not sealed(s) or not sealed(s+12.) or _walled(s) and _walled(s+12.): continue
		var f=track.frame(mid)
		place("Tube",f)
		place("TubeFloor",f.translated_local(Vector3(0,-1.1,0)))
		if s%48==0: place("TubeRib",track.frame(s))
		if s%48==0:
			var top=upright(s)
			var g=height(top.origin.x,top.origin.z)
			var clear=top.origin.y-g
			if clear>10.5:
				place("TubePylon",top)
				var y0=top.origin.y-8.5
				var length=y0-g+1.5
				place("TubePylonShaft",Transform3D(top.basis.scaled_local(Vector3(1,length/shaft.size.y,1)),Vector3(top.origin.x,y0,top.origin.z)))
				place("TubeFoot",Transform3D(top.basis,Vector3(top.origin.x,g,top.origin.z)))
			else:
				for side in [-1,1]:
					var foot=upright(s,Vector3(side*12.,0,0))
					foot.origin.y=height(foot.origin.x,foot.origin.z)
					place("TubeFoot",foot)
	for w in track.VACUUM:
		# Outer doors: the exit mouth faces along the route, the re-entry faces back at it.
		place("Airlock",track.frame(w[0]))
		place("Airlock",track.frame(w[1]).rotated_local(Vector3.UP,PI))
		for s in range(int(w[0])+12,int(w[1])-8,4):
			if in_gap(s): continue
			var f=track.frame(s+2)
			place("Kerb",f.translated_local(Vector3(11.75,0,0)))
			place("Kerb",f.translated_local(Vector3(-11.75,0,0)).rotated_local(Vector3.UP,PI))
			if s%40==0:
				for side in [-1,1]: place("Beacon",upright(s,Vector3(side*14.,0,0)).translated_local(Vector3(0,track.frame(s).origin.y-upright(s).origin.y,0)))
			if s%120==0:
				var side=1 if (int(s/120.))%2==0 else -1
				var t=upright(s,Vector3(side*17.,0,0))
				t.origin.y=height(t.origin.x,t.origin.z)
				place("LightMast",t.rotated_local(Vector3.UP,0. if side>0 else PI))
	# Low-g launch ramp: its 4 m rise scaled to the 1.2 m ramp in track.gd, ending at the lip.
	place("JumpRamp",track.frame(track.GAP_START-15.).scaled_local(Vector3(1,.3,1)))
	for hp in track.HOPS: place("JumpRamp",track.frame(hp[0]-4.).scaled_local(Vector3(1,.3,.7)))
	_rille_dressing()
	_climb_rails()
	place("Gate",track.frame(13000.).scaled_local(Vector3.ONE*.9))
	place("Gate",track.frame(60.).scaled_local(Vector3.ONE*.9))
	for b in track.barriers():
		if not vacuum(b-20.) and not vacuum(b+20.): place("Gate",track.frame(b).scaled_local(Vector3.ONE*.95))

func structures():
	# Tranquility Base: habitat dome, modules and greenhouses beside the start.
	stand("HabDome",120,-110,.4)
	stand("HabModule",260,62,1.2)
	stand("HabModule",300,78,1.5)
	stand("Greenhouse",420,74,.2)
	stand("Greenhouse",470,96,.2)
	stand("Radiator",560,-64,.3)
	stand("Radiator",600,-70,.3)
	stand("Lander",920,-78,2.)
	stand("Monument",1120,52,.5)
	for i in 10:
		for row in 3:
			stand("SolarField",1250+i*45,(70+row*14)*(1 if i%2==0 else -1),0.)
	for i in 6: stand("PowerPylon",1300+i*160,-150,0.)
	# Mare surface: harvesters and haulers at work along the open road.
	stand("Rover",2180,38,.6)
	stand("He3Harvester",2330,-95,1.1)
	stand("Hauler",2420,52,-.4)
	stand("Hauler",2460,64,-.3)
	stand("Refinery",2560,-150,.3)
	stand("Drone_Hopper",2250,28,0.,1.,9.)
	stand("Drone_Hopper",2520,-30,0.,1.,14.)
	# Shackleton rim: beacons and a telescope on the crest.
	stand("Telescope",3120,120,0.)
	stand("Beacon",3150,40,0.,3.)
	stand("Dish",4200,-120,.7)
	# Dune sea: the regolith printer extruding the next tube.
	stand("Printer",5200,90,-.6)
	stand("Hauler",5260,60,1.)
	stand("Rover",5900,-50,2.4)
	stand("Lander",6400,95,.5)
	# Mass driver over the cutting, on two piers.
	var md=upright(7200.)
	md.origin.y=curve(PLAIN,7200.)-.2
	place("MassDriver",md.rotated_local(Vector3.UP,PI*.5))
	for side in [-1,1]:
		var pier=upright(7200.,Vector3(side*24.,0,0))
		var g=height(pier.origin.x,pier.origin.z)
		place("TubePylonShaft",Transform3D(Basis.IDENTITY.scaled_local(Vector3(2,md.origin.y-g+.5,2)),Vector3(pier.origin.x,md.origin.y,pier.origin.z)))
	stand("Radiator",7050,-60,0.)
	stand("SolarField",7350,70,0.)
	stand("SolarField",7380,90,0.)
	# Highlands observatory, reactor and radiator wall.
	stand("Telescope",8600,110,.3)
	stand("Dish",8800,-120,.9)
	stand("Dish",9000,140,-.4)
	stand("ReactorCap",10200,-130,0.)
	for i in 5: stand("Radiator",10120+i*22,-90,0.)
	for i in 8: stand("PowerPylon",10300+i*140,120,0.)
	# Copernicus: crater-rim scarps round the jump bowl.
	for k in 18:
		var a=k*TAU/18.
		var c=track.frame(11680.).origin
		var r=330.
		var p=c+Vector3(sin(a),0,cos(a))*r
		var l=locate(p.x,p.z)
		if absf(l.y)<60.: continue
		var t=Transform3D(Basis(Vector3.UP,a),Vector3(p.x,height(p.x,p.z)-2.,p.z))
		place("CraterRim_A",t)
	for k in 14:
		var a=k*TAU/14.+.2
		var c=track.frame(3600.).origin
		var p=c+Vector3(sin(a),0,cos(a))*450.
		if absf(locate(p.x,p.z).y)<60.: continue
		place("CraterRim_A",Transform3D(Basis(Vector3.UP,a).scaled_local(Vector3.ONE*1.4),Vector3(p.x,height(p.x,p.z)-3.,p.z)))
	# A survey camp in the far shadow gives the long jump a floor, a wall and a scale.
	for c in [["HabModule",11990,46,.3],["HabModule",12012,58,1.2],["Greenhouse",11975,66,.8],["Hauler",12040,34,2.4],["Rover",11950,-34,.9],["Rover",12065,-28,2.7],["Printer",12020,-52,.4],["Radiator",11955,58,0.]]: stand(c[0],c[1],c[2],c[3])
	for c in [[11905,-30],[11935,38],[11995,-40],[12030,42],[12085,-36],[12100,34]]:
		stand("LightMast",c[0],c[1],0.)
		var p:=_at(c[0],c[1]*.8)
		_omni(Vector3(p.x,height(p.x,p.z)+9.,p.z),Color(1.,.88,.7),70.,75.).distance_fade_begin=900.
	stand("Rover",12280,40,.4)
	stand("Lander",11000,-80,1.)
	# Vault approach: the monument vitrine before the finish.
	stand("Monument",12700,-60,1.)
	stand("HabDome",12950,140,2.)

# ---- sky, light, dust ---------------------------------------------------------
func build(route_node):
	track=route_node
	_tables()
	if DisplayServer.get_name()=="headless":
		road()
		return
	load_assets()
	await track.breathe()
	var game=get_parent()
	var sky=ShaderMaterial.new()
	sky.shader=load("res://sky_moon.gdshader")
	sky.set_shader_parameter("earth",load("res://surfaces/moon/earth_albedo.png"))
	game.env.sky.sky_material=sky
	game.env.sky.process_mode=Sky.PROCESS_MODE_QUALITY
	_plan_chunks()
	await track.breathe()
	var started=Time.get_ticks_msec()
	await track.finished(WorkerThreadPool.add_group_task(_chunk,_chunks.size()))
	road()
	tubes()
	await track.breathe()
	structures()
	await track.breathe()
	habitats()
	await track.breathe()
	forcefields()
	await track.breathe()
	life()
	await track.breathe()
	signs()
	await track.breathe()
	_assemble()
	await track.breathe()
	print("Moon built ms ",Time.get_ticks_msec()-started)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--look="):
			for item in arg.get_slice("=",1).split(","): _look.append(item.split_floats(":"))
	set_process(true)

func set_tier(level):
	tier=level

func configure_bounce(_source:Environment):
	pass

func mist(_t,_size,_density):
	pass

func atmosphere(game,s:float):
	var env:Environment=game.env
	# No air: no fog, no scattering. One hard white sun low in the east.
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color(.42,.48,.6)
	var inside:=0. if vacuum(s) else 1.
	var hab:float=track.habitat(s)
	var farm:float=hab if s>4000. else 0.
	env.ambient_light_energy=lerpf(lerpf(.09,.42,inside),.44,hab)
	env.ambient_light_color=Color(.42,.48,.6).lerp(Color(.5,.4,.62) if farm>0. else Color(.4,.5,.68),hab)
	# Humid air inside the domes: enough to show the shafts between the ribs, dark enough to keep the lamps strong.
	env.fog_enabled=hab>0.01
	env.fog_density=.0011*hab
	env.tonemap_exposure=lerpf(.92,1.06,hab)
	env.fog_light_color=Color(.3,.2,.36) if farm>0. else Color(.2,.23,.3)
	env.fog_sky_affect=0.
	env.fog_aerial_perspective=0.
	env.glow_hdr_threshold=1.4
	env.ssr_enabled=env.ssr_enabled
	var az:=deg_to_rad(-38.+.002*s)
	var el:=deg_to_rad(9.)
	game.sun.look_at_from_position(Vector3.ZERO,-Vector3(sin(az)*cos(el),sin(el),-cos(az)*cos(el)))
	game.sun.light_color=Color(1.,.985,.96)
	game.sun.light_energy=3.4
	game.sun.light_angular_distance=.53
	if mats.has("terrain"): mats.terrain.set_shader_parameter("sun_dir",-game.sun.global_basis.z)
	if game.verify and game.race and game.race.countdown<=0.:
		var here=zone(s) if not game.race.finished else "finish"
		if _fps[0]=="": _fps=[here,0,Time.get_ticks_usec()]
		if here!=_fps[0]:
			if _fps[1]>30: print("Moon zone ",_fps[0]," fps ",snappedf(_fps[1]*1e6/(Time.get_ticks_usec()-_fps[2]),.1),"  cpu_ms ",snappedf(_ft[0]/_fps[1],.01)," gpu_ms ",snappedf(_ft[1]/_fps[1],.01))
			_fps=[here,0,Time.get_ticks_usec()]
			_ft=[0.,0.]
		var _rid=get_viewport().get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(_rid,true)
		_ft[0]+=RenderingServer.viewport_get_measured_render_time_cpu(_rid)+RenderingServer.get_frame_setup_time_cpu()
		_ft[1]+=RenderingServer.viewport_get_measured_render_time_gpu(_rid)
		_fps[1]+=1

# Regolith thrown by the wheels on the open surface: ballistic, no drag, no billow.
func _make_dust()->CPUParticles3D:
	var p=CPUParticles3D.new()
	p.local_coords=false
	p.amount=90
	p.lifetime=2.4
	p.direction=Vector3(0,.55,1)
	p.spread=14.
	p.initial_velocity_min=6.
	p.initial_velocity_max=15.
	p.gravity=Vector3(0,-track.MOON_GRAVITY,0)
	p.damping_min=0.
	p.damping_max=0.
	p.emission_shape=CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents=Vector3(.9,.05,.2)
	p.position=Vector3(0,.15,1.9)
	var q=QuadMesh.new()
	q.size=Vector2(.22,.22)
	var m=StandardMaterial3D.new()
	m.albedo_color=Color(.62,.6,.57,.85)
	m.albedo_texture=GradientTexture2D.new()
	m.albedo_texture.fill=GradientTexture2D.FILL_RADIAL
	m.albedo_texture.fill_from=Vector2(.5,.5)
	m.albedo_texture.fill_to=Vector2(1.,.5)
	m.albedo_texture.width=32
	m.albedo_texture.height=32
	m.albedo_texture.gradient=Gradient.new()
	m.albedo_texture.gradient.colors=PackedColorArray([Color.WHITE,Color(1,1,1,0)])
	m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
	m.vertex_color_use_as_albedo=true
	q.material=m
	p.mesh=q
	var ramp=Gradient.new()
	ramp.colors=PackedColorArray([Color(1,1,1,.9),Color(1,1,1,0)])
	p.color_ramp=ramp
	p.emitting=false
	return p

func _process(_dt):
	var game=get_parent()
	if not game.race or not is_instance_valid(game.race.player): return
	var race=game.race
	if not _look.is_empty() or _look_wait>0:
		_look_step(game,race)
		_animate(_dt,race)
		return
	_animate(_dt,race)
	# Set-piece callouts: recorded line if present, otherwise subtitle only.
	if race.countdown<=0. and race.get("sound") and not race._demo:
		for v in _vo_spots:
			if race.distance>=v[0] and race.distance<v[0]+150.:
				race.sound.speak(v[1],v[2],2,120.)
	if _dust.is_empty():
		for car in [race.player]+race.opponents:
			var p=_make_dust()
			car.add_child(p)
			_dust.append(p)
	for i in _dust.size():
		var s:float=race.distance if i==0 else race._ai_s[i-1]
		var v:float=race.speed if i==0 else race._ai_v[i-1]
		var on:bool=vacuum(s) and not track.airborne(s) and v>25. and race.countdown<=0. and not race.paused
		_dust[i].emitting=on
		_dust[i].initial_velocity_max=8.+v*.08

# --look=s[:right:up[:ahead[:aim right[:aim up]]]],... parks the camera on the course and saves a frame each (as preserve.gd).
func _look_step(game,race):
	if game.warming: return
	if _look_wait==0:
		if _look.is_empty():
			set_process(false)
			await race.sound.shutdown()
			get_tree().quit()
			return
		var v:PackedFloat64Array=_look[0]
		race.set_physics_process(false)
		race.distance=v[0]
		race.countdown=0.
		game.console.hud.hide()
		var cam:Camera3D=race._chase_camera
		cam.global_position=track.frame(v[0])*Vector3(v[1] if v.size()>1 else 0.,v[2] if v.size()>2 else 3.2,0)
		cam.look_at(track.frame(v[0]+(v[3] if v.size()>3 else 70.))*Vector3(v[4] if v.size()>4 else 0.,v[5] if v.size()>5 else 1.5,0))
		cam.fov=62
		for car in race.opponents+[race.player]: car.visible=false
	_look_wait+=1
	if _look_wait==50:
		var v:PackedFloat64Array=_look.pop_front()
		game.snapshot(game.shot_path.get_base_dir()+"/look-%05d%s.png"%[v[0],"" if v.size()<2 else "_%d_%d"%[v[1],int(v[2]) if v.size()>2 else 3]])
		_look_wait=0
		if _look.is_empty():
			set_process(false)
			await race.sound.shutdown()
			get_tree().quit()

# ---- colonies -----------------------------------------------------------------
func _smat(shader:String)->ShaderMaterial:
	var m=ShaderMaterial.new()
	m.shader=load("res://"+shader)
	return m

func _emit(c:Color,e:=4.)->StandardMaterial3D:
	var m=StandardMaterial3D.new()
	m.albedo_color=c
	m.emission_enabled=true
	m.emission=c
	m.emission_energy_multiplier=e
	return m

func _lit(c:Color,rough:=.6)->StandardMaterial3D:
	var m=StandardMaterial3D.new()
	m.albedo_color=c
	m.roughness=rough
	return m

func _multi(m:Mesh,items:Array,colors:=[],range_end:=700.,shadow:=false)->MultiMeshInstance3D:
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_colors=not colors.is_empty()
	mm.mesh=m
	mm.instance_count=items.size()
	for i in items.size():
		mm.set_instance_transform(i,items[i])
		if mm.use_colors: mm.set_instance_color(i,colors[i])
	var node=MultiMeshInstance3D.new()
	node.multimesh=mm
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
	node.visibility_range_end=range_end
	add_child(node)
	return node

# Same as _multi, split into size-m cells so frustum culling, range and LOD act per cell.
func _cells(m:Mesh,items:Array,colors:=[],range_end:=700.,shadow:=false,size:=48.):
	var groups={}
	for i in items.size():
		var o:Vector3=items[i].origin
		var k=Vector2i(floori(o.x/size),floori(o.z/size))
		if not groups.has(k): groups[k]=[[],[]]
		groups[k][0].append(items[i])
		if not colors.is_empty(): groups[k][1].append(colors[i])
	for k in groups: _multi(m,groups[k][0],groups[k][1],range_end,shadow)

const CLOTHES=["1d2430","2b2f36","3a3f47","4a2b28","27405f","5b5348","2f3d33","6d6a66","15171c","7a3b2a","1d2430","2b2f36","c9c6bd","a62a24","2f62a0","c9a23a"]
func _crowd(items:Array,rng:RandomNumberGenerator):
	var poses={"Person_Stand":[[],[]],"Person_Cheer":[[],[]],"Person_Wave":[[],[]]}
	for t in items:
		var key=poses.keys()[rng.randi()%3]
		poses[key][0].append(t)
		poses[key][1].append(Color(CLOTHES[rng.randi()%CLOTHES.size()]).srgb_to_linear())
	for key in poses: _cells(mesh(key),poses[key][0],poses[key][1],320.,false,96.)

# Point in a dome's frame: d right of the road, ahead along the road at entry s.
func _at(s:float,d:float,y:=0.)->Vector3:
	var t=upright(s,Vector3(d,0,0))
	return t.origin+Vector3(0,y,0)

func habitats():
	var rng=RandomNumberGenerator.new()
	rng.seed=track.course_seed+77
	for k in _domes.size():
		var dm=_domes[k]
		var c_s:float=dm[4]
		var R:float=dm[3]
		var centre=Vector3(dm[0],dm[2],dm[1])
		var farm:=k==1
		# Shell, with the two road portals cut out where the forcefields stand.
		var shell=MeshInstance3D.new()
		var sphere=SphereMesh.new()
		sphere.radius=R
		sphere.height=R
		sphere.is_hemisphere=true
		sphere.radial_segments=96
		sphere.rings=32
		shell.mesh=sphere
		shell.scale=Vector3(1,.6,1)
		shell.position=centre-Vector3(0,.8,0)
		var glass=_smat("dome_glass.gdshader")
		dome_materials.append(glass)
		glass.render_priority=-1
		if farm: glass.set_shader_parameter("glow",Color(1.,.3,.75))
		# Where the road actually crosses the wall circle.
		var ends=[]
		for dir in [-1,1]:
			var at:float=c_s
			while absf(at-c_s)<R*1.6:
				var o=track.frame(at).origin
				if Vector2(o.x-centre.x,o.z-centre.z).length()>=R: break
				at+=dir*2.
			ends.append(track.frame(at).origin+Vector3(0,2,0))
		glass.set_shader_parameter("portal_a",ends[0])
		glass.set_shader_parameter("portal_b",ends[1])
		glass.set_shader_parameter("portal_r",18.)
		shell.material_override=glass
		shell.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(shell)
		# Footing: a low concrete plinth with a light line hides the seam where the shell meets the ground.
		# Segments, so the road portals stay open.
		var feet=[]
		var lights=[]
		var n:=int(TAU*R/4.)
		for i in n:
			var a:=TAU*i/n
			var p:Vector3=centre+Vector3(sin(a)*R,-.45,cos(a)*R)
			if p.distance_to(ends[0])<20. or p.distance_to(ends[1])<20.: continue
			var b:=Basis(Vector3.UP,a)
			feet.append(Transform3D(b.scaled_local(Vector3(4.3,1.1,3.4)),p))
			lights.append(Transform3D(b.scaled_local(Vector3(4.3,.12,.12)),p+Vector3(sin(a),0,cos(a))*1.75+Vector3(0,.5,0)))
		var foot=BoxMesh.new()
		foot.material=_panel("5f6369","concrete")
		foot.material.set_shader_parameter("concrete",true)
		_multi(foot,feet,[],900.)
		var strip=BoxMesh.new()
		strip.material=_emit(Color(.45,.85,1.),3.)
		_multi(strip,lights,[],900.)
		# Floor and the ring footing.
		var floor_mesh=CylinderMesh.new()
		floor_mesh.top_radius=R
		floor_mesh.bottom_radius=R
		floor_mesh.height=.6
		floor_mesh.radial_segments=96
		var fl=MeshInstance3D.new()
		fl.mesh=floor_mesh
		fl.position=centre-Vector3(0,.56,0)
		var pm=_smat("plaza.gdshader")
		pm.set_shader_parameter("farm",1. if farm else 0.)
		pm.set_shader_parameter("centre",centre)
		pm.set_shader_parameter("radius",R)
		pm.set_shader_parameter("stone",load("res://surfaces/concrete.png"))
		pm.set_shader_parameter("moss",load("res://surfaces/nature/meadow_albedo.png"))
		pm.set_shader_parameter("soil",load("res://surfaces/nature/mud_albedo.png"))
		fl.material_override=pm
		add_child(fl)
		_dome_frame(R,centre,ends)
		_grandstands(c_s,R,rng,farm)
		if farm: _farm(c_s,R,centre,rng)
		else: _colony(c_s,R,centre,rng)

# Structure shared by both domes: arches every 20 degrees clear of the portals, hoops, and a cliff of
# terraced homes round the wall. The arches cast the shadows that sweep the road; the cliff casts none, or
# the 9 degree sun would never reach the floor.
func _dome_frame(R:float,centre:Vector3,ends:Array):
	var base:=Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*R/250.),centre-Vector3(0,.8,0))
	var gates=[]
	for e in ends: gates.append(atan2(e.x-centre.x,e.z-centre.z))
	var ribs=[]
	for i in 18:
		var a:float=gates[0]+deg_to_rad(10.+20.*i)
		if absf(angle_difference(a,gates[1]))>deg_to_rad(6.5): ribs.append(base*Transform3D(Basis(Vector3.UP,a),Vector3.ZERO))
	_multi(mesh("DomeRib"),ribs,[],1500.,true)
	_multi(mesh("DomeNet"),[base],[],1500.)
	var homes={"Habitat_A":[],"Habitat_B":[],"Habitat_C":[]}
	for i in 50:
		var a:=TAU*i/50.
		var clear:=true
		# The whole depth of the bay stays 34 m from the road.
		for r in [178.,205.,232.]:
			var p:Vector3=base*(Vector3(sin(a),0,cos(a))*r)
			clear=clear and absf(locate(p.x,p.z).y)>46.
		if clear: homes[homes.keys()[[0,1,0,2,0][i%5]]].append(base*Transform3D(Basis(Vector3.UP,a),Vector3(0,.5,0)))
	for id in homes: _cells(mesh(id),homes[id],[],1100.,false,1.)

func _omni(p:Vector3,c:Color,e:float,r:float)->OmniLight3D:
	var l:=OmniLight3D.new()
	l.position=p
	l.light_color=c
	l.light_energy=e
	l.omni_range=r
	l.omni_attenuation=1.3
	l.distance_fade_enabled=true
	l.distance_fade_begin=260.
	l.distance_fade_length=60.
	add_child(l)
	return l

func _pools(items:Array,tint:Color,energy:float):
	var pool=QuadMesh.new()
	pool.material=_smat("light_pool.gdshader")
	pool.material.set_shader_parameter("tint",tint)
	pool.material.set_shader_parameter("energy",energy)
	_multi(pool,items,[],400.)

# Loose planting: n plants from ids between lateral d0 and d1 either side, inside the dome.
func _plant(ids:Array,n:int,d0:float,d1:float,sc:Vector2,ctx:Array,reach:float,shadow:=false):
	var rng:RandomNumberGenerator=ctx[2]
	var centre:Vector3=ctx[1]
	var sets={}
	for i in n:
		var s:float=ctx[0]+rng.randf_range(-1.,1.)*ctx[3]
		var side:=1. if i%2 else -1.
		var d:=rng.randf_range(d0,d1)
		if d<28. and _stand_at(ctx,s,side): continue
		var p:=upright(s,Vector3(side*d,0,0)).origin
		if Vector2(p.x-centre.x,p.z-centre.z).length()>ctx[3]*.96 or absf(locate(p.x,p.z).y)<d0-1.: continue
		p.y=centre.y-.28
		var id:String=ids[rng.randi()%ids.size()]
		if not sets.has(id): sets[id]=[]
		sets[id].append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled_local(Vector3.ONE*rng.randf_range(sc.x,sc.y)),p))
	for id in sets: _cells(mesh(id),sets[id],[],reach,shadow,48.)

# One stand of three bays each side, staggered, so one side of the dome is always open to view.
func _stand_at(ctx:Array,s:float,side:float,pad:=4.)->bool:
	var off:float=(s-ctx[0])*side
	return off>52.-pad and off<124.+pad

func _grandstands(c_s:float,R:float,rng:RandomNumberGenerator,farm:bool):
	var steps=[]
	var people=[]
	for side in [-1.,1.]:
		for k in 3:
			var t=upright(c_s+side*(64.+k*24.))
			steps.append(Transform3D(t.basis if side>0. else t.basis*Basis(Vector3.UP,PI),t.origin+t.basis.x*side*18.))
			for row in 5:
				var d:float=side*(18.+row*1.6)
				for n in 20:
					if rng.randf()<.25: continue
					var at=t.origin+t.basis.x*(d+rng.randf_range(-.2,.2))+t.basis.z*(n*1.12-11.+rng.randf_range(-.3,.3))+Vector3(0,.3+row*.6,0)
					people.append(Transform3D(Basis(Vector3.UP,(-PI*.5 if side>0. else PI*.5)+t.basis.get_euler().y+rng.randf_range(-.4,.4)).scaled_local(Vector3.ONE*rng.randf_range(.88,1.04)),at))
	_cells(mesh("Grandstand"),steps,[],600.,true,96.)
	# Gallery over the road between the portal and the centre.
	var g=upright(c_s-R*.6)
	_multi(mesh("GalleryBridge"),[g],[],900.,true)
	for n in 40:
		var x=rng.randf_range(-25.,25.)
		people.append(Transform3D(Basis(Vector3.UP,PI+rng.randf_range(-.4,.4)),g.origin+g.basis.x*x+g.basis.z*rng.randf_range(-2.8,2.)+Vector3(0,17.6,0)))
	_crowd(people,rng)

# Tranquility: the Arbor over the road at the centre, falls from its lowest garden, trams round the terraces.
func _colony(c_s:float,R:float,centre:Vector3,rng:RandomNumberGenerator):
	var floor_y:=centre.y-.26
	var mid:=upright(c_s)
	mid.origin.y=floor_y
	_multi(mesh("Spire"),[mid],[],1500.,true)
	_falls(mid)
	for x in [-20.,20.]:
		_omni(mid*Vector3(x,34,0),Color(1.,.68,.38),26.,64.).light_cull_mask=1
		_omni(mid*Vector3(0,64.,x*1.1),Color(1.,.7,.4),20.,46.)
		_omni(mid*Vector3(x*1.35,12,0),Color(.4,.78,1.),40.,48.)
	var ctx=[c_s,centre,rng,R]
	_plant(["Fern_A","GrassPatch_A","Bush_B","FlowerPatch_A","GrassPatch_A"],1500,14.2,24.,Vector2(.9,1.7),ctx,150.)
	_plant(["Bush_A","Bush_B"],420,18.,46.,Vector2(1.2,2.2),ctx,240.)
	_plant(["Birch_A_mid","Willow_A_mid","Oak_A_mid"],130,23.,60.,Vector2(.5,.85),ctx,600.,true)
	_plant(["Birch_A_mid","Oak_A_mid"],90,60.,150.,Vector2(.6,1.),ctx,700.)
	var kerbs=[]
	var lamps=[]
	var pools=[]
	var s:=c_s-R*.95
	var n:=0
	while s<c_s+R*.95:
		for side in [-1.,1.]:
			var t:=upright(s,Vector3(side*13.6,0,0))
			t.origin.y=floor_y
			if side<0.: t.basis=t.basis*Basis(Vector3.UP,PI)
			if not _stand_at(ctx,s,side,0.): kerbs.append(t)
			if n%4==(0 if side>0. else 2):
				var l:=t.translated_local(Vector3(.9,0,0))
				l.basis=l.basis*Basis(Vector3.UP,PI)
				lamps.append(l)
				pools.append(Transform3D(Basis(Vector3.RIGHT,-PI*.5).scaled_local(Vector3(24,24,1)),t*Vector3(-.8,.42,0)))
		s+=8.
		n+=1
	_cells(mesh("Planter"),kerbs,[],320.,false,96.)
	_multi(mesh("Lamp"),lamps,[],420.)
	_pools(pools,Color(1.,.68,.36),.32)
	# Tram beam in front of the terraces on slim piers, two trams each way.
	var ring:=Transform3D(Basis.IDENTITY,centre+Vector3(0,22,0))
	_multi(mesh("Guideway"),[ring],[],1200.,true)
	var piers=[]
	for i in 36:
		var p:=centre+Vector3(sin(i*TAU/36.),0,cos(i*TAU/36.))*164.
		if absf(locate(p.x,p.z).y)>18.: piers.append(Transform3D(Basis.IDENTITY.scaled(Vector3(1.6,20.2,1.6)),Vector3(p.x,centre.y+9.9,p.z)))
	var pier=CylinderMesh.new()
	pier.height=1.
	pier.top_radius=.5
	pier.bottom_radius=.7
	pier.radial_segments=10
	pier.rings=1
	pier.material=_panel("5f6369","concrete")
	pier.material.set_shader_parameter("concrete",true)
	_multi(pier,piers,[],900.)
	for i in 4: _mover("Tram",{"kind":"tram","centre":centre+Vector3(0,22,0),"r":164.,"phase":i*TAU/4.,"speed":.11})
	_drones(8,R,centre,rng,26.,80.)

func _mover(id:String,mv:Dictionary):
	mv.node=MeshInstance3D.new()
	mv.node.mesh=mesh(id)
	add_child(mv.node)
	_movers.append(mv)

func _drones(n:int,R:float,centre:Vector3,rng:RandomNumberGenerator,low:float,high:float):
	for i in n: _mover("Drone_Hopper",{"kind":"orbit","centre":centre+Vector3(0,rng.randf_range(low,high),0),"r":rng.randf_range(R*.15,R*.6),"phase":rng.randf()*TAU,"speed":rng.randf_range(.1,.3)})

# Two curved sheets off the rim of the Arbor's 46 m garden, either side of the road, into misted pools.
func _falls(mid:Transform3D):
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.,1.]:
		for i in 10:
			for j in 12:
				for c in [[0,0],[1,0],[1,1],[0,0],[1,1],[0,1]]:
					var u:float=(i+c[0])/10.
					var v:float=(j+c[1])/12.
					var a:float=side*PI*.5+(u-.5)*.62
					var r:=33.4+1.8*sqrt(v)
					st.set_uv(Vector2(side*30.+u*21.,u*2.-1.))
					st.set_uv2(Vector2(v,44.6))
					st.set_normal(Vector3(sin(a),0,cos(a)))
					st.add_vertex(Vector3(sin(a)*r,45.-44.6*v,cos(a)*r))
	var noise:=NoiseTexture2D.new()
	noise.seamless=true
	noise.generate_mipmaps=true
	noise.noise=FastNoiseLite.new()
	noise.noise.frequency=.02
	var water:=_smat("falls.gdshader")
	water.set_shader_parameter("streaks",noise)
	water.set_shader_parameter("water",load("res://surfaces/fall.png"))
	st.set_material(water)
	# On its own layer, so the warm lamps under the garden leave the water white.
	_multi(st.commit(),[mid],[],900.).layers=16
	var spray:=_smat("falls.gdshader")
	spray.set_shader_parameter("streaks",noise)
	spray.set_shader_parameter("spray",true)
	var q:=QuadMesh.new()
	q.material=spray
	var items=[]
	var tones=[]
	for i in 16:
		var side:=1. if i%2 else -1.
		items.append(mid*Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*(10.+i%5*2.)),Vector3(side*(35.+i%3),2.+i%4,(i-7.5)*1.5)))
		tones.append(Color(1,1,1,.3))
	_multi(q,items,tones,500.)
	var pool:=CylinderMesh.new()
	pool.top_radius=12.
	pool.bottom_radius=12.
	pool.height=.5
	pool.material=_lit(Color(.02,.05,.06),.06)
	_multi(pool,[mid.translated_local(Vector3(-38,.2,0)),mid.translated_local(Vector3(38,.2,0))],[],700.)

# One crop band: rows every step metres from d0 to d1 either side, segments every seg metres along the road.
func _band(rows:Dictionary,ctx:Array,ids:Array,d0:float,d1:float,step:float,seg:float):
	var c_s:float=ctx[0]
	var R:float=ctx[1]
	var centre:Vector3=ctx[2]
	var k:=0
	for side in [-1,1]:
		var d:=d0
		while d<d1:
			var id:String=ids[k%ids.size()]
			k+=1
			var s0:=c_s-R+fposmod(d*1.7,seg)
			while s0<c_s+R:
				var t=upright(s0,Vector3(side*d,0,0))
				var here:=s0
				s0+=seg
				var p:Vector3=t.origin
				if Vector2(p.x-centre.x,p.z-centre.z).length()>R-8.: continue
				if d<28. and _stand_at(ctx,here,side): continue
				p.y=ctx[3]
				if not rows.has(id): rows[id]=[]
				rows[id].append(Transform3D(t.basis if side>0 else t.basis*Basis(Vector3.UP,PI),p))
			d+=step

# Highland farm: tomatoes and salad along the kerb, an avenue of grow towers behind them, the Helix winding
# round the road at the centre and a harvest crane working over it.
func _farm(c_s:float,R:float,centre:Vector3,rng:RandomNumberGenerator):
	var floor_y:=centre.y-.26
	var rows={}
	var ctx=[c_s,R,centre,floor_y,rng]
	_band(rows,ctx,["Planter"],13.4,14.,1.,8.)
	_band(rows,ctx,["GreensBed"],15.,16.,2.,6.2)
	_band(rows,ctx,["TomatoRow","TomatoRow","PepperRow"],17.4,23.,1.9,6.2)
	_band(rows,ctx,["TomatoRow","PepperRow","TomatoRow"],35.,48.,3.2,6.2)
	var ranges={"Planter":320.,"GreensBed":150.,"TomatoRow":190.,"PepperRow":170.}
	for id in rows: _cells(mesh(id),rows[id],[],ranges[id],false,48.)
	# The Helix: two strands of planted trays, 34 m radius, one turn in 150 m: three whole arches,
	# foot to foot, one every 75 m.
	var trays=[]
	for i in 220:
		for strand in 2:
			var a:=TAU*i/110.+PI*strand
			# Strand 0 begins and ends at the crown: keep only its middle arch.
			if strand==0 and (i<55 or i>165): continue
			var s:=c_s-150.+i*1.37
			var y:=16.+cos(a)*34.
			if y<1.: continue
			var t:=upright(s)
			t.origin.y=floor_y
			var up:=t.basis*Vector3(-sin(a),-cos(a),0)
			var fwd:=(t.basis*Vector3(cos(a)*34.*TAU/150.,-sin(a)*34.*TAU/150.,-1.)).normalized()
			trays.append(Transform3D(Basis(fwd,up,fwd.cross(up).normalized()),t*Vector3(sin(a)*34.,y,0)))
	var towers={"GrowTower_A":[],"GrowTower_B":[],"GrowTower_C":[]}
	var pools=[]
	for line in [[28.,24.,1.],[58.,36.,1.1],[96.,48.,1.2]]:
		var s:float=c_s-R*.9
		var n:=0
		while s<c_s+R*.9:
			for side in [-1.,1.]:
				var p:=upright(s,Vector3(side*line[0],0,0)).origin
				if Vector2(p.x-centre.x,p.z-centre.z).length()>172. and line[0]>40. or _stand_at(ctx,s,side) and line[0]<40.: continue
				p.y=floor_y
				if trays.any(func(q): return Vector2(q.origin.x-p.x,q.origin.z-p.z).length()<8.): continue
				towers[towers.keys()[(n+int(side>0.))%3]].append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled_local(Vector3.ONE*line[2]*rng.randf_range(.92,1.05)),p))
				if line[0]<40.: pools.append(Transform3D(Basis(Vector3.RIGHT,-PI*.5).scaled_local(Vector3(30,30,1)),p+Vector3(0,.5,0)))
			s+=line[1]
			n+=1
	for id in towers: _cells(mesh(id),towers[id],[],700.,true,64.)
	_pools(pools,Color(1.,.22,.62),.28)
	_multi(mesh("HelixTray"),trays,[],900.,true)
	for i in 6:
		var p:=upright(c_s-200.+i*80.,Vector3((22. if i%2 else -22.),0,0)).origin
		_omni(p+Vector3(0,14,0),Color(1.,.28,.7) if i%3 else Color(1.,.9,.76),14.,44.)
	_plant(["Oak_A_mid","Willow_A_mid","Birch_A_mid"],110,64.,160.,Vector2(.5,.8),[c_s,centre,rng,R],600.)
	_mover("Gantry",{"kind":"gantry","s":c_s-60.,"y":floor_y})
	_drones(8,R,centre,rng,14.,50.)
	print("Moon farm towers ",towers.GrowTower_A.size()*3," trays ",trays.size())

# ---- forcefields --------------------------------------------------------------
func _arch_mesh()->ArrayMesh:
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n=40
	for i in n:
		var a0=PI*i/n
		var a1=PI*(i+1)/n
		for v in [Vector3.ZERO,Vector3(cos(a0)*16.4,sin(a0)*15.6,0),Vector3(cos(a1)*16.4,sin(a1)*15.6,0)]:
			st.add_vertex(v+Vector3(0,.0,0))
	return st.commit()

func forcefields():
	var arch=_arch_mesh()
	for b in track.barriers():
		var f=track.frame(b)
		var node=MeshInstance3D.new()
		node.mesh=arch
		var m=_smat("forcefield.gdshader")
		var to_vac:bool=vacuum(b+12.) or vacuum(b-12.)
		m.set_shader_parameter("tint",Color(.25,.75,1.) if to_vac else Color(.45,1.,.75))
		node.material_override=m
		node.transform=f
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		# Emitter ring framing the membrane, and condensation haze on the pressurised side.
		var ring=TorusMesh.new()
		ring.inner_radius=15.9
		ring.outer_radius=16.9
		ring.rings=64
		var rn=MeshInstance3D.new()
		rn.mesh=ring
		rn.transform=f.rotated_local(Vector3.RIGHT,PI*.5).scaled_local(Vector3(1,1,.96))
		rn.material_override=_emit(Color(.35,.85,1.),6.)
		add_child(rn)
		var haze=MeshInstance3D.new()
		haze.mesh=arch
		var hm=StandardMaterial3D.new()
		hm.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		hm.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		hm.albedo_color=Color(.8,.9,1.,.03)
		hm.cull_mode=BaseMaterial3D.CULL_DISABLED
		haze.material_override=hm
		var side:float=1. if vacuum(b+12.) else -1.
		for k in 3:
			var hz=haze.duplicate()
			hz.transform=f.translated_local(Vector3(0,0,side*(1.5+k*1.8)))
			add_child(hz)
		haze.free()
		_fields.append([b,m,0.])

# ---- surface life -------------------------------------------------------------
func life():
	var rng=RandomNumberGenerator.new()
	rng.seed=track.course_seed+99
	# Rovers and haulers driving surface tracks beside the route.
	for k in 10:
		var id="Rover" if k%2==0 else "Hauler"
		var n=MeshInstance3D.new()
		n.mesh=mesh(id)
		add_child(n)
		var s0=[1300.,2100.,2400.,5400.,6000.,7100.,7300.,10500.,11200.,12100.][k]
		_movers.append({"kind":"drive","node":n,"s":s0,"d":(45.+rng.randf()*40.)*(1 if k%3 else -1),"v":rng.randf_range(6.,14.)*(1 if k%2 else -1),"range":260.})
	# Convoys: a rover leading three haulers in line along the surface tracks.
	for c in [[2560.,30.,6.],[2520.,-40.,6.],[4700.,-85.,-8.],[6200.,95.,10.],[10900.,-75.,-9.]]:
		for k in 4:
			var n=MeshInstance3D.new()
			n.mesh=mesh("Rover" if k==0 else "Hauler")
			add_child(n)
			_movers.append({"kind":"drive","node":n,"s":c[0]-k*16.*signf(c[2]),"d":c[1],"v":c[2],"range":420.})
	# Regolith mining: an excavator pit with a refinery, haulers and a conveyor tower throwing spoil
	# in clean ballistic arcs (no air: the dust never billows, it falls on parabolas).
	var dust_mat=ShaderMaterial.new()
	dust_mat.shader=load("res://moon_dust.gdshader")
	for site in [[2720.,-62.],[5650.,140.],[6650.,-150.],[10300.,130.]]:
		stand("Refinery",site[0]+30.,site[1]+40.*signf(site[1]),rng.randf()*TAU)
		stand("Ejecta_A",site[0],site[1],rng.randf()*TAU,1.4)
		stand("Hauler",site[0]-25.,site[1]-10.*signf(site[1]),rng.randf()*TAU)
		stand("SolarField",site[0]+80.,site[1]+30.*signf(site[1]),0.)
		var t=upright(site[0],Vector3(site[1],0,0))
		t.origin.y=height(t.origin.x,t.origin.z)+3.
		var plume=GPUParticles3D.new()
		plume.amount=420
		plume.lifetime=7.
		plume.preprocess=7.
		plume.fixed_fps=30
		var pm=ParticleProcessMaterial.new()
		pm.emission_shape=ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius=.5
		pm.particle_flag_align_y=true
		pm.direction=Vector3(0,.8,-1.)
		pm.spread=2.5
		pm.initial_velocity_min=7.4
		pm.initial_velocity_max=8.3
		pm.gravity=Vector3(0,-1.62,0)
		pm.scale_min=.9
		pm.scale_max=1.7
		var g=Gradient.new()
		g.offsets=PackedFloat32Array([0.,.05,.85,1.])
		g.colors=PackedColorArray([Color(1,1,1,0),Color(1,1,1,1),Color(1,1,1,.8),Color(1,1,1,0)])
		pm.color_ramp=GradientTexture1D.new()
		pm.color_ramp.gradient=g
		plume.process_material=pm
		plume.draw_pass_1=QuadMesh.new()
		plume.material_override=dust_mat
		plume.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		plume.transform=t.rotated_local(Vector3.UP,rng.randf()*TAU)
		plume.visibility_aabb=AABB(Vector3(-80,-10,-160),Vector3(160,90,200))
		plume.visibility_range_end=1600.
		add_child(plume)
	# More solar arrays and parked landers on the open mare.
	for f in [[2820.,52.],[2980.,-58.],[1700.,-120.],[3900.,150.],[8000.,-140.],[11700.,160.]]: stand("SolarField",f[0],f[1],0.)
	for l in [[2900.,40.],[2250.,-95.],[6900.,110.],[12000.,-110.]]: stand("Lander",l[0],l[1],rng.randf()*TAU)
	# Lit hab clusters on the crater rims.
	for spot in [[3130,170],[3130,-190],[4060,210],[9120,160],[9880,-170],[11350,240]]:
		stand("HabModule",spot[0],spot[1],rng.randf()*TAU)
		stand("HabModule",spot[0]+20,spot[1]+18*signf(spot[1]),rng.randf()*TAU)
		stand("Greenhouse",spot[0]-25,spot[1]+30*signf(spot[1]),rng.randf()*TAU)
		stand("LightMast",spot[0],spot[1]-22*signf(spot[1]),0.)
		stand("Radiator",spot[0]+40,spot[1],0.)
	# Spaceport beside the mass driver: three pads, a parked ship, and a lander cycling up and down.
	for i in 3:
		var t=upright(7330+i*64,Vector3(-82,0,0))
		t.origin.y=height(t.origin.x,t.origin.z)
		var pad=CylinderMesh.new()
		pad.top_radius=22.
		pad.bottom_radius=24.
		pad.height=1.2
		pad.radial_segments=32
		var pn=MeshInstance3D.new()
		pn.mesh=pad
		pn.position=t.origin+Vector3(0,.6,0)
		pn.material_override=_lit(Color(.7,.7,.68),.8)
		add_child(pn)
		var ring=TorusMesh.new()
		ring.inner_radius=18.5
		ring.outer_radius=19.3
		var rn=MeshInstance3D.new()
		rn.mesh=ring
		rn.position=t.origin+Vector3(0,1.25,0)
		rn.material_override=_emit(Color(1.,.55,.15),5.)
		add_child(rn)
		if i==0: place("Lander",t.translated_local(Vector3(0,1.2,0)))
		if i==2:
			_lander=MeshInstance3D.new()
			_lander.mesh=mesh("Lander")
			_lander.position=t.origin+Vector3(0,1.2,0)
			add_child(_lander)
			var glow=OmniLight3D.new()
			glow.light_color=Color(1.,.6,.3)
			glow.omni_range=40.
			glow.light_energy=0.
			glow.name="Glow"
			_lander.add_child(glow)
			var flame=MeshInstance3D.new()
			var cone=CylinderMesh.new()
			cone.top_radius=1.6
			cone.bottom_radius=.1
			cone.height=10.
			flame.mesh=cone
			flame.position=Vector3(0,-4,0)
			flame.material_override=_emit(Color(1.,.75,.4),8.)
			flame.name="Flame"
			_lander.add_child(flame)
			_lander_dust=_make_dust()
			_lander_dust.amount=240
			_lander_dust.lifetime=4.
			_lander_dust.direction=Vector3(0,.25,0)
			_lander_dust.spread=88.
			_lander_dust.initial_velocity_min=10.
			_lander_dust.initial_velocity_max=26.
			_lander_dust.emission_box_extents=Vector3(4,.1,4)
			_lander_dust.position=t.origin+Vector3(0,1.5,0)
			_lander_dust.mesh.size=Vector2(.6,.6)
			add_child(_lander_dust)
			_lander.set_meta("base",_lander.position)
	stand("Monument",7480,-150,0.)
	# Mass-driver cargo pods: glowing capsules streak along the rail and off its far end.
	for i in 2:
		var pod=MeshInstance3D.new()
		var cap=CapsuleMesh.new()
		cap.radius=1.2
		cap.height=6.
		pod.mesh=cap
		pod.material_override=_emit(Color(.6,.9,1.),9.)
		add_child(pod)
		var light=OmniLight3D.new()
		light.light_color=Color(.5,.85,1.)
		light.omni_range=30.
		light.light_energy=5.
		pod.add_child(light)
		_pods.append([pod,i*3.])
	# Blinking beacons on every pylon foot and pad: emissive spheres keyed by phase.
	var bl=[]
	for s in range(-200,13400,96):
		if not sealed(s) or in_dome(s): continue
		for side in [-1,1]: bl.append(Transform3D(Basis.IDENTITY,track.frame(s)*Vector3(side*17.2,16.4,0)))
	var bulb=SphereMesh.new()
	bulb.radius=.35
	bulb.height=.7
	bulb.radial_segments=12
	bulb.rings=6
	var blink=ShaderMaterial.new()
	blink.shader=Shader.new()
	blink.shader.code="shader_type spatial;render_mode unshaded;void fragment(){vec3 w=(INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz;float on=step(.82,fract(TIME*.7+fract(w.z*.013)));ALBEDO=vec3(1.,.15,.1)*(.15+on*6.);}"
	bulb.material=blink
	_multi(bulb,bl,[],1600.)

# Distance-to-colony boards on the tube roofs, colony names over the dome portals.
func signs():
	var dests=[[600.,"TRANQUILITY COLONY"],[2000.,"MARE SURFACE  ·  AIRLOCK 1"],[7200.,"KEPLER SPACEPORT"],[8700.,"HIGHLAND FARM DOME"],[13000.,"COPERNICUS VAULT"]]
	for s in range(200,12900,500):
		if not sealed(s) or in_dome(s) or not sealed(s+40.): continue
		var next=null
		for d in dests:
			if d[0]>s+60.:
				next=d
				break
		if next==null: continue
		var label=Label3D.new()
		label.text="%s   %.1f KM  ▸" % [next[1],(next[0]-s)/1000.]
		label.font_size=96
		label.pixel_size=.022
		label.modulate=Color(.55,.95,1.)
		label.outline_size=0
		label.shaded=false
		label.double_sided=false
		label.transform=track.frame(s).translated_local(Vector3(0,12.2,0)).rotated_local(Vector3.UP,PI)
		label.visibility_range_end=420.
		add_child(label)
		var board=MeshInstance3D.new()
		var bm=BoxMesh.new()
		bm.size=Vector3(label.text.length()*1.25+3.,3.,.2)
		board.mesh=bm
		board.material_override=_lit(Color(.03,.05,.08),.4)
		board.transform=track.frame(s).translated_local(Vector3(0,12.2,.15))
		add_child(board)
	# Names on the lit panel over each portal.
	var portals:={60.:.9,13000.:.9}
	for b in track.barriers():
		if not vacuum(b-20.) and not vacuum(b+20.): portals[b]=.95
	for s in portals:
		var near=dests.filter(func(d): return d[0]>=s)
		if near.is_empty(): continue
		var label=Label3D.new()
		label.text=near[0][1] if s!=60. else "TRANQUILITY COLONY"
		label.font_size=160
		label.pixel_size=.0092*minf(1.,20./label.text.length())
		label.modulate=Color(.02,.03,.05)
		label.outline_modulate=Color(.02,.03,.05)
		label.outline_size=14
		label.shaded=false
		label.double_sided=false
		label.visibility_range_end=700.
		label.transform=track.frame(s).translated_local(Vector3(0,15.,.95)*portals[s])
		add_child(label)

func _animate(dt:float,race):
	_time+=dt
	var car_pos:Vector3=race.player.global_position
	for m in _crowd_mats: m.set_shader_parameter("car",car_pos)
	for f in _fields:
		var m:ShaderMaterial=f[1]
		var d:float=absf(race.distance-f[0])
		if d<10. and f[2]<.5:
			f[2]=1.
			m.set_shader_parameter("hit",Vector2(race._lateral,1.2))
		f[2]=maxf(0.,f[2]-dt*1.4)
		m.set_shader_parameter("flash",f[2])
	for mv in _movers:
		var n:Node3D=mv.node
		if car_pos.distance_squared_to(n.global_position)>1.6e6 and Engine.get_process_frames()%15!=0: continue
		match mv.kind:
			"tram","orbit":
				var a:float=mv.phase+_time*mv.speed
				var p:Vector3=mv.centre+Vector3(sin(a),0,cos(a))*mv.r
				n.global_transform=Transform3D(Basis(Vector3.UP,a+PI*.5),p)
			"gantry":
				var t=upright(mv.s+sin(_time*.12)*70.)
				t.origin.y=mv.y
				n.global_transform=t
			"drive":
				var s:float=mv.s+fposmod(_time*mv.v,mv.range)
				var t=upright(s,Vector3(mv.d,0,0))
				t.origin.y=height(t.origin.x,t.origin.z)
				n.global_transform=t.rotated_local(Vector3.UP,0. if mv.v<0 else PI)
	var md=upright(7200.)
	md.origin.y=curve(PLAIN,7200.)+6.
	for p in _pods:
		var t:float=fposmod(_time+p[1],6.)
		var x:float=-70.+t*t*16.
		p[0].visible=t<4.5
		p[0].global_transform=Transform3D(md.basis*Basis(Vector3.FORWARD,PI*.5),md.origin+md.basis.x*x+Vector3(0,maxf(0.,x-60.)*.25,0))
	if _lander:
		# 20 s cycle: rest, climb on its engine, hover, descend, settle.
		var c:float=fposmod(_time,20.)
		var y:float=smoothstep(4.,10.,c)*60.*(1.-smoothstep(12.,18.,c))
		var burn:bool=c>3.5 and c<18.5
		_lander.position=_lander.get_meta("base")+Vector3(0,y,0)
		_lander.get_node("Glow").light_energy=8. if burn else 0.
		_lander.get_node("Flame").visible=burn
		_lander_dust.emitting=burn and y<25.

# Mag-rail climb: glowing adhesion rails along both kerbs and lit rungs across the deck.
func _climb_rails():
	var rails=[]
	for w in track.CLIMBS:
		var at:float=w[0]-40.
		while at<w[1]+30.:
			var f:Transform3D=track.frame(at)
			for side in [-1.,1.]: rails.append(Transform3D(f.basis.scaled_local(Vector3(.4,.22,2.3)),f*Vector3(side*10.6,.15,0)))
			if int(at)%12==0: rails.append(Transform3D(f.basis.scaled_local(Vector3(19.,.04,.35)),f*Vector3(0,.03,0)))
			# Rail gantries over the climb: two posts and a lit crossbar every 24 m.
			if int(at)%24==0:
				for side in [-1.,1.]: rails.append(Transform3D(f.basis.scaled_local(Vector3(.5,7.,.5)),f*Vector3(side*11.4,3.5,0)))
				rails.append(Transform3D(f.basis.scaled_local(Vector3(23.,.45,.5)),f*Vector3(0,7.,0)))
			at+=2.
	if rails.is_empty(): return
	# Floodlights up the crater wall so the climb, the strata and the floor below are lit.
	for w in track.CLIMBS:
		for k in 4:
			var f:Transform3D=track.frame(lerpf(w[0]-20.,w[1]+10.,k/3.))
			var l=OmniLight3D.new()
			l.light_color=Color(1.,.86,.66)
			l.light_energy=8.
			l.omni_range=60.
			l.position=f*Vector3(0,9.,0)
			add_child(l)
	var m=BoxMesh.new()
	m.material=_emit(Color(.35,.85,1.),3.)
	_multi(m,rails,[],900.)

# Rille chain: boulders down the walls and on the floor, survey masts and beacons on both rims,
# and work lamps in each trench so the floor reads instead of going black.
func _rille_dressing():
	var rng=RandomNumberGenerator.new()
	rng.seed=track.course_seed+77
	var marks=[]
	for hp in track.HOPS:
		var c:float=(hp[0]+hp[1])*.5
		for k in 26:
			var s:float=c+rng.randf_range(-28.,28.)
			var d:float=rng.randf_range(-160.,160.)
			if absf(d)<16.: continue
			stand(["MoonRock_B","MoonRock_C","MoonRock_D","MoonRock_E"][k%4],s,d,rng.randf()*TAU,rng.randf_range(.6,1.6))
		for rim in [hp[0]-2.,hp[1]+2.]:
			for side in [-1.,1.]:
				stand("LightMast",rim,side*24.,0.)
				for k in 6:
					var o:Vector3=upright(rim,Vector3(side*(30.+k*14.),0,0)).origin
					marks.append(Transform3D(Basis.IDENTITY.scaled_local(Vector3(.7,.7,.7)),Vector3(o.x,height(o.x,o.z)+.6,o.z)))
		# Work lamps down on the floor: light raking across it shows the rubble, light from above hid it.
		for lamp in [[c+4.,-24.,Color(1.,.90,.77),38.],[c+26.,30.,Color(.80,.87,1.),20.]]:
			stand("LightMast",lamp[0],lamp[1],0.)
			var l=OmniLight3D.new()
			l.light_color=lamp[2]
			l.light_energy=lamp[3]
			l.omni_range=110.
			l.omni_attenuation=1.
			var o:Vector3=upright(lamp[0],Vector3(lamp[1],0,0)).origin
			l.position=Vector3(o.x,height(o.x,o.z)+7.,o.z)
			add_child(l)
	var m=BoxMesh.new()
	m.material=_emit(Color(1.,.55,.15),6.)
	_multi(m,marks,[],900.)
