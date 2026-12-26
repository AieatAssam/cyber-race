extends Node3D
## THE PRESERVE. A sealed biosphere reserve crossed by a road on needle pylons.
## Stands in for city.gd under the node name "City". main.gd, console.gd and
## cabin.gd read: track, mats, models, road_material, glass_deck, set_tier(),
## configure_bounce(), mist(), atmosphere() and SHOTS.
## Assets come from flora.glb and preserve_kit.glb by object name through mesh().
## A missing file or object becomes a primitive of the size listed in FALLBACK.
const SHOTS=[60,400,500,800,900,1500,2100,2700,3000,3400,3800,4200,4600,4690,5000,5340,5400,5900,6300,6800,7240,7450,7600,7690,7800,8000,8200,8400,8600,8800,9200,9550,9700,9900,10100,10400,10440,10900,11000,11150,11260,11330,11450,11900,12300,12700,12850,12950]
const CELL=192.
const REACH=1450.
const NEAR_TREES=130.
# Understorey hands over to its card much sooner.
const NEAR_UNDER=66.
const FADE=30.
const TREE_BLEND=30.
# The camera stays on the road, so only trees this close to the centreline are ever drawn in full.
const HERO_BAND=104.
const TUNNEL=[9600.,9850.]
const ECO=7250.
# Far rocket launches light at these distances; audio.gd plays the rumble RUMBLE m later.
const LAUNCH=[3000.,11500.]
const RUMBLE=900.
# Far-future technology beyond the reserve (nature/preserve_tech.glb). World x, z of the big pieces:
# the course runs x 60..400 towards -Z, so these stand 0.6-1.5 km off it, at the boundary.
const ELEVATOR=Vector2(600,-13900)
const PORT=Vector2(-500,-6000)
const ARCOLOGY=[[Vector2(800,-2000),"Arcology_A",.8],[Vector2(1150,-3350),"Arcology_C",1.9],[Vector2(-450,-4200),"Arcology_A",0.],[Vector2(-610,-4420),"Arcology_C",.6],[Vector2(20,-4560),"Arcology_B",1.2],[Vector2(1010,-6500),"Arcology_B",2.],[Vector2(1180,-6260),"Arcology_A",.4],[Vector2(-450,-9600),"Arcology_A",2.4]]
# Maglev viaducts: two ends in world x, z and the deck height at each end. The east line runs
# past the meadows and the canyon's outside bends; the west one crosses the river gap.
const VIADUCT=[[Vector2(980,-4500),Vector2(900,-9300),290.,345.],[Vector2(-520,-6900),Vector2(-430,-8900),330.,330.]]
# The gorge river above the centre fall: s, metres right of the centreline, lip first.
const RIVER=[Vector2(11440,0),Vector2(11520,-30),Vector2(11620,-85),Vector2(11780,-175)]
# Water levels by stretch of course: lake, canyon river, gorge pool.
const WATER=[[2450.,4500.,30.],[7400.,8850.,40.],[11150.,11450.,345.]]
# Ground under the centreline. The deck profile lives in track.gd.
const GROUND=[[-400,40],[0,40],[900,52],[1700,38],[2400,50],[2880,28.5],[3250,28.5],[3500,24],[4050,24],[4500,54],[5300,92],[5900,62],[6600,104],[7000,92],[7450,128],[7520,128],[7650,34],[8600,34],[8750,84],[9300,200],[10000,330],[10900,508],[12000,482],[12900,522],[13800,525]]
# s, far rise, rise start, rise end, near relief, far relief, ridged peaks
const SHAPE=[[-400,34,150,700,5,22,0],[2500,34,150,700,5,22,0],[2850,22,400,820,4,14,0],[3300,22,400,820,2.5,14,0],[4100,22,380,820,3,14,0],[4500,60,250,900,12,30,0],[7400,60,250,900,12,30,0],[7600,130,42,112,6,22,0],[8600,130,42,112,6,22,0],[8850,250,60,800,8,50,90],[11000,220,80,800,8,50,120],[12000,280,220,900,4,40,150],[13800,280,220,900,4,40,150]]
const CLEAR=[[-400,7],[2900,5],[4050,5],[4400,7],[9560,7],[9600,5],[9850,5],[9890,7],[13800,6]]
const CAP_SLOPE=[[-400,1.2],[7195,1.2],[7215,5],[7285,5],[7305,1.2],[9570,1.2],[9600,8],[9850,8],[9880,1.2],[13800,1.2]]
# Bedrock at the surface: s, how far the canyon's walls stand as cliffs, how far slopes step back in benches.
const CLIFF=[[7480,0,0],[7600,1,.5],[8740,1,.6],[8860,0,1],[10330,0,1],[10420,0,.9],[13000,0,.8]]
# Modelled rock faces, FACE m of road to a piece: s from, to, where to start looking for the wall, sample spacing, scale.
# The canyon's walls, then the mountainsides of the pass, further off and coarser.
const FACES=[[7488,8896,36.,3.6,1.],[8896,9536,84.,10.,2.5],[9920,10368,84.,10.,2.5],[10624,11008,84.,10.,2.5]]
const FACE=64
# Biome weights along the course: forest, wetland, meadow, canyon, alpine, glacier.
const BIOME=[[[-400,1],[2550,1],[2950,0]],[[2600,0],[2900,1],[4100,1],[4350,0]],[[4150,0],[4450,1],[7400,1],[7560,0]],[[7450,0],[7600,1],[8650,1],[8800,0]],[[8650,0],[8900,1],[11500,1],[12100,0]],[[11500,0],[12100,1]]]
# names, spacing, min and max metres from the centreline, biome weights, scale range, kind
const RULES=[
	# Old growth: a few giants, many young redwoods in the gaps between them, hemlock under both.
	[["Sequoia_A","Sequoia_B","Sequoia_A","Sequoia_D"],19.,0.,330.,[.62,0,0,0,0,0],.72,1.22,"tree"],
	[["Sequoia_C","Sequoia_E"],11.,0.,330.,[.5,0,0,0,0,0],.45,1.2,"tree"],
	[["Sequoia_A_far","Sequoia_B_far","Sequoia_C_far","Sequoia_D_far","Sequoia_E_far"],26.,330.,1150.,[.9,.2,0,0,0,0],.7,1.2,"far"],
	[["Hemlock_A"],8.,0.,115.,[.5,.05,.03,.12,.3,0],.3,1.3,"under"],
	[["Snag_A"],46.,0.,220.,[.5,.12,0,.2,.35,.15],.5,1.25,"tree"],
	[["Pine_A","Pine_D","Pine_A","Pine_B","Pine_C","Pine_D"],12.5,0.,260.,[.1,.03,.05,.28,.6,.03],.45,1.35,"tree"],
	[["Pine_A_far","Pine_B_far","Pine_C_far","Pine_D_far"],26.,260.,1050.,[.1,.3,.1,.35,.65,0],.6,1.4,"far"],
	[["Birch_A","Birch_B","Oak_A","Oak_B"],11.,0.,330.,[.12,.2,.9,.05,0,0],.55,1.25,"copse"],
	[["Birch_A_far","Birch_B_far","Oak_A_far","Oak_B_far"],24.,330.,1050.,[0,.3,.9,0,0,0],.7,1.3,"copsefar"],
	[["Willow_A","Willow_B"],13.,0.,420.,[0,.9,0,0,0,0],.8,1.2,"shoretree"],
	[["Fern_A","Fern_B"],3.6,0.,64.,[.7,0,0,0,0,0],.7,1.5,"small"],
	[["Bush_A","Bush_B"],7.,0.,130.,[.3,.25,.14,.2,.2,0],.7,1.5,"small"],
	[["Grass_A","Grass_B"],2.3,0.,44.,[0,.5,.9,0,.35,0],.7,1.5,"grass"],
	[["Flower_A","Flower_B"],4.,0.,52.,[0,0,.55,0,.2,0],.8,1.4,"flower"],
	[["Reed_A"],2.6,0.,130.,[0,.9,0,0,0,0],.8,1.4,"reed"],
	[["Lily_A"],5.,0.,90.,[0,.5,0,0,0,0],.8,1.6,"lily"],
	[["Rock_A","Rock_B","Rock_C","Rock_D"],15.,0.,220.,[.12,.05,.08,.5,.4,.07],.6,2.2,"rock"],
	[["Boulder_A","Boulder_B"],32.,0.,320.,[.05,0,.03,.4,.3,.05],.6,1.5,"rock"],
	[["Log_A","Log_B","Stump_A"],21.,0.,90.,[.4,0,0,0,0,0],.8,1.3,"small"],
	# Dense meadow sward and wildflower drifts, used when flora.glb carries the patches.
	[["GrassPatch_A","GrassPatch_B"],2.4,0.,78.,[0,.35,1.,0,.4,0],1.05,1.5,"patch"],
	[["FlowerPatch_A"],4.5,0.,64.,[0,0,.9,0,.25,0],.8,1.3,"drift"],
	# Stunted firs in sheltered clumps above the forest's edge, thinning with height.
	[["Hemlock_A","Hemlock_A","Pine_B","Pine_D"],9.,0.,430.,[0,0,0,0,.7,.7],.2,.72,"dwarf"]]
# Optional flora.glb objects: a rule drops them, never boxes them, when they are absent.
const OPTIONAL=["GrassPatch_A","GrassPatch_B","FlowerPatch_A","Log_B"]
# name: [size, placeholder kind, colour or trunk radius]. Sizes are width, height, depth.
const FALLBACK={
	"Sequoia_A":[Vector3(18,78,18),"conifer",2.9],"Sequoia_B":[Vector3(16,66,16),"conifer",2.5],
	"Sequoia_D":[Vector3(17,70,17),"conifer",2.6],"Sequoia_E":[Vector3(14,54,14),"conifer",1.35],
	"Pine_C":[Vector3(9,27,9),"conifer",.42],"Pine_D":[Vector3(8,20,8),"conifer",.27],"Willow_B":[Vector3(10,8,10),"broadleaf","6b8a45"],
	"Pine_A":[Vector3(8,24,8),"conifer",.45],"Pine_B":[Vector3(7,18,7),"conifer",.4],
	"Birch_A":[Vector3(7,14,7),"broadleaf","6f8f3a"],"Birch_B":[Vector3(6,11,6),"broadleaf","7a9a3e"],
	"Oak_A":[Vector3(15,16,15),"broadleaf","3f6427"],"Willow_A":[Vector3(11,10,11),"broadleaf","6b8a45"],
	"Fern_A":[Vector3(1.4,.9,1.4),"tuft","2f5a26"],"Fern_B":[Vector3(1.1,.7,1.1),"tuft","356329"],
	"Bush_A":[Vector3(2.2,1.6,2.2),"bush","35592a"],"Bush_B":[Vector3(1.6,1.2,1.6),"bush","44682d"],
	"Grass_A":[Vector3(.7,.55,.7),"tuft","6c9a3a"],"Grass_B":[Vector3(.6,.4,.6),"tuft","86a544"],
	"Reed_A":[Vector3(.7,2.1,.7),"tuft","8d9a52"],"Flower_A":[Vector3(.3,.45,.3),"flower","f3d23c"],
	"Flower_B":[Vector3(.3,.4,.3),"flower","c86bd8"],"Lily_A":[Vector3(1.1,.05,1.1),"pad","3c7a3a"],
	"Rock_A":[Vector3(1.6,1.,1.6),"rock",0],"Rock_B":[Vector3(1.1,.7,1.1),"rock",0],
	"Rock_C":[Vector3(2.2,1.3,2.2),"rock",0],"Rock_D":[Vector3(.8,.5,.8),"rock",0],
	"Boulder_A":[Vector3(5,3.6,5),"rock",0],"Boulder_B":[Vector3(7,4.4,7),"rock",0],
	"Block_A":[Vector3(2,1.4,2),"rock",0],"Block_A_Red":[Vector3(2,1.4,2),"rock",0],
	"Log_A":[Vector3(1.2,1.2,9),"log",0],"Stump_A":[Vector3(2.4,1.3,2.4),"stump",0],
	"PylonCap":[Vector3(9,7,3.4),"hang","c9cdd0"],"PylonShaft":[Vector3(1.5,1,1.5),"shaft","c9cdd0"],
	"PylonFoot":[Vector3(5,1.4,5),"box","9a9d9e"],"Subdeck":[Vector3(22.8,1.1,4),"subdeck","30363c"],
	"Baffle":[Vector3(.35,1.05,4),"baffle","d7dbdd"],"Gate":[Vector3(27,12,1.6),"arch","d7dbdd"],
	"SensorMast":[Vector3(.3,8,.3),"mast","aab2b8"],"TunnelRib":[Vector3(25.4,11.6,.9),"arch","8f969b"],
	"EcoBridge":[Vector3(90,11,36),"bridge","b9b6ae"],"Dome_A":[Vector3(120,60,120),"dome",0],
	"Dome_B":[Vector3(40,20,40),"dome",0],"SeedVault":[Vector3(27,15,5),"arch","e2e4e3"],
	"Scrubber":[Vector3(24,90,24),"tower","dfe3e4"],"MistHarvester":[Vector3(7,22,7),"tower","cfd6d8"],
	"WindKite":[Vector3(14,.4,5),"box","f2f4f4"],"SolarPetal":[Vector3(5,5.5,5),"tower","2a3a55"],
	"GlacierArray":[Vector3(30,3.5,10),"box","dfeaf2"],"TreeRing":[Vector3(11,.9,11),"shaft","8a6a45"],
	"CanopyWalk":[Vector3(2.2,1.2,20),"box","8a6a45"],"RangerPod":[Vector3(5,3.4,5),"dome",0],
	"ClocheBarn":[Vector3(20,13,28),"cloche",0],"StoneWall":[Vector3(.7,1.15,4),"box","77736b"],
	"Drone_Seeder":[Vector3(1.8,.5,1.8),"box","e8ecee"],"Deer_A":[Vector3(.55,1.5,1.6),"animal","7a5a3c"],
	"Deer_B":[Vector3(.5,1.25,1.4),"animal","8a6a48"],"Bison_A":[Vector3(1.3,1.9,3.),"animal","3d2c22"],
	"Crane_A":[Vector3(.35,1.5,.9),"animal","e9e9e4"]}
# Visibility by object family: [range end, casts shadow, cell size]
const RANGE={"small":[115.,false,48.],"grass":[82.,false,48.],"patch":[82.,false,24.],"drift":[70.,false,24.],"flower":[74.,false,48.],"reed":[125.,false,48.],"lily":[115.,false,48.],"rock":[430.,true,CELL],"tree":[1600.,true,96.],"copse":[1600.,true,96.],"under":[1600.,true,96.],"dwarf":[1600.,true,96.],"shoretree":[1600.,true,96.],"far":[1700.,false,CELL],"copsefar":[1700.,false,CELL]}
const KIT_RANGE={"Baffle":[270.,false],"Subdeck":[520.,false],"PylonCap":[1300.,true],"PylonShaft":[1300.,true],"PylonFoot":[700.,false],"SensorMast":[330.,false],"StoneWall":[380.,false],"Deer_A":[330.,true],"Deer_B":[330.,true],"Bison_A":[380.,true],"Crane_A":[260.,false],"Drone_Seeder":[420.,false],"TunnelRib":[700.,false],"SolarPetal":[700.,true],"TreeRing":[600.,true],"CanopyWalk":[600.,true],"Tether":[900.,false],"Brace":[1300.,true],"Block_A":[260.,true],"GlacierArray":[700.,true],"AtmoPylon":[830.,false,110.],"WeatherMast":[830.,false,110.],"ViaductDeck":[830.,false,110.],"ViaductPier":[830.,false,110.],"Outpost":[780.,false,110.]}

var track
var mats={}
var models={}
var road_material:ShaderMaterial
var glass_deck=ShaderMaterial.new()
var tier=1
var corridor_rejects=0
var _fix={}
var _mat_cache={}
var _radius:={}
var _height:={}
var _noise:=FastNoiseLite.new()
var _hills:=FastNoiseLite.new()
var _ridge:=FastNoiseLite.new()
var _patch:=FastNoiseLite.new()
# Per track frame, the same index as track.frames.
var _n:int
var _start:=60.
var _o:=PackedVector3Array()
var _fw:=PackedVector3Array()
var _g:=PackedFloat32Array()
var _deck:=PackedFloat32Array()
var _cap:=PackedFloat32Array()
var _capk:=PackedFloat32Array()
var _shape:Array[PackedFloat32Array]=[]
var _biome:Array[PackedFloat32Array]=[]
var _cut:=PackedFloat32Array()
var _bench:=PackedFloat32Array()
var _faces:=[]   # start of the first column, side, start of the search, spacing, scale, across the road
var _rows:=PackedVector3Array() # levels of the rock faces: bed coordinate, bed, height within it
var _level:=PackedFloat32Array()
var _zs:=PackedInt32Array()
var _z0:float
var _mesa:=0.   # height of the plateau the space elevator stands on
var _chunks:=[]
var _results:=[]
var _placed={}
var _look=[]
var _look_wait=0
var _fps=[0,0,0]
var _ft=[0.,0.]
var _vo_spots:=[]
var _vo_biome=-2
var _lit=-1.
var _next_launch=0
var _far_mats:Array[ShaderMaterial]=[]
var _far_plane:=0.
var _bands=[]   # backdrop terrain: node, its far edge in world z
var _anchor:Transform3D
var _trains=[]
var _climbers=[]
var _rocket=[]
var _tech:=not "--no-tech" in OS.get_cmdline_user_args()
var _rules:=[]
var _spots:=[]
var _wild={}
var _herds=[]
var _herd_xz:=PackedVector2Array()
var _herd_road:=PackedVector2Array()

static func curve(points:Array,s:float)->float:
	if s<=points[0][0]: return points[0][1]
	for i in range(1,points.size()):
		if s<points[i][0]:
			return lerpf(points[i-1][1],points[i][1],smoothstep(points[i-1][0],points[i][0],s))
	return points[-1][1]

# ---- assets -----------------------------------------------------------------
func load_assets():
	for path in ["res://nature/flora.glb","res://nature/preserve_kit.glb","res://nature/preserve_rock.glb","res://nature/preserve_tech.glb"]:
		if not ResourceLoader.exists(path): continue
		var scene=load(path)
		if not scene is PackedScene: continue
		var root=scene.instantiate()
		for item in root.find_children("*","MeshInstance3D",true,false):
			if not item.mesh: continue
			_adopt(item.mesh,item.name=="Baffle")
			models[str(item.name)]=item.mesh
			if str(item.name) in ["Grass_A","Grass_B"]: # taller tufts of the same sward, not a paler plant
				for i in item.mesh.get_surface_count():
					var blade=item.mesh.surface_get_material(i)
					if blade is ShaderMaterial: blade.set_shader_parameter("tint",blade.get_shader_parameter("tint")*Color(.66,.74,.5))
			if str(item.name).ends_with("Patch_A") or str(item.name).ends_with("Patch_B"):
				# The sward takes the lawn's green and melts into it with distance.
				for i in item.mesh.get_surface_count():
					var leaf=item.mesh.surface_get_material(i)
					if leaf is ShaderMaterial:
						leaf.set_shader_parameter("tint",leaf.get_shader_parameter("tint")*Color(.78,.81,.66))
						leaf.set_shader_parameter("ground_fade",1.)
						leaf.set_shader_parameter("macro",_macro())
			if not item.transform.basis.is_equal_approx(Basis.IDENTITY): _fix[str(item.name)]=item.transform.basis
		root.free()
	# The cockpit comes from the shared kit.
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

# Material classes are chosen by name prefix in the GLBs.
func _adopt(m:Mesh,rail:=false):
	var tall=maxf(.2,m.get_aabb().end.y)
	for i in m.get_surface_count():
		var src=m.surface_get_material(i)
		if not src is BaseMaterial3D: continue
		var id=src.resource_name
		if id=="leaf_far":
			if not _mat_cache.has(id):
				var card=ShaderMaterial.new()
				card.shader=load("res://impostor.gdshader")
				card.set_shader_parameter("albedo_tex",src.albedo_texture)
				card.set_shader_parameter("normal_tex",src.normal_texture)
				_mat_cache[id]=card
			m.surface_set_material(i,_mat_cache[id])
		elif id.begins_with("leaf_") or id.begins_with("flower_"):
			var leaf=ShaderMaterial.new()
			leaf.resource_name=id
			leaf.shader=load("res://flora.gdshader")
			if src.albedo_texture: leaf.set_shader_parameter("albedo_tex",src.albedo_texture)
			if src.normal_texture: leaf.set_shader_parameter("normal_tex",src.normal_texture)
			leaf.set_shader_parameter("tint",src.albedo_color*(Color(.8,.78,.8) if id in ["leaf_oak","leaf_birch"] else Color.WHITE)) # the scans are spring green
			leaf.set_shader_parameter("tall",tall)
			leaf.set_shader_parameter("tree",bool(m.surface_get_format(i)&Mesh.ARRAY_FORMAT_TEX_UV2))
			leaf.set_shader_parameter("sway",clampf(tall*.12,.05,.45))
			leaf.set_shader_parameter("cut",src.alpha_scissor_threshold if src.transparency==BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR else (0. if src.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED else .4))
			m.surface_set_material(i,leaf)
		elif id.begins_with("rock_") or id.begins_with("bark_"):
			# Shared by every mesh that uses the texture set.
			if not _mat_cache.has(id):
				var rock=ShaderMaterial.new()
				rock.resource_name=id
				rock.shader=load("res://rock.gdshader")
				rock.set_shader_parameter("albedo_tex",src.albedo_texture)
				rock.set_shader_parameter("normal_tex",src.normal_texture)
				rock.set_shader_parameter("rough",src.roughness)
				rock.set_shader_parameter("bark",id.begins_with("bark_"))
				rock.set_shader_parameter("macro",_macro())
				# Scanned albedo needs no lift.
				rock.set_shader_parameter("bump",1.)
				rock.set_shader_parameter("alpine",.8 if id.begins_with("rock_") else 0.)
				rock.set_shader_parameter("lift",1.)
				rock.set_shader_parameter("sand",.85 if id.ends_with("_red") else 0.)
				_mat_cache[id]=rock
			m.surface_set_material(i,_mat_cache[id])
		elif id=="steel_alloy" and rail:
			var hand=ShaderMaterial.new()
			hand.shader=load("res://handrail.gdshader")
			hand.set_shader_parameter("albedo_tex",src.albedo_texture)
			hand.set_shader_parameter("normal_tex",src.normal_texture)
			hand.set_shader_parameter("orm_tex",src.roughness_texture)
			m.surface_set_material(i,hand)
		elif id.begins_with("glass_"):
			if src.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED:
				src.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
				src.albedo_color.a=.16
			src.roughness=minf(src.roughness,.06)
			if id=="glass_baffle":
				# Clear enough to watch the reserve through, without a white sky sheen.
				src.albedo_color.a=.07
				src.metallic_specular=.1
				# No sky radiance: Fresnel otherwise turns the panes into pale mirrors at grazing angles.
				src.disable_ambient_light=true
				src.roughness=.2
		elif id=="frit_dots":
			# A faint bird-strike pattern, not a screen across the view.
			src.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
			src.albedo_color.a=.09
		elif id=="fabric_net":
			# Binary-alpha mesh: cut out, so it sorts and never reads as a pale box.
			src.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			src.alpha_scissor_threshold=.4
			src.alpha_antialiasing_mode=BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
		elif id=="soil_top":
			# Planted decks match the forest floor rather than dry sand.
			src.albedo_color=Color(.62,.6,.5)
		elif id=="emit_blink":
			if not _mat_cache.has(id):
				var blink=ShaderMaterial.new()
				blink.shader=Shader.new()
				blink.shader.code=BLINK_SHADER
				_mat_cache[id]=blink
			m.surface_set_material(i,_mat_cache[id])
		elif id.begins_with("emit_") and not src.emission_enabled:
			src.emission_enabled=true
			src.emission=src.albedo_color
			src.emission_energy_multiplier=2.5

# Reach of a scaled object below a height above its root.
func _reach(id:String,sc:float,below:float)->float:
	var bands:Array=_radius[id]
	var h:=below/sc
	var r:float=bands[0 if h<=12. else (1 if h<=30. else (2 if h<=60. else 3))]   # BANDS
	return r*sc

func mesh(id:String)->Mesh:
	if not models.has(id): models[id]=_placeholder(id)
	return models[id]

func _pmat(key):
	if not _mat_cache.has(key):
		var m=StandardMaterial3D.new()
		if key=="glass":
			m.albedo_color=Color(.75,.9,.95,.14)
			m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness=.04
			m.metallic=.25
			m.cull_mode=BaseMaterial3D.CULL_DISABLED
		elif key=="emit":
			m.albedo_color=Color("bfffe6")
			m.emission_enabled=true
			m.emission=Color("7dffd0")
			m.emission_energy_multiplier=3.
		else:
			m.albedo_color=Color(key)
			m.roughness=.86
		_mat_cache[key]=m
	return _mat_cache[key]

func _part(m:ArrayMesh,p:PrimitiveMesh,at:Vector3,col:String,rot:=Basis.IDENTITY):
	var st=SurfaceTool.new()
	st.append_from(p,0,Transform3D(rot,at))
	st.commit(m)
	m.surface_set_material(m.get_surface_count()-1,_pmat(col))

func _cyl(top:float,bottom:float,h:float)->CylinderMesh:
	var c=CylinderMesh.new()
	c.top_radius=top
	c.bottom_radius=bottom
	c.height=h
	c.radial_segments=7
	c.rings=1
	return c

func _ball(r:float,h:float,half:=false)->SphereMesh:
	var s=SphereMesh.new()
	s.radius=r
	s.height=h
	s.radial_segments=10 if not half else 24
	s.rings=5 if not half else 10
	s.is_hemisphere=half
	return s

func _box(v:Vector3)->BoxMesh:
	var b=BoxMesh.new()
	b.size=v
	return b

func _placeholder(id:String)->Mesh:
	var base=id.trim_suffix("_far")
	var spec=FALLBACK.get(base,[Vector3.ONE*2.,"box","8a9096"])
	var v:Vector3=spec[0]
	if base!=id and models.has(base): v=models[base].get_aabb().size
	var m=ArrayMesh.new()
	match spec[1]:
		"conifer":
			var trunk_radius:float=spec[2] if base==id or not models.has(base) else v.x*.1
			_part(m,_cyl(trunk_radius*.5,trunk_radius,v.y*.8),Vector3(0,v.y*.4,0),"4d3323")
			for i in 3: _part(m,_cyl(v.x*.1 if i<2 else 0.,v.x*(.5-.09*i),v.y*.27),Vector3(0,v.y*(.5+.19*i),0),["1d3a22","234527","2b5230"][i])
		"broadleaf":
			_part(m,_cyl(v.x*.025,v.x*.045,v.y*.5),Vector3(0,v.y*.25,0),"5b4a3a")
			_part(m,_ball(v.x*.42,v.y*.62),Vector3(0,v.y*.66,0),spec[2] if spec[2] is String else "4f7a30")
			_part(m,_ball(v.x*.3,v.y*.42),Vector3(v.x*.2,v.y*.56,v.x*.1),"456f2b")
			_part(m,_ball(v.x*.28,v.y*.4),Vector3(-v.x*.2,v.y*.6,-v.x*.12),"5a8436")
		"tuft":
			for i in 5: _part(m,_cyl(0.,v.x*.09,v.y*(.7+.06*i)),Vector3(cos(i*1.26)*v.x*.25,v.y*.33,sin(i*1.26)*v.x*.25),spec[2],Basis(Vector3(sin(i*1.26),0,-cos(i*1.26)),.28))
		"bush": _part(m,_ball(v.x*.5,v.y*1.3),Vector3(0,v.y*.4,0),spec[2])
		"flower":
			_part(m,_cyl(.012,.012,v.y),Vector3(0,v.y*.5,0),"4d7a30")
			_part(m,_ball(v.x*.3,v.x*.4),Vector3(0,v.y,0),spec[2])
		"pad": _part(m,_cyl(v.x*.5,v.x*.5,.04),Vector3(0,.02,0),spec[2])
		"rock": _part(m,_ball(v.x*.5,v.y*1.35),Vector3(0,v.y*.3,0),"77736c")
		"cliff":
			_part(m,_ball(v.x*.5,v.y*1.5),Vector3(0,v.y*.3,-v.z*.4),"726d66")
			_part(m,_ball(v.x*.3,v.y*1.1),Vector3(v.x*.3,v.y*.2,-v.z*.2),"7d776e")
		"log": _part(m,_cyl(v.y*.5,v.y*.5,v.z),Vector3(0,v.y*.45,0),"4d3323",Basis(Vector3.RIGHT,PI*.5))
		"stump": _part(m,_cyl(v.x*.42,v.x*.5,v.y),Vector3(0,v.y*.5,0),"4d3323")
		"hang": _part(m,_cyl(v.z*.3,v.x*.5,v.y),Vector3(0,-1.-v.y*.5,0),spec[2],Basis(Vector3.RIGHT,PI))
		"shaft": _part(m,_cyl(v.x*.5,v.x*.5,v.y),Vector3(0,v.y*.5,0),spec[2])
		"subdeck": _part(m,_box(v),Vector3(0,-.25-v.y*.5,0),spec[2])
		"baffle":
			_part(m,_box(v),Vector3(11.4+v.x*.5,v.y*.5,0),spec[2])
			_part(m,_box(Vector3(.06,.08,v.z)),Vector3(11.37,v.y*.8,0),"emit")
		"arch":
			for d in [-1,1]: _part(m,_box(Vector3(1.1,v.y,v.z)),Vector3(d*(v.x*.5+.55),v.y*.5,0),spec[2])
			_part(m,_box(Vector3(v.x+2.2,1.1,v.z)),Vector3(0,v.y+.55,0),spec[2])
			_part(m,_box(Vector3(v.x,.12,.2)),Vector3(0,v.y-.06,0),"emit")
		"bridge":
			_part(m,_box(Vector3(v.x,2.6,v.z)),Vector3(0,v.y-1.3,0),spec[2])
			_part(m,_box(Vector3(v.x,.7,v.z*.94)),Vector3(0,v.y+.3,0),"55753a")
			for d in [-1,1]: _part(m,_box(Vector3(1.6,v.y-2.6,v.z*.8)),Vector3(d*14.6,(v.y-2.6)*.5,0),spec[2])
		"dome":
			_part(m,_ball(v.x*.5,v.y,true),Vector3.ZERO,"glass")
			_part(m,_cyl(v.x*.505,v.x*.505,v.y*.04),Vector3(0,v.y*.02,0),"d9dddd")
		"cloche":
			_part(m,_box(Vector3(v.x*.6,v.y*.5,v.z*.7)),Vector3(0,v.y*.25,0),"7a2f24")
			_part(m,_box(Vector3(v.x*.64,v.y*.06,v.z*.74)),Vector3(0,v.y*.53,0),"3a3532")
			_part(m,_box(v),Vector3(0,v.y*.5,0),"glass")
		"tower":
			_part(m,_cyl(v.x*.28,v.x*.5,v.y),Vector3(0,v.y*.5,0),spec[2])
			_part(m,_cyl(v.x*.3,v.x*.3,v.y*.02),Vector3(0,v.y*.92,0),"emit")
		"mast":
			_part(m,_cyl(v.x*.3,v.x*.5,v.y),Vector3(0,v.y*.5,0),spec[2])
			_part(m,_ball(.22,.44),Vector3(0,v.y,0),"emit")
		"animal":
			_part(m,_box(Vector3(v.x,v.y*.42,v.z*.72)),Vector3(0,v.y*.68,0),spec[2])
			_part(m,_box(Vector3(v.x*.55,v.y*.3,v.z*.3)),Vector3(0,v.y*.92,-v.z*.44),spec[2])
			for i in 4: _part(m,_box(Vector3(v.x*.22,v.y*.5,v.x*.22)),Vector3((i%2-.5)*v.x*.7,v.y*.25,((i>>1)-.5)*v.z*.55),spec[2])
		_: _part(m,_box(v),Vector3(0,v.y*.5,0),spec[2])
	return m

# Horizontal reach below 12, 30 and 60 m and overall, so a canopy may spread
# above the road while the trunk and low limbs stay out of the corridor.
const BANDS=[12.,30.,60.]
func _measure(id:String):
	if _radius.has(id): return
	var m=mesh(id)
	var box=m.get_aabb()
	var full=maxf(maxf(absf(box.position.x),absf(box.end.x)),maxf(absf(box.position.z),absf(box.end.z)))
	var reach=[0.,0.,0.,full]
	if box.end.y>BANDS[0]:
		for surface in m.get_surface_count():
			var vertices:PackedVector3Array=m.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			for v in vertices:
				var r:float=v.x*v.x+v.z*v.z
				for b in 3:
					if v.y<BANDS[b] and r>reach[b]: reach[b]=r
		for b in 3: reach[b]=sqrt(reach[b])
	else: reach=[full,full,full,full]
	_radius[id]=reach
	_height[id]=box.end.y

func _texture(id:String,kind:String):
	var path="res://surfaces/nature/%s_%s.png"%[id,kind]
	if ResourceLoader.exists(path): return load(path)
	# Stand-in until the baked surface arrives.
	var t=NoiseTexture2D.new()
	t.width=512
	t.height=512
	t.seamless=true
	t.generate_mipmaps=true
	t.noise=FastNoiseLite.new()
	t.noise.seed=id.hash()%9999
	t.noise.frequency=.05 if id!="cliff" else .022
	t.noise.fractal_octaves=5
	if kind=="normal":
		t.as_normal_map=true
		t.bump_strength=5. if id!="snow" else 1.5
	else:
		var tones={"forest_floor":["241a10","4a3a22","2c3a17"],"meadow":["33521d","5a7d2c","86973f"],"cliff":["4b4741","7c766d","a39c90"],"gravel":["5a554b","8a8474","aba592"],"mud":["2a2118","4a3d2c","5c4e3a"],"snow":["d5dfea","eef3f8","ffffff"]}[id]
		t.color_ramp=Gradient.new()
		t.color_ramp.offsets=PackedFloat32Array([.15,.5,.85])
		t.color_ramp.colors=PackedColorArray([Color(tones[0]),Color(tones[1]),Color(tones[2])])
	return t

func _macro()->NoiseTexture2D:
	if not mats.has("macro"):
		var macro=NoiseTexture2D.new()
		macro.seamless=true
		macro.generate_mipmaps=true
		macro.noise=FastNoiseLite.new()
		macro.noise.frequency=.012
		macro.noise.fractal_octaves=4
		mats.macro=macro
	return mats.macro

# ---- terrain field ----------------------------------------------------------
func _tables():
	var frames=track.frames
	_n=frames.size()
	_start=track.START
	for i in 7: _shape.append(PackedFloat32Array())
	for i in 6: _biome.append(PackedFloat32Array())
	for i in _n:
		var s=(i-track.START)*track.STEP
		var f:Transform3D=frames[i]
		_o.append(f.origin)
		_fw.append((-f.basis.z*Vector3(1,0,1)).normalized())
		_g.append(curve(GROUND,s))
		_deck.append(f.origin.y)
		_cap.append(f.origin.y-curve(CLEAR,s))
		_capk.append(curve(CAP_SLOPE,s))
		for k in 6:
			var row=[]
			for p in SHAPE: row.append([p[0],p[k+1]])
			_shape[k].append(curve(row,s))
		for k in 6: _biome[k].append(curve(BIOME[k],s))
		_cut.append(curve(CLIFF.map(func(p): return [p[0],p[1]]),s))
		_bench.append(curve(CLIFF.map(func(p): return [p[0],p[2]]),s))
		var level=-1000.
		for w in WATER:
			if s>w[0] and s<w[1]: level=w[2]
		_level.append(level)
	# The course runs towards -Z without doubling back, so z indexes it.
	_z0=_o[0].z
	var j=0
	for k in int((_z0-_o[_n-1].z)/8.)+1:
		while j<_n-2 and _o[j+1].z>_z0-k*8.: j+=1
		_zs.append(j)
	_noise.seed=track.course_seed
	_noise.noise_type=FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency=.0045
	_noise.fractal_octaves=5
	_hills.seed=track.course_seed+1
	_hills.frequency=.0011
	_hills.fractal_octaves=3
	_ridge.seed=track.course_seed+2
	_ridge.frequency=.0015
	_ridge.fractal_type=FastNoiseLite.FRACTAL_RIDGED
	_ridge.fractal_octaves=3
	_ridge.fractal_gain=.42
	_patch.seed=track.course_seed+3
	_patch.frequency=.0042
	_patch.fractal_octaves=2
	_mesa=height(ELEVATOR.x,ELEVATOR.y)+25.

# The beds of terrain.gdshader: height above a warped plane that dips a few degrees, then bed number and height within it.
func dip(x:float,z:float)->float:
	return x*.05+z*.035+4.*sin(x*.0113+z*.0071)+2.*sin(z*.023-x*.017)

func bed(b:float)->float:
	return (b+1.6*sin(b*.31)+.4*sin(b*.83+1.))/7.

func _hash(x:float,y:float)->float:
	var a:=fposmod(x*.1031,1.)
	var b:=fposmod(y*.1031,1.)
	var q:=a*(b+33.33)+b*(a+33.33)+a*(a+33.33)
	return fposmod((a+q+b+q)*(a+q),1.)

# Frame index (fractional) and signed metres right of the centreline.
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
	# Far from the road the nearest point is ambiguous. Ease back to the z index.
	return Vector2(lerpf(fi,from_z,smoothstep(260.,700.,absf(d))),d)

func height(x:float,z:float)->float:
	var l:=locate(x,z)
	return height_at(x,z,l.x,l.y)

# Couloirs and ribs on the alpine slopes: waves laid across the fall line, blended between jittered cells so they
# branch, then a finer set that drains into the first. x = metres added to the ground, y = how deep in a couloir.
func couloirs(x:float,z:float,j:int,d:float)->Vector2:
	var amp:float=_shape[5][j]
	var ad:=absf(d)
	var from:float=_shape[1][j]
	var to:float=_shape[2][j]
	if amp<=0. or ad<=from: return Vector2.ZERO
	var u:=clampf((ad-from)/(to-from),0.,1.)
	var t:=u*u*(3.-2.*u)
	# Fall line of the broad shape: the valley side plus the ridge field.
	var lift:=_shape[0][j]*6.*u*(1.-u)/(to-from)*signf(d)
	var gx:=-_fw[j].z*lift+(_ridge.get_noise_2d(x+30.,z)-_ridge.get_noise_2d(x-30.,z))*amp*t/60.
	var gz:=_fw[j].x*lift+(_ridge.get_noise_2d(x,z+30.)-_ridge.get_noise_2d(x,z-30.))*amp*t/60.
	var steep:=sqrt(gx*gx+gz*gz)
	if steep<.02: return Vector2.ZERO
	var out:=0.
	var deep:=0.
	var strong:=smoothstep(.12,.5,steep)*smoothstep(0.,.12,u)*minf(amp/90.,1.)
	for octave in 2:
		var size:=150. if octave==0 else 64.
		var g:=sqrt(gx*gx+gz*gz)+1e-6
		var ax:=-gz/g
		var az:=gx/g
		var cx:=floorf(x/size)
		var cz:=floorf(z/size)
		var co:=0.
		var si:=0.
		for iz in range(-1,2):
			for ix in range(-1,2):
				var qx:=cx+ix
				var qz:=cz+iz
				var a:=fposmod(sin(qx*127.1+qz*311.7+octave*19.)*43758.5453,1.)
				var b:=fposmod(a*57.31+qx*.317,1.)
				var vx:=x-(qx+.2+.6*a)*size
				var vz:=z-(qz+.2+.6*b)*size
				var w:=maxf(0.,1.-(vx*vx+vz*vz)/(size*size*1.7))
				w*=w
				var phase:=(vx*ax+vz*az)*TAU/(size*.82)+a*TAU
				co+=cos(phase)*w
				si+=sin(phase)*w
		var len:=sqrt(co*co+si*si)+1e-5
		var clean:=minf(len*2.5,1.)
		# Broad snow floors, sharp ribs between them.
		var p:=.5+.5*co/len*clean
		var tall:=(20. if octave==0 else 5.)*strong
		out+=(p*p-.38)*tall
		deep+=(1.-p)*(.65 if octave==0 else .35)
		# The first set tilts the ground the second runs down.
		var push:=-si/len*clean*p*tall*TAU/(size*.82)
		gx+=push*ax
		gz+=push*az
	return Vector2(out,deep*strong)

func height_at(x:float,z:float,fi:float,d:float)->float:
	var j:=int(fi)
	var f:=fi-j
	var ad:=absf(d)
	var s:=(fi-_start)*4.
	# Between two steps of the course, or ridges that cross it come out terraced.
	var tall:=lerpf(_shape[0][j],_shape[0][j+1],f)
	var start:=lerpf(_shape[1][j],_shape[1][j+1],f)
	var t:=smoothstep(start,lerpf(_shape[2][j],_shape[2][j+1],f),ad)
	var rise:=tall*t*(.72+.5*_hills.get_noise_2d(x,z))
	var cut:=lerpf(_cut[j],_cut[j+1],f)
	if d>0.: cut*=smoothstep(56.,100.,absf(s-7700.)) # the falls keep their lip
	if cut>0.:
		# Rubble, a face broken into buttresses and gullies, a bench, a second face set back.
		var side:=signf(d)
		var all:=tall*(.72+.5*_hills.get_noise_2d(x,z))
		var first:=all*(.5+.35*_noise.get_noise_2d(s*1.7,side*900.))
		var tread:=13.+10.*_noise.get_noise_2d(s*2.3,side*1300.)
		var u:=ad-start-12.-20.*_noise.get_noise_2d(s*3.,side*500.)
		var wall:=.55*clampf(u+14.,0.,14.)+minf(maxf(u,0.)*3.,first)
		u-=first/3.
		wall+=.25*clampf(u,0.,tread)
		rise=lerpf(rise,wall+minf(maxf(u-tread,0.)*2.6,maxf(all-first-11.,0.)),cut)
	# The river leaves the canyon through a gap in its left wall.
	if d<0. and s>7500. and s<7960.: rise*=1.-smoothstep(7520.,7600.,s)*(1.-smoothstep(7800.,7940.,s))
	var h:=lerpf(_g[j],_g[j+1],f)+rise+_noise.get_noise_2d(x,z)*lerpf(_shape[3][j],_shape[4][j],t)*1.7
	if _shape[5][j]>0.:
		var crest:=_ridge.get_noise_2d(x,z)
		h+=crest*_shape[5][j]*t+couloirs(x,z,j,d).x
		# Summits split into towers and notches, clear of the falls.
		var split:=smoothstep(-.1,.5,crest)*smoothstep(170.,320.,ad)
		if split>0. and s>8900. and not (s>10900. and s<11700.): h+=_ridge.get_noise_2d(x*3.3+700.,z*3.3)*_shape[5][j]*.34*split
	if s>9540. and s<9910.: h+=85.*smoothstep(9560.,9608.,s)*(1.-smoothstep(9800.,9900.,s))
	var cap:=lerpf(_cap[j],_cap[j+1],f)
	if s>ECO-60. and s<ECO+60.:
		var land:=smoothstep(ECO-50.,ECO-25.,s)*(1.-smoothstep(ECO+25.,ECO+50.,s))*smoothstep(15.,24.,ad)*(1.-smoothstep(120.,260.,ad))
		h=lerpf(h,cap+17.5,land)
	if s>2880. and s<4080.:
		# Low islets break up the lake beside the causeway.
		h+=7.5*smoothstep(.22,.5,_patch.get_noise_2d(x*.9,z*.9))*smoothstep(24.,50.,ad)*smoothstep(2880.,3000.,s)*(1.-smoothstep(3980.,4080.,s))
	if s>11100. and s<11520.:
		# Box gorge under the jump: open to the left. On the right a headwall climbs
		# well above the road so its falls show from the approach.
		# Both lips are bitten back unevenly, never a ruled edge.
		var bite:=11.+16.*_hills.get_noise_2d(x*6.,z*6.)+7.*_patch.get_noise_2d(x*9.,z*9.)
		h-=172.*smoothstep(11188.,11212.,s-maxf(bite,0.))*(1.-smoothstep(11388.,11412.,s+maxf(bite,0.)))*(1.-smoothstep(150.,220.,d))
		h+=115.*smoothstep(11100.,11210.,s)*(1.-smoothstep(11400.,11520.,s))*smoothstep(226.,292.,d)
		# The stream has cut a notch in the headwall's lip.
		h-=16.*(1.-smoothstep(12.,34.,absf(s-11300.+7.*_noise.get_noise_2d(d*3.,40.))))*smoothstep(222.,262.,d)
	if s>11400. and s<11820.:
		var near:=1e9
		for i in RIVER.size()-1:
			var from:Vector2=RIVER[i]
			var to:Vector2=RIVER[i+1]
			var q:=Geometry2D.get_closest_point_to_segment(Vector2(s,d),from,to)
			near=minf(near,q.distance_to(Vector2(s,d)))
		h-=4.*(1.-smoothstep(6.,16.,near))
	if not ((s>2400. and s<4520.) or (s>7380. and s<8880.) or (s>9500. and s<9950.) or (s>11050. and s<11560.) or absf(s-ECO)<90.):
		# Knolls and banks lift the ground into view beside the road, each side on its own.
		var kn:=smoothstep(.02,.4,_patch.get_noise_2d(x*.5+signf(d)*700.,z*.5))*smoothstep(17.,34.,ad)*(1.-smoothstep(60.,150.,ad))
		if kn>0.: h=maxf(h,lerpf(h,lerpf(_deck[j],_deck[j+1],f)+4.+5.*_noise.get_noise_2d(x*1.7,z*1.7),kn))
	if _mesa>0. and z<ELEVATOR.y+950.:
		h=lerpf(_mesa,h,smoothstep(420.,950.,Vector2(x,z).distance_to(ELEVATOR)))
	# Benches: every fourth bed or so is hard. The slope steepens across it and lies back above, only ever by losing ground.
	var from:=maxf(start,cut*145.)
	var hard:=_bench[j]*smoothstep(44.,62.,h)*smoothstep(from-30.,from+30.,ad)
	if s>7560. and s<7860.: hard*=smoothstep(140.,190.,absf(s-7700.)+absf(d-77.)) # the falls keep their lips
	if s>8560. and s<8880.: hard*=smoothstep(60.,130.,ad)
	if s>10980. and s<11640.: hard=0.
	if hard>0.:
		var u:=bed(h+dip(x,z))*.23+.4+.35*_noise.get_noise_2d(x*2.,z*2.)
		var g:=u-floorf(u)
		h-=30.*hard*(g-(g*.3 if g<.56 else .168+(g-.56)*1.891))*smoothstep(-.35,.1,_patch.get_noise_2d(x*.8+90.,z*.8))
	# Keep clear of the deck: a bank no steeper than the cap slope, eased in so it is never a flat cut.
	var k:=_capk[j]
	if k<2.: k*=.62+.3*_patch.get_noise_2d(x*1.3,z*1.3)
	var lim:=cap+maxf(0.,ad-15.)*k
	var e:=clampf(.5+(lim-h)/8.,0.,1.)
	return lerpf(lim,h,e)-4.*e*(1.-e)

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
	# Bare ground out to the space elevator and round it, beyond the course's own reach.
	for x in range(-1300,1301,int(CELL)):
		for z in range(-1300,3401,int(CELL)):
			var cc=Vector2i(floori((ELEVATOR.x+x)/CELL),floori((ELEVATOR.y+z)/CELL))
			if not nearest.has(cc): nearest[cc]=REACH
	for cc in nearest:
		var dd:float=nearest[cc]
		_chunks.append([cc.x,cc.y,4 if dd<200. else (8 if dd<620. else (16 if dd<1150. else 32)),dd])
	for span:Array in FACES:
		for s in range(span[0],span[1],int(FACE*span[4])):
			for side:float in [-1.,1.]:
				if side<0. or absf(s+32.-7700.)>90.: _faces.append([float(s),side,span[2],span[3],span[4],false,span])
	# The mountain over the tunnel's mouth faces down the road: its columns run out from the portal.
	for side:float in [-1.,1.]:
		for k in 3: _faces.append([19.+k*FACE,side,0.,4.,1.,true,[]])
	# Rows of the rock faces: a pair close together at every bedding plane, so ledges are crisp, and more
	# where the blocks of _proud change over.
	# The tilt of the beds carries them far below zero down the course.
	var last:=floorf(bed(-700.))
	for i in 13000:
		var b:=i*.1-700.
		var at:=bed(b)
		if floorf(at)>last:
			last=floorf(at)
			var low:=b
			var top:=b+3.
			while bed(top)<last+1.: top+=.1
			for f:float in [.1/(top-low),.17,.32,.345,.5,.655,.68,.84,1.-.12/(top-low)]: _rows.append(Vector3(lerpf(low,top,f),last,f))
	_results.resize(_chunks.size()+_faces.size())

func _build(index:int):
	# Faces take longest, so they go first and no thread is left waiting on one at the end.
	var job:=_results.size()-1-index
	if job<_chunks.size(): _chunk(job)
	else: _face(job)

# Runs on worker threads: heights, normals, biome colours, water and scatter.
# GDScript patches untyped operators in place the first time they run, which crashes when two threads
# do it together, so every operand in _chunk and in what it calls is typed.
func _chunk(index:int):
	var c:Array=_chunks[index]
	var step:int=c[2]
	var reach:float=c[3]
	var n:int=int(float(int(CELL))/step)
	var m:=n+3
	var x0:float=float(c[0])*CELL-step
	var z0:float=float(c[1])*CELL-step
	var hs:=PackedFloat32Array()
	var fis:=PackedFloat32Array()
	var ds:=PackedFloat32Array()
	hs.resize(m*m)
	fis.resize(m*m)
	ds.resize(m*m)
	var low:=1e9
	for iz in m:
		for ix in m:
			var x:=x0+ix*step
			var z:=z0+iz*step
			var l:=locate(x,z)
			var k:=iz*m+ix
			fis[k]=l.x
			ds[k]=l.y
			var back:=_behind((l.x-_start)*4.,l.y)
			if back.x>0.:
				# The ground ahead, drawn here: it stays inside the rock of _face, which the coarse grid would cut through.
				var fw:Vector3=_fw[int(l.x)]
				var side:=signf(l.y)
				hs[k]=height_at(x-(-fw.z*side*back.x+fw.x*back.y),z-(fw.x*side*back.x+fw.z*back.y),l.x-back.y*.25,l.y-side*back.x)
			else: hs[k]=height_at(x,z,l.x,l.y)
			low=minf(low,hs[k])
	var verts:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var colors:=PackedColorArray()
	var uvs:=PackedVector2Array()
	uvs.resize(m*m)
	verts.resize(m*m)
	normals.resize(m*m)
	colors.resize(m*m)
	var level:float=_level[int(fis[(m*m)>>1])]
	for iz in m:
		for ix in m:
			var k:=iz*m+ix
			var h:=hs[k]
			var nrm:=Vector3(hs[iz*m+maxi(ix-1,0)]-hs[iz*m+mini(ix+1,m-1)],2.*step,hs[maxi(iz-1,0)*m+ix]-hs[mini(iz+1,m-1)*m+ix]).normalized()
			# A lowered outer ring hides seams against a coarser neighbour.
			var rim:=ix==0 or iz==0 or ix==m-1 or iz==m-1
			verts[k]=Vector3(x0+ix*step,h-(step*.6+.5 if rim else 0.),z0+iz*step)
			normals[k]=nrm
			var j:=int(fis[k])
			# Couloir depth, less the sharpness of a summit: wind keeps the points bare.
			var peak:=smoothstep(.25,.8,(h-(hs[iz*m+maxi(ix-1,0)]+hs[iz*m+mini(ix+1,m-1)]+hs[maxi(iz-1,0)*m+ix]+hs[mini(iz+1,m-1)*m+ix])*.25)/step)
			uvs[k]=Vector2(_biome[3][j],couloirs(verts[k].x,verts[k].z,j,ds[k]).y-peak if _shape[5][j]>0. else 0.)
			var trees:=1.-smoothstep(385.,450.,h)
			var patch:=smoothstep(-.1,.25,_patch.get_noise_2d(verts[k].x*2.,verts[k].z*2.))
			colors[k]=Color(
				clampf(_biome[0][j]+_biome[1][j]*smoothstep(33.,40.,h)*.6+_biome[4][j]*trees*(1.-patch)*.8,0.,1.),
				clampf(_biome[2][j]+_biome[1][j]*.6+_biome[4][j]*trees*patch,0.,1.),
				1.-smoothstep(.3,3.2,h-level),
				_biome[5][j])
	var indices:=PackedInt32Array()
	indices.resize((m-1)*(m-1)*6)
	var q:=0
	for iz in m-1:
		for ix in m-1:
			var a:=iz*m+ix
			indices[q]=a; indices[q+1]=a+1; indices[q+2]=a+m
			indices[q+3]=a+1; indices[q+4]=a+m+1; indices[q+5]=a+m
			q+=6
	var scatter:={}
	var out:={"verts":verts,"normals":normals,"colors":colors,"uvs":uvs,"indices":indices,"scatter":scatter}
	if low<level:
		# Flat sheet with baked depth, kept only where the bed is below it.
		var w:=maxi(1,int(8./step))
		var wv:=PackedVector3Array()
		var wc:=PackedColorArray()
		var wi:=PackedInt32Array()
		var wm:=int(float(n)/w)+1
		for iz in wm:
			for ix in wm:
				var k:=(iz*w+1)*m+ix*w+1
				wv.append(Vector3(x0+(ix*w+1)*step,level,z0+(iz*w+1)*step))
				var wp:=Vector3(x0+(ix*w+1)*step,level,z0+(iz*w+1)*step)
				var foam:=0.
				for f:Array in _spots:
					var pool:Vector3=f[1]
					var width:float=f[2]
					if absf(pool.y-level)<2.: foam=maxf(foam,1.-smoothstep(width*.25,width*.9+12.,Vector2(wp.x-pool.x,wp.z-pool.z).length()))
				wc.append(Color(clampf((level-hs[k])/6.,0.,1.),foam,0))
		for iz in wm-1:
			for ix in wm-1:
				var a:=iz*wm+ix
				if wc[a].r+wc[a+1].r+wc[a+wm].r+wc[a+wm+1].r<=0.: continue
				wi.append_array(PackedInt32Array([a,a+1,a+wm,a+1,a+wm+1,a+wm]))
		if wi.size(): out.water=[wv,wc,wi]
	if reach<1300.: out.rejects=_scatter(c,m,step,x0,z0,hs,fis,ds,level,scatter)
	_results[index]=out

# One set of joints `wide` metres apart: x, y = how far this block stands out and how it is turned, -1..1, z = metres to
# the nearest joint, w = a dice roll for the block.
func _joints(s:float,wide:float,key:float,lean:float)->Vector4:
	var a:=s/wide+_hash(key,20.)*9.+lean
	var c:=floorf(a)
	var t:=a-c
	return Vector4(_hash(c,key)*2.-1.,(_hash(c,key+31.)*2.-1.)*(t-.5),minf(t,1.-t)*wide,_hash(c,key+60.))

# How far the rock stands out from the smooth face at s metres along it. Pillars run through every bed, hard beds stand
# proud of soft ones, each bed is parted into blocks by joints of its own, and each block into smaller ones, all flat
# faces turned a little from one another. Some blocks have fallen out.
func _proud(s:float,side:float,row:Vector3,bed_:PackedFloat32Array)->float:
	var i:=row.y
	var pillar:=_joints(s+bed_[0],21.,side*7.+900.,0.)
	var out:=2.6+1.3*pillar.x+1.5*pillar.y
	if pillar.w>.4: out-=1.6*(1.-smoothstep(0.,2.2,pillar.z))
	out+=bed_[1]*(1.+.8*_noise.get_noise_2d(s*4.,i*40.))
	var course:=i*3.+side
	var block:=_joints(s,bed_[2],course,bed_[3])
	out+=.8*block.x+.9*block.y+(row.z-.5)*(block.w-.5)*1.6
	if block.w>.45: out-=.9*(1.-smoothstep(0.,1.1,block.z))
	if block.w>.86: out-=1.6
	course=i*3.+floorf(row.z*2.99)+400.+side
	block=_joints(s,bed_[4],course,0.)
	return clampf(out+.45*block.x+.5*block.y,.4,6.)

# What _proud needs of a row that is the same all along it.
func _bed_row(side:float,row:Vector3)->PackedFloat32Array:
	var course:=row.y*3.+side
	return PackedFloat32Array([4.*_noise.get_noise_2d(row.x*9.,side*300.),1.7*(_hash(row.y,1.)-.5),6.+8.*_hash(course,3.),
		(row.z-.5)*(_hash(course,5.)-.5)*.5,3.+3.5*_hash(row.y*3.+floorf(row.z*2.99)+400.+side,3.)])

# The rock face of one stretch of road cut: columns every 1.28 m along it, rows laid on the beds. Each point is where
# its bed meets the ground, pushed out towards the road by _proud; where the ground is too gentle for rock it sinks out of sight.
func _face(index:int):
	var plan:Array=_faces[index-_chunks.size()]
	var s0:float=plan[0]
	var side:float=plan[1]
	var near:float=plan[2]
	var span:float=plan[3]
	var big:float=plan[4]
	var across:bool=plan[5]
	var step:=1.28*big
	const REACH_OUT:=26
	const SIDE:=4 # columns shared with each neighbour, so both work out the same seam
	const COLS:=int(FACE/1.28)+1+SIDE*2
	var cols:=COLS
	var from:=PackedVector3Array() # each column's foot and the way into the rock
	var into:=PackedVector3Array()
	var frame:=PackedInt32Array()
	var beds:=[]
	var tops:=[]
	var low:=1e9
	var high:=-1e9
	for c in cols:
		var s:=s0+(c-SIDE)*step
		var fi:=(TUNNEL[0] if across else s)*.25+_start
		var j:=int(fi)
		var o:=_o[j].lerp(_o[j+1],fi-j)
		var fw:=_fw[j].lerp(_fw[j+1],fi-j)
		var right:=Vector3(-fw.z,0.,fw.x)*side
		from.append(o+right*s-fw*84. if across else o+right*near)
		into.append(fw if across else right)
		frame.append(j)
		var b:=PackedFloat32Array()
		var h:=PackedFloat32Array()
		beds.append(b)
		tops.append(h)
		if c%2: continue
		b.resize(REACH_OUT)
		h.resize(REACH_OUT)
		for k in REACH_OUT:
			var p:=from[c]+into[c]*(k*span)
			h[k]=height(p.x,p.z) if across else height_at(p.x,p.z,fi,side*(near+k*span))
			b[k]=h[k]+dip(p.x,p.z)
			low=minf(low,b[k])
			high=maxf(high,b[k])
	# The ground is smooth between two columns: every other one is their mean.
	for c in range(1,cols-1,2):
		var b0:PackedFloat32Array=beds[c-1]
		var b1:PackedFloat32Array=beds[c+1]
		var h0:PackedFloat32Array=tops[c-1]
		var h1:PackedFloat32Array=tops[c+1]
		var b:=PackedFloat32Array()
		var h:=PackedFloat32Array()
		b.resize(REACH_OUT)
		h.resize(REACH_OUT)
		for k in REACH_OUT:
			b[k]=(b0[k]+b1[k])*.5
			h[k]=(h0[k]+h1[k])*.5
		beds[c]=b
		tops[c]=h
	var first:=0
	while first<_rows.size()-1 and _rows[first+1].x<low: first+=1
	var last:=first
	while last<_rows.size()-1 and _rows[last].x<high: last+=1
	# Coarser faces take every other row, counted from the same one in every piece so that seams meet.
	var skip:=1 if big<2. else 2
	first-=first%(9*skip)
	var rows:=(last-first)/skip+1
	var along_beds:Array[PackedFloat32Array]=[]
	for n in rows: along_beds.append(_bed_row(side,_rows[first+n*skip]))
	var pos:=PackedVector3Array()
	var show:=PackedFloat32Array()
	var proud:=PackedFloat32Array()
	var away:=PackedFloat32Array()
	var steep:=PackedFloat32Array()
	var toes:=PackedInt32Array()
	pos.resize(cols*rows)
	show.resize(cols*rows)
	proud.resize(cols*rows)
	away.resize(cols*rows)
	steep.resize(cols*rows)
	for c in cols:
		var b:PackedFloat32Array=beds[c]
		var h:PackedFloat32Array=tops[c]
		var toe:=0
		while toe<REACH_OUT-4 and h[toe+1]-h[toe]<span*1.1: toe+=1
		toes.append(toe)
		var k:=0
		for n in rows:
			var x:=_rows[first+n*skip].x
			while k<REACH_OUT-3 and b[k+1]<x: k+=1
			var f:=clampf((x-b[k])/maxf(b[k+1]-b[k],.01),0.,1.)
			away[n*cols+c]=k+f
			if toe<REACH_OUT-4 and x<b[REACH_OUT-1]: steep[n*cols+c]=1. if k<toe else smoothstep(.95,1.35,minf(h[k+1]-h[k],h[k+2]-h[k+1])/span)
	# A lone steep column is no cliff: rock shows where its neighbours stand up too.
	var stand_:=PackedFloat32Array()
	stand_.resize(cols*rows)
	for n in rows:
		var run:=0.
		for c in range(-3,cols):
			run+=steep[n*cols+mini(c+3,cols-1)]
			if c>3: run-=steep[n*cols+c-4]
			if c>=0: stand_[n*cols+c]=run/7.
	var scatter:={}
	var rng:=RandomNumberGenerator.new()
	rng.seed=hash([s0,side,track.course_seed])
	for c in cols:
		var s:=s0+(c-SIDE)*step+(5000. if across else 0.)
		var ends:=smoothstep(5211.,5190.,s) if across else _ends(plan[6],s,side)
		var o:=from[c]
		var right:=into[c]
		var b:PackedFloat32Array=beds[c]
		var h:PackedFloat32Array=tops[c]
		var toe:=toes[c]
		for n in rows:
			var row:=_rows[first+n*skip]
			var at:=n*cols+c
			var seen:=smoothstep(.45,.95,stand_[at])*ends
			var k:=int(away[at])
			var y:=lerpf(h[k],h[k+1],away[at]-k)
			# The face starts close to the ground at its toe and gathers relief as it climbs. Below the toe it goes straight down.
			var out:=0.
			if seen>0.: out=lerpf(.3,_proud(s/big,side,row,along_beds[n]),.3+.7*smoothstep(-.5,5.,y-h[toe]))*big
			var ad:=maxf(away[at],toe+.2)*span
			proud[at]=out
			show[at]=seen
			pos[at]=o+right*(ad-lerpf(-5.*big,out,seen))
			pos[at].y=y-1.5*big*(1.-seen) if k>=toe else row.x-(b[toe]-h[toe])
			if c<SIDE or c>=cols-SIDE-1 or seen<.6 or k<=toe: continue
			# Turf, shrubs and stunted trees hold on where a bed steps back.
			if n>0 and row.z<.05 and proud[at-cols]-out>.7*big and rng.randf()<.2:
				var place_:=pos[at]-right*rng.randf_range(.1,.7)
				var tree:=rng.randf()<.22 and proud[at-cols]-out>1.2*big # only a wide ledge carries one
				var id:String="Bush_A" if rng.randf()<.5 else "Bush_B"
				if tree: id="Hemlock_A"
				var sc:=rng.randf_range(.16,.34)*sqrt(big) if tree else rng.randf_range(.5,1.1)
				_drop(scatter,id,"under" if tree else "small",Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*sc),place_-Vector3(0,.5 if tree else .15,0)))
		if c<SIDE or c>=cols-SIDE-1: continue
		# Fallen blocks at the foot of the face, big ones rolled furthest.
		if toe>=REACH_OUT-4: continue
		for n in 2:
			if rng.randf()>.27: continue
			var huge:=pow(rng.randf(),4.)
			var ad:=(toe+.5)*span-rng.randf()*lerpf(4.,12.,huge)
			var sc:=lerpf(.4,2.6,huge)*big
			var p:=o+right*ad+right.cross(Vector3.UP)*rng.randf_range(-1.,1.)
			if absf(locate(p.x,p.z).y)<17.+sc*1.6: continue
			var v:=clampf(ad/span,0.,REACH_OUT-2.)
			p.y=lerpf(h[int(v)],h[int(v)+1],v-int(v))-sc*.25
			_drop(scatter,"Block_A_Red" if _biome[3][frame[c]]>.5 else "Block_A","rock",Transform3D(Basis(Vector3(rng.randf()-.5,1.,rng.randf()-.5).normalized(),rng.randf()*TAU).scaled(Vector3.ONE*sc),p))
	var verts:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var colors:=PackedColorArray()
	var uvs:=PackedVector2Array()
	var recess:=PackedVector2Array()
	var indices:=PackedInt32Array()
	var wide:=cols-SIDE*2
	# Seen from the road the columns run right to left on the right-hand side, and the other way round on the portal.
	var hand:=-side if across else side
	for n in rows:
		for c in range(SIDE,cols-SIDE):
			var at:=n*cols+c
			var up:=mini(n+1,rows-1)*cols
			var down:=maxi(n-1,0)*cols
			var nrm:=(pos[up+c]-pos[down+c]).cross(pos[at+1]-pos[at-1])*hand
			verts.append(pos[at])
			normals.append(nrm.normalized() if nrm.length_squared()>1e-6 else Vector3.UP)
			var j:=frame[c]
			var trees:=1.-smoothstep(385.,450.,pos[at].y)
			colors.append(Color(clampf(_biome[0][j]+_biome[4][j]*trees*.4,0.,1.),clampf(_biome[2][j]+_biome[4][j]*trees*.4,0.,1.),0.,_biome[5][j]))
			uvs.append(Vector2(_biome[3][j],0.))
			var around:=(proud[at-1]+proud[at+1]+proud[mini(n+3,rows-1)*cols+c]*1.4+proud[maxi(n-3,0)*cols+c]*.6+proud[up+c])*.2
			recess.append(Vector2(clampf((around-proud[at])*.42/big,0.,1.)*show[at],1.))
	for n in rows-1:
		for c in wide-1:
			var at:=n*cols+c+SIDE
			if show[at]+show[at+1]+show[at+cols]+show[at+cols+1]<.05: continue
			var a:=n*wide+c
			if hand>0.: indices.append_array(PackedInt32Array([a,a+1,a+wide,a+1,a+wide+1,a+wide]))
			else: indices.append_array(PackedInt32Array([a,a+wide,a+1,a+1,a+wide,a+wide+1]))
	_results[index]={"verts":verts,"normals":normals,"colors":colors,"uvs":uvs,"uv2s":recess,"indices":indices,"scatter":scatter}

# How far the ground is drawn back behind the rock faces: x away from the road, y along it.
func _behind(s:float,d:float)->Vector2:
	if s<7480. or s>11010.: return Vector2.ZERO
	var ad:=absf(d)
	if s>float(TUNNEL[0])-90. and s<float(TUNNEL[0])+20.: return Vector2(0.,4.*smoothstep(19.,27.,ad)*smoothstep(211.,190.,ad)*smoothstep(float(TUNNEL[0])-90.,float(TUNNEL[0])-76.,s)*smoothstep(float(TUNNEL[0])+20.,float(TUNNEL[0]),s))
	for span:Array in FACES:
		var from:float=span[0]
		var to:float=span[1]
		var near:float=span[2]
		var big:float=span[4]
		if s<from or s>to or ad<near: continue
		var end:=near+25.*float(span[3])
		return Vector2(3.6*big*_ends(span,s,d)*smoothstep(near,near+8.,ad)*smoothstep(end,end-15.,ad),0.)
	return Vector2.ZERO

# 0 where a run of rock faces ends or breaks off for the falls, 1 from 20 m in.
func _ends(span:Array,s:float,d:float)->float:
	var gap:=maxf(7616.-s,s-7808.) if d>0. else 20.
	return smoothstep(0.,20.,minf(gap,minf(s-float(span[0]),float(span[1])-s)))

func _drop(out:Dictionary,id:String,tag:String,t:Transform3D):
	var grid:=48. if tag!="rock" else CELL
	var key:=id+"|"+tag+"|"+str(floori(t.origin.x/grid))+"|"+str(floori(t.origin.z/grid))
	if not out.has(key): out[key]=[]
	var batch:Array=out[key]
	batch.append(t)

func _scatter(c:Array,m:int,step:int,x0:float,z0:float,hs:PackedFloat32Array,fis:PackedFloat32Array,ds:PackedFloat32Array,level:float,out:Dictionary)->int:
	var rejected:=0
	var rng:=RandomNumberGenerator.new()
	rng.seed=hash([c[0],c[1],track.course_seed])
	var centre:=int(fis[(m*m)>>1])
	var wide:=int(170./4.)
	var cx:float=c[0]
	var cz:float=c[1]
	var reach:float=c[3]
	for rule:Array in _rules:
		var nearest:float=rule[2]
		var furthest:float=rule[3]
		if reach>furthest+140. or reach<nearest-140.: continue
		var small:float=rule[5]
		var large:float=rule[6]
		var weights:=PackedFloat64Array(rule[4])
		var any:=0.
		for b in 6:
			if weights[b]>0.: any+=_biome[b][clampi(centre-wide,0,_n-1)]+_biome[b][centre]+_biome[b][clampi(centre+wide,0,_n-1)]
		if any<=0.: continue
		var kind:String=rule[7]
		var names:Array=rule[0]
		var spacing:float=rule[1]
		var cell:float=RANGE[kind][2]
		var count:=int(CELL/spacing)
		var tree:=kind in ["tree","under","copse","shoretree","far","copsefar","dwarf"]
		for gz in count:
			for gx in count:
				var px:float=cx*CELL+(gx+rng.randf())*spacing
				var pz:float=cz*CELL+(gz+rng.randf())*spacing
				var roll:=rng.randf()
				var u:=(px-x0)/step
				var v:=(pz-z0)/step
				var ix:=int(u)
				var iz:=int(v)
				var k:=iz*m+ix
				var ad:=absf(ds[k])
				if ad>furthest or ad<nearest: continue
				var j:=int(fis[k])
				var p:=0.
				for b in 6: p+=weights[b]*_biome[b][j]
				if tree:
					p*=1.-.35*smoothstep(120.,330.,ad)
					# Groves and glades: the big trees stand in groups and the understorey takes the light between.
					var grove:=smoothstep(-.32,.22,_patch.get_noise_2d(px*2.1,pz*2.1))
					if kind=="tree" or kind=="far": p*=.3+1.*grove
					elif kind=="under": p*=1.25-.8*grove
					elif kind=="dwarf": p*=smoothstep(.02,.4,_patch.get_noise_2d(px*1.6,pz*1.6))
				elif kind=="grass": p*=1.-smoothstep(28.,44.,ad)
				# The sward thins with distance; past it the terrain's meadow colour carries the lawn.
				elif kind=="patch": p*=1.-.7*smoothstep(34.,78.,ad)
				elif kind=="drift" and _patch.get_noise_2d(px*2.3,pz*2.3)<.18: continue
				if roll>p: continue
				var fu:=u-ix
				var fv:=v-iz
				var h:=lerpf(lerpf(hs[k],hs[k+1],fu),lerpf(hs[k+m],hs[k+m+1],fu),fv)
				var slope:=Vector2(hs[k+1]-hs[k],hs[k+m]-hs[k])/step
				var steep:=slope.length()
				var depth:=level-h
				var id:String=names[rng.randi()%names.size()]
				# Forests hold many small trees and few great ones.
				var sc:=lerpf(small,large,pow(rng.randf(),1.5) if tree else rng.randf())
				var tall:float=_height[id]
				var y:=h
				if kind=="reed":
					if depth<-.25 or depth>.8: continue
				elif kind=="lily":
					if depth<.3 or depth>2.6 or _patch.get_noise_2d(px*4.,pz*4.)<.05: continue
					y=level+.02
				elif kind=="shoretree":
					if depth>-.2 or depth<-4.5 or steep>.5: continue
				elif depth>-.15: continue
				elif kind=="rock" and steep>.8: continue
				if tree or kind=="small":
					var open:=false
					# Clearing round each herd plus a sight-line wedge back to the road.
					for hi in _herd_xz.size():
						var q:=Geometry2D.get_closest_point_to_segment(Vector2(px,pz),_herd_road[hi],_herd_xz[hi])
						var w:=lerpf(30.,40.,_herd_road[hi].distance_to(q)/maxf(_herd_road[hi].distance_to(_herd_xz[hi]),1.))
						if q.distance_squared_to(Vector2(px,pz))<w*w: open=true
					if open: continue
				if tree:
					if steep>.65: continue
					if kind=="dwarf":
						if h<395. or rng.randf()<smoothstep(480.,640.,h): continue
					elif _biome[4][j]>.5 and rng.randf()<smoothstep(390.,455.,h): continue
					if kind.begins_with("copse") and _patch.get_noise_2d(px,pz)<.12: continue
				# No meadow on bare rock or above the snowline.
				if kind in ["small","grass","flower","patch","drift"] and (h>rng.randf_range(400.,440.) or steep>(1.1 if kind=="small" else .75)): continue
				if kind=="flower" and _patch.get_noise_2d(px*3.,pz*3.)<.1: continue
				# Nothing reaches into the driving corridor. Low growth may sit under the deck.
				if y+tall*sc>_deck[j]-2.5 and ad<13.+_reach(id,sc,_deck[j]+6.-y):
					rejected+=1
					continue
				var orientation:=Basis(Vector3.UP,rng.randf()*TAU)
				if kind=="rock":
					orientation=Basis(Vector3(rng.randf()-.5,1.,rng.randf()-.5).normalized(),rng.randf()*TAU)
					y-=tall*sc*.18
				elif kind=="patch" or kind=="drift":
					# Blades stay upright while the turf they stand in follows the slope.
					orientation=Basis(Vector3(1.,slope.x,0.),Vector3.UP,Vector3(0.,slope.y,1.))*orientation
				elif tree: y-=.4
				elif id.begins_with("Log"):
					# Lie along the ground, not propped on it: tilt to the slope and sink a third.
					orientation=Basis(Quaternion(Vector3.UP,Vector3(-slope.x,1.,-slope.y).normalized()))*orientation
					y-=tall*sc*.35
				var tag:=kind
				var grid:=cell
				if kind in ["tree","under","copse","shoretree","dwarf"]:
					if kind=="dwarf": tag="under"
					if ad<HERO_BAND: grid=48.
					else:
						tag="card"
						grid=96.
				var key:=id+"|"+tag+"|"+str(floori(px/grid))+"|"+str(floori(pz/grid))
				if not out.has(key): out[key]=[]
				var batch:Array=out[key]
				batch.append(Transform3D(orientation.scaled(Vector3.ONE*sc),Vector3(px,y,pz)))

	return rejected

# ---- assembly ---------------------------------------------------------------
func _node(id:String,items:Array,range_end:float,shadow:bool,range_begin:=0.)->MultiMeshInstance3D:
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=mesh(id)
	mm.instance_count=items.size()
	var fix=_fix.get(id)
	for i in items.size(): mm.set_instance_transform(i,items[i] if fix==null else Transform3D(items[i].basis*fix,items[i].origin))
	var node=MultiMeshInstance3D.new()
	node.multimesh=mm
	node.gi_mode=GeometryInstance3D.GI_MODE_STATIC if shadow else GeometryInstance3D.GI_MODE_DISABLED
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_begin=range_begin
	node.visibility_range_end=range_end
	if RenderingServer.get_current_rendering_method()=="forward_plus":
		node.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		node.visibility_range_end_margin=minf(24.,range_end*.2)
		node.visibility_range_begin_margin=FADE if range_begin>0. else 0.
	add_child(node)
	return node

# Engine culling uses the batch centre. Pad that bound so each crown has
# finished its own fade before the entire MultiMesh leaves the render list.
func _tree_batch(id:String,items:Array,enter:float,leave:float)->MultiMeshInstance3D:
	var node:=_node(id,items,leave,false)
	# The per-tree shader already handles the transition. Keep opaque trees
	# on the depth-tested path instead of fading the entire MultiMesh too.
	node.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	var radius:=node.multimesh.get_aabb().size.length()*.5
	node.visibility_range_begin=maxf(0.,enter-TREE_BLEND-radius)
	node.visibility_range_end=leave+radius
	node.visibility_range_begin_margin=0.
	node.visibility_range_end_margin=0.
	node.set_instance_shader_parameter("tree_ranges",Vector4(enter-TREE_BLEND,enter,leave-TREE_BLEND,leave))
	return node

func _assemble():
	var ground=ShaderMaterial.new()
	ground.shader=load("res://terrain.gdshader")
	for id in ["forest_floor","meadow","cliff","gravel","mud","snow"]:
		var short="rock" if id=="cliff" else id.get_slice("_",0)
		ground.set_shader_parameter(short+"_a",_texture(id,"albedo"))
		ground.set_shader_parameter(short+"_n",_texture(id,"normal"))
	ground.set_shader_parameter("macro",_macro())
	var relief=NoiseTexture2D.new()
	relief.seamless=true
	relief.as_normal_map=true
	relief.bump_strength=9.
	relief.generate_mipmaps=true
	relief.noise=FastNoiseLite.new()
	relief.noise.seed=7
	relief.noise.frequency=.016
	relief.noise.fractal_octaves=4
	ground.set_shader_parameter("macro_n",relief)
	mats.terrain=ground
	_backdrop(ground)
	var ripples=NoiseTexture2D.new()
	ripples.seamless=true
	ripples.as_normal_map=true
	ripples.bump_strength=6.
	ripples.generate_mipmaps=true
	ripples.noise=FastNoiseLite.new()
	ripples.noise.frequency=.03
	ripples.noise.fractal_octaves=4
	for w in WATER.size():
		var water=ShaderMaterial.new()
		water.shader=load("res://water.gdshader")
		water.set_shader_parameter("ripples",ripples)
		water.set_shader_parameter("flow",[Vector2(.012,.008),Vector2(.09,.16),Vector2(.2,.03)][w])
		water.set_shader_parameter("chop",[.05,.3,.45][w])
		mats["water%d"%w]=water
	var instances=0
	for i in _results.size():
		var r=_results[i]
		var step:int=_chunks[i][2] if i<_chunks.size() else 0 # 0: a rock face
		corridor_rejects+=r.get("rejects",0)
		var arrays=[]
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=r.verts
		arrays[Mesh.ARRAY_NORMAL]=r.normals
		arrays[Mesh.ARRAY_COLOR]=r.colors
		arrays[Mesh.ARRAY_TEX_UV]=r.uvs
		arrays[Mesh.ARRAY_INDEX]=r.indices
		if step==0:
			if r.indices.is_empty(): continue
			arrays[Mesh.ARRAY_TEX_UV2]=r.uv2s
		var land=MeshInstance3D.new()
		land.mesh=ArrayMesh.new()
		land.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		land.material_override=ground
		land.gi_mode=GeometryInstance3D.GI_MODE_STATIC
		land.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if step<=8 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(land)
		if r.has("water"):
			var sheet=[]
			sheet.resize(Mesh.ARRAY_MAX)
			sheet[Mesh.ARRAY_VERTEX]=r.water[0]
			sheet[Mesh.ARRAY_COLOR]=r.water[1]
			sheet[Mesh.ARRAY_INDEX]=r.water[2]
			var up=PackedVector3Array()
			up.resize(r.water[0].size())
			up.fill(Vector3.UP)
			sheet[Mesh.ARRAY_NORMAL]=up
			var pool=MeshInstance3D.new()
			pool.mesh=ArrayMesh.new()
			pool.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,sheet)
			var which=0
			for w in WATER.size():
				if is_equal_approx(WATER[w][2],r.water[0][0].y): which=w
			pool.material_override=mats["water%d"%which]
			pool.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pool.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
			add_child(pool)
		# Far crowns use per-root shader distances, so equivalent cards
		# can share one draw per terrain chunk instead of per 48 m cell.
		var crowns := {}
		for key in r.scatter:
			var id:String=key.get_slice("|",0)
			var kind:String=key.get_slice("|",1)
			var items:Array=r.scatter[key]
			instances+=items.size()
			if kind in ["tree","under","copse","shoretree","card"]:
				var start:=0.
				if kind!="card":
					start=NEAR_UNDER if kind=="under" else NEAR_TREES
					_tree_batch(id,items,0.,start).lod_bias=3.
				var group := id+"|"+str(start)
				if not crowns.has(group): crowns[group]=[]
				crowns[group].append_array(items)
			elif kind=="rock":
				# Each stone comes and goes on its own; fading a whole cell left half-clear boulders in view.
				_tree_batch(id,items,0.,760. if id.begins_with("Boulder") else (260. if id.begins_with("Block_A") else 430.)).cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			else:
				var batch:=_node(id,items,RANGE[kind][0],RANGE[kind][1])
				if kind in ["grass","flower","patch","drift","small"]:
					batch.layers=16 # Omit ground clutter from cubemap captures.
		for group in crowns:
			var cards:=_tree_batch(group.get_slice("|",0)+"_far",crowns[group],float(group.get_slice("|",1)),1600.)
			cards.extra_cull_margin=12. # the quad turns in the shader
			_shade(cards)
	_results.clear()
	for key in _placed:
		var id:String=key.get_slice("|",0)
		if id in ["Deer_A","Deer_B","Bison_A","Crane_A"]: _wild[id]=_wild.get(id,0)+_placed[key].size()
		var config=KIT_RANGE.get(id,[2600.,true])
		var node=_node(id,_placed[key],config[0],config[1])
		# Technology fades out well before the far plane instead of being cut by it.
		if config.size()>2: node.visibility_range_end_margin=config[2]
		instances+=_placed[key].size()
	_placed.clear()
	print("Preserve wildlife ",_wild)
	print("Preserve chunks ",_chunks.size()," instances ",instances," corridor rejects ",corridor_rejects)

func _shade(cards:MultiMeshInstance3D):
	var shade=MultiMeshInstance3D.new()
	shade.multimesh=cards.multimesh
	shade.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	shade.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
	shade.extra_cull_margin=12.
	shade.visibility_range_end=170.+cards.multimesh.get_aabb().size.length()*.25
	shade.visibility_range_end_margin=40.
	shade.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	add_child(shade)

func place(id:String,t:Transform3D):
	var key=id+"|"+str(floori(t.origin.x/CELL))+"|"+str(floori(t.origin.z/CELL))
	if not _placed.has(key): _placed[key]=[]
	_placed[key].append(t)

# Road frame without pitch or bank, for things that stand plumb.
func upright(s:float,offset:=Vector3.ZERO)->Transform3D:
	var f:Transform3D=track.frame(s)
	var forward=(-f.basis.z*Vector3(1,0,1)).normalized()
	return Transform3D(Basis.looking_at(forward),f.origin).translated_local(offset)

# Stand an object on the terrain beside the road. Refuses the driving corridor.
func stand(id:String,s:float,d:float,yaw:=0.,sc:=1.,lift:=0.)->bool:
	var t=upright(s,Vector3(d,0,0))
	var l=locate(t.origin.x,t.origin.z)
	var y=height_at(t.origin.x,t.origin.z,l.x,l.y)
	if not _radius.has(id): _measure(id)
	if y+lift+_height[id]*sc>_deck[int(l.x)]-2.5 and absf(l.y)<13.+_reach(id,sc,_deck[int(l.x)]+6.-y-lift):
		corridor_rejects+=1
		return false
	t.origin.y=maxf(y,_level[int(l.x)]-.4 if id.begins_with("Crane") else -1e9)+lift
	place(id,t.rotated_local(Vector3.UP,yaw).scaled_local(Vector3.ONE*sc))
	return true

# Where a stretch of roadside stands highest against the deck, so what is put
# there shows over the baffles. Returns s and signed d.
func perch(s0:int,s1:int,side:int,d0:float,d1:float)->Vector2:
	var best=Vector2(s0,side*d0)
	var top=-1e9
	for s in range(s0,s1,20):
		for k in 5:
			var d=side*lerpf(d0,d1,k/4.)
			var p=upright(s,Vector3(d,0,0)).origin
			var v=height(p.x,p.z)-track.frame(s).origin.y-absf(d)*.05
			if v>top:
				top=v
				best=Vector2(s,d)
	return best

# Stretches with no room for a canopy tower: the overpass, the falls, the tunnel, the climb and the gorge.
func no_canopy(s:float)->bool:
	return absf(s-ECO)<140. or (s>7560. and s<7860.) or (s>8560. and s<8800.) or (s>TUNNEL[0]-130. and s<TUNNEL[1]+60.) or (s>10300. and s<10600.) or (s>10980. and s<11620.)

func in_gap(s)->bool:
	return track.airborne(s)

func road():
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var baffle=mesh("Baffle").get_aabb()
	var edge=0. if absf(baffle.get_center().x)>5. else 11.4
	var shaft=mesh("PylonShaft").get_aabb()
	for s in range(-200,13520,4):
		if in_gap(s): continue
		var a=track.frame(s)
		var b=track.frame(s+4)
		for j in [0,2,1,2,3,1]:
			var t=a if j<2 else b
			var x=-11.4 if j%2==0 else 11.4
			st.set_uv(Vector2(x,s if j<2 else s+4))
			st.set_normal(t.basis.y)
			st.add_vertex(t*Vector3(x,0,0))
		var mid=track.frame(s+2)
		place("Subdeck",mid.translated_local(Vector3(0,-.06,0)))
		place("Baffle",mid.translated_local(Vector3(edge,0,0)))
		place("Baffle",mid.translated_local(Vector3(-edge,0,0)).rotated_local(Vector3.UP,PI))
		var in_tunnel=s>=TUNNEL[0]-8 and s<=TUNNEL[1]+8
		if s%48==0 and not in_tunnel and track.climb(s)<.01 and (s<track.GAP_START-24 or s>track.GAP_END+24):
			var top=upright(s)
			place("PylonCap",top)
			var foot=height(top.origin.x,top.origin.z)
			var length=top.origin.y-8.-foot
			if length>.5:
				var sy=(length+1.)/shaft.size.y
				place("PylonShaft",Transform3D(top.basis.scaled(Vector3(1,sy,1)),Vector3(top.origin.x,foot-shaft.position.y*sy,top.origin.z)))
				place("PylonFoot",Transform3D(top.basis,Vector3(top.origin.x,foot,top.origin.z)))
		if s%240==120 and not in_tunnel and not in_gap(s):
			var side=1 if (int(s/240.))%2==0 else -1
			place("SensorMast",mid.translated_local(Vector3(side*11.75,0,0)).rotated_local(Vector3.UP,0. if side>0 else PI))
	st.generate_tangents()
	var n=MeshInstance3D.new()
	n.mesh=st.commit()
	n.layers=4
	road_material=ShaderMaterial.new()
	# Same surface as the city without the electro-adhesion rails at 7.5 km, in neutral grey stone rather than wet blue tar.
	var shader=Shader.new()
	shader.code=load("res://road.gdshader").code.replace("edge_aa(7490.,s)*edge_aa(s,8460.)","0.")\
		.replace("vec3(.053,.064,.092)","vec3(.067,.067,.068)").replace("oil*vec3(.021,.006,.038)","oil*vec3(.008,.008,.009)")\
		.replace("base_rough-=.19*seal","base_rough-=.06*seal").replace("SPECULAR+=.14*seal","SPECULAR+=.04*seal")
	road_material.shader=shader
	road_material.set_shader_parameter("guide_light", Vector3(.16,.84,.46))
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

# Superellipse section shared with TunnelRib (clear 26 x 13 m), dropped to the girder.
func _arch(angle:float,r:float)->Vector3:
	return Vector3(r*signf(cos(angle))*sqrt(absf(cos(angle))),-3.5+(r+3.5)*sqrt(absf(sin(angle))),0)

func tunnel():
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lamps=SurfaceTool.new()
	lamps.begin(Mesh.PRIMITIVE_TRIANGLES)
	# The portal vaults reach 34 m in: lining, lamps and ribs stop at their back walls, or the bend pushes them through.
	for s in range(int(TUNNEL[0])+32,int(TUNNEL[1])-32,4):
		var a=track.frame(s)
		var b=track.frame(s+4)
		for i in 12:
			var quad=[]
			for corner in [[a,i],[a,i+1],[b,i],[b,i+1]]:
				var angle=PI*corner[1]/12.
				quad.append([corner[0]*_arch(angle,13.75),corner[0].basis*Vector3(-cos(angle),-sin(angle),0)])
			for k in [0,2,1,1,2,3]:
				st.set_normal(quad[k][1])
				st.add_vertex(quad[k][0])
		# Two continuous light lines high on the lining.
		for angle in [.32*PI,.68*PI]:
			var across=Vector3(-sin(angle),cos(angle),0)*.3
			var centre=_arch(angle,13.6)
			for k in [[a,-1],[b,-1],[a,1],[a,1],[b,-1],[b,1]]: lamps.add_vertex(k[0]*(centre+across*k[1]))
	var glow=MeshInstance3D.new()
	glow.mesh=lamps.commit()
	glow.material_override=StandardMaterial3D.new()
	glow.material_override.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.material_override.albedo_color=Color(2.1,1.8,1.4)
	glow.material_override.cull_mode=BaseMaterial3D.CULL_DISABLED
	glow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(glow)
	var tube=MeshInstance3D.new()
	tube.mesh=st.commit()
	var lining=StandardMaterial3D.new()
	# Bare rock between the ribs.
	lining.albedo_color=Color("8a8378")
	lining.albedo_texture=_texture("cliff","albedo")
	lining.normal_enabled=true
	lining.normal_texture=_texture("cliff","normal")
	lining.normal_scale=1.6
	lining.uv1_triplanar=true
	lining.uv1_scale=Vector3.ONE*.07
	lining.roughness=.9
	lining.cull_mode=BaseMaterial3D.CULL_DISABLED
	tube.material_override=lining
	tube.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	add_child(tube)
	for s in range(int(TUNNEL[0])+6,int(TUNNEL[1]),12):
		if s>TUNNEL[0]+36. and s<TUNNEL[1]-36.: place("TunnelRib",track.frame(s))
		if s%48==6:
			var lamp=OmniLight3D.new()
			lamp.position=track.frame(s)*Vector3(0,9.5,0)
			lamp.omni_range=44
			lamp.omni_attenuation=.5
			lamp.light_energy=5.
			lamp.light_color=Color("fff1d6")
			lamp.distance_fade_enabled=true
			lamp.distance_fade_begin=260
			lamp.distance_fade_length=60
			add_child(lamp)
	# Blasted spoil in the cuttings either side of each portal.
	var rng=RandomNumberGenerator.new()
	rng.seed=9600
	for s in [TUNNEL[0]-112.,TUNNEL[0]-90.,TUNNEL[0]-68.,TUNNEL[0]-48.,TUNNEL[1]+48.,TUNNEL[1]+68.,TUNNEL[1]+90.,TUNNEL[1]+112.]:
		for i in 26:
			var d:float=(17.+absf(rng.randfn(0.,7.)))*(1. if i%2 else -1.)
			stand("Block_A",s+rng.randf_range(-12.,12.),d,rng.randf()*TAU,rng.randf_range(.5,1.3)+(1.2 if i%9==0 else 0.),-.1)
	place("SeedVault",track.frame(TUNNEL[0]))
	place("SeedVault",track.frame(TUNNEL[1]).rotated_local(Vector3.UP,PI))

# Falling water draped just clear of the rock between two points: two sheets,
# the outer one narrower and faster, and spray thrown up from the foot.
# Relief on the gorge's far wall: rock ledges at strata levels, some jutting as overhangs, with
# shrubs on the wider shelves. Found by walking each lateral line down the face.
func gorge_ledges():
	var rng=RandomNumberGenerator.new()
	rng.seed=4411
	for di in 60:
		var d:=-260.+di*8.7+rng.randf_range(-2.,2.)
		if absf(d)<46. or absf(d+112.)<20. or absf(d-92.)<16.: continue
		var prev:=-1e9
		for k in 90:
			var t:=upright(11360.+k,Vector3(d,0,0))
			var h:=height(t.origin.x,t.origin.z)
			for li in 6:
				var lv:float=[330.,346.,362.,378.,394.,408.][li]+sin(d*.021+li*1.7)*7.+sin(d*.07+li)*2.5
				if prev<lv and h>=lv and rng.randf()<.85:
					# Ledge: a scanned boulder flattened into a shelf, bedded into the face.
					var wide:=rng.randf_range(9.,20.)
					var out:=rng.randf_range(2.,4.5)
					var b:=t.basis.rotated(Vector3.UP,rng.randf_range(0.,TAU))
					var o:=t.origin+Vector3(0,lv-t.origin.y,0)+t.basis.z*out*.2
					var boulder:="Boulder_A" if rng.randf()<.5 else "Boulder_B"
					place(boulder,Transform3D(b.scaled(Vector3(wide/6.,rng.randf_range(.35,.7),out*2./6.)),o))
					if out>2.8 and lv<440.:
						for q in rng.randi_range(1,3):
							var at_:=o+t.basis.x*rng.randf_range(-wide*.35,wide*.35)+Vector3(0,1.2,0)
							if rng.randf()<.35: place("Pine_B",Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(.25,.45)),at_))
							else: place("Bush_A" if rng.randf()<.5 else "Bush_B",Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(.8,1.4)),at_))
			prev=h
	# Scree fans at the foot of the wall.
	for k in 140:
		var d:=rng.randf_range(-250.,250.)
		var t:=upright(rng.randf_range(11370.,11400.),Vector3(d,0,0))
		var y:=height(t.origin.x,t.origin.z)
		if y>358.: continue
		place(["Rock_A","Rock_B","Rock_C","Rock_D"][k%4],Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(.8,2.)),Vector3(t.origin.x,y,t.origin.z)))

func falls(top:Vector3,bottom:Vector3,width:float):
	var side=(bottom-top).cross(Vector3.UP).normalized()
	var away=((bottom-top)*Vector3(1,0,1)).normalized()
	if not mats.has("falls"):
		var streaks=NoiseTexture2D.new()
		streaks.seamless=true
		streaks.generate_mipmaps=true
		streaks.noise=FastNoiseLite.new()
		streaks.noise.frequency=.02
		for key in ["falls","spray"]:
			mats[key]=ShaderMaterial.new()
			mats[key].shader=load("res://falls.gdshader")
			mats[key].set_shader_parameter("streaks",streaks)
		mats.spray.set_shader_parameter("spray",true)
		mats.falls.set_shader_parameter("wild",1.)
		mats.falls.set_shader_parameter("water",load("res://surfaces/fall.png"))
	var rows=[]
	var run=0.
	for i in 33:
		var p=top.lerp(bottom,i/32.)
		p.y=clampf(height(p.x,p.z)+1.6,bottom.y,top.y)
		# Past the lip the water leaves the rock and falls clear of its ledges.
		p+=away*9.*smoothstep(top.y-2.,top.y-30.,p.y)
		if i: run+=p.distance_to(rows[-1][0])
		# It leaves a narrow notch, is pinched and shouldered aside by the rock, and fans out below.
		var wide=(.55+.55*i/32.)*(1.+.55*_noise.get_noise_2d(p.y*2.3,top.x))
		var shift=_noise.get_noise_2d(p.y*1.6,top.z)*width*.35*sin(i/32.*PI)
		rows.append([p,run,wide,shift])
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 32:
		for c in 6:
			for k in [[i,c],[i,c+1],[i+1,c],[i,c+1],[i+1,c+1],[i+1,c]]:
				var u=k[1]/3.-1.
				var row=rows[k[0]]
				st.set_uv(Vector2(u*width*.5+top.x,u))
				st.set_uv2(Vector2(row[1]/run,run))
				# The middle of the sheet bellies out from the wall.
				st.add_vertex(row[0]+side*(u*width*.5*row[2]+row[3])+away*cos(u*PI*.5)*width*.05)
	st.generate_normals()
	var sheet=MeshInstance3D.new()
	sheet.mesh=st.commit()
	sheet.material_override=mats.falls
	sheet.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sheet.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
	add_child(sheet)
	# Loose water thrown clear of the sheet: soft billboards dropped from the lip under gravity,
	# spreading and thinning as they fall.
	var drop_h=top.y-bottom.y
	var fall_t=sqrt(2.*maxf(drop_h,10.)/9.8)
	# Several strands of uneven width and density across the lip, not one uniform curtain.
	var srng=RandomNumberGenerator.new()
	srng.seed=int(width*97.+top.x)
	var gaps_:=0.
	var strands=[]
	while gaps_<.92:
		var sw:float=srng.randf_range(.12,.38)
		strands.append([gaps_+sw*.5,minf(sw,1.-gaps_),srng.randf_range(.5,1.5)])
		gaps_+=sw+srng.randf_range(.02,.1)
	for st_ in strands:
		var sw:float=st_[1]
		var dens:float=st_[2]
		var ox:float=(st_[0]-.5)*width
		var clumps=GPUParticles3D.new()
		clumps.amount=clampi(int(width*7.*sw*dens),20,260)
		clumps.lifetime=fall_t
		clumps.preprocess=fall_t
		clumps.randomness=.5
		clumps.fixed_fps=30
		var cm=ParticleProcessMaterial.new()
		cm.emission_shape=ParticleProcessMaterial.EMISSION_SHAPE_BOX
		cm.emission_box_extents=Vector3(width*.46*sw,.5,1.)
		cm.direction=Vector3(0,-.3,1)
		cm.spread=8.
		cm.initial_velocity_min=2.
		cm.initial_velocity_max=5.
		cm.gravity=Vector3(0,-9.8,0)
		cm.damping_min=0.
		cm.damping_max=.6
		cm.scale_min=clampf(width*sw*.18,2.,9.)
		cm.scale_max=clampf(width*sw*.4,3.5,18.)
		var spread=Curve.new()
		spread.max_value=2.
		spread.add_point(Vector2(0,.45))
		spread.add_point(Vector2(1,1.6))
		cm.scale_curve=CurveTexture.new()
		cm.scale_curve.curve=spread
		var life=Gradient.new()
		life.offsets=PackedFloat32Array([0.,.06,.8,1.])
		life.colors=PackedColorArray([Color(1,1,1,0),Color(1,1,1,1),Color(1,1,1,.9),Color(1,1,1,0)])
		cm.color_ramp=GradientTexture1D.new()
		cm.color_ramp.gradient=life
		clumps.process_material=cm
		clumps.draw_pass_1=QuadMesh.new()
		if not mats.has("clump"):
			mats.clump=mats.spray.duplicate()
			mats.clump.set_shader_parameter("dense",1.)
		clumps.material_override=mats.clump
		clumps.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var lip_at:Vector3=rows[1][0]+away*2.
		clumps.transform=Transform3D(Basis.looking_at(-away),lip_at).translated_local(Vector3(ox,0,0))
		clumps.visibility_aabb=AABB(Vector3(-width,-drop_h-20.,-40.),Vector3(width*2.,drop_h+40.,80.))
		clumps.visibility_range_end=2200.
		add_child(clumps)
	# Churning foam pool at the foot.
	var pool=MeshInstance3D.new()
	var pq=PlaneMesh.new()
	pq.size=Vector2(width*1.9,width*1.4)
	pool.mesh=pq
	if not mats.has("foam"):
		mats.foam=ShaderMaterial.new()
		mats.foam.shader=load("res://foam.gdshader")
	pool.material_override=mats.foam
	pool.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pool.transform=Transform3D(Basis.looking_at(-away),bottom+away*(width*.3)+Vector3(0,.4,0))
	add_child(pool)
	# Spray boils up where the water lands, drifts out and thins. Fog for close passes.
	var drop=top.y-bottom.y
	var puffs=GPUParticles3D.new()
	puffs.amount=clampi(int(width*2.),24,90)
	puffs.lifetime=5.
	puffs.preprocess=5.
	puffs.randomness=1.
	puffs.fixed_fps=30
	var pm=ParticleProcessMaterial.new()
	pm.emission_shape=ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents=Vector3(width*.5,1.5,3.)
	pm.direction=Vector3(0,1,.5)
	pm.spread=35.
	pm.initial_velocity_min=clampf(drop*.03,1.,5.)
	pm.initial_velocity_max=clampf(drop*.07,2.,11.)
	pm.gravity=Vector3(0,-.5,0)
	pm.damping_min=.3
	pm.damping_max=.8
	pm.scale_min=clampf(width*.28,5.,16.)
	pm.scale_max=clampf(width*.55,9.,30.)
	var grow=Curve.new()
	grow.add_point(Vector2(0,.35))
	grow.add_point(Vector2(1,1))
	pm.scale_curve=CurveTexture.new()
	pm.scale_curve.curve=grow
	var fade=Gradient.new()
	fade.offsets=PackedFloat32Array([0.,.15,1.])
	fade.colors=PackedColorArray([Color(1,1,1,0),Color(1,1,1,1),Color(1,1,1,0)])
	pm.color_ramp=GradientTexture1D.new()
	pm.color_ramp.gradient=fade
	puffs.process_material=pm
	puffs.draw_pass_1=QuadMesh.new()
	puffs.material_override=mats.spray
	puffs.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	puffs.transform=Transform3D(Basis.looking_at(-away),bottom+away*(9.+width*.04)+Vector3(0,2,0))
	puffs.visibility_aabb=AABB(Vector3(-width,-10,-40),Vector3(width*2.,drop*.7+40.,120))
	# A thin veil of mist hangs along the whole drop in front of the sheets.
	var veil=puffs.duplicate()
	veil.amount=clampi(int(width*.8),10,28)
	var vm:ParticleProcessMaterial=pm.duplicate()
	vm.emission_box_extents=Vector3(width*.45,drop*.4,2.)
	vm.direction=Vector3(0,.2,1)
	vm.initial_velocity_min=.3
	vm.initial_velocity_max=1.5
	vm.gravity=Vector3(0,-.2,0)
	veil.process_material=vm
	veil.transform=Transform3D(Basis.looking_at(-away),top.lerp(bottom,.55)+away*(10.+width*.05))
	veil.visibility_aabb=AABB(Vector3(-width,-drop,-30),Vector3(width*2.,drop*2.,60))
	add_child(veil)
	puffs.visibility_range_end=1500.
	add_child(puffs)
	# Churning white water: dense small fast puffs boiling up right at the plunge line.
	var boil=puffs.duplicate()
	boil.amount=clampi(int(width*2.5),30,110)
	boil.lifetime=1.8
	boil.preprocess=2.
	var bm:ParticleProcessMaterial=pm.duplicate()
	bm.emission_box_extents=Vector3(width*.48,.5,1.5)
	bm.spread=55.
	bm.initial_velocity_min=clampf(drop*.05,2.,6.)
	bm.initial_velocity_max=clampf(drop*.12,4.,14.)
	bm.gravity=Vector3(0,-4.,0)
	bm.scale_min=clampf(width*.12,2.5,7.)
	bm.scale_max=clampf(width*.25,4.,12.)
	boil.process_material=bm
	boil.transform=Transform3D(Basis.looking_at(-away),bottom+away*4.+Vector3(0,.5,0))
	boil.visibility_range_end=900.
	add_child(boil)
	mist(Transform3D(Basis.IDENTITY,bottom+Vector3(0,10,0)),Vector3(width*2.6,50,width*2.6),.03)

func structures():
	var rng=RandomNumberGenerator.new()
	rng.seed=track.course_seed+77
	var lettering:=SystemFont.new()
	lettering.font_names=PackedStringArray(["Avenir Next","Helvetica Neue","Arial"])
	lettering.font_weight=800
	lettering.font_italic=true
	for gate in [[0,"OLD GROWTH"],[track.MID,"REWILD"],[track.HIGH,"ALPINE"],[int(track.length_m),"FINISH"]]:
		var frame:Transform3D=track.frame(gate[0])
		place("Gate",frame)
		var l:=Label3D.new()
		l.text=gate[1]
		l.font=lettering
		l.font_size=150
		l.pixel_size=.0125
		l.modulate=Color("e9f3df")
		l.outline_size=0
		l.double_sided=false
		l.visibility_range_end=700.
		l.transform=frame.translated_local(Vector3(0,10.85,.09))
		add_child(l)
	# Old growth: ringed giants flank the road, some joined by a canopy walk overhead.
	for i in 3: stand("MistHarvester",420+i*900,[52,-64,58][i],rng.randf()*TAU)
	for i in 6:
		var s=[520,980,1460,1880,2240,2560][i]
		var at=[0.,0.]
		for k in 2:
			for d in range(20,36,2):
				if stand("Sequoia_A" if k==0 else "Sequoia_B",s,(k*2-1)*d,rng.randf()*TAU,1.15):
					at[k]=float((k*2-1)*d)
					place("TreeRing",upright(s,Vector3(at[k],15.,0)).scaled_local(Vector3.ONE*1.25))
					break
		if at[0]*at[1]<0. and i%2==0:
			var span=at[1]-at[0]-6.
			for k in 2: place("CanopyWalk",upright(s,Vector3((k-.5)*span*.5,15.4,0)).rotated_local(Vector3.UP,PI*.5).scaled_local(Vector3(1,1,span*.5/20.)))
	for i in 14:
		var s=300+i*520
		place("Drone_Seeder",upright(s,Vector3([-17,19,-24,16][i%4],5.+i%5*1.5,0)).scaled_local(Vector3.ONE*2.2))
	for item in [[1500,-40],[5600,62],[10300,-52],[12500,46]]: stand("RangerPod",item[0],item[1],rng.randf()*TAU)
	# Wetland: cranes wade where the water is ankle deep.
	# They gather in loose groups of five to nine.
	var waders=0
	var group=Vector3.ZERO
	var tries=300
	for attempt in 2400:
		if waders>=24: break
		if tries>=300 or group.z<=0.:
			group=Vector3(rng.randf_range(2900,4100),rng.randf_range(25,100)*(1 if rng.randf()<.5 else -1),rng.randi_range(5,9))
			tries=0
		tries+=1
		var s=group.x+rng.randf_range(-22,22)
		var d=group.y+rng.randf_range(-12,12)
		var p=upright(s,Vector3(d,0,0)).origin
		var depth=30.-height(p.x,p.z)
		if depth>.05 and depth<.45 and stand("Crane_A",s,d,rng.randf()*TAU,rng.randf_range(.9,1.25)):
			waders+=1
			group.z-=1
	# Rewilded country.
	for i in 3: stand("MistHarvester",[3050,3480,3920][i],[-74,88,-62][i],rng.randf()*TAU)
	stand("Dome_A",3550,-440)
	stand("Dome_A",4900,-330)
	stand("Dome_A",6500,380)
	for item in [[4700,170],[5200,-150],[5750,210],[6150,-190],[6900,160],[10600,-140],[12400,180]]: stand("Dome_B",item[0],item[1])
	for item in [[4750,5150,1],[5500,5900,-1],[6200,6600,1],[6800,7150,-1]]:
		var spot=perch(item[0],item[1],item[2],34,70)
		stand("ClocheBarn",spot.x,spot.y,rng.randf_range(-.5,.5))
	stand("Scrubber",6000,-420)
	stand("Scrubber",8950,430)
	stand("Scrubber",10950,-190)
	stand("Scrubber",12330,-150)
	stand("Scrubber",12780,170)
	stand("Scrubber",13140,-74)
	stand("Scrubber",13260,86)
	for i in 8: stand("GlacierArray",12700+(i>>1)*70,(i%2*2-1)*(34+i%3*8),rng.randf_range(-.3,.3),1.25)
	place("EcoBridge",upright(ECO))
	# Drystone walls run along the contours.
	for chain in 9:
		var s=4580+chain*300+rng.randf()*120
		var side=1 if chain%2==0 else -1
		var dir:Vector3=upright(s).basis.x*side
		var p:Vector3=upright(s,Vector3(side*rng.randf_range(19,30),0,0)).origin
		for seg in 44:
			var fall=Vector3(height(p.x+3.,p.z)-height(p.x-3.,p.z),0,height(p.x,p.z+3.)-height(p.x,p.z-3.))
			var along=Vector3(-fall.z,0,fall.x)
			if along.length()>.08:
				along=along.normalized()*(1. if along.dot(dir)>0. else -1.)
				dir=dir.lerp(along,.45).normalized()
			var q=p+dir*4.
			if absf(locate(q.x,q.z).y)<15.5: break
			var ya=height(q.x,q.z)
			var yb=height(p.x,p.z)
			place("StoneWall",Transform3D(Basis.looking_at(dir),Vector3((p.x+q.x)*.5,(ya+yb)*.5-.08,(p.z+q.z)*.5)).rotated_local(Vector3.RIGHT,atan2(ya-yb,4.)))
			p=q
	# Wind kites fly on tethers.
	models["Tether"]=ArrayMesh.new()
	_part(models["Tether"],_cyl(.07,.07,1.),Vector3(0,.5,0),"30343a")
	for i in 10:
		var s=4500+i*310
		var kite=upright(s,Vector3([44,-70,85,-38,60][i%5],20.+i%4*7.,0))
		place("WindKite",kite.rotated_local(Vector3.UP,.5).rotated_local(Vector3.RIGHT,.25).scaled_local(Vector3.ONE*1.6))
		var foot=kite.origin+kite.basis.z*26.
		foot.y=height(foot.x,foot.z)
		var up=kite.origin-foot
		var x=up.cross(Vector3.RIGHT).normalized()
		place("Tether",Transform3D(Basis(x,up,x.cross(up.normalized())),foot))
	for item in [[4700,5000,-1],[6000,6350,-1],[9000,9300,1],[10600,10850,1]]:
		var spot=perch(item[0],item[1],item[2],26,60)
		for i in 6: stand("SolarPetal",spot.x+(i>>1)*10-10,spot.y+(i%2)*9*item[2],i*1.1)
	for herd in _herds:
		var spot:Vector2=herd[0]
		if herd[2]=="Bison_A": continue
		var heading=rng.randf()*TAU
		for i in rng.randi_range(10,16): stand(herd[2] if i%3 else ("Deer_A" if herd[2]=="Deer_B" else "Deer_B"),spot.x+rng.randf_range(-16,16),spot.y+rng.randf_range(-5,12)*herd[1],heading+rng.randf_range(-.9,.9)+(PI if i%5==4 else 0.),rng.randf_range(1.15,1.45))
	for herd in _herds:
		if herd[2]!="Bison_A": continue
		var graze:Vector2=herd[0]
		var heading=rng.randf()*TAU
		for i in herd[3]: stand("Bison_A",graze.x+rng.randf_range(-30,30),graze.y+rng.randf_range(-6,24)*herd[1],heading+rng.randf_range(-.6,.6),rng.randf_range(1.3,1.7))
	flocks()
	# Glacier monitoring arrays: a line beside the road and a field on the ice.
	for i in 12: stand("GlacierArray",12040+i*78,[30,-34,46,-40,36][i%5],rng.randf_range(-.4,.4),1.25)
	for i in 15: stand("GlacierArray",12300+(int(i/3.))*44,62+(i%3)*30,.2,1.25)
	for f in _spots: falls(f[0],f[1],f[2])
	# The big canyon fall comes out between boulders on its lip.
	var lip:Array=_spots[-2]
	var over:Vector3=((lip[1]-lip[0])*Vector3(1,0,1)).normalized()
	var beside:=over.cross(Vector3.UP)
	for i in 9:
		var at:Vector3=lip[0]+beside*((i-4)*4.6+rng.randf_range(-1.,1.))-over*rng.randf_range(1.,3.5)
		var big:=rng.randf_range(.8,1.5)
		at.y=height(at.x,at.z)-big*.9
		place("Boulder_A" if i%2 else "Boulder_B",Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*big),at))
	gorge_ledges()
	_climb_rails()
	# Spray from the falls drifting across the flight line at the leap.
	var drift=GPUParticles3D.new()
	drift.amount=70
	drift.lifetime=7.
	drift.preprocess=7.
	drift.fixed_fps=30
	var dm=ParticleProcessMaterial.new()
	dm.emission_shape=ParticleProcessMaterial.EMISSION_SHAPE_BOX
	dm.emission_box_extents=Vector3(90.,25.,70.)
	dm.direction=Vector3(-1,.15,0)
	dm.spread=20.
	dm.initial_velocity_min=3.
	dm.initial_velocity_max=7.
	dm.gravity=Vector3.ZERO
	dm.scale_min=10.
	dm.scale_max=26.
	var dg=Gradient.new()
	dg.offsets=PackedFloat32Array([0.,.3,1.])
	dg.colors=PackedColorArray([Color(1,1,1,0),Color(1,1,1,.55),Color(1,1,1,0)])
	dm.color_ramp=GradientTexture1D.new()
	dm.color_ramp.gradient=dg
	drift.process_material=dm
	drift.draw_pass_1=QuadMesh.new()
	drift.material_override=mats.spray
	drift.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drift.transform=upright(11330,Vector3(0,-30,0))
	drift.visibility_aabb=AABB(Vector3(-200,-80,-150),Vector3(400,160,300))
	add_child(drift)
	tech()
	# Layered mist: a dense ground layer in the hollows and a thin one at mid-trunk.
	for s in range(200,2800,330):
		mist(upright(s,Vector3(0,-12,0)),Vector3(460,22,330),.016)
		mist(upright(s+165,Vector3(0,14,0)),Vector3(520,30,300),.005)
	for s in range(2900,4100,400): mist(upright(s,Vector3([-130,150,-160][int((s-2900)/400.)],-4.5,0)),Vector3(420,4,400),.012)

# Aircraft-warning beacons: unshaded HDR so the glow carries through the haze, each on its own beat.
const BLINK_SHADER="""shader_type spatial;
render_mode unshaded,shadows_disabled;
varying float beat;
void vertex(){ vec3 o=MODEL_MATRIX[3].xyz; beat=fract(o.x*.0137+o.z*.0071); }
void fragment(){ float on=step(.6,fract(TIME*.75+beat)); ALBEDO=vec3(1.,.13,.05)*mix(.25,12.,on); }
"""

func _ground(p:Vector2)->Vector3:
	return Vector3(p.x,height(p.x,p.y),p.y)

# A big piece beyond the reserve. It stands at its true place; far.gdshader keeps it inside the view range.
func _far_add(id:String,t:Transform3D)->MeshInstance3D:
	var n=MeshInstance3D.new()
	n.mesh=mesh(id)
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
	n.extra_cull_margin=16384.   # past the far plane, where the engine would drop it
	n.transform=t
	add_child(n)
	for i in n.mesh.get_surface_count():
		n.set_surface_override_material(i,_far_material(n.mesh.surface_get_material(i)))
	return n

func _far_material(src:Material)->ShaderMaterial:
	if not _mat_cache.has(src.get_rid()):
		var m:=ShaderMaterial.new()
		m.shader=load("res://far.gdshader")
		if src is BaseMaterial3D:
			m.set_shader_parameter("albedo",src.albedo_color)
			if src.albedo_texture: m.set_shader_parameter("albedo_tex",src.albedo_texture)
			if src.normal_texture: m.set_shader_parameter("normal_tex",src.normal_texture)
			if src.roughness_texture: m.set_shader_parameter("orm_tex",src.roughness_texture)
			m.set_shader_parameter("roughness",src.roughness)
			m.set_shader_parameter("metallic",src.metallic)
			if src.emission_enabled:
				m.set_shader_parameter("emission",src.emission)
				m.set_shader_parameter("energy",src.emission_energy_multiplier)
		else:
			m.set_shader_parameter("blink",true)
			m.set_shader_parameter("albedo",Color.BLACK)
			m.set_shader_parameter("emission",Color(1.,.4,.25))
			m.set_shader_parameter("energy",12.)
		_mat_cache[src.get_rid()]=m
		_far_mats.append(m)
	return _mat_cache[src.get_rid()]

# The land past the view range, on a 32 m grid taken from the finished chunks, so far landmarks stand on ground
# instead of in the haze. The engine drops a whole chunk that meets the far plane, so this starts one chunk sooner,
# a little behind the real ground.
func _backdrop(ground:ShaderMaterial):
	var far:ShaderMaterial=ground.duplicate()
	far.shader=Shader.new()
	far.shader.code=ground.shader.code.replace("shader_type spatial;","shader_type spatial;\nrender_mode skip_vertex_transform;\n#include \"res://far_depth.gdshaderinc\"\nvarying float depth;")\
		.replace("canyon=UV.x;}","canyon=UV.x;vec3 view=(MODELVIEW_MATRIX*vec4(VERTEX,1.)).xyz;depth=-view.z;POSITION=far_clip(PROJECTION_MATRIX,view,4.);VERTEX=far_haze(view,far_plane);}")\
		.replace("void fragment(){","void fragment(){\n if(depth<far_plane-280.) discard;")\
		.replace("+nxy(macro_n,wp.xz*.0131+.3)*.6","")   # its 76 m tile repeats visibly on a whole mountain
	far.set_shader_parameter("distant",true)
	mats.backdrop=far
	_far_mats.append(far)
	var bands:={}
	for i in _chunks.size():
		var band:int=floori(_chunks[i][1]/8.)
		if not bands.has(band):
			var empty:=[]
			empty.resize(Mesh.ARRAY_MAX)
			empty[Mesh.ARRAY_VERTEX]=PackedVector3Array()
			empty[Mesh.ARRAY_NORMAL]=PackedVector3Array()
			empty[Mesh.ARRAY_COLOR]=PackedColorArray()
			empty[Mesh.ARRAY_TEX_UV]=PackedVector2Array()
			empty[Mesh.ARRAY_INDEX]=PackedInt32Array()
			bands[band]=empty
		var a:Array=bands[band]
		var r:Dictionary=_results[i]
		var step:int=_chunks[i][2]
		var m:=int(CELL)/step+3
		var level:float=r.water[0][0].y if r.has("water") else -1e9
		var first:int=a[Mesh.ARRAY_VERTEX].size()
		for iz in 7:
			for ix in 7:
				var k:=(1+iz*32/step)*m+1+ix*32/step
				var v:Vector3=r.verts[k]
				a[Mesh.ARRAY_NORMAL].append(r.normals[k] if v.y>level else Vector3.UP)
				v.y=maxf(v.y,level)
				a[Mesh.ARRAY_VERTEX].append(v)
				a[Mesh.ARRAY_COLOR].append(r.colors[k])
				a[Mesh.ARRAY_TEX_UV].append(r.uvs[k])
				if ix<6 and iz<6:
					var q:=first+iz*7+ix
					a[Mesh.ARRAY_INDEX].append_array(PackedInt32Array([q,q+1,q+7,q+1,q+8,q+7]))
	for band in bands:
		var land:=MeshInstance3D.new()
		land.mesh=ArrayMesh.new()
		land.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,bands[band])
		land.material_override=far
		land.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		land.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
		land.extra_cull_margin=16384.
		add_child(land)
		_bands.append([land,band*8.*CELL])

# Highest ground in a band beside the course, for ridge pylons and cliff-edge outposts.
func _ridge_spot(s0:float,s1:float,side:int,d0:float,d1:float)->Vector3:
	var best=Vector3.ZERO
	var top=-1e9
	for s in range(int(s0),int(s1),25):
		for k in 7:
			var p=upright(s,Vector3(side*lerpf(d0,d1,k/6.),0,0)).origin
			var h=height(p.x,p.z)
			if h>top:
				top=h
				best=Vector3(p.x,h,p.z)
	return best

func tech():
	if not _tech: return
	var rng=RandomNumberGenerator.new()
	rng.seed=track.course_seed+2101
	# Space elevator ground station on its plateau past the glacier; the painted tether rises out of it.
	_anchor=Transform3D(Basis(Vector3.UP,.3).scaled(Vector3.ONE*1.8),_ground(ELEVATOR)+Vector3(0,14,0))
	_far_add("ElevatorAnchor",_anchor)
	var tether=_far_add("Tether3D",_anchor)
	var lit:ShaderMaterial=tether.get_surface_override_material(0).duplicate()
	lit.set_shader_parameter("thread",2.2)
	tether.set_surface_override_material(0,lit)
	_far_mats.append(lit)
	for i in 3: _climbers.append(_far_add("Climber",_anchor))
	# Spaceport on the western shelf: tower, mount and rocket, a sister pad, tank farm and landing pads.
	var port=Transform3D(Basis(Vector3.UP,.9).scaled(Vector3.ONE*1.5),_ground(PORT))
	_far_add("LaunchTower",port)
	_far_add("LaunchMount",port.translated_local(Vector3(30,0,0)))
	var rocket=port.translated_local(Vector3(30,24,0))
	_rocket=[_far_add("Rocket",rocket),_far_add("Plume",rocket),rocket]
	_rocket[1].visible=false
	_far_add("LaunchTower",port.translated_local(Vector3(0,0,-260)))
	_far_add("LaunchMount",port.translated_local(Vector3(30,0,-260)))
	_far_add("Rocket",port.translated_local(Vector3(30,24,-260)))
	_far_add("TankFarm",port.translated_local(Vector3(-170,0,-120)))
	# In a line away from the road, each on its own ground.
	for k in 3:
		var pad=port.translated_local(Vector3(-100-k*90,0,110+k*70))
		pad.origin.y=height(pad.origin.x,pad.origin.z)+4.
		_far_add("LandingPad",pad)
	# Arcologies at the reserve boundary, over the treeline.
	for a in ARCOLOGY: _far_add(a[1],Transform3D(Basis(Vector3.UP,a[2]),_ground(a[0])))
	# Atmosphere pylons and weather masts on the ridgelines, alternating sides.
	var k=0
	for s in range(900,13400,620):
		var side=1 if k%2==0 else -1
		var at=_ridge_spot(s,s+400,side,220,520)
		place("AtmoPylon" if k%3!=2 else "WeatherMast",Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*1.5),at))
		k+=1
	# Processors on the canyon rims, standing over the walls that hide everything further out.
	for c in [[7650,7850,-1],[8100,8300,1],[8450,8650,-1]]:
		place("AtmoPylon",Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*1.3),_ridge_spot(c[0],c[1],c[2],120,200)))
	# Maglev freight viaducts across the far valleys, each with a pod train.
	for v in VIADUCT:
		var a3=Vector3(v[0].x,v[2],v[0].y)
		var b3=Vector3(v[1].x,v[3],v[1].y)
		var run=b3-a3
		var orientation=Basis.looking_at(run.normalized()).scaled(Vector3.ONE*1.4)
		var plumb=Basis.looking_at((run*Vector3(1,0,1)).normalized()).scaled(Vector3.ONE*1.4)
		var spans=ceili(run.length()/140.)
		for i in spans:
			var c=a3+run*(i+.5)/spans
			place("ViaductDeck",Transform3D(orientation,c))
			# Piers only where the deck is off the ground.
			var ground=height(c.x,c.z)
			if ground<c.y-12.:
				place("ViaductPier",Transform3D(plumb,c))
				place("ViaductFoot",Transform3D(plumb,Vector3(c.x,ground,c.z)))
		var train=MeshInstance3D.new()
		train.mesh=mesh("PodTrain")
		train.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		train.visibility_range_end=830.
		train.visibility_range_end_margin=110.
		add_child(train)
		_trains.append([train,a3+Vector3(0,.8,0),b3+Vector3(0,.8,0),rng.randf()])
	# Ranger and research outposts, cantilevered toward the road from cliff edges.
	for o in [[7700,8000,-1],[8150,8500,1],[10150,10450,-1],[10950,11150,1],[12100,12400,-1],[1900,2200,1]]:
		var spot=_ridge_spot(o[0],o[1],o[2],150,260)
		var l=locate(spot.x,spot.z)
		var face=_fw[int(l.x)]
		place("Outpost",Transform3D(Basis.looking_at(Vector3(-face.z,0,face.x)*-o[2]).scaled(Vector3.ONE*1.6),spot))

# Per frame: the view range for the far shaders, the climbers, the trains and the rocket.
func _animate_tech(game):
	if _climbers.is_empty(): return
	var cam=get_viewport().get_camera_3d()
	if not cam: return
	var eye=cam.global_position
	if _far_plane!=cam.far:
		_far_plane=cam.far
		for m in _far_mats: m.set_shader_parameter("far_plane",_far_plane)
	for b in _bands: b[0].visible=b[1]<eye.z
	var now=Time.get_ticks_msec()*.001
	for i in _climbers.size():
		var f=fmod(now*.004+i*.33,1.)
		_climbers[i].transform=_anchor.translated_local(Vector3(0,300.+(1.-f if i==1 else f)*2300.,0))
	if _rocket.size():
		var t=game.race.elapsed-_lit if game.race and _lit>=0. and _next_launch==1 else -1.
		var base:Transform3D=_rocket[2]
		if t>=0.:
			# Rides the painted plume's head (sky_day.gdshader launch arc), so the two stay one rocket.
			var launch_vector:Vector3=base.origin-eye
			var reach:=launch_vector.length()
			var head=func(progress:float)->Vector3:
				var az:=atan2(launch_vector.x,-launch_vector.z)+.42*progress*progress
				var el:=atan2(launch_vector.y,Vector2(launch_vector.x,launch_vector.z).length())+.5*progress
				return eye+Vector3(sin(az)*cos(el),sin(el),-cos(az)*cos(el))*reach
			var u:=pow(clampf(t/40.,0.,1.),.8)
			var at:Vector3=head.call(u)
			var axis:Vector3=(head.call(u+.02)-at).normalized()
			var side:=axis.cross(Vector3.FORWARD).normalized()
			var lift=Transform3D(Basis(side,axis,side.cross(axis)),at)
			_rocket[0].transform=lift
			_rocket[1].transform=lift
			_rocket[0].visible=t<45.
			_rocket[1].visible=t<41.
		else:
			_rocket[0].transform=base
			_rocket[0].visible=true
			_rocket[1].visible=false
	for train in _trains:
		var f=fmod(now*.012+train[3],1.)
		# Grow out of and shrink into the deck ends instead of popping.
		var grow:=smoothstep(0.,.05,f)*smoothstep(1.,.95,f)
		train[0].visible=grow>.01
		var pos:Vector3=train[1].lerp(train[2],f)
		train[0].global_transform=Transform3D(Basis.looking_at((train[2]-train[1]).normalized()).scaled(Vector3(1.4,1.4,1.4*grow)),pos+Vector3(0,.4,0))
	var sky:ShaderMaterial=game.env.sky.sky_material
	sky.set_shader_parameter("port3d",true)
	var e:Vector3=_anchor.origin-eye
	sky.set_shader_parameter("elev_az",atan2(e.x,-e.z))
	var b:Vector3=(_rocket[2] as Transform3D).origin-eye
	sky.set_shader_parameter("pad_dir",Vector2(atan2(b.x,-b.z),atan2(b.y,Vector2(b.x,b.z).length())))

# Every fall as [lip, foot, width]: the gorge, then the canyon. Worked out before the
# terrain threads run, so the plunge pools get their foam and the rock its wet streaks.
# Herds stand on the highest rise of their stretch, so they show against the sky over the
# baffles. Planned before the scatter threads, which keep trees and shrubs off those rises.
# Each: [Vector2(s, d), side, kind, count] and its world centre in _herd_xz.
func _plan_herds():
	for herd in [[4500,4800,1,"Deer_A",0],[5100,5400,-1,"Deer_B",0],[5950,6250,1,"Deer_A",0],[6600,6900,-1,"Deer_B",0],[2250,2450,1,"Deer_A",0],[2600,2800,-1,"Deer_B",0],[5350,5800,1,"Bison_A",18],[6250,6600,-1,"Bison_A",14],[9000,9350,-1,"Bison_A",11],[4300,6900,1,"Deer_A",-1]]:
		# Close to the course and up on the rises, so herds read from the chase camera.
		# Count -1: a roadside herd on open ground at road level, close enough to read at speed.
		var spot=perch(herd[0],herd[1],herd[2],24,48)
		if herd[4]<0:
			# Where the ground beside the road sits at deck level, so the barrier does not hide them.
			var best:=1e9
			for at in range(herd[0],herd[1],10):
				var o:=upright(at,Vector3(herd[2]*22.,0,0)).origin
				var dv:=absf(height(o.x,o.z)-track.frame(at).origin.y+.5)
				if dv<best:
					best=dv
					spot=Vector2(at,herd[2]*22.)
		_herds.append([spot,herd[2],herd[3],herd[4]])
		var c=upright(spot.x+8.,Vector3(spot.y+herd[2]*6.,0,0)).origin
		_herd_xz.append(Vector2(c.x,c.z))
		var r=upright(spot.x+8.).origin
		_herd_road.append(Vector2(r.x,r.z))

func _plan_falls():
	var gorge=upright(11300)
	# A river passes under the landing and drops straight ahead of the jump; the
	# headwall falls pour in from the right and two ribbons flank the landing.
	var lip=gorge*Vector3(300,0,0)
	lip.y=height(lip.x,lip.z)+.5
	_spots.append([lip,gorge*Vector3(146,-gorge.origin.y+345.5,0),36.])
	_spots.append([gorge*Vector3(226,-6,-70),gorge*Vector3(146,-gorge.origin.y+345.5,-66),14.])
	for item in [[0,64],[-112,22],[92,16]]:
		lip=upright(11420 if item[0] else 11440,Vector3(item[0],0,0)).origin
		lip.y=height(lip.x,lip.z)
		var pool=upright(11378,Vector3(item[0],0,0)).origin
		pool.y=345.5
		_spots.append([lip,pool,float(item[1])])
	# The waterfall drop: a big fall pours off the canyon lip beside the road as the cars drop.
	var dl=upright(7700,Vector3(112,0,0)).origin
	var df=upright(7700,Vector3(42,0,0)).origin
	dl.y=height(dl.x,dl.z)+.5
	df.y=height(df.x,df.z)+.5
	_spots.append([dl,df,46.])
	var head=upright(8744).origin
	var foot=upright(8612).origin
	head.y=height(head.x,head.z)+.6
	foot.y=40.2
	_spots.append([head,foot,46.])

# The river that feeds the centre fall runs in from the left across the plateau, in a
# channel carved by height_at(). A draped sheet of the canyon water follows it to the lip.
func river():
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows=[]
	for i in RIVER.size()-1:
		for k in 10:
			var a:Vector2=RIVER[i].lerp(RIVER[i+1],k/10.)
			rows.append(upright(a.x,Vector3(a.y,0,0)).origin)
	rows.append(upright(RIVER[-1].x,Vector3(RIVER[-1].y,0,0)).origin)
	for i in rows.size()-1:
		var quad=[]
		for p in [rows[i],rows[i+1]]:
			var along=(rows[i+1]-rows[i])*Vector3(1,0,1)
			var side=along.cross(Vector3.UP).normalized()*9.5
			for q in [p-side,p+side]:
				quad.append(Vector3(q.x,height(p.x,p.z)+1.2,q.z))
		for k in [0,2,1,1,2,3]:
			st.set_color(Color(.1,smoothstep(rows.size()-6.,rows.size()-1.,i+k/2)*.8,0))
			st.set_normal(Vector3.UP)
			st.add_vertex(quad[k])
	var sheet=MeshInstance3D.new()
	sheet.mesh=st.commit()
	sheet.material_override=mats.water1
	sheet.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sheet)

# Falls soak the rock either side of them: darker, glossier, in terrain and the cliff scans.
func _wet():
	var tops=[]
	var bots=[]
	for f in _spots:
		tops.append(Vector4(f[0].x,f[0].y,f[0].z,f[2]*.5+8.))
		bots.append(Vector4(f[1].x,f[1].y-10.,f[1].z,0.))
	for m in [mats.terrain]+_mat_cache.values().filter(func(x): return x is ShaderMaterial and x.resource_name.begins_with("rock_")):
		m.set_shader_parameter("wet_top",tops)
		m.set_shader_parameter("wet_bot",bots)
		m.set_shader_parameter("wet_count",tops.size())

# Bird flocks wheel above the road. The motion is all in the vertex shader, so the
# MultiMesh carries identity instances and a custom AABB that covers the whole orbit.
const FLOCK_SHADER="""shader_type spatial;
render_mode cull_disabled;
uniform float wheel=.11;
void vertex(){
 float id=float(INSTANCE_ID);
 float a=TIME*wheel+id*.13;
 float r=26.+mod(id*17.3,19.);
 vec3 c=vec3(cos(a)*r,sin(TIME*.6+id)*2.5+mod(id*7.1,8.),sin(a)*r*.55);
 vec3 dir=normalize(vec3(-sin(a),0.,cos(a)*.55));
 vec3 side=normalize(cross(vec3(0.,1.,0.),dir));
 vec3 v=VERTEX;
 v.y+=sin(TIME*7.+id*1.7)*abs(v.x)*.8;
 VERTEX=c+side*v.x+vec3(0.,v.y,0.)-dir*v.z;
 NORMAL=vec3(0.,1.,0.);
}
void fragment(){ALBEDO=vec3(.06,.06,.065);ROUGHNESS=.9;}
"""
func flocks():
	var bird=ArrayMesh.new()
	var arrays=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=PackedVector3Array([Vector3(-1.1,.05,.15),Vector3(0,0,-.35),Vector3(0,0,.3),Vector3(1.1,.05,.15),Vector3(0,0,.3),Vector3(0,0,-.35)])
	bird.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var m=ShaderMaterial.new()
	m.shader=Shader.new()
	m.shader.code=FLOCK_SHADER
	bird.surface_set_material(0,m)
	for item in [[900,-50,30],[3300,70,26],[5200,-60,34],[6800,55,30],[8100,-40,40],[10300,60,36],[12500,-70,30]]:
		var mm=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=bird
		mm.instance_count=18
		for i in 18: mm.set_instance_transform(i,Transform3D.IDENTITY)
		var node=MultiMeshInstance3D.new()
		node.multimesh=mm
		node.custom_aabb=AABB(Vector3(-50,-6,-30),Vector3(100,20,60))
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end=700.
		node.transform=upright(item[0],Vector3(item[1],item[2],0))
		add_child(node)

# Sun shafts through the old-growth canopy: long crossed cards laid along the low dawn
# sun, added on top in warm light. They thin near the camera and towards both ends.
const SHAFT_SHADER="""shader_type spatial;
render_mode blend_add,unshaded,cull_disabled,depth_draw_never,shadows_disabled,fog_disabled;
uniform vec3 warm:source_color=vec3(1.,.78,.5);
uniform float power=.05;
varying float seed;
void vertex(){seed=MODEL_MATRIX[3].x*.37+MODEL_MATRIX[3].z*.11;}
void fragment(){
 float across=1.-abs(UV.x*2.-1.);
 float along=smoothstep(0.,.25,UV.y)*smoothstep(1.,.55,UV.y);
 float flicker=.75+.25*sin(TIME*.4+seed+UV.y*6.);
 float near=smoothstep(6.,40.,length(VERTEX));
 // Edge-on cards would read as lines: fade them as they turn side-on to the view.
 float face=abs(dot(normalize(NORMAL),normalize(VERTEX)));
 ALBEDO=warm*power*across*across*along*flicker*near*smoothstep(.1,.5,face);
}
"""
func shafts():
	var el=deg_to_rad(13.)
	var az=deg_to_rad(-16.)
	var dir=Vector3(sin(az)*cos(el),sin(el),-cos(az)*cos(el)).normalized()
	var beam=ArrayMesh.new()
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Two crossed 1 x 1 quads along +Y; scaled per shaft.
	for k in 2:
		var side=Vector3(.5,0,0) if k==0 else Vector3(0,0,.5)
		var n=Vector3(0,0,1) if k==0 else Vector3(1,0,0)
		for c in [[0,0],[1,0],[0,1],[1,0],[1,1],[0,1]]:
			st.set_normal(n)
			st.set_uv(Vector2(c[0],c[1]))
			st.add_vertex(side*(c[0]*2.-1.)+Vector3(0,c[1],0))
	st.commit(beam)
	var m=ShaderMaterial.new()
	m.shader=Shader.new()
	m.shader.code=SHAFT_SHADER
	beam.surface_set_material(0,m)
	var rng=RandomNumberGenerator.new()
	rng.seed=track.course_seed+91
	var items=[]
	for i in 70:
		var s=rng.randf_range(250,2500)
		var foot=upright(s,Vector3(rng.randf_range(-70,70),0,0)).origin
		foot.y=height(foot.x,foot.z)
		var length=rng.randf_range(90,170)
		var width=rng.randf_range(2.5,7.)
		var x=dir.cross(Vector3.UP).normalized()
		var z=x.cross(dir)
		items.append(Transform3D(Basis(x*width,dir*length,z*width),foot))
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=beam
	mm.instance_count=items.size()
	for i in items.size(): mm.set_instance_transform(i,items[i])
	var node=MultiMeshInstance3D.new()
	node.multimesh=mm
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)

func mist(t,size,density):
	if RenderingServer.get_current_rendering_method()!="forward_plus": return
	var fog=FogVolume.new()
	fog.transform=t
	fog.size=size
	fog.material=FogMaterial.new()
	fog.material.density=density
	fog.material.height_falloff=.02
	fog.material.edge_fade=.5
	fog.shape=RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	add_child(fog)

# Cache only the standard course. Seeded events never grow the cache or
# reuse another layout. Bump the version when changing terrain generation.
const TERRAIN_CACHE := "user://preserve-grid-v14.bin"

func _terrain_key() -> int:
	return hash([Engine.get_version_info().hex,track.course_seed,_chunks,_faces,_rules,_spots,_radius,_height,HERO_BAND])

func _restore_terrain(key:int) -> bool:
	if not FileAccess.file_exists(TERRAIN_CACHE): return false
	var file:=FileAccess.open(TERRAIN_CACHE,FileAccess.READ)
	if not file or file.get_length()<12 or file.get_64()!=key: return false
	if file.get_32()!=file.get_length()-12: return false
	var cached=file.get_var(false)
	if not cached is Array or cached.size()!=_results.size(): return false
	_results=cached
	return true

func _save_terrain(key:int):
	var file:=FileAccess.open(TERRAIN_CACHE,FileAccess.WRITE)
	if not file: return
	file.store_64(key)
	file.store_32(0)
	file.store_var(_results,false)
	var length:=file.get_position()-12
	file.seek(8)
	file.store_32(length)

func build(route_node):
	track=route_node
	set_process(false)
	_tables()
	if DisplayServer.get_name()=="headless":
		# Simulation only: the surface, its collision and the cockpit lookup.
		for id in ["Subdeck","Baffle","PylonCap","PylonShaft","PylonFoot","SensorMast"]: models[id]=ArrayMesh.new()
		road()
		_placed.clear()
		return
	load_assets()
	await track.breathe()
	for rule in RULES:
		var names=rule[0].filter(func(id): return models.has(id) or id not in OPTIONAL)
		if names.is_empty(): continue
		var r=rule.duplicate()
		r[0]=names
		_rules.append(r)
		for id in names: _measure(id)
	for id in ["Block_A","Block_A_Red"]: _measure(id) # before the workers start reading the tables
	var game=get_parent()
	var sky=ShaderMaterial.new()
	sky.shader=load("res://sky_day.gdshader")
	game.env.sky.sky_material=sky
	game.env.sky.process_mode=Sky.PROCESS_MODE_REALTIME
	game.env.fog_aerial_perspective=.55
	game.env.fog_sky_affect=.25
	game.env.glow_hdr_threshold=1.6
	game.env.volumetric_fog_albedo=Color(.92,.95,1.)
	game.sun.light_volumetric_fog_energy=1.2
	game.env.volumetric_fog_length=150.
	game.env.volumetric_fog_anisotropy=.55
	_plan_falls()
	await track.breathe()
	_plan_herds()
	await track.breathe()
	_plan_chunks()
	await track.breathe()
	var started=Time.get_ticks_msec()
	var cacheable:bool=track.course_seed==2062 and not OS.has_feature("web")
	var key:=_terrain_key()
	var cached:=cacheable and _restore_terrain(key)
	var terrain_job:=-1
	if not cached: terrain_job=WorkerThreadPool.add_group_task(_build,_results.size())
	road()
	tunnel()
	await track.breathe()
	if not cached:
		await track.finished(terrain_job)
		if cacheable: _save_terrain(key)
	elif "--profile-load" in OS.get_cmdline_user_args(): print("Preserve terrain cache hit")
	structures()
	await track.breathe()
	_assemble()
	await track.breathe()
	river()
	await track.breathe()
	shafts()
	await track.breathe()
	_wet()
	await track.breathe()
	print("Preserve built ms ",Time.get_ticks_msec()-started)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--look="):
			for item in arg.get_slice("=",1).split(","): _look.append(item.split_floats(":"))
	set_process(not _look.is_empty())

func set_tier(level):
	tier=level

func configure_bounce(_source:Environment):
	pass

# s, sun elevation and bearing right of -Z in degrees, sun colour, sun energy,
# fog density, fog colour, exposure, haze, cloud cover, volumetric density, ambient
const AIR=[
	[0,15,-16,"ffd2a6",3.9,.0008,"8aa6ad",1.04,.5,.4,.0065,.7],
	[2500,17,-18,"ffd8b0",3.5,.0007,"94aeb8",.96,.42,.4,.0045,.8],
	[3100,22,-24,"ffe6c8",2.9,.0003,"a9c4de",.78,.2,.38,.0009,.95],
	[4700,46,38,"fff3e2",3.1,.0003,"9dc0e6",.72,.12,.42,.0008,1.],
	[7500,50,58,"fff3e2",3.1,.0003,"9dc0e6",.72,.1,.36,.0007,1.],
	[8800,40,72,"fff8f0",2.9,.0004,"9dbde6",.64,.1,.3,.001,1.05],
	[9640,38,72,"fff8f0",2.9,.0004,"9dbde6",.64,.1,.3,.001,1.05],
	# The sun swings behind the road inside the tunnel so it lights the far gorge wall.
	[9810,34,-125,"fffaf4",3.0,.0003,"97b9ea",.6,.05,.26,.0008,1.1],
	[13000,27,-112,"fff6ec",3.0,.0003,"97b9ea",.58,.0,.22,.0007,1.1]]
func atmosphere(game,s:float):
	var i=1
	while i<AIR.size()-1 and s>AIR[i][0]: i+=1
	var a=AIR[i-1]
	var b=AIR[i]
	var t=clampf(inverse_lerp(a[0],b[0],s),0.,1.)
	var el=deg_to_rad(lerpf(a[1],b[1],t))
	var az=deg_to_rad(lerpf(a[2],b[2],t))
	var inside=smoothstep(TUNNEL[0]-10.,TUNNEL[0]+30.,s)*(1.-smoothstep(TUNNEL[1]-30.,TUNNEL[1]+10.,s))
	var env:Environment=game.env
	game.sun.look_at_from_position(Vector3.ZERO,-Vector3(sin(az)*cos(el),sin(el),-cos(az)*cos(el)))
	game.sun.light_color=Color(a[3]).lerp(Color(b[3]),t)
	game.sun.light_energy=lerpf(a[4],b[4],t)
	env.fog_density=lerpf(a[5],b[5],t)
	env.fog_light_color=Color(a[6]).lerp(Color(b[6]),t)
	# Dawn in the redwoods: cool blue-green shade, warmth only in the sun shafts.
	var wood=1.-smoothstep(2450.,2950.,s)
	env.fog_sun_scatter=(.12+.3*lerpf(a[8],b[8],t))*(1.-.75*wood)
	env.volumetric_fog_albedo=Color(.92,.95,1.).lerp(Color(.7,.84,.86),wood)
	env.volumetric_fog_emission=Color(.006,.012,.014)*wood
	env.volumetric_fog_ambient_inject=lerpf(.6,0.,wood)
	env.ambient_light_color=Color(.5,.68,.74)
	env.ambient_light_sky_contribution=1.-.5*wood
	env.tonemap_exposure=lerpf(a[7],b[7],t)*(1.+.1*inside)
	env.volumetric_fog_density=lerpf(a[10],b[10],t)
	env.ambient_light_energy=lerpf(a[11],b[11],t)*(1.-.85*inside)
	var sky:ShaderMaterial=env.sky.sky_material
	sky.set_shader_parameter("haze",lerpf(a[8],b[8],t))
	sky.set_shader_parameter("cover",lerpf(a[9],b[9],t))
	sky.set_shader_parameter("glow",1.-.7*wood)
	if game.race:
		if s<LAUNCH[0]:
			_next_launch=0
			_lit=-1.
		if _next_launch<LAUNCH.size() and s>=LAUNCH[_next_launch]:
			_lit=game.race.elapsed
			_next_launch+=1
			sky.set_shader_parameter("pad",float(_next_launch-1))
		sky.set_shader_parameter("launch",game.race.elapsed-_lit if _lit>=0. else -1.)
	_animate_tech(game)
	for id in ["terrain","backdrop"]:
		if mats.has(id): mats[id].set_shader_parameter("sun_dir",-game.sun.global_basis.z)
	# Copilot callout when the dominant biome changes (alpine has no line).
	if game.race and game.race.countdown>0.: _vo_biome=-2
	if game.race and game.race.countdown<=0. and game.race.get("sound"):
		var dom=-1
		var best=.6
		for k in 6:
			var bw:float=_biome[k][clampi(int(s/4.)+int(_start),0,_n-1)]
			if bw>best:
				best=bw
				dom=k
		if dom>=0 and dom!=_vo_biome:
			if _vo_biome!=-2:
				var line=[["vo_pr_old_growth","OLD-GROWTH RESERVE"],["vo_pr_wetlands","WETLAND CAUSEWAY  //  MIRROR LAKE AHEAD"],["vo_pr_meadow","REWILDED MEADOWS  //  WILDLIFE ON THE MOVE"],["vo_pr_canyon","RIVER CANYON  //  CROSSWIND RISING"],[],["vo_pr_glacier","GLACIER SECTOR  //  GRIP REDUCED"]][dom]
				if line.size(): game.race.sound.speak(line[0],line[1],1,30.)
			_vo_biome=dom
		# Landmark callouts a few seconds before the eco-bridge and the seed-vault portal.
		if _vo_spots.is_empty(): _vo_spots=[[ECO-260.,"vo_pr_overpass","WILDLIFE OVERPASS AHEAD"],[TUNNEL[0]-260.,"vo_pr_seed_vault","SEED VAULT PORTAL"],[7470.,"vo_pr_falls_drop","WATERFALL DROP AHEAD  //  HOLD IT STRAIGHT"],[10200.,"vo_pr_headwall","HEADWALL MAG-RAIL  //  ADHESION ENGAGED"]]
		for v in _vo_spots:
			if s>=v[0] and s<v[0]+200.:
				game.race.sound.speak(v[1],v[2],2,120.)
	# Mean fps per biome for --verify runs.
	if game.verify and game.race and game.race.countdown<=0. and _fps[0]<6:
		var here=_fps[0]
		var top=.6
		for k in 6:
			var w:float=_biome[k][clampi(int(s/4.)+int(_start),0,_n-1)]
			if w>top:
				top=w
				here=k
		if game.race.finished: here=6
		if _fps[2]==0: _fps[2]=Time.get_ticks_usec()
		if here!=_fps[0]:
			if _fps[1]>30: print("Preserve biome ",["forest","wetland","meadow","canyon","alpine","glacier"][_fps[0]]," fps ",snappedf(_fps[1]*1e6/(Time.get_ticks_usec()-_fps[2]),.1),"  cpu_ms ",snappedf(_ft[0]/_fps[1],.01)," gpu_ms ",snappedf(_ft[1]/_fps[1],.01))
			_fps=[here,0,Time.get_ticks_usec()]
			_ft=[0.,0.]
		var _rid=get_viewport().get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(_rid,true)
		_ft[0]+=RenderingServer.viewport_get_measured_render_time_cpu(_rid)+RenderingServer.get_frame_setup_time_cpu()
		_ft[1]+=RenderingServer.viewport_get_measured_render_time_gpu(_rid)
		_fps[1]+=1

# --look=s[:right:up[:ahead[:aim right[:aim up]]]],... parks the camera on the course and saves a frame each.
func _process(_dt):
	var game=get_parent()
	if game.warming or not game.race: return
	var race=game.race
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
	RenderingServer.force_draw(false) # macOS stops drawing a covered window
	_look_wait+=1
	if _look_wait==50:
		var v:PackedFloat64Array=_look.pop_front()
		game.snapshot(game.shot_path.get_base_dir()+"/look-%05d%s.png"%[v[0],"" if v.size()<2 else "_%d_%d"%[v[1],int(v[2]) if v.size()>2 else 3]])
		_look_wait=0

# Mag-rail climb: glowing adhesion rails along both kerbs and lit rungs across the deck, on a braced steel trestle.
func _climb_rails():
	var rails=[]
	var steel=[]
	models["Brace"]=ArrayMesh.new()
	var tube:=_cyl(.16,.16,1.)
	tube.radial_segments=14
	_part(models["Brace"],tube,Vector3(0,.5,0),"8d979d")
	var strut=func(a:Vector3,b:Vector3,thick:float):
		var up=b-a
		var x=up.cross(Vector3(.3,.1,.9)).normalized()
		place("Brace",Transform3D(Basis(x*thick,up,x.cross(up.normalized())*thick),a))
	for w in track.CLIMBS:
		var last=[]
		for at in range(int(w[0])-60,int(w[1])+61,16):
			var f:Transform3D=track.frame(at)
			var legs=[]
			for side in [-1.,1.]:
				var top:Vector3=f*Vector3(side*8.6,-1.7,0)
				legs.append([top,Vector3(top.x,minf(height(top.x,top.z)-1.,top.y),top.z)])
			if minf(legs[0][0].y-legs[0][1].y,legs[1][0].y-legs[1][1].y)<4.:
				last=[]
				continue
			for leg in legs:
				strut.call(leg[1],leg[0],3.4)
				place("PylonFoot",Transform3D(Basis.IDENTITY,leg[1]+Vector3(0,1.,0)))
			strut.call(legs[0][0],legs[1][0],2.6)
			# Panels of cross bracing across the pair and back to the last one, all below the lower deck.
			var y:float=minf(legs[0][0].y,legs[1][0].y)-3.
			var low:float=maxf(legs[0][1].y,legs[1][1].y)
			while y>low+5.:
				var under:=maxf(y-15.,low+1.5)
				var at_y=func(leg,h): return Vector3(leg[0].x,h,leg[0].z)
				strut.call(at_y.call(legs[0],y),at_y.call(legs[1],y),1.5)
				strut.call(at_y.call(legs[0],y),at_y.call(legs[1],under),1.)
				strut.call(at_y.call(legs[1],y),at_y.call(legs[0],under),1.)
				for k in 2:
					if last.is_empty() or y>last[k][0].y-2.: continue
					strut.call(at_y.call(legs[k],y),at_y.call(last[k],y),1.3)
					if under>last[k][1].y: strut.call(at_y.call(legs[k],y),at_y.call(last[k],under),.9)
				y-=15.
			last=legs
		var at:float=w[0]-40.
		while at<w[1]+30.:
			var f:Transform3D=track.frame(at)
			for side in [-1.,1.]: rails.append(Transform3D(f.basis.scaled_local(Vector3(.4,.22,2.3)),f*Vector3(side*10.6,.15,0)))
			if int(at)%12==0: rails.append(Transform3D(f.basis.scaled_local(Vector3(19.,.04,.35)),f*Vector3(0,.03,0)))
			# Rail gantries over the climb every 24 m: a braced steel portal with a light strip let into its inner edge.
			if int(at)%24==0:
				var bar=func(list:Array,x:float,y:float,z:float,size:Vector3): list.append(Transform3D(f.basis.scaled_local(size),f*Vector3(x,y,z)))
				for side in [-1.,1.]:
					for z in [-.42,.42]: bar.call(steel,side*11.65,3.4,z,Vector3(.34,7.4,.16))
					for y in 6: bar.call(steel,side*11.65,.7+y*1.2,0,Vector3(.24,.14,.84))
					bar.call(steel,side*11.65,.1,0,Vector3(1.1,.5,1.5))
					bar.call(rails,side*11.46,3.6,0,Vector3(.07,6.6,.16))
				for z in [-.42,.42]:
					for y in [7.,7.75]: bar.call(steel,0,y,z,Vector3(23.7,.16,.16))
				for x in range(-9,10): bar.call(steel,x*1.27,7.37,0,Vector3(.12,.62,.92))
				bar.call(rails,0,6.88,0,Vector3(22.8,.07,.16))
			at+=2.
	if rails.is_empty(): return
	var lit=StandardMaterial3D.new()
	lit.albedo_color=Color(.35,.85,1.)
	lit.emission_enabled=true
	lit.emission=Color(.35,.85,1.)
	lit.emission_energy_multiplier=3.
	var paint=StandardMaterial3D.new()
	paint.albedo_color=Color("59636a")
	paint.metallic=.7
	paint.roughness=.42
	for pair in [[rails,lit],[steel,paint]]:
		var m=BoxMesh.new()
		m.material=pair[1]
		var mm=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=m
		mm.instance_count=pair[0].size()
		for i in pair[0].size(): mm.set_instance_transform(i,pair[0][i])
		var node=MultiMeshInstance3D.new()
		node.multimesh=mm
		if pair[1]==lit: node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
