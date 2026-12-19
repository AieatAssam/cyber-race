extends Node3D
## Shared two-sided ribbon meshes. UV2 holds lateral flex and pulse offset.
var surface: SurfaceTool
var library := {}
var solids := []
var particles := []
var animated := true
var material := ShaderMaterial.new()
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

func beam(a: Vector3,b: Vector3,width: float,color: Color):
	var v := (b-a).normalized()
	var x := v.cross(Vector3.BACK if absf(v.z)<.95 else Vector3.UP).normalized()*width
	var y := v.cross(x)
	for d in [x,y]:
		strip([[a-d,a+d,0],[b-d,b+d,0]],color)

const FRAME = Color(.18,.24,.32,0)
const LIGHT = Color(1,.94,.74,1)
const SHELL = Color(.76,.88,.96,.34)

func bloom(jelly: bool):
	# Two whorls of swept petals or a scalloped bell with trailing filaments.
	for i in 24:
		var ang := TAU*i/24.
		var out := Vector3(cos(ang),0,sin(ang))
		var axis := out.cross(Vector3.UP)
		var rows := []
		for j in 17:
			var t := j/16.
			var r := 7.*sin(t*1.85) if jelly else (9.-3.*(i%2))*t
			var h := 5.*cos(t*1.85) if jelly else 6.*sin(t*2.6)+t*(i%2)*4.
			var p := out*r+Vector3.UP*h
			var w := r*.132 if jelly else 1.25*sin(PI*t)
			var wing := axis*w
			rows.append([p-wing,p+wing,t*.42])
		strip(rows,Color(.55,.26,.7,.52) if i%2 else SHELL,ang)
		if jelly and i%2: continue
		rows=[]
		for j in 21:
			var t := j/20.
			var p := out*(5.-t*3.)+axis*sin(t*9.+ang)+Vector3.DOWN*t*(11.+5.*sin(ang*3.))
			if not jelly: p=out*(.3+t*t*2.)+Vector3.UP*t*(6.+sin(ang*3.))
			var w := Vector3.RIGHT*(.1-.06*t)
			rows.append([p-w,p+w,t*1.2 if jelly else t*.2])
		strip(rows,LIGHT,ang)
	if not jelly:
		beam(Vector3.DOWN*78.,Vector3.ZERO,.63,Color(.09,.27,.12,.08))

func geode():
	for i in 23:
		var rot := Basis(Vector3.UP,i*2.4)*Basis(Vector3.FORWARD,.06*i)
		var h := 23.-i*.65+sin(i*17.)*3.
		var tip := rot*Vector3.UP*h
		for j in 6:
			var a := rot*Vector3.RIGHT.rotated(Vector3.UP,j*TAU/6.)*h*.096
			var b := rot*Vector3.RIGHT.rotated(Vector3.UP,(j+1)*TAU/6.)*h*.096
			strip([[a,b,0],[tip*.76+a,tip*.76+b,0],[tip,tip,0]],Color(.21,.36,.62,.12+.065*(j%3)),i*.7)
			if j%3==0: beam(tip*.76+a,tip,.045,LIGHT)

func array_mesh(dish: bool):
	# Parabolic receiver or rotating segmented flywheel.
	for i in 48:
		var a := Vector3.RIGHT.rotated(Vector3.BACK,i*TAU/48.)
		var b := Vector3.RIGHT.rotated(Vector3.BACK,(i+1)*TAU/48.)
		if dish:
			var rows := []
			for j in 9:
				var r := 1.+j*1.4
				var z := Vector3.BACK*r*r*.025
				rows.append([a*r+z,b*r+z,0])
			strip(rows,Color(.66,.74,.84,.05) if i%4 else FRAME)
			if i%12==0: beam(rows.back()[0],Vector3.BACK*9.,.115,FRAME)
			beam(rows.back()[0],rows.back()[1],.1,LIGHT)
		else:
			for r in [8.,12.,13.]:
				beam(a*r,b*r,.42 if r==12. else .12,FRAME if r==12. else LIGHT)
			if i%3:
				strip([[a*8.,b*8.,0],[a*11.7,b*11.7,0]],Color(.13,.22,.56,.14))
			if i%6==0:
				beam(a*2.,a*12.,.32,FRAME)
				beam(a*12.,a*14.,.26,LIGHT)
		beam(a*2.,b*2.,.35,LIGHT)
	if dish:
		beam(Vector3.BACK*8.,Vector3.BACK*10.,.67,LIGHT)
		beam(Vector3.ZERO,Vector3.DOWN*64.,1.,FRAME)
		for side in [-1.,1.]:
			for j in 8:
				var p := Vector3.DOWN*j*5.
				var q: Vector3 = p+Vector3.RIGHT*side*2.6
				beam(q,q+Vector3.DOWN*5.,.24,FRAME)
				beam(q,p+Vector3.DOWN*5.,.19,FRAME)
				beam(q,p,.11,LIGHT if j%3==0 else FRAME)

# Pollen, plankton and incandescent cinders share a single mesh per course.
# Two crossed diamonds keep the sparks visible when the course banks.
func swarm():
	var scatter := RandomNumberGenerator.new()
	scatter.seed=42
	for i in 180:
		var p := Vector3(scatter.randf_range(-4.,4.),scatter.randf_range(-5.,7.),scatter.randf_range(-42.,42.))
		p.y+=2.*sin(.21*p.z)
		var r := scatter.randf_range(.023,.105)
		for axis in [Vector3.RIGHT,Vector3.BACK]:
			var tip := Vector3.UP*r*1.6
			strip([[p-tip,p-tip,1.],[p-axis*r,p+axis*r,1.],[p+tip,p+tip,1.]],LIGHT,i*2.4)

func model(kind: String):
	if not library.has(kind):
		surface=SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		match kind:
			"bloom","bell": bloom(kind=="bell")
			"crystal": geode()
			"swarm": swarm()
			"glider","ray","probe": flyers(kind)
			_: array_mesh(kind=="dish")
		surface.generate_normals()
		surface.set_material(material)
		library[kind]=surface.commit()
	return library[kind]

func build(route):
	material.shader=preload("res://living_world.gdshader")
	rng.seed=2062
	add_crossings(route)
	for s in range(160,12900,320):
		var side := rng.randi_range(0,1)*2-1
		var kind := ""
		var tint := Color.WHITE
		var height := 0.
		var distance := 32.
		match route.stage:
			"preserve":
				kind="bloom"
				tint=Color("ff627e") if s<4300 else Color("ffc143") if s<8700 else Color("39ffd1")
				height=rng.randf_range(-6.,6.)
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
				if s>8150 and s<11000: continue
				kind="crystal"
				height=-10.
				distance=26.
				tint=Color("45deff") if s<5200 else Color("ff4914") if s<11000 else Color("bf83ff")
			"moon":
				kind="dish"
				height=10.
				tint=Color("ff952a") if s<6500 else Color("50dbff")
			"orbit":
				if s<3200 or s%640==160: continue
				kind="wheel"
				height=13.
				distance=64.
				tint=Color("4deaff") if s<8500 else Color("ff8443")
			_: return
		if kind in ["bloom","bell","crystal"]:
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
				dust.set_instance_shader_parameter("tint",Color("ffbd41") if kind=="bloom" else tint)
				dust.set_instance_shader_parameter("phase",float(s+bank))
				dust.set_instance_shader_parameter("drift",1.5)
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

# Crossings are keyed to route distance so the lead animal or craft passes
# overhead just before the player. Each formation shares one animated mesh.
const CROSSINGS = {
	"preserve": [650,1740,3120,4300,5700,6690,8380,9690,12340],
	"ocean": [530,1460,2800,4270,5700,6320,7340,8620,11240,12600],
	"hekla": [550,1340,2050,5720,7320,7940,11400,12450],
	"moon": [610,1720,2850,4330,5690,7460,9220,10440,12700],
	"orbit": [4240,5080,5720,7470,8460,10200,11860]
}
var crossings := []
var game

func flyers(kind: String):
	if kind=="probe":
		# Foil-wrapped bus, bifacial cell banks, antenna and attitude lights.
		beam(Vector3.FORWARD*2.,Vector3.BACK*2.,.94,Color(.78,.42,.08,.045))
		beam(Vector3.LEFT*6.,Vector3.RIGHT*6.,.1,FRAME)
		beam(Vector3.UP*2.,Vector3.DOWN*2.,.12,SHELL)
		for side in [-1.,1.]:
			var z := Vector3(0.,.68,1.12)
			for i in 9:
				var a: Vector3=Vector3.RIGHT*side*(1.1+i*.58)
				var b: Vector3=a+Vector3.RIGHT*side*.54
				strip([[a-z,a+z,0],[b-z,b+z,0]],Color(.024,.09,.26,.045))
			var tip: Vector3=Vector3.RIGHT*side*6.34
			beam(tip-z,tip+z,.065,LIGHT)
		return
	var ray := kind=="ray"
	for side in [-1.,1.]:
		var rows := []
		for i in 21:
			var t := i/20.
			var x: float = side*t*(5.8 if ray else 3.8)
			var chord := (2.8 if ray else 1.35)*pow(1.-t,.72)+.025
			var p := Vector3(x,.45*sin(t*PI),t*t*1.7)
			rows.append([p+Vector3.FORWARD*chord*.55,p+Vector3.BACK*chord,t*t])
		strip(rows,Color(.045,.155,.24,.21) if ray else Color(.93,.74,.22,.12))
	beam(Vector3.FORWARD*1.4,Vector3.BACK*1.6,.29,FRAME)
	if ray: beam(Vector3.BACK,Vector3.BACK*6.,.055,SHELL)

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
			body.position=Vector3(rank*(9 if j%2 else -9),sin(float(j)*4.)*2.,rank*11.+sin(j)*3.)
			body.rotation.z=.42*sin(j+1.)
			body.rotation.x=.26 if j%2 else -.24
			body.scale=Vector3.ONE*(1.35 if j==0 else .93)
			group.add_child(body)
			body.set_instance_shader_parameter("phase",float(j)*2.4)
			body.set_instance_shader_parameter("tint",Color("ffa454") if kind=="glider" else Color("5de3ff"))
			body.set_instance_shader_parameter("drift",1.7)
			body.set_instance_shader_parameter("flap",1.4 if kind=="ray" else 2.3 if kind=="glider" else 0.)

func configure(detail: bool, shadows: bool, motes: bool, motion: bool):
	animated=motion
	material.set_shader_parameter("motion",float(motion))
	for obj in solids:
		obj.visibility_range_end=650. if detail else 320.
		obj.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED if shadows and detail else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for dust in particles: dust.visible=motes
	for item in crossings: item[1].visible=false

func _process(_dt):
	if not animated: return
	if not game.race: return
	for item in crossings:
		var d: float=item[0]-game.race.distance
		var group: Node3D=item[1]
		group.visible=d > -120. and d<850.
		if group.visible:
			var base: Transform3D=item[2]
			group.transform=base.translated_local(Vector3.BACK*(d-85.)*.29)
