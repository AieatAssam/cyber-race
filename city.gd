extends Node3D
var track
var rng=RandomNumberGenerator.new()
var batches={}
var mats={}
var cube=bevelled()
var tower_mesh=ArrayMesh.new()
var glass=ShaderMaterial.new()
var occupied={}
var models={}
var modules={}
# Unit box with zero-width faces along its edges and corners. UV2 marks it for
# cladding.gdshaderinc, which opens them into a bevel; other shaders see a plain box.
func bevelled():
	var a=BoxMesh.new().get_mesh_arrays()
	var p=a[Mesh.ARRAY_VERTEX]
	var n=a[Mesh.ARRAY_NORMAL]
	var idx=Array(a[Mesh.ARRAY_INDEX])
	var add=func(i,j,k):
		var q=[i,j,k].map(func(v):return p[v]*.8+n[v]*.1)
		var out=(q[1]-q[0]).cross(q[2]-q[0]).dot(n[i]+n[j]+n[k])
		idx.append_array([i,k,j] if out>0. else [i,j,k])
	for i in 24:
		for j in range(i+1,24):
			if not p[i].is_equal_approx(p[j]): continue
			for k in range(j+1,24):
				if p[i].is_equal_approx(p[k]): add.call(i,j,k)
			# The other end of this edge, joined once.
			var along=n[i].cross(n[j]).abs()
			if p[i].dot(along)>0.: continue
			var far=p[i]+along
			for k in 24:
				if not p[k].is_equal_approx(far): continue
				if n[k].is_equal_approx(n[i]):
					add.call(i,j,k)
				elif n[k].is_equal_approx(n[j]):
					for m in 24:
						if p[m].is_equal_approx(far) and n[m].is_equal_approx(n[i]): add.call(m,j,k)
	var mark=PackedVector2Array()
	mark.resize(24)
	mark.fill(Vector2(0,7))
	a[Mesh.ARRAY_INDEX]=PackedInt32Array(idx)
	a[Mesh.ARRAY_TEX_UV2]=mark
	var box_mesh=ArrayMesh.new()
	box_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
	return box_mesh
func load_models():
	var distant=ShaderMaterial.new()
	distant.shader=load("res://distant.gdshader")
	var skyline=ShaderMaterial.new()
	skyline.shader=load("res://distant_solid.gdshader")
	mats.rotorLamp=ShaderMaterial.new()
	mats.rotorLamp.shader=preload("res://rotor.gdshader")
	for i in 5:
		var cloth=ShaderMaterial.new()
		cloth.shader=preload("res://spectator.gdshader")
		cloth.set_shader_parameter("fabric",i)
		mats[["jacket","skin","denim","hair","silk"][i]]=cloth
	mats.windscreen=StandardMaterial3D.new()
	mats.windscreen.albedo_color=Color("163345")
	mats.windscreen.metallic=.72
	mats.windscreen.roughness=.12
	mats.windscreen.emission_enabled=true
	mats.windscreen.emission=Color("10293a")
	mats.windscreen.clearcoat_enabled=true
	mats.windscreen.clearcoat=.85
	mats.airframe=StandardMaterial3D.new()
	mats.airframe.albedo_color=Color("aec8d3")
	mats.airframe.metallic=.53
	mats.airframe.roughness=.26
	mats.airframe.emission_enabled=true
	mats.airframe.emission=Color("354654")
	mats.trim=StandardMaterial3D.new()
	mats.trim.albedo_color=Color("1b2129")
	mats.trim.metallic=.35
	mats.trim.roughness=.42
	mats.disc=ShaderMaterial.new()
	mats.disc.shader=preload("res://impeller.gdshader")
	mats.Ribbon=ShaderMaterial.new()
	mats.Ribbon.shader=preload("res://ribbon.gdshader")
	var insets={}
	for key in ["ice","pink","amber","white","red","guide","cabinLight"]:
		var inset=ShaderMaterial.new()
		inset.shader=preload("res://inset.gdshader")
		inset.set_shader_parameter("tint",mats[key].albedo_color)
		inset.set_shader_parameter("power",mats[key].emission_energy_multiplier*.69)
		insets[key]=inset
	mats.suede=mats.dark
	for slot in ["crowd","lantern","louvre","skyline"]:
		var made=ShaderMaterial.new()
		made.shader=load("res://city/"+slot+".gdshader")
		mats["paper" if slot=="lantern" else slot]=made
	var library=load("res://kits.glb").instantiate()
	var scenery=load("res://city/city_kit.glb").instantiate()
	mats.stone=metal("a39389")
	mats.stone.set_shader_parameter("concrete",true)
	mats.stone_lod=metal("a39389",0.,true)
	mats.stone_lod.set_shader_parameter("concrete",true)
	mats.carbon=metal("262d39")
	mats.carbon.set_shader_parameter("carbon",true)
	mats.carbon_lod=metal("262d39",0.,true)
	mats.carbon_lod.set_shader_parameter("carbon",true)
	mats.mirror=ShaderMaterial.new()
	mats.mirror.shader=load("res://mirror.gdshader")
	for item in library.get_children()+scenery.get_children():
		if not item is MeshInstance3D: continue
		var mesh=item.mesh.duplicate()
		var is_lod=item.name.begins_with("Bay") or item.name.begins_with("Icon") or item.name in ["Barrier","RailFar"]
		for i in mesh.get_surface_count():
			var slot=mesh.surface_get_material(i).resource_name
			if slot=="ice" and item.name in ["Barrier","RailFar"]:
				mesh.surface_set_material(i,mats.dark_lod)
				continue
			if slot in ["crowd","paper","louvre","skyline"]:
				mesh.surface_set_material(i,mats[slot])
			elif slot=="glass":
				mesh.surface_set_material(i,distant if item.name.ends_with("L2") else (skyline if item.name=="Arcology" or item.name.begins_with("Sky") else (mats.glass_lod if is_lod else mats.glass)))
			elif slot=="leaf":
				mesh.surface_set_material(i,mats.leaf_lod if item.name in ["Bay3L0","Bay3L1"] else mats.leaf)
			elif is_lod and slot in ["alloy","dark","stone","carbon"]:
				mesh.surface_set_material(i,mats[slot+"_lod"])
			else:
				mesh.surface_set_material(i,insets.get(slot,mats[slot]))
		models[str(item.name)]=mesh
	models.air=models.ExpressPod
	models.commuters=models.Commuter
	models.Shade=models.Bay0L2.duplicate()
	for i in models.Shade.get_surface_count(): models.Shade.surface_set_material(i,mats.dark)
	library.free()
	scenery.free()

func module(key,t,data):
	var cell=Vector3i((t.origin/Vector3(192,192,192)).floor())
	var id=[key,cell]
	if not modules.has(id): modules[id]=[]
	modules[id].append([t,data])

func assemble():
	for id in modules:
		var bounds=AABB()
		var hull=models[id[0]+"L0"].get_aabb()
		for item in modules[id]:
			var transformed=item[0]*hull
			bounds=transformed if not bounds.has_volume() else bounds.merge(transformed)
		for level in 3:
			var key=id[0]+"L"+str(level)
			batches[key]=modules[id]
			flush_batches()
			# Identical bounds keep LOD switches synchronized across different silhouettes.
			get_child(-1).custom_aabb=bounds
			set_cell(get_child(-1),bounds.get_center(),level+1)
		# Low-poly glazing in the road camera and static probes. The
		# driving and wall cameras retain all three dithered levels.
		var proxy=MultiMeshInstance3D.new()
		proxy.multimesh=get_child(-1).multimesh
		proxy.layers=8
		proxy.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
		proxy.custom_aabb=bounds
		proxy.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		proxy.visibility_range_end=305
		add_child(proxy)
	modules.clear()

func set_cell(node,center,index):
	node.set_meta("cell",Vector4(center.x,center.y,center.z,index))
	node.set_instance_shader_parameter("lod_cell",node.get_meta("cell"))

func actor(key):
	var n=MeshInstance3D.new()
	n.mesh=models[key]
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)
	return n

func metal(hex,energy=0.0,lod=false):
	if energy==0.:
		var panel=ShaderMaterial.new()
		var shader_path="res://cladding.gdshader" if lod or not ResourceLoader.exists("res://cladding_solid.gdshader") else "res://cladding_solid.gdshader"
		panel.shader=load(shader_path)
		panel.set_shader_parameter("metal_color",Color(hex))
		var surface={"a39389":"concrete","262d39":"carbon","283344":"cladding"}.get(hex,"panel")
		panel.set_shader_parameter("micro",load("res://surfaces/"+surface+".png"))
		return panel
	var m=StandardMaterial3D.new()
	m.albedo_color=Color(hex)
	m.metallic=.48
	m.roughness=.32
	if energy>0:
		m.emission_enabled=true
		m.emission=m.albedo_color
		m.emission_energy_multiplier=energy
	return m

func batch(key,t,custom=Color.WHITE):
	if not batches.has(key): batches[key]=[]
	batches[key].append([t,custom])

# Custom alpha seeds the weathering in cladding.gdshaderinc.
func soiled(p):
	return Color(1,1,1,.02+.98*fposmod(p.dot(Vector3(.131,.071,.173)),1.))

func box(key,t,pos,size):
	t=t.translated_local(pos)
	batch(key,t.scaled_local(size),soiled(t.origin))

func cable(a,b,diameter,sag=0.):
	var prev=a
	var steps=12 if sag>0 else 1
	for j in range(1,steps+1):
		var t=float(j)/steps
		var point=a.lerp(b,t)-Vector3.UP*sag*(cosh(1.)-cosh(2.*t-1.))/(cosh(1.)-1.)
		beam("Duct",prev,point,diameter,diameter)
		prev=point

func beam(key,a,b,width,depth):
	var v=b-a
	var up=Vector3.UP if abs(v.normalized().y)<.99 else Vector3.RIGHT
	batch(key,Transform3D(Basis.looking_at(v,up).scaled_local(Vector3(width,depth,v.length()+.04)),(a+b)*.5),soiled(a))

func flush_batches():
	if batches.has("Barrier"): batches.RailFar=batches.Barrier
	for id in batches:
		var key=id.get_slice("@",0)
		var mm=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_custom_data=true
		mm.mesh=models.get(id,tower_mesh as Mesh if key=="glass" else cube)
		var folk=key.begins_with("Crowd") or key.begins_with("Seated")
		# The Traffic option drops instances from the end: shuffle people so a stand thins evenly.
		if folk: batches[id].sort_custom(func(a,b):return a[1].r<b[1].r)
		mm.instance_count=batches[id].size()
		for i in mm.instance_count:
			var item=batches[id][i]
			mm.set_instance_transform(i,item[0])
			mm.set_instance_custom_data(i,item[1])
		var node=MultiMeshInstance3D.new()
		node.multimesh=mm
		# Voxelize one tower shell per plot. Small props and shader-driven
		# vehicles would otherwise leave stale radiance in the moving GI grid.
		if not (key in ["Lobby","Subdeck","marquee","ice","amber","pink","alloy","dark","glass"] or ((key.begins_with("Bay") or key.begins_with("Icon")) and key.ends_with("2"))):
			node.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
		if key.begins_with("Bay") or key.begins_with("Icon") or key in ["Garden","Roof0","Roof1","Roof2","Roof3","Barrier","RailFar","Farm","Orchard","Gallery","Transfer","Spire","Duct","Mast","Kiosk","stud_amber","stud_white","Shuttle","Drone","Beacon","Saddle","Frame","Guide"]:
			node.layers=16
		if key.begins_with("Bay"):
			node.set_meta("lod",key.right(1).to_int())
		if key.begins_with("Fan") or key in ["air","commuters"]: node.set_meta("traffic",true)
		if key in ["air","drones","launch","lift","commuters","falls"]: node.extra_cull_margin=180
		if mats.has(key): node.material_override=filaments.get(key,mats[key])
		if key in ["ice","pink","amber","red","white","stud_amber","stud_white","pulse","lift","launch","drones","air","cascade","falls","spill","Louvre","Lantern0","Lantern1","marquee","storm","Kiosk","Farm","Gallery","commuters"]: node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end=1250 if key=="glass" else 760
		if key in ["Kiosk","commuters","falls","cascade","Gallery","Louvre","Lantern0","Lantern1"]:
			node.visibility_range_end=395
		if key.begins_with("Fan"):
			node.layers=16
			if key in ["Fan6","Fan9"]: node.extra_cull_margin=10
		if folk or key=="Umbrella":
			if folk: node.set_meta("traffic",true)
			node.layers=16
			# Far rows draw as the mesh's lowest LOD; ending any nearer leaves the stands empty on approach.
			node.visibility_range_end=320
			node.extra_cull_margin=2.
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
		if key.begins_with("Fan") or key=="Ribbon":
			node.visibility_range_end=105 if key!="Ribbon" else 270
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if key=="Subdeck":
			node.layers=16
			node.material_override=mats.dark
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if key=="Mirror":
			node.layers=2
			node.visibility_range_end=1500
		if key.begins_with("Sky"):
			node.visibility_range_end=1400
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
		if key=="Arcology":
			node.visibility_range_end=1650
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
		if key=="HoloArch":
			node.visibility_range_end=420
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
		if key in ["Transfer","Barrier","Roof0","Roof1","Roof2","Roof3","Lobby","Garden"]:
			node.visibility_range_end=385
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if key=="Shade":
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			# The sun is low enough for a tower to shade the road from kilometres off: any range here pops.
			node.visibility_range_end=0.
		if key=="Barrier": node.visibility_range_end=220
		if key in ["Mast","Portal","Duct","Shuttle","Drone","Beacon","alloy","dark","Kiosk","Train","Seats","Orchard","Spire","Mirror","water","Bell","Frame","Guide","Saddle"]:
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if key in ["Mast","Portal","Duct","Shuttle","Drone","Beacon","Kiosk","Garden","Farm","Seats"]:
			node.visibility_range_end=110 if key=="Garden" else 270
		if key=="RailFar":
			node.visibility_range_begin=160
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if key.begins_with("Bay") or key.begins_with("Icon"):
			var level=key.right(1).to_int()
			node.visibility_range_begin=[0,112,250][level]
			node.visibility_range_end=[161,318,1300][level]
			node.visibility_range_begin_margin=18 if level else 0
			if level>0 or key.begins_with("Bay"): node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if RenderingServer.get_current_rendering_method()=="forward_plus" and key!="Shade":
			node.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			node.visibility_range_end_margin=minf(65.,node.visibility_range_end*.16)
			if node.visibility_range_begin>0.: node.visibility_range_begin_margin=24.
			if key in ["RailFar","Barrier"]:
				set_cell(node,mm.get_aabb().get_center(),4 if key=="Barrier" else 5)
		add_child(node)
	batches.clear()

func shell():
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var corners=[Vector2(-.36,-.5),Vector2(.36,-.5),Vector2(.5,-.36),Vector2(.5,.36),Vector2(.36,.5),Vector2(-.36,.5),Vector2(-.5,.36),Vector2(-.5,-.36)]
	var u=0.
	for i in 8:
		var a=corners[i]
		var b=corners[(i+1)%8]
		var w=a.distance_to(b)
		for j in [0,2,1,2,3,1]:
			var p=a if j<2 else b
			st.set_normal(Vector3(b.y-a.y,0,a.x-b.x).normalized())
			st.set_uv(Vector2(u if j<2 else u+w,j%2))
			st.add_vertex(Vector3(p.x,j%2,p.y))
		u+=w
	tower_mesh=st.commit()

func tower(p,w,h,rot):
	var t=Transform3D(Basis(Vector3.UP,rot),p)
	reserve(p,w*.69)
	var kind=tower_id%5
	tower_id+=1
	var color=Color(w,h,rng.randf(),kind*.2+.07)
	var k=w/40.
	if tower_id%4==0 and h>65 and tower_id%7!=0 and h<=810:
		var sign_t=t.translated_local(Vector3(0,h*.71,20.5*k))
		batch("marquee",sign_t.scaled_local(Vector3(13*k,26,.85)),Color(.18,1.08,1.68,kind) if kind%2 else Color(1.78,.16,.33,kind))
	if h>128 and (tower_id%7==0 or h>810):
		module("Icon"+str(5 if h>=1000 else (int(tower_id/7.))%6),t.scaled_local(Vector3(k,h/200.,k)),color)
		return
	# A closed, low-poly shadow hull per tower avoids shadowing thousands of individual fins.
	batch("Shade",t.scaled_local(Vector3(k,h/32.,k)))
	batch("Lobby",t.scaled_local(Vector3(k,1,k)),color)
	var count=maxi(1,roundi((h-10)/(28.+8.*color.b)))
	var step=(h-10)/count
	var setback=floori(count*.68)+1
	if setback<count and kind in [0,2,4]:
		batch("Transfer",t.translated_local(Vector3.UP*(10+setback*step)).scaled_local(Vector3(k,1,k)))
	for j in count:
		var width=k*(.84 if j>=setback and kind in [0,2,4] else 1.)
		var bay=t.translated_local(Vector3.UP*(10+j*step))
		if kind==1: bay=bay.rotated_local(Vector3.UP,-j*PI*.5)
		module("Bay"+str(kind),bay.scaled_local(Vector3(width,step/32.,width)),color)
	batch("Roof"+str(tower_id%4),t.translated_local(Vector3.UP*h).scaled_local(Vector3(k,1,k)))

var tower_id=0
func in_gap(s):
	return track.airborne(s)

func protected_span(s):
	return (s>1440 and s<1850) or (s>2100 and s<2450) or (s>2910 and s<4050) or (s>4900 and s<5230) or (s>7470 and s<8510) or (s>10960 and s<11600) or (s>11760 and s<12200)

# Spatial bins hold actual circular envelopes, including the rotated corners.
func reserve(p,r):
	var key=Vector2i(floor(p.x/96),floor(p.z/96))
	if not occupied.has(key): occupied[key]=[]
	occupied[key].append(Vector3(p.x,r,p.z))

func vacant(p,r):
	var c=Vector2i(floor(p.x/96),floor(p.z/96))
	for x in range(-1,2):
		for z in range(-1,2):
			for item in occupied.get(c+Vector2i(x,z),[]):
				if Vector2(p.x-item.x,p.z-item.z).length_squared()<pow(item.y+r,2): return false
	return true

func district():
	for i in range(-200,13600,12):
		var t=track.frame(i)
		reserve(t.origin,26 if i<4300 else 21)
	for i in range(-160,13500,52):
		var t=track.frame(i)
		var right=Vector3.UP.cross(t.basis.z).normalized()
		for side in [-1,1]:
			var prev=null
			for row in 7:
				var p=t.origin+right*side*(57+row*78+rng.randf_range(-9,9))+t.basis.z*rng.randf_range(-15,15)
				var w=rng.randf_range(26,42) if row==0 else rng.randf_range(34,65)
				if not vacant(p,w*.69): continue
				var h=max(40,t.origin.y+rng.randf_range(-85,175)+row*17)
				if i>8500:
					h=max(60,h-(45 if row<2 else 56))
					if (i>10900 and i<11580) or (i>11680 and i<12180): h-=62
				elif i>4300 and row<2: h=max(42,h-61)
				if rng.randf()<.09: h+=170
				var base=Vector3(p.x,-12,p.z)
				var angle=rng.randf_range(-.35,.35)
				if row>=2:
					reserve(base,w*.69)
					tower_id+=1
					batch("Sky"+str(tower_id%8),Transform3D(Basis(Vector3.UP,angle),base).scaled_local(Vector3(w/40.,(h+12)/200.,w/40.)),Color(w,h,rng.randf(),.45))
				elif i>4300 and (tower_id+row)%5==0:
					reserve(base,w*.69)
					tower_id+=1
					batch("Spire" if tower_id%2 else "Orchard",Transform3D(Basis(Vector3.UP,angle),base).scaled_local(Vector3(w/40.,(h+12)/200.,w/40.)),Color(w,h,.47,.61))
				else: tower(base,w,h+12,angle)
				if prev and rng.randf()<.28 and i<10800:
					var a=Vector3(p.x,min(h,prev.y)*.85,p.z)
					var b=Vector3(prev.x,a.y,prev.z)
					var span=Transform3D(Basis.looking_at(b-a),.5*(a+b)).rotated_local(Vector3.UP,PI/2)
					batch("Bridge",span.scaled_local(Vector3(a.distance_to(b)/24.,1,1)))
					beam("amber",a+Vector3.UP*2,b+Vector3.UP*2,10.2,.35)
				prev=Vector3(p.x,h,p.z)
		if (i+160)%312==0:
			for side in [-1,1]:
				var far_p=t.origin+right*side*rng.randf_range(680,1260)+t.basis.z*rng.randf_range(-120,120)
				if vacant(far_p,48):
					reserve(far_p,48)
					var arc_h=rng.randf_range(290,580)
					var arc_w=rng.randf_range(44,76)
					var arc_base=Vector3(far_p.x,-40,far_p.z)
					var arc_ang=rng.randf_range(-.4,.4)
					if (int(i/312.)+side)%2==0:
						batch("Arcology",Transform3D(Basis(Vector3.UP,arc_ang),arc_base).scaled_local(Vector3(arc_w/42.,arc_h/205.,arc_w/42.)),Color(arc_w,arc_h,rng.randf(),.35))
					else:
						tower_id+=1
						batch("Sky"+str(tower_id%8),Transform3D(Basis(Vector3.UP,arc_ang),arc_base).scaled_local(Vector3(arc_w/40.,arc_h/200.,arc_w/40.)),Color(arc_w,arc_h,rng.randf(),.55))
					# Distant elevated sky-traffic light trails
					var sky_y=t.origin.y+rng.randf_range(45,190)
					box("ice" if side>0 else "pink",Transform3D(Basis(Vector3.UP,arc_ang),Vector3(far_p.x,sky_y,far_p.z)),Vector3(0,0,0),Vector3(240,.55,.85))
			flush_batches()
	flush_batches()

var glass_deck
var road_material
func road():
	var deck=SurfaceTool.new()
	deck.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# One mesh to every 400 m: every shadowed lamp redraws the road it can reach, and that must not be all 13 km.
	var lengths=[st]
	for s in range(-200,13520,4):
		if s%400==0:
			st=SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			lengths.append(st)
		if in_gap(s): continue
		var a=track.frame(s)
		var b=track.frame(s+4)
		var clear=s>=track.GLASS_START and s<track.GLASS_END
		var surface=deck if clear else st
		# Two triangles to a stretch crease the lane lines wherever the road rolls: cut it across, and along too on the wall ride.
		var cuts:=4 if s>=track.WALL_START-8. and s<track.WALL_END+8. else 1
		for i in cuts:
			var u:=s+4.*i/cuts
			var v:=s+4.*(i+1)/cuts
			var near_:Transform3D=track.frame(u)
			var far_:Transform3D=track.frame(v)
			for k in 8:
				for j in [0,2,1,2,3,1]:
					var t=near_ if j<2 else far_
					var x=-11.4+(k+j%2)*2.85
					surface.set_uv(Vector2(x,u if j<2 else v))
					surface.set_normal(t.basis.y)
					surface.add_vertex(t*Vector3(x,0,0))
		var mid=track.frame(s+2)
		if not clear: box("Subdeck",mid,Vector3(0,-1.1,0),Vector3(22.6,2,4.6))
		for d in [-1,1]:
			batch("Barrier",mid.translated_local(Vector3(d*11.4,0,0)))
			if s%12==0:
				box("stud_amber",mid,Vector3(d*10.34,.023,0),Vector3(.13,.05,.29))
				box("stud_white",mid,Vector3(d*3.69,.015,0),Vector3(.11,.03,.19))
			if s%8==0: box("stud_white",mid,Vector3(d*10.91,.25,0),Vector3(.09,.18,.41))
		if not clear and s%48==0 and (s<7500 or s>8450):
			batch("Pier",Transform3D(Basis.IDENTITY,Vector3(a.origin.x,-5,a.origin.z)).scaled_local(Vector3(.55,(a.origin.y+2)/100.,.55)))
			for d in [-1,1]:
				beam("dark",a*Vector3(0,-14,0),a*Vector3(d*10,-1,0),2,2)
				if s%210>18 and s%210<142: batch("Mast",a.translated_local(Vector3(d*11.8,0,0)).rotated_local(Vector3.UP,PI if d<0 else 0.))
		if s%144==0 and not protected_span(s) and not (s>9000 and s<9400):
			gantry(mid,s)
		elif s%288==72 and s>200 and not protected_span(s) and not (s>8950 and s<9450) and (s<7400 or s>8550):
			batch("HoloArch",mid)
		if s%400==0: flush_batches()
	var panel=MeshInstance3D.new()
	panel.mesh=deck.commit()
	panel.material_override=ShaderMaterial.new()
	panel.material_override.shader=load("res://deck.gdshader")
	glass_deck=panel.material_override
	add_child(panel)
	var body=StaticBody3D.new()
	var floor_shape=CollisionShape3D.new()
	floor_shape.shape=panel.mesh.create_trimesh_shape()
	body.add_child(floor_shape)
	add_child(body)
	var m=ShaderMaterial.new()
	road_material=m
	m.shader=load("res://road.gdshader")
	for length in lengths:
		var mesh=length.commit_to_arrays()
		if not mesh[Mesh.ARRAY_VERTEX]: continue
		length.generate_tangents()
		var n=MeshInstance3D.new()
		n.mesh=length.commit()
		n.layers=4
		n.material_override=m
		add_child(n)
		var shape=CollisionShape3D.new()
		shape.shape=n.mesh.create_trimesh_shape()
		body.add_child(shape)
	var noise=FastNoiseLite.new()
	noise.frequency=.085
	var tex=NoiseTexture2D.new()
	tex.noise=noise
	tex.seamless=true
	m.set_shader_parameter("grain",tex)
	m.set_shader_parameter("micro",preload("res://surfaces/asphalt.png"))
	var clouds=MeshInstance3D.new()
	clouds.mesh=PlaneMesh.new()
	clouds.mesh.size=Vector2(5600,5600)
	clouds.mesh.subdivide_width=96
	clouds.mesh.subdivide_depth=96
	clouds.position=track.frame(11000).origin
	clouds.position.y=515.
	clouds.material_override=ShaderMaterial.new()
	clouds.material_override.shader=load("res://clouds.gdshader")
	clouds.material_override.set_shader_parameter("field",tex)
	clouds.material_override.set_shader_parameter("origin",track.frame(8700).origin)
	clouds.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(clouds)
	flush_batches()

func gate(s,title):
	var t=track.frame(s)
	var finish=s==13000
	for d in [-1,1]:
		# Laced twin-column tower on a cast plinth.
		box("stone",t,Vector3(d*12.5,-.3,0),Vector3(2.2,2,3.4))
		box("dark",t,Vector3(d*12.5,.95,0),Vector3(1.7,.5,2.9))
		for z in [-1,1]:
			box("alloy",t,Vector3(d*12.3,6.8,z*1.05),Vector3(.52,11.6,.52))
			box("alloy",t,Vector3(d*13.15,6.8,z*.8),Vector3(.26,11.6,.26))
		for y in 6:
			var lo=1.4+y*1.8
			beam("alloy",t*Vector3(d*12.3,lo,1),t*Vector3(d*12.3,lo+1.8,-1),.13,.13)
			beam("alloy",t*Vector3(d*12.3,lo,-1),t*Vector3(d*12.3,lo+1.8,1),.13,.13)
			box("dark",t,Vector3(d*12.7,lo,0),Vector3(1.1,.16,2.3))
		box("dark",t,Vector3(d*12.02,5,1.36),Vector3(.5,8.6,.16))
		box("amber",t,Vector3(d*12.02,5,1.45),Vector3(.2,8.2,.08))
		box("dark",t,Vector3(d*13.4,2,1.1),Vector3(.8,1.7,.7))
		cable(t*Vector3(d*13.4,2.8,1),t*Vector3(d*12.8,8.6,1),.07,.4)
		if finish:
			for y in 8:
				for x in 2: box("white" if (x+y)%2 else "dark",t,Vector3(d*(12.75+x*.62),2.2+y*.62,1.52),Vector3(.6,.6,.08))
	# Box truss header: four chords, zigzag webs and cross frames.
	for z in [-1,1]:
		for y in [8.75,12.2]: box("alloy",t,Vector3(0,y,z*1.05),Vector3(26.2,.34,.34))
		for x in range(-6,6):
			beam("alloy",t*Vector3(x*2.05,8.75,z*1.05),t*Vector3(x*2.05+1.025,12.2,z*1.05),.15,.15)
			beam("alloy",t*Vector3(x*2.05+1.025,12.2,z*1.05),t*Vector3(x*2.05+2.05,8.75,z*1.05),.15,.15)
	for x in range(-6,7):
		box("dark",t,Vector3(x*2.05,12.2,0),Vector3(.12,.12,2))
		box("dark",t,Vector3(x*2.05,8.75,0),Vector3(.12,.12,2))
	# LED cabinet wall in a framed bezel, hung in front of the truss.
	box("dark",t,Vector3(0,10.5,1.42),Vector3(20.4,2.7,.34))
	for x in range(-4,5): box("carbon",t,Vector3(x*2.2,10.5,1.61),Vector3(2.16,2.36,.07))
	for d in [-1,1]:
		box("alloy",t,Vector3(0,10.5+d*1.36,1.5),Vector3(20.8,.15,.6))
		box("alloy",t,Vector3(d*10.32,10.5,1.5),Vector3(.15,2.85,.6))
		box("white",t,Vector3(0,10.5+d*1.23,1.68),Vector3(20,.05,.06))
		box("red" if finish else "amber",t,Vector3(d*11.6,12.62,.9),Vector3(.3,.34,.3))
	for x in range(-5,6):
		box("dark",t,Vector3(x*2.05,8.5,1.2),Vector3(.75,.3,.5))
		box("white",t,Vector3(x*2.05,8.33,1.2),Vector3(.55,.05,.34))
	if finish:
		for x in range(-20,20):
			for y in 2: box("white" if (x+y)%2 else "dark",t,Vector3(x*.51+.255,12.66+y*.5,1.42),Vector3(.5,.49,.12))
	var label=Label3D.new()
	label.text=title
	label.font_size=112
	label.pixel_size=.0185
	label.outline_size=0
	label.modulate=Color(1,.92,.59)
	label.transform=t.translated_local(Vector3(0,10.5,1.7))
	add_child(label)

# Girder deck for the overhead crossings: edge beams, cross ribs, pipe runs and drip rails.
func span(t,y,length,width,depth):
	box("dark",t,Vector3(0,y,0),Vector3(length,depth*.45,width))
	for d in [-1,1]:
		box("alloy",t,Vector3(0,y-depth*.12,d*width*.5),Vector3(length,depth*.8,.36))
		for e in [-1,1]: box("dark",t,Vector3(0,y-depth*.12+e*depth*.4,d*width*.5),Vector3(length,.16,.9))
		beam("Duct",t*Vector3(-length*.5,y-depth*.44,d*width*.22),t*Vector3(length*.5,y-depth*.44,d*width*.22),.5,.5)
	for x in range(-int(length/12.),int(length/12.)+1):
		box("dark",t,Vector3(x*6,y-depth*.36,0),Vector3(.5,depth*.36,width-.5))
		for d in [-1,1]: box("dark",t,Vector3(x*6,y-depth*.12,d*(width*.5+.24)),Vector3(.22,depth*.76,.3))

func terminal(point):
	# Each pier stays vertical even when the crossing guideway banks.
	if point.y<8: return
	var height=point.y+12.
	var foot=Vector3(point.x,-12,point.z)
	batch("Pier",Transform3D(Basis.IDENTITY,foot).scaled_local(Vector3(1,height/100.,1)))
	batch("Saddle",Transform3D(Basis.IDENTITY,point))
	reserve(point,11)

func transit():
	for s in range(120,13200,164):
		if (s-120)%328==0: flush_batches()
		if protected_span(s) or (s>=9510 and s<=9830): continue
		var t=track.frame(s).rotated_local(Vector3.UP,rng.randf_range(-.48,.48))
		var y=rng.randf_range(34,69)
		if s%3==0: y=-38
		span(t,y,330,11,4)
		for d in [-1,1]:
			terminal(t*Vector3(158*d,y-1.9,0))
			box("ice",t,Vector3(0,y+.9,d*5.6),Vector3(330,.32,.3))
			for j in range(-4,5):
				box("alloy",t,Vector3(j*32,y-2,d*4),Vector3(1,2,1))
		train(t.translated_local(Vector3(0,y+4,0)),trains.size())

	flush_batches()
	for start in track.RINGS:
		for j in 32:
			var t=track.frame(start+j*8)
			var r=16+2.4*sin(j*.32)
			var hub=t.translated_local(Vector3(0,4,0))
			hoop(hub.scaled_local(Vector3.ONE*(r/16.)),16.,"alloy" if j%4==0 else "dark",1.5,2.2)
			for k in 64:
				# Every fourth ring is lit all the way round, the rest in four arcs.
				if j%4 and k%16>2: continue
				var ring=hub.rotated_local(Vector3.BACK,(k-1)*TAU/64+j*.048)
				batch("pulse",ring.translated_local(Vector3(0,r*.955,0)).scaled_local(Vector3(r*.0985,.12,.34)),Color(3,.35,.04) if start==5320 else Color(.03,1.35,2.8))
			if j==31: continue
			# Purlins and conduit tie the ribs into one vault.
			var ahead=track.frame(start+j*8+8).translated_local(Vector3(0,4,0))
			var next_r=16+2.4*sin((j+1)*.32)
			for k in range(-3,4):
				var up=Vector3(sin(k*.42),cos(k*.42),0)
				beam("Duct" if k%2 else "dark",hub*(up*(r+1.05)),ahead*(up*(next_r+1.05)),.34,.5 if k%2==0 else .34)
		flush_batches()
	flush_batches()
	gate(72,"S T R A T A    /    2 0 6 2")
	flush_batches()
	gate(4300,"0 2    /    A E R O P O R T")
	flush_batches()
	gate(8700,"0 3    /    S K Y L I N E")
	flush_batches()
	gate(13000,"F I N I S H")
	flush_batches()

var filaments={}
func build(route_node):
	track=route_node
	rng.seed=track.course_seed
	glass.shader=load("res://facade_solid.gdshader" if ResourceLoader.exists("res://facade_solid.gdshader") else "res://facade.gdshader")
	glass.set_shader_parameter("micro",preload("res://surfaces/glass.png"))
	mats={"glass":glass,"alloy":metal("8798a8"),"dark":metal("283344"),"ice":metal("46e3ff",4),"amber":metal("ff922f",5),"red":metal("ff3421",5),"white":metal("ffeeda",4)}
	var glass_lod=ShaderMaterial.new()
	glass_lod.shader=load("res://facade.gdshader")
	glass_lod.set_shader_parameter("micro",preload("res://surfaces/glass.png"))
	mats.glass_lod=glass_lod
	mats.alloy_lod=metal("8798a8",0.,true)
	mats.dark_lod=metal("283344",0.,true)
	mats.marquee=ShaderMaterial.new()
	mats.marquee.shader=preload("res://marquee.gdshader")
	shell()
	await track.breathe()
	mats.leaf=ShaderMaterial.new()
	mats.leaf.shader=load("res://foliage.gdshader")
	mats.leaf_lod=ShaderMaterial.new()
	mats.leaf_lod.shader=load("res://foliage_lod.gdshader" if ResourceLoader.exists("res://foliage_lod.gdshader") else "res://foliage.gdshader")
	mats.bark=StandardMaterial3D.new()
	mats.bark.albedo_color=Color("2a2019")
	mats.bark.roughness=.88
	mats.bark.metallic=0.
	mats.cabinLight=metal("ffe1aa",1.85)
	mats.pink=metal("ff3684",3.35)
	mats.guide=metal("ee7719",1.45)
	load_models()
	await track.breathe()
	for key in ["ice","pink","red","amber","white"]:
		var strip=ShaderMaterial.new()
		strip.shader=preload("res://filament.gdshader")
		strip.set_shader_parameter("tint",mats[key].albedo_color)
		strip.set_shader_parameter("power",mats[key].emission_energy_multiplier)
		filaments[key]=strip
	mats.stud_amber=mats.amber
	mats.stud_white=mats.white
	filaments.stud_amber=filaments.amber
	filaments.stud_white=filaments.white

	landmarks()
	await track.breathe()
	if DisplayServer.get_name()!="headless":
		weather=preload("res://weather.gd").new()
		add_child(weather)
	specials()
	await track.breathe()
	road()
	await track.breathe()
	rail_ribbons()
	await track.breathe()
	transit()
	await track.breathe()
	habitats()
	await track.breathe()
	district()
	await track.breathe()
	promenades()
	await track.breathe()
	spectacles()
	await track.breathe()
	orbital()
	await track.breathe()
	assemble()
	await track.breathe()
	guidance()
	await track.breathe()
	box("dark",Transform3D.IDENTITY,Vector3(0,-15,-2200),Vector3(15000,4,15000))
	flush_batches()
	await track.breathe()

# The middle stratum is a transfer level. Long glass trains cross the road
# on suspended guideways. The upper terraces carry circumferential habitats.
var trains=[]
var transit_time=0.
func train(t,index):
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=models.Train
	mm.instance_count=7
	for j in 7:
		mm.set_instance_transform(j,Transform3D(Basis(Vector3.UP,PI/2),Vector3((j-3)*16.,0,0)))
	var root=MultiMeshInstance3D.new()
	root.multimesh=mm
	root.transform=t
	root.visibility_range_end=690
	root.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(root)
	trains.append([root,t,index])

func set_tier(tier):
	for lamp in hero_lights: lamp.visible=tier==2

func _process(delta):
	if get_tree().paused: return
	if reflection_environment:
		var source=get_parent().env
		reflection_environment.fog_light_color=source.fog_light_color
		reflection_environment.fog_density=source.fog_density
		reflection_environment.tonemap_exposure=source.tonemap_exposure
	transit_time+=delta*(.32+.68*get_parent().race.controls.options.get("Animation",1))
	update_specials()
	whale.get_child(0).set_blend_shape_value(0,.5+.5*sin(transit_time*2.))
	sentinel.get_child(0).set_blend_shape_value(0,.5+.5*sin(transit_time*1.5))
	whale.get_child(1).set_blend_shape_value(0,whale.get_child(0).get_blend_shape_value(0))
	sentinel.get_child(1).set_blend_shape_value(0,sentinel.get_child(0).get_blend_shape_value(0))
	var s=get_parent().race.distance
	mats.launch.set_shader_parameter("launch_phase",clampf((s-9600.)/110.,0.,1.))
	var sea_phase=smoothstep(1460.,1840.,s)
	whale.transform=ocean.translated_local(Vector3(lerpf(-69.,45.,sea_phase),sin(transit_time)*4.,0)).rotated_local(Vector3.UP,lerpf(.35,-.48,sea_phase))
	for item in vtols:
		var phase=sin(transit_time*.54+item[1].origin.z)*.5+.5
		item[0].transform=item[1].translated_local(Vector3(phase*6,2+phase*14,0))
	for item in rotors: item[0].transform=item[1].rotated_local(Vector3.BACK,transit_time*1.7)
	for i in express.size(): express[i].transform=rail(clampf(s*.79+1060,4650,5700)-i*16.5).translated_local(Vector3(0,2.6,0))
	for label in signs: label.modulate.a=.85+.15*sin(transit_time*6+label.position.z)
	var cam=get_viewport().get_camera_3d()
	var cam_pos=cam.global_position if cam else Vector3.ZERO
	for item in trains:
		if cam and item[1].origin.distance_squared_to(cam_pos)>1210000.: continue
		var x=fposmod(transit_time*31.+item[2]*79.,390.)-195.
		item[0].transform=item[1].translated_local(Vector3(x if item[2]%2==0 else -x,0,0))

func habitats():
	for s in [670,1390,2460,4140,4870,5900,6770,7410,8660,9440,10200,10910,11700,12800]:
		var t=track.frame(s)
		var origin=t.origin
		var forward=-t.basis.z
		forward.y=0.
		t=Transform3D(Basis.looking_at(forward.normalized()),origin)
		var upper=s>8700
		var radius=74. if upper else 51.
		var base=37. if upper else 49.
		var count=3 if upper else 1
		for layer in count:
			var height=base+layer*18
			var r=radius-layer*5.
			batch("Habitat",t.translated_local(Vector3.UP*height).scaled_local(Vector3(r/51.,1,r/51.)))
		for d in [-1,1]:
			var anchor=t*Vector3(d*radius,0,0)
			if not vacant(anchor,22): continue
			tower(Vector3(anchor.x,-12,anchor.z),32.,origin.y+base+count*18+47.,0.)
			for j in range(-3,4):
				beam("alloy",t*Vector3(d*radius,base+count*18+27,0),t*Vector3(d*radius*cos(j*.21),base+count*18-15,radius*sin(j*.21)),.55,.55)
		flush_batches()

func guidance():
	var start=get_child_count()
	for s in range(96,12980,16):
		var t=track.frame(s)
		if in_gap(s): continue
		var bend=t.basis.z.signed_angle_to(track.frame(s+20).basis.z,Vector3.UP)
		if abs(bend)<.068: continue
		var side=signf(bend)
		var arrow=t.translated_local(Vector3(11.65*side,2.0,0)).rotated_local(Vector3.UP,-side*.75)
		box("dark",arrow,Vector3.ZERO,Vector3(2.9,1.65,.17))
		for j in [-1,0,1]:
			for y in [-1,1]:
				beam("amber",arrow*Vector3(j*.82+side*.25,y*.57,.12),arrow*Vector3(j*.82-side*.23,0,.12),.15,.16)
		if s>96 and (s-96)%256==0: flush_batches()
	flush_batches()
	for i in range(start,get_child_count()):
		get_child(i).layers=16

func kinetic(key,kind):
	var mat=ShaderMaterial.new()
	mat.shader=load("res://kinetic.gdshader")
	mat.set_shader_parameter("kind",kind)
	mats[key]=mat

# One smooth ring in the local XY plane, `width` thick and `depth` along its axis.
func hoop(t,r,key,width,depth=0.):
	if depth==0.: depth=width
	var id="%s@%s/%s/%s"%[key,r,width,depth]
	if not models.has(id): models[id]=ring_mesh(r,width,depth,key in ["alloy","dark"] and minf(width,depth)>1.)
	batch(id,t,soiled(t.origin))

func ring_mesh(r,width,depth,flanged):
	var w=width*.5
	var d=depth*.5
	var b=minf(w,d)*.24
	# Section faces as [from,to] in (radius,axis), bevelled where neighbours almost meet.
	var faces=[[Vector2(-w,-d+b),Vector2(-w,d-b)]]
	if flanged:
		var f=w*.42
		var g=d*.30
		faces+=[[Vector2(b-w,d),Vector2(f-w,d)],[Vector2(f-w,d),Vector2(f-w,d-g)],[Vector2(f-w,d-g),Vector2(w-f,d-g)],[Vector2(w-f,d-g),Vector2(w-f,d)],[Vector2(w-f,d),Vector2(w-b,d)]]
	else: faces.append([Vector2(b-w,d),Vector2(w-b,d)])
	for i in faces.size(): faces.append([-faces[i][0],-faces[i][1]])
	var steps=clampi(int(r*4.),40,192)
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in steps+1:
		var turn=Basis(Vector3.BACK,TAU*i/steps)
		for face in faces:
			var n=(face[1]-face[0]).orthogonal().normalized()
			for j in 2:
				st.set_normal(turn*Vector3(0,-n.x,-n.y))
				st.set_uv(Vector2(TAU*r*i/steps,j))
				st.add_vertex(turn*Vector3(0,r+face[j].x,face[j].y))
	var row=faces.size()*2
	for i in steps:
		for j in row:
			var a=i*row+j
			var c=i*row+(j+1)%row
			for k in [a,a+row,c,c,a+row,c+row]: st.add_index(k)
	return st.commit()

var whale
var ocean
var rotors=[]
var express=[]
var vtols=[]
var signs=[]
var hero_lights=[]
func landmarks():
	models.drones=models.Drone
	for key in ["air","drones","pulse","lift","launch"]: kinetic(key,{"air":0,"drones":2,"pulse":3,"lift":4,"launch":5}[key])
	for i in range(-200,13600,16): reserve(track.frame(i).origin,18)
	for s in range(0,13100,210):
		var t=track.frame(s)
		if protected_span(s) or (s>=9510 and s<=9830): continue
		var flat=Transform3D(Basis.looking_at((-t.basis.z*Vector3(1,0,1)).normalized()),t.origin)
		if s<4300:
			for j in 7:
				var y=[-29,-16,23,31,42,55,71][j]
				for n in 18:
					var a=flat.translated_local(Vector3(0,y,n%2*3))
					batch("air",a.scaled_local(Vector3(11,.33,.55)),Color(4,.15,.24,rng.randf()*26) if n%2 else Color(.1,2.,4.,rng.randf()*26))
				if j in [2,4]:
					for d in [-1,1]: terminal(flat*Vector3(d*155,y-3,0))
					span(flat,y-2,320,9,2)
					box("pink",flat,Vector3(0,y-1,4.6),Vector3(320,.32,.25))
			mist(flat.translated_local(Vector3(-16,2,0)),Vector3(14,22,27),.11)
		if (s<2450 or s>4300) and (s<5900 or s>7020) and (s<7400 or s>8700):
			var side=1 if s%420==0 and (s<4420 or s>5750) else -1
			var sign_t=flat.translated_local(Vector3(24*side,16,0)).rotated_local(Vector3.UP,-side*.62)
			var label=Label3D.new()
			label.text=["N Ø V A\n//  09","O 2\nORBIT","V O L T\n+   +   +","A E R O\n2 0 6 2"][int(s/210.)%4]
			label.font_size=96
			label.pixel_size=.048
			label.outline_size=0
			label.modulate=Color(1,.17,.56) if side==1 else Color(.28,.95,1)
			label.transform=sign_t
			label.visibility_range_end=440
			add_child(label)
			signs.append(label)
			batch("Frame",sign_t)
			for h in [-7,7]: box("pink" if side==1 else "ice",sign_t,Vector3(0,h,0),Vector3(22,.29,.45))
		if s>8700:
			if s<8870 or s>9510: mist(flat.translated_local(Vector3(0,-103,0)),Vector3(420,77,250),.072)
			for x in [-96,120]: terminal(flat*Vector3(x,54,0))
			for n in range(-4,5):
				batch("Bridge",flat.translated_local(Vector3(n*24+12,57,0)))
				beam("alloy",flat*Vector3(n*24,58,0),flat*Vector3(n*24+24,74,0),2,2)
				beam("alloy",flat*Vector3(n*24,74,0),flat*Vector3(n*24+24,58,0),2,2)
			box("white",flat,Vector3(12,54,0),Vector3(216,.33,2))
			var core=flat.translated_local(Vector3(130,0,-24))
			if not vacant(core.origin,49):
				flush_batches()
				continue
			tower(core.origin-Vector3.UP*410,71,1020,0)
			for j in 180:
				var a=core.rotated_local(Vector3.UP,j*.18)
				beam("amber",a*Vector3(0,j*3-78,41),core.rotated_local(Vector3.UP,(j+1)*.18)*Vector3(0,j*3-75,41),1.5,1.5)
				if j%12==0:
					batch("Garden",a.translated_local(Vector3(0,j*3-79,38)).scaled_local(Vector3(2,1,3)))
		flush_batches()
	for s in range(2170,2381,7):
		var t=track.frame(s)
		for side in [-1,1]:
			for h in range(-1,9):
				var bay=t.translated_local(Vector3(14.4*side,h*5,0)).rotated_local(Vector3.UP,PI if side<0 else 0.)
				batch("Gallery",bay,Color(8,5,h*.07,.4))
				if h%3==0: box("ice",bay,Vector3(.05,1.5,0),Vector3(.16,.13,7.5))
			box("alloy",t,Vector3(13*side,20,0),Vector3(1,52,1))
		box("dark",t,Vector3(0,38,0),Vector3(35,4,8))
	flush_batches()
	for s in range(2570,2880,4): louvres(track.frame(s).translated_local(Vector3(-18.4,-4,0)).rotated_local(Vector3.UP,PI),19,4.)
	flush_batches()
	for s in [300,3750,7200,10250,12520]:
		var t=track.frame(s)
		for x in range(-10,11):
			for y in 4:
				batch("drones",t.translated_local(Vector3(x*.96,15-abs(x)*.61+y*.89,0)).scaled_local(Vector3.ONE*.63),Color(.3,6.,3.,rng.randf()))
		flush_batches()
	for s in range(4500,5750,8):
		var t=rail(s)
		reserve(t.origin,6)
		batch("Guide",t)
		box("guide",t,Vector3(-2.4,0,0),Vector3(.24,.18,9))
	for j in 6:
		flush_batches()
		express.append(actor("Train"))
	for s in [4720,5650,6620,7050]:
		var t=track.frame(s).translated_local(Vector3(-43,20,0))
		reserve(t.origin,25)
		for j in 24:
			var a=t.rotated_local(Vector3.UP,j*.1)
			batch("Farm",a.translated_local(Vector3.UP*(j*4-35)).scaled_local(Vector3(1,1,.76)),Color(37,4,.32,.68))
		flush_batches()
	var fusion=track.frame(5120).translated_local(Vector3(0,20,0))
	batch("Fusion",fusion.rotated_local(Vector3.RIGHT,PI/2))
	for j in 36:
		var a=fusion.rotated_local(Vector3.BACK,j*TAU/36)
		box("dark",a,Vector3(0,52,-2),Vector3(5,25,8))
		box("alloy",a,Vector3(0,52,3),Vector3(2.4,25,2))
		box("white",a,Vector3(0,63,4.1),Vector3(1.6,2,.4))
	for r in [39,40,64]: hoop(fusion,r,"amber" if r==40 else "alloy",.64)
	for r in [46,58]:
		for j in 96:
			var a=fusion.rotated_local(Vector3.BACK,TAU*j/96.)
			batch("pulse",a.translated_local(Vector3(0,r,2)).scaled_local(Vector3(3.6,2.1,1.8)),Color(7,.93,.02))
	flush_batches()
	for s in [4600,6920,7320]:
		# The first pad spans the express route. Keep its underside above the train roof.
		var t=track.frame(s).translated_local(Vector3(32,13,0) if s==4600 else Vector3(27,6,0))
		reserve(t.origin,15)
		var pad=t.rotated_local(Vector3.RIGHT,PI*.5)
		hoop(pad,10,"ice",.58)
		batch("Roof0",t.translated_local(Vector3.DOWN*3).scaled_local(Vector3(.62,.65,.62)))
		flush_batches()
		vtols.append([actor("Shuttle"),t])
		for j in 14:
			var a=pad.rotated_local(Vector3.BACK,TAU*j/14.)
			box("ice",a,Vector3(0,9,-4),Vector3(.17,.17,8))
		flush_batches()
	for j in 5:
		var t=track.frame(6175+j*43).translated_local(Vector3(34,17,0)).rotated_local(Vector3.UP,-1.)
		reserve(t.origin,20)
		hoop(t,19,"alloy",3)
		hoop(t,17,"ice",.6)
		mist(t,Vector3(44,44,20),.05)
		flush_batches()
		for k in 11:
			var a=Transform3D.IDENTITY.rotated_local(Vector3.BACK,k*TAU/11)
			box("alloy",a,Vector3(0,9,0),Vector3(3,15,1))
			box("amber",a,Vector3(0,15,0),Vector3(3,1,1.2))
		hoop(Transform3D.IDENTITY,3,"dark",3)
		hoop(Transform3D.IDENTITY,4.7,"amber",.34)
		rotors.append([group_batch(),t])
	var tether=Transform3D(Basis.IDENTITY,track.frame(12100)*Vector3(-60,0,0))
	box("dark",tether,Vector3(0,600,0),Vector3(8,2000,8))
	for j in 30:
		batch("lift",tether.translated_local(Vector3(0,120,0)).scaled_local(Vector3(16,3,16)),Color(9,2,.12,j*8))
	var launcher=track.frame(9750).translated_local(Vector3(39,0,0))
	reserve(launcher.origin,19)
	for d in [-1,1]:
		box("dark",launcher,Vector3(d*11,-28,0),Vector3(4,120,5))
		box("amber",launcher,Vector3(d*11,1,3),Vector3(.7,52,1))
	for j in 6:
		hoop(launcher.translated_local(Vector3(0,6*j,-j*2)).rotated_local(Vector3.RIGHT,1.23),10,"alloy",1.8)
	var gun=launcher.translated_local(Vector3(0,42,0)).rotated_local(Vector3.RIGHT,-.34)
	batch("launch",gun.scaled_local(Vector3(4,86,4)),Color(14,4,.5))
	flush_batches()
	make_whale()
	for s in range(0,13100,155):
		var probe=ReflectionProbe.new()
		probe.cull_mask=9
		probe.position=track.frame(s).translated_local(Vector3(0,8,0)).origin
		probe.box_projection=true
		probe.size=Vector3(196,126,196)
		probe.max_distance=170
		probe.blend_distance=16
		add_child(probe)
	for s in range(50,13000,80):
		var lamp=AreaLight3D.new() as Light3D if RenderingServer.get_current_rendering_method()=="forward_plus" and s in [50,930] else OmniLight3D.new()
		var odd=(int((s-50)/80.))%2==0
		if lamp is AreaLight3D:
			hero_lights.append(lamp)
			lamp.visible=get_parent().tier==2
			lamp.area_size=Vector2(10,5)
			lamp.area_range=24
		else: lamp.omni_range=17
		lamp.light_color=Color("ff1573") if odd else Color("12cfff")
		lamp.light_energy=13 if s<4300 else 9
		lamp.light_volumetric_fog_energy=1.2
		lamp.distance_fade_enabled=true
		lamp.distance_fade_begin=125
		lamp.distance_fade_length=35
		# A staggered second row of lateral pools lights the outer lane.
		var fill=OmniLight3D.new()
		fill.transform=track.frame(s+32).translated_local(Vector3(-8,4,0))
		fill.visible=get_parent().tier==2
		fill.light_color=Color("ff386b") if odd else Color("20ccff")
		fill.light_energy=43.2
		fill.light_volumetric_fog_energy=.5
		fill.omni_range=28.
		fill.distance_fade_enabled=true
		fill.distance_fade_begin=95.
		fill.distance_fade_length=45.
		hero_lights.append(fill)
		add_child(fill)
		lamp.transform=track.frame(s).translated_local(Vector3(7,6,0))
		add_child(lamp)

# A light wall facing local -X: louvre trays on a ribbed backing, closed off by a sill and a coping.
func louvres(t,rows,length):
	for k in rows: batch("Louvre",t.translated_local(Vector3(0,k*1.6,0)).scaled_local(Vector3(1,1,length*.5+.01)))
	box("dark",t,Vector3(.35,rows*.8,0),Vector3(.6,rows*1.6,length))
	for y in [-.12,rows*1.6+.12]: box("alloy",t,Vector3(-.25,y,0),Vector3(1.5,.26,length+.02))
	for z in [-1,1]: box("alloy",t,Vector3(-.05,rows*.8,z*length*.5),Vector3(.3,rows*1.6,.1))

# Box truss across the road between two walls or towers, with a light line under each lower chord.
func truss(t,x0,x1,y,tone):
	for z in [-.7,.7]:
		for h in [0.,1.7]: beam("alloy",t*Vector3(x0,y+h,z),t*Vector3(x1,y+h,z),.2,.2)
		beam(tone,t*Vector3(x0+.6,y-.17,z),t*Vector3(x1-.6,y-.17,z),.1,.1)
	var bays=roundi((x1-x0)/1.9)
	for i in bays+1:
		var x=lerpf(x0,x1,float(i)/bays)
		for h in [0.,1.7]: box("alloy",t,Vector3(x,y+h,0),Vector3(.1,.1,1.4))
		for z in [-.7,.7]:
			box("alloy",t,Vector3(x,y+.85,z),Vector3(.1,1.7,.1))
			if i<bays: beam("alloy",t*Vector3(x,y+(1.7 if i%2 else 0.),z),t*Vector3(lerpf(x0,x1,(i+1.)/bays),y+(0. if i%2 else 1.7),z),.1,.1)
	for x in [x0,x1]: box("dark",t,Vector3(x,y+.85,0),Vector3(.5,2.6,2.1))

func rail(s):
	return track.frame(s).translated_local(Vector3(19+smoothstep(5520.,5750.,s)*50,2.4,0))

func group_batch():
	var n=Node3D.new()
	var idx=get_child_count()
	flush_batches()
	add_child(n)
	while get_child(idx)!=n: get_child(idx).reparent(n,false)
	return n

func mist(t,size,density):
	if RenderingServer.get_current_rendering_method()!="forward_plus": return
	var fog=FogVolume.new()
	fog.transform=t
	fog.size=size
	fog.material=FogMaterial.new()
	fog.material.density=density
	fog.material.height_falloff=.02
	fog.material.edge_fade=.38
	fog.material.emission=Color(.09,.14,.26)
	add_child(fog)

func make_whale():
	ocean=track.frame(1750).translated_local(Vector3(0,37,0))
	whale=Node3D.new()
	add_child(whale)
	var mat=ShaderMaterial.new()
	mat.shader=load("res://hologram.gdshader")
	var n=MeshInstance3D.new()
	n.mesh=models.Whale
	n.scale=Vector3.ONE*2.88
	n.material_override=mat
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	whale.add_child(n)
	hologram_depth(whale,n,"21daff",Vector3(34,8,9))

func gantry(t,s):
	var tone="amber" if s>=4300 and s<8700 else "ice"
	batch("Portal",t)
	if s>8700:
		for d in [-1,1]: batch("Garden",t.translated_local(Vector3(d*15,4,0)).rotated_local(Vector3.UP,PI/2).scaled_local(Vector3(.62,.66,.85)))
	for j in range(-3,4):
		box(tone,t,Vector3(j*3.5,10.33,0),Vector3(3,.19,1))
		box("alloy",t,Vector3(j*3.5,11,1),Vector3(.22,1.46,.52))
	flood(t,Color("ffc896") if tone=="amber" else Color("88deff"))

func flood(t,c):
	var lamp=SpotLight3D.new()
	lamp.transform=t.translated_local(Vector3(0,10,0)).rotated_local(Vector3.RIGHT,-PI*.5)
	lamp.spot_range=34
	lamp.spot_angle=49
	lamp.light_color=c
	lamp.light_energy=52
	lamp.light_volumetric_fog_energy=2.1
	lamp.distance_fade_enabled=true
	lamp.distance_fade_begin=94
	lamp.distance_fade_length=35
	add_child(lamp)
	return lamp

var sentinel=Node3D.new()
var weather
var reflection_environment:Environment

func configure_bounce(source:Environment):
	# The two planar views supply specular radiance. Reuse direct light,
	# probes and sky there instead of building extra screen-space or GI passes.
	reflection_environment=source.duplicate()
	reflection_environment.ssao_enabled=false
	reflection_environment.ssil_enabled=false
	reflection_environment.volumetric_fog_enabled=false
	reflection_environment.glow_enabled=false
	reflection_environment.adjustment_enabled=false
	reflection_environment.sdfgi_enabled=false
	reflection_environment.ssr_enabled=false
	mirror_cam.environment=reflection_environment
	if weather: weather.mirror.environment=reflection_environment

var mirror_view=SubViewport.new()
var mirror_cam=Camera3D.new()
var mirror_plane:Plane
var face=ShaderMaterial.new()
func mask():
	var head=MeshInstance3D.new()
	head.mesh=models.Fox
	head.mesh.surface_set_material(0,face)
	head.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sentinel.add_child(head)
	hologram_depth(sentinel,head,"ff5822",Vector3(18,19,15))

func specials():
	# The guardian's ears, cheek plates, muzzle pivot as a unit.
	add_child(sentinel)
	sentinel.position=track.frame(3650)*Vector3(37,35,0)
	face.shader=load("res://guardian.gdshader")
	mask()
	for j in range(3400,3721,40): reserve(track.frame(j)*Vector3(45,0,0),40)
	for j in range(1530,1820,22):
		for d in [-1,1]: reserve(track.frame(j)*Vector3(d*51,0,0),36)
	for j in range(9040,9360,8):
		var span=track.frame(j)
		for h in range(8,165,24):
			for d in [-1,1]:
				box("dark",span,Vector3(d*19,-h,0),Vector3(11,4,9))
				box("ice" if h%48==8 else "amber",span,Vector3(d*13.4,-h,0),Vector3(.32,1.3,9))
			if j%32==0:
				box("alloy",span,Vector3(0,-h-3,0),Vector3(36,1.2,2))
				box("ice",span,Vector3(0,-h-2.3,0),Vector3(26,.33,.8))
	flush_batches()
	var t=track.frame(3500).translated_local(Vector3(-17,0,0))
	mirror_plane=Plane(t.basis.x,t.origin)
	mirror_view.screen_space_aa=1
	mirror_view.positional_shadow_atlas_size=0
	mirror_view.size=Vector2i(800,450)
	mirror_view.render_target_update_mode=SubViewport.UPDATE_DISABLED
	add_child(mirror_view)
	mirror_view.add_child(mirror_cam)
	mirror_cam.cull_mask=9
	mirror_cam.far=420.
	mats.mirror.set_shader_parameter("reflection",mirror_view.get_texture())
	for j in range(-490,500,20):
		reserve(t*Vector3(-8,0,j),12)
		for y in range(-147,168,42):
			batch("Mirror",t.translated_local(Vector3(0,y,j)).rotated_local(Vector3.UP,PI/2))
	flush_batches()
	for j in range(7540,8420,18):
		var wt=track.frame(j)
		var wt_ad=smoothstep(7500.,7770.,float(j))*(1.-smoothstep(8180.,8450.,float(j)))
		for d in [-1,1]:
			box("dark",wt,Vector3(d*12.2,1.1,0),Vector3(1.1,2.6,1.6))
			box("ice" if d>0 else "pink",wt,Vector3(d*11.6,1.6,0),Vector3(.26,1.8,4.2*wt_ad+.8))
			if j%36==0 and wt_ad>.4:
				# Structural magnetic clamp strut arching cleanly over the outer shoulder
				box("alloy",wt,Vector3(d*12.5,3.2,0),Vector3(1.6,1.2,.8))
	for j in range(7770,8180,10):
		var a=track.frame(j)
		var block=a.translated_local(Vector3(-420,-34,0)).rotated_local(Vector3.BACK,-PI/2)
		batch("glass",block.scaled_local(Vector3(64,590,10)),Color(40,590,.48,.75))
		reserve(block.origin,34)
		box("dark",a,Vector3(0,-1.6,0),Vector3(34,2,11))
		for d in [-1,1]:
			box("amber",a,Vector3(15*d,-.51,0),Vector3(.4,.36,11))
			box("alloy",a,Vector3(d*74,-1.9,0),Vector3(118,1,1))
		if j%80==10:
			# World-upright landmark tower + horizontal floor bands & vertical waterfall for visceral 90-deg orientation
			var drop_pt=a*Vector3(-56,28,0)
			var up_rot=Transform3D(Basis.IDENTITY,drop_pt)
			box("dark",up_rot,Vector3(0,-90,0),Vector3(24,220,24))
			for fl in range(-4,4):
				box("ice" if fl%2==0 else "amber",up_rot,Vector3(0,fl*22-30,12.2),Vector3(24.4,1.2,.6))
			# World-vertical waterfall pouring down past the lower edge of the wall
			var wf_pos=a*Vector3(-22,12,0)
			var wf_t=Transform3D(Basis.looking_at((-a.basis.z*Vector3(1,0,1)).normalized()),wf_pos)
			box("spill",wf_t,Vector3(0,-24,0),Vector3(.28,48,11))
			for k in 10:
				batch("cascade",wf_t.translated_local(Vector3(0,0,k*1.0-4.5)).scaled_local(Vector3(.22,6+k%4,.22)),Color(.10,.72,1.45,k*1.1))
			if j%160==10:
				mist(wf_t.translated_local(Vector3(0,-26,0)),Vector3(12,18,16),.06)
	flush_batches()
	for s in [11200,11400]:
		var a=track.frame(s)
		for d in [-1,1]:
			tower(a*Vector3(d*42,-700,0),44,810,a.basis.get_euler().y)
			for j in 9:
				cable(a*Vector3(d*24,76-j*6,0),a*Vector3(d*12,-2,(1 if s==11200 else -1)*(111-j*12)),.31,2.1-j*.21)
			box("amber",a,Vector3(0,-.13,0),Vector3(23,.35,.64))
	for j in range(11210,11400,10):
		var a=track.frame(j)
		for d in [-1,1]:
			var pod=a.translated_local(Vector3(d*13,track.air_height(j),0))
			batch("Beacon",pod)
	flush_batches()
	var lift=track.frame(12100)
	lift=Transform3D(Basis.looking_at((-lift.basis.z*Vector3(1,0,1)).normalized()),lift*Vector3(-60,0,0))
	reserve(lift.origin,36)
	batch("LiftBase",lift)
	for d in [-1,1]:
		box("alloy",lift,Vector3(13*d,300,0),Vector3(5,1800,7))
		box("ice",lift,Vector3(13*d,300,4),Vector3(1,1800,1))
	for i in range(-15,28):
		var h=i*27
		beam("alloy",lift*Vector3(-13,h,0),lift*Vector3(13,h+27,0),2,2)
		if i%4==0:
			var hub=lift.translated_local(Vector3(0,h,0)).rotated_local(Vector3.RIGHT,PI*.5)
			hoop(hub,24,"alloy",7)
			hoop(hub,28,"amber",1.3)
	flush_batches()
	for s in [300,950,1100,1710,1750,2170,2240,2320,2680,2810,3120,3440,3650,3750,4280,4560,4720,5120,5320,5440,5650,6175,6320,6620,6920,7050,7200,7320,7800,7970,8140,8700,9040,9330,9750,10250,10580,10700,11190,11410,12100,12520]:
		flood(track.frame(s),Color("70bfff") if s>=3000 and s<=4000 else Color("fc3f83") if s<4300 else Color("ffc9a0") if s<8700 else Color("75ddff"))

func update_specials():
	var cam=get_viewport().get_camera_3d()
	if not cam: return
	var s=get_parent().race.distance
	sentinel.visible=s>2760 and s<4090
	if sentinel.visible:
		sentinel.look_at(Vector3(cam.position.x,sentinel.position.y,cam.position.z),Vector3.UP,true)
	var reflect_now=get_parent().race.controls.options.get("Planar",1) and s>2700 and s<4050
	mats.mirror.set_shader_parameter("live",float(get_parent().race.controls.options.get("Planar",1)))
	mirror_view.render_target_update_mode=SubViewport.UPDATE_ALWAYS if reflect_now else SubViewport.UPDATE_DISABLED
	if reflect_now:
		var n=mirror_plane.normal
		mirror_cam.position=cam.position-2.*n*mirror_plane.distance_to(cam.position)
		mirror_cam.basis=Basis.looking_at(-cam.basis.z.bounce(n),cam.basis.y.bounce(n))
		mirror_cam.fov=cam.fov

func promenades():
	var p_start=get_child_count()
	for start in [35,260,650,1290,1770,1960,2460,2860,4060,4440,5720,6440,7280,8530,9430,10920,12320]:
		for side in [-1,1]:
			for j in 9:
				var t=track.frame(start+j*8).translated_local(Vector3(side*18,1.3,0)).rotated_local(Vector3.UP,-side*PI/2)
				box("dark",t,Vector3(0,-1,0),Vector3(8.25,2,10))
				box("ice" if side>0 else "amber",t,Vector3(0,-.16,5),Vector3(8.15,.18,.14))
				if start<4300 and j%3==0:
					var span_start=t*Vector3(0,7.5,2.6)
					for segment in range(1,7):
						var tip=t*Vector3(segment*3.95,7.5-2.4*sin(segment*PI/6),2.6)
						beam("Duct",span_start,tip,.11,.11)
						span_start=tip
					flood(t.translated_local(Vector3(0,-3,6)),Color("ff9955") if side<0 else Color("ff447a")).set_meta("minor_spot",true)
				if start<4300 and (j+side+start)%4!=0:
					batch("Kiosk",t)
					for x in [-3.8,3.8]: batch("Lantern1",t.translated_local(Vector3(x,3.42,1.86)).rotated_local(Vector3.UP,x+j).scaled_local(Vector3.ONE*.78),Color(.1 if side<0 else .7,.6,.8,fposmod(x*.31+j*.37,1.)))
					batch("Fan4",t.translated_local(Vector3(0,0,1.27)),Color(.72,.22,.045,j))
					box("alloy",t,Vector3(0,.48,1.97),Vector3(2.6,.96,.5))
					box("amber",t,Vector3(0,.94,1.97),Vector3(2.72,.07,.61))
					var storefront=t.translated_local(Vector3(0,5.74,.6))
					box("dark",storefront,Vector3.ZERO,Vector3(7.4,1.71,.39))
					var menu=Label3D.new()
					menu.text=["NOODLE  88","KAI  /  FM","NITE  OWL","SODA  LAB","LUMA"][(j+start+side)%5]
					menu.pixel_size=.009
					menu.font_size=98
					menu.modulate=Color("ff915f") if side<0 else Color("74eef7")
					menu.transform=storefront.translated_local(Vector3.BACK*.23)
					menu.visibility_range_end=172
					menu.layers=16
					add_child(menu)
					if j%4==0: mist(t.translated_local(Vector3(0,2,3)),Vector3(5,8,4),.085)
				elif j%3==0:
					batch("Garden",t.scaled_local(Vector3(.67,1,.52)))
				if j==4:
					var walker="Fan9" if (int(start/10)+(1 if side>0 else 0))%2==0 and models.has("Fan9") else "Fan6"
					batch(walker,t.translated_local(Vector3(0,0,2.66)).rotated_local(Vector3.UP,PI/2),Color(.23,.44,.71,-1.24-side*.15))
				if j==5 and start>4300:
					box("alloy",t,Vector3(3,1.45,3.35),Vector3(.19,2.9,.21))
					box("ice",t,Vector3(3,2.63,3.35),Vector3(1.37,.61,.25))
					for q in 5: spectator(t.translated_local(Vector3(2.-q*.93,0,3.6)).rotated_local(Vector3.UP,1.5),q*2.3+start,false,side>0)
					continue
				for k in 4:
					var f=t.translated_local(Vector3(k*2-3,.78,3.65+.37*sin(j+k)))
					var phase=j*.71+k
					if k==1 and j%3==0: continue
					spectator(f.translated_local(Vector3(.47*sin(phase),-.78,0)).rotated_local(Vector3.UP,.5*sin(phase*3.)),phase,start<4300,side>0)
				for h in [.42,1.1]:
					cable(t*Vector3(-4.1,h,4.8),t*Vector3(4.1,h,4.8),.086)
				for x in [-3,0,3]: box("alloy",t,Vector3(x,.55,4.8),Vector3(.1,1.1,.1))
		flush_batches()
		for idx in range(p_start,get_child_count()):
			var ch=get_child(idx)
			if ch is MultiMeshInstance3D and ch.material_override==mats.alloy: ch.layers=16
		p_start=get_child_count()

# One person at `t`, facing local +Z, dressed and posed from `n`. Some hold umbrellas in the undercity rain.
func spectator(t,n,rain,pink,seated=false):
	var r=[0,1,2,3].map(func(i):return fposmod(sin(n*12.9898+i*78.233+t.origin.x)*43758.5453,1.))
	var pose=8 if seated else [0,0,1,1,1,2,2,2,3,3,4,4,5,7][int(r[0]*13.99)]
	if seated: pose=[8,8,8,3,4,5][int(r[0]*5.99)]
	elif rain and r[3]<.13: pose=6
	t=t.scaled_local(Vector3.ONE*(.93+.13*r[3]))
	batch(("Seated"+str(int(r[1]*2.99))) if seated else "Crowd"+str(int(r[1]*5.99)),t,Color(r[2],r[3],float(pink),pose+.02+.96*fposmod(n*.37,1.)))
	if pose==6: batch("Umbrella",t.translated_local(Vector3(.18,1.24,.38)).rotated_local(Vector3.RIGHT,.12*(r[2]-.5)),Color(r[0],r[2],float(pink),9.5))

func spectacles():
	kinetic("cascade",8)
	mats.spill=ShaderMaterial.new()
	mats.spill.shader=preload("res://spillway.gdshader")
	mats.water=ShaderMaterial.new()
	mats.water.shader=preload("res://canal.gdshader")
	# Night bazaar, strings sag down to a nine metre clearance.
	for j in 10:
		var t=track.frame(318+j*7)
		for d in [-1,1]:
			box("dark",t,Vector3(14*d,6,0),Vector3(.55,18,.55))
		for k in range(-7,8):
			var p=Vector3(k*2,10+.09*k*k+sin(j),0)
			beam("alloy",t*p,t*(p+Vector3(2,.09*(2*k+1),0)),.105,.105)
			var r=[0,1,2,3].map(func(n):return fposmod(sin((j*15+k)*12.9898+n*78.233)*43758.5453,1.))
			batch("Lantern"+str(int(r[0]>.62)),t.translated_local(p-Vector3(0,.12+.2*r[1],0)).rotated_local(Vector3.UP,r[2]*TAU).scaled_local(Vector3.ONE*(.86+.36*r[3])),Color(r[1],r[2],r[3],fposmod(r[0]*7.,1.)))
		if j%3==0: flood(t,Color("ec7742"))
	flush_batches()
	# Suspended tram hall, with a diagonal illuminated rib vault.
	for j in 16:
		var t=track.frame(2550+j*6)
		for d in [-1,1]:
			var a=t*Vector3(d*14,-3,0)
			var b=t*Vector3(d*13,8,0)
			var tip=t*Vector3(0,15,-d*4)
			beam("alloy",a,b,1.3,1.3)
			beam("dark",b,tip,1.6,1.6)
			beam("pink",b-Vector3.UP,tip-Vector3.UP,.35,.45)
			if j%4==0: batch("Train",t.translated_local(Vector3(d*17,6,0)))
	flush_batches()
	# Paired evaporators with bright collars and rising mist.
	for j in 4:
		var t=track.frame(5780+j*26)
		for d in [-1,1]:
			var core=t.translated_local(Vector3(22*d,0,0))
			batch("glass",core.translated_local(Vector3.DOWN*42).scaled_local(Vector3(19,67,19)),Color(.5,.5,.7,.4))
			for k in 7:
				var ring=core.translated_local(Vector3.UP*(k*4)).rotated_local(Vector3.RIGHT,PI/2)
				hoop(ring,10.4,"alloy",1.3)
				hoop(ring.translated_local(Vector3.BACK*.91),10.4,"amber",.32)
			mist(core.translated_local(Vector3.UP*32),Vector3(19,23,19),.17)
	flush_batches()
	# An elevated aqueduct cascading between planted decks.
	for j in 3:
		var t=track.frame(6930+j*26)
		box("alloy",t,Vector3(0,14,0),Vector3(58,2.5,10))
		box("ice",t,Vector3(0,13,5),Vector3(58,.38,.45))
		for d in [-1,1]:
			box("water",t,Vector3(22*d,.93,0),Vector3(19,.55,26.1))
			box("alloy",t,Vector3(31*d,-1,0),Vector3(1,5,26))
			batch("Garden",t.translated_local(Vector3(17*d,16,0)))
			box("spill",t,Vector3(d*14.6,6.7,0),Vector3(.23,12.8,13))
			for i in 42:
				var p=t.translated_local(Vector3(d*(15+.34*sin(i)),13,i*.26-5))
				batch("cascade",p.scaled_local(Vector3(.17,3+i%5,.15)),Color(.07,.65,1.35,i*1.37))
			mist(t.translated_local(Vector3(15*d,0,0)),Vector3(6,11,16),.09)
	flush_batches()
	# A fan of tilted solar collectors on the cloud break.
	for j in 12:
		var t=track.frame(8620+j*6)
		for d in [-1,1]:
			var wing=t.translated_local(Vector3(14*d,0,0)).rotated_local(Vector3.BACK,-d*(.15+j*.076))
			box("dark",wing,Vector3(0,9,0),Vector3(1,40,4.7))
			box("amber",wing,Vector3(-d*.56,14,0),Vector3(.28,30,2.2))
			beam("amber",wing*Vector3(0,29,0),t*Vector3(0,11,-2),.34,.34)
			for k in 6: box("ice",wing,Vector3(0,4+k*4,2.4),Vector3(1,.21,.2))
	flush_batches()
	# Asymmetric cable stays spanning the cloud harbour.
	for d in [-1,1]:
		var t=track.frame(10988+d*30)
		var peak=t*Vector3(18*d,49,0)
		beam("alloy",t*Vector3(16*d,-50,0),peak,3,4)
		for i in range(-10,11):
			var anchor=track.frame(10988+d*30+i*8)*Vector3(13*d,0,0)
			cable(anchor,peak-Vector3.UP*abs(i)*1.4,.27,abs(i)*.19)
	flush_batches()

func hologram_depth(parent,outer,tone,radii):
	var inner=outer.duplicate()
	inner.scale*=.78
	parent.add_child(inner)
	var dust=CPUParticles3D.new()
	dust.amount=690
	dust.local_coords=true
	dust.lifetime=3.
	dust.emission_shape=CPUParticles3D.EMISSION_SHAPE_SPHERE
	dust.emission_sphere_radius=1.
	dust.scale=radii
	dust.gravity=Vector3.ZERO
	dust.direction=Vector3.UP
	dust.initial_velocity_max=.16
	dust.mesh=SphereMesh.new()
	dust.mesh.radial_segments=6
	dust.mesh.rings=3
	dust.mesh.radius=.011
	dust.mesh.height=.022
	dust.mesh.material=metal(tone,3.)
	dust.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(dust)
	var spill=OmniLight3D.new()
	spill.light_color=Color(tone)
	spill.light_energy=62
	spill.omni_range=88
	spill.distance_fade_enabled=true
	spill.distance_fade_begin=180
	spill.distance_fade_length=70
	spill.position=Vector3.DOWN*17
	parent.add_child(spill)

func orbital():
	# World-fixed inclined orbital track, double hull with transfer stations.
	var hub=Transform3D(Basis(Vector3.BACK,.19),track.frame(10100).origin+Vector3.UP*349)
	# The sun-side ring: a pressure hull between two flanges, ribbed, with a lit seam on each edge.
	var plane=hub.rotated_local(Vector3.RIGHT,PI*.5)
	hoop(plane,1260,"dark",50,40)
	for d in [-1,1]:
		hoop(plane.translated_local(Vector3(0,0,24*d)),1260,"alloy",64,9)
		for e in [-1,1]: hoop(plane.translated_local(Vector3(0,0,24*d)),1260+e*32.4,"amber",.9,1.6)
	for j in 192:
		var t=hub.rotated_local(Vector3.UP,j*TAU/192.)
		box("alloy" if j%4==0 else "dark",t,Vector3(0,0,-1260),Vector3(7 if j%4==0 else 3,40,58))
		if j%2: box("ice",t,Vector3(0,-7,-1234.6),Vector3(26,1.1,.5))
		if j%12==0:
			box("alloy",t,Vector3(0,0,-1260),Vector3(46,72,72))
			box("dark",t,Vector3(0,0,-1260),Vector3(30,96,40))
			for d in [-1,1]: box("ice",t,Vector3(0,34*d,-1260),Vector3(47,1.4,73))
	# Default city cull range is shorter than the orbital radius.
	var start=get_child_count()
	flush_batches()
	for i in range(start,get_child_count()):
		get_child(i).visibility_range_end=3000

# Join adjacent luminous faces with shared endpoints, even through the bank.
func rail_ribbons():
	var ribbon=SurfaceTool.new()
	for s in range(-200,13520,4):
		if posmod(s,400)==200: ribbon.begin(Mesh.PRIMITIVE_TRIANGLES)
		if not in_gap(s):
			for d in [-1,1]:
				for j in [0,2,1,2,3,1]:
					var t=track.frame(s+4 if j>=2 else s)
					var edge=1 if j%2 else -1
					ribbon.set_normal(t.basis.y)
					ribbon.set_uv(Vector2(edge,0))
					ribbon.add_vertex(t*Vector3(10.72*d,.84+.088*edge,0))
		if s%400==196 or s==13516:
			var n=MeshInstance3D.new()
			n.mesh=ribbon.commit()
			n.material_override=ShaderMaterial.new()
			n.material_override.shader=preload("res://rail.gdshader")
			n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			n.visibility_range_end=850
			add_child(n)
