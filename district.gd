extends Node3D
## Local scene choreography. The anchor is a race distance, so a retry and
## a replay see the same crossing even when the wall clock has advanced.
const SHOWS={485:"Intercept",2050:"Strata fleet",3970:"Storm front",6070:"Freight transfer",7210:"Aviary",8860:"Sky arena",10185:"Aurora liner",11230:"Jump express",12890:"Finale"}
var fleet=[]
var shows={}
var beacons=[]
var sounds=[]
var tickers=[]
var c
var race
var track
var clock=0.
var active=""
var lights=[]
var deliveries=[]
var service=[]

func mesh(parent,shape,mat,pos,dimensions):
	var n=MeshInstance3D.new()
	n.mesh=shape
	if mat!="": n.material_override=c.mats[mat]
	n.position=pos
	n.scale=dimensions
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(n)
	return n
# A lightning channel: each halving kinks it less, and it sheds thinner, dimmer forks on the way down.
func strike(st,rng,a,b,width,depth):
	var pts=[a,b]
	var sway:float=a.distance_to(b)*.11
	for i in 7-depth:
		var next=[pts[0]]
		for k in pts.size()-1:
			next.append((pts[k]+pts[k+1])*.5+Vector3(rng.randf_range(-1,1),rng.randf_range(-.35,.35),rng.randf_range(-1,1))*sway)
			next.append(pts[k+1])
		pts=next
		sway*=.55
	for k in pts.size()-1:
		var fade:float=1. if depth==0 else 1.-.8*k/pts.size()
		st.set_color(Color(1,1,1)*fade*[1.,.45,.2][depth])
		for side in [Vector3.RIGHT,Vector3.BACK]:
			var w:Vector3=side*width*fade*.5
			for v in [pts[k]-w,pts[k]+w,pts[k+1]+w,pts[k]-w,pts[k+1]+w,pts[k+1]-w]: st.add_vertex(v)
		if depth<2 and rng.randf()<[.13,.16][depth]:
			var reach:float=(b-a).length()*rng.randf_range(.16,.38)
			strike(st,rng,pts[k],pts[k]+Vector3(rng.randf_range(-.8,.8),-1,rng.randf_range(-.5,.5)).normalized()*reach,width*.42,depth+1)

func block(parent,mat,pos,dimensions):
	var part=mesh(parent,c.cube,mat,pos,dimensions)
	if c.filaments.has(mat): part.material_override=c.filaments[mat]
	return part
func label(parent,caption,pos,px):
	var n=Label3D.new()
	n.position=pos
	n.text=caption
	n.font_size=96
	n.pixel_size=px
	n.outline_size=0
	n.modulate=Color(.3,1,1)
	parent.add_child(n)
	return n
func build(city,driver):
	c=city
	track=c.track
	race=driver
	infrastructure()
	vistas()
	c.mats.storm=ShaderMaterial.new()
	c.mats.storm.shader=preload("res://storm.gdshader")
	horizon()
	var halo=QuadMesh.new()
	halo.size=Vector2(1.85,1.85)
	halo.material=ShaderMaterial.new()
	halo.material.shader=preload("res://corona.gdshader")
	halo.material.set_shader_parameter("tint",Color("36daff"))
	for i in 76:
		var n=Node3D.new()
		add_child(n)
		fleet.append(n)
		var kind=i%4
		if i<4:
			mesh(n,c.models.Drone,"",Vector3.ZERO,Vector3.ONE*.83)
			if i==0:
				block(n,"amber",Vector3(0,-.25,0),Vector3(.57,.19,.43))
				for side in [-1,1]:
					block(n,"dark",Vector3(.29*side,-.29,0),Vector3(.045,.34,.47))
			mesh(n,halo,"",Vector3(0,0,.44),Vector3.ONE*.42) # just off the tail, or the card cuts the hull
		else:
			mesh(n,c.models[["Shuttle","Taxi","Train","Hauler"][kind]],"",Vector3.ZERO,Vector3.ONE*[.41,1.,.48,.9][kind])
			for d in [-1,1] if kind==0 else []:
				block(n,"white",Vector3(d*.25,-.15,-1.7),Vector3(.2,.08,.16))
				block(n,"red",Vector3(d*.17,.21,2.24),Vector3(.12,.07,.12))
			for d in [-1,1] if kind==2 else []:
				block(n,"white",Vector3(d*.39,0,-2.5),Vector3(.32,.18,.63))
				block(n,"red",Vector3(d*.39,0,2.5),Vector3(.22,.14,1.1))
			if kind==2: block(n,"amber",Vector3(0,.8,0),Vector3(1.5,.32,5))
	for s in SHOWS:
		var node=Node3D.new()
		node.transform=track.frame(s+47)
		add_child(node)
		shows[s]=node
		match s:
			485:
				for i in 3:
					var ship=mesh(node,c.models.Shuttle,"",Vector3.ZERO,Vector3.ONE*1.17)
					beacons.append(block(ship,"red",Vector3(0,1.7,0),Vector3(3,.95,1.65)))
					block(ship,"ice",Vector3(0,-1.45,0),Vector3(3,.4,1.3))
			2050:
				for row in 3:
					for j in 17:
						var p=Vector3((j-8)*1.18+(1-row)*3,14-row*3.2+clampf((j-8)*.48,-1.8,1.8),0)
						var dot=mesh(node,c.models.Drone,"",p,Vector3.ONE*.8)
						dot.set_meta("home",p)
						block(dot,"pink" if row==1 else "ice",Vector3(0,0,.3),Vector3(1.25,.94,.85))
			3970:
				var rng=RandomNumberGenerator.new()
				rng.seed=3970
				var st=SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				for d in [-1,1]: strike(st,rng,Vector3(d*58,150,-46-d*30),Vector3(d*24,-14,-30-d*30),.42,0)
				var arc=StandardMaterial3D.new()
				arc.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
				arc.cull_mode=BaseMaterial3D.CULL_DISABLED
				arc.vertex_color_use_as_albedo=true
				arc.albedo_color=Color(5.2,6.4,9.)
				c.mats.lightning=arc
				mesh(node,st.commit(),"lightning",Vector3.ZERO,Vector3.ONE)
				c.mist(node.transform.translated_local(Vector3(0,12,0)),Vector3(140,56,70),.021)
			6070:
				for d in [-1,1]:
					block(node,"amber",Vector3(19*d,13,0),Vector3(1,30,1))
					for h in 7: block(node,"dark",Vector3(19*d,h*4,0),Vector3(2,.5,2))
				block(node,"alloy",Vector3(0,26,0),Vector3(52,2,3))
				block(node,"amber",Vector3(0,25,1.6),Vector3(52,.32,.24))
				var cargo=Node3D.new()
				node.add_child(cargo)
				block(cargo,"dark",Vector3.ZERO,Vector3(13,5,5))
				for d in [-1,1]:
					block(cargo,"alloy",Vector3(d*5,6,0),Vector3(.18,9,.18))
					block(cargo,"amber",Vector3(0,d*2.5,2.51),Vector3(13,.21,.19))
				label(cargo,"K  /  062",Vector3(0,0,2.6),.024)
			7210:
				var crane=preload("res://flyer.gd").new().crane()
				c.mats.crane=ShaderMaterial.new()
				c.mats.crane.shader=preload("res://flyer.gdshader")
				for j in 36:
					var bird=mesh(node,crane,"crane",Vector3.ZERO,Vector3.ONE*(1.25+.15*sin(j*5.)))
					bird.rotation=Vector3(.12,-PI*.5+.14*sin(j*3.),0)
					bird.set_instance_shader_parameter("phase",j*1.7)
					bird.set_instance_shader_parameter("drift",.35)
					bird.set_instance_shader_parameter("flap",11.)
			8860:
				for j in 6:
					var t=track.frame(s+j*18)
					c.hoop(t,23+j*.9,"alloy",1.6)
					c.hoop(t,22+j*.9,"ice" if j%2 else "pink",.34)
				c.flush_batches()
				tickers.append(label(node,"LIVE",Vector3(0,10,0),.025))
				block(node,"dark",Vector3(0,10,-.4),Vector3(36,4.8,.6))
			10185:
				mesh(node,SphereMesh.new(),"alloy",Vector3.ZERO,Vector3(68,14,15))
				block(node,"dark",Vector3(0,-1,5),Vector3(47,8,5))
				for d in [-1,1]:
					block(node,"ice",Vector3(0,d*4-1,7.6),Vector3(47,.24,.25))
					block(node,"pink",Vector3(d*24,0,0),Vector3(1,12,2))
				tickers.append(label(node,"A U R O R A",Vector3(0,-1,7.8),.05))
			11230:
				for j in 6: mesh(node,c.models.Train,"",Vector3((j-2)*16,0,0),Vector3.ONE).rotation.y=PI*.5
			12890:
				# Shells over the line and the run-off, so they still fill the sky behind the results.
				var shell=_shell()
				for i in 11:
					var burst=MeshInstance3D.new()
					burst.mesh=shell
					burst.position=Vector3([-34,30,-12,48,-52,14,-28,40,-6,-46,26][i],[24,34,44,20,31,27,46,38,33,22,42][i],-i*21)
					burst.rotation=Vector3(i,i*2.3,0)
					burst.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					burst.extra_cull_margin=60.
					node.add_child(burst)
					burst.set_instance_shader_parameter("tint",[Color("ffb03a"),Color("4fe3ff"),Color("ff4fa0"),Color("fff0c8"),Color("7dff9a")][i%5])
					burst.set_instance_shader_parameter("reach",22.+i%3*6.)
	for s in [310,1880,3660,4900,6440,7050,8830,8990,9950,12100,12810]:
		stands(s)
	for s in range(400,13000,600):
		if track.WALL_START<s and s<track.WALL_END: continue
		var t=track.frame(s)
		for d in [-1,1]:
			var beam=block(self,"ice",Vector3.ZERO,Vector3(.11,70,.11))
			lights.append([beam,t.translated_local(Vector3(21*d,4,0)),d])
	for i in 5:
		var sound=AudioStreamPlayer3D.new()
		sound.stream=race.sound._read(["air","drive","crowd","siren","air"][i],true)
		sound.bus="SFX"
		sound.unit_size=14.
		sound.max_distance=190.
		sound.doppler_tracking=AudioStreamPlayer3D.DOPPLER_TRACKING_IDLE_STEP
		sound.volume_db=-13.
		add_child(sound)
		sounds.append(sound)
		sound.play()
func stands(s):
	# No roof where one would cut the lanterns, the mirror wall, the hoops or the hinged fins.
	var roofed=not s in [310,3260,3660,8830,9950]
	for d in [-1,1]:
		for j in 8:
			var t=track.frame(s+j*8)
			if j%3==0:
				var aisle=t.translated_local(Vector3(d*14.22,1,0))
				var walker="Fan9" if (j+(1 if d>0 else 0))%2==0 and c.models.has("Fan9") else "Fan6"
				c.batch(walker,aisle,Color(.76,.29,.055,-1.32-j*.022))
			for y in [1.45,1.95]: c.cable(t*Vector3(d*13.86,y,4),t*Vector3(d*13.86,y,-4),.06)
			for z in [-3,-1,1,3]: c.box("alloy",t,Vector3(d*13.86,1.45,z),Vector3(.06,1.1,.06))
			# transit() stands a sign every 210 m; the ones on the left lean through the roof line.
			var free=d>0 or absf(fposmod(s+j*8+105.,210.)-105.)>=11.
			if free and s!=3260: c.box("dark",t,Vector3(d*22.4,6.6,0),Vector3(.3,4.2,7.9)) # the mirror wall would show its bare back
			if roofed and free:
				# Cantilever roof on raking frames, lit from under its front edge.
				c.beam("alloy",t*Vector3(d*22.8,2,3.9),t*Vector3(d*22.6,12.2,3.9),.5,.6)
				c.beam("alloy",t*Vector3(d*24.8,2,3.9),t*Vector3(d*22.6,9.4,3.9),.3,.3)
				c.beam("alloy",t*Vector3(d*22.6,12.1,3.9),t*Vector3(d*15.2,13.1,3.9),.24,.42)
				c.beam("alloy",t*Vector3(d*22.6,9.6,3.9),t*Vector3(d*17.6,12.5,3.9),.2,.26)
				var roof=t.translated_local(Vector3(d*19,12.85,0)).rotated_local(Vector3.BACK,-d*.134)
				c.box("dark",roof,Vector3.ZERO,Vector3(8.2,.16,8))
				for z in 5: c.box("alloy",roof,Vector3(0,.12,z*1.6-3.2),Vector3(8.2,.1,.09))
				c.box("alloy",roof,Vector3(-d*4.1,.02,0),Vector3(.2,.44,8))
				c.box("white",roof,Vector3(-d*3.4,-.14,0),Vector3(.16,.09,6.6))
			for h in 4:
				c.box("dark",t,Vector3(d*(15+h*2),h*1.4,0),Vector3(2.1,2,8))
				c.box("pink" if d==1 else "ice",t,Vector3(d*(13.91+h*2),h*1.4+.8,0),Vector3(.07,.09,7.9))
				c.batch("Seats",t.translated_local(Vector3(d*(15.32+h*2),h*1.4+1.,0)).rotated_local(Vector3.UP,0. if d>0 else PI))
				# A seat every .88 m, nearly all taken, and people squeezed in between and along the front of the row.
				for i in 17:
					var phase=i*1.94+j*11.32+h*2.57+d
					var extra=i>8
					if cos(phase*13.)>(.70 if extra else .95): continue
					var seated=not extra and fposmod(phase*.618,1.)<.22
					var away=0. if seated else (-.74 if extra else -.42)+.16*cos(phase)
					var z=(i-9)*1.06-3.3 if extra else i*.88-3.52
					var p=t.translated_local(Vector3(d*(15.3+h*2+away),h*1.4+1.-(.44 if seated else 0.),z+(0. if seated else .16*sin(phase)))).rotated_local(Vector3.UP,-d*PI*.5+(.12 if seated else .45)*sin(phase))
					c.spectator(p,phase,s<4300,d==1,seated)
	c.flush_batches()
func _process(dt):
	var opt=race.controls.options
	var s=race.distance
	clock+=dt*(.26+.74*opt.get("Animation",1))
	for j in c.signs.size():
		var board=c.signs[j]
		if board.position.distance_squared_to(race.player.position)<160000:
			board.text=["N Ø V A\n//  09","O 2\nORBIT","V O L T\n+   +   +","A E R O\n2 0 6 2"][(j+int(clock*.44))%4]
	animate_industry(s)
	animate_vistas(s)
	for unit in service:
		var bot=unit[0]
		bot.visible=absf(unit[2]-s)<122.
		if bot.visible:
			bot.transform=unit[1].translated_local(Vector3(2.6*sin(clock*1.2),.9*sin(clock*2.4),0))
	for stop in deliveries:
		var craft=stop[0]
		craft.visible=absf(stop[2]-s)<184.
		if craft.visible:
			var lift=smoothstep(-.64,.92,cos(clock*.47+stop[2]))
			craft.transform=stop[1].translated_local(Vector3(0,.73+lift*12.,lift*7.)).scaled_local(Vector3.ONE*.58)
	var count=[12,42,76][opt.get("Traffic",2)]
	for i in fleet.size():
		var n=fleet[i]
		n.visible=i<count
		if not n.visible: continue
		var d=1 if i%2 else -1
		if i<4:
			var lead=25.+sin(clock*.73)*6. if i==0 else 14.+i*2.+sin(clock*2+i)*4.
			var lane=7.3+sin(clock*.94) if i==0 else 10.+i*.67
			n.transform=track.frame(s+lead).translated_local(Vector3(d*lane,3.64+.38*sin(clock*3+i)+track.air_height(s+lead),0))
			n.look_at(race.player.position,Vector3.UP,true)
		else:
			var at=fposmod(i*91.+clock*(31.+i%4*7.)*d-s,510.)-64.
			var t=track.frame(clampf(s+at,0.,13000.))
			n.transform=t.translated_local(Vector3(d*(18+i%6*5)+sin(clock+i)*3,6+i%7*3+(1.-smoothstep(24.,92.,absf(fposmod(s+at+105,210)-105)))*22,0)).rotated_local(Vector3.UP,PI if d<0 else 0.).rotated_local(Vector3.BACK,.25*sin(clock+i))
	for pair in lights:
		var a=pair[1]
		pair[0].visible=a.origin.distance_squared_to(race.player.position)<210000
		if pair[0].visible:
			pair[0].transform=a.rotated_local(Vector3.BACK,pair[2]*(.5+.45*sin(clock+a.origin.z))).translated_local(Vector3(0,35,0)).scaled_local(Vector3(.11,70,.11))
	active=""
	var reduced=opt.get("Reduced flash",0)
	c.mats.storm.set_shader_parameter("reduced",bool(reduced))
	for anchor in shows:
		var performance=shows[anchor]
		var phase=(s-anchor)/95.
		performance.visible=phase> -4 and (phase<1.3 or anchor==12890)
		if not performance.visible: continue
		if absf(phase)<1.: active=SHOWS[anchor]
		var base=track.frame(anchor+47)
		match anchor:
			485:
				for j in 3:
					performance.get_child(j).position=Vector3(phase*29+(j-1)*12,8+abs(j-1)*3+sin(clock*5),-j*5)
					performance.get_child(j).rotation.z=sin(phase)*.48
					beacons[j].visible=reduced or sin(clock*15+j)>.0
			2050:
				for dot in performance.get_children():
					dot.position=dot.get_meta("home")+Vector3(sin(dot.get_index()),cos(dot.get_index()),0)*28*smoothstep(.05,.55,phase)
			3970:
				performance.visible=absf(phase)<.85 and (reduced or absf(phase)<.29 or cos(phase*18)>-.35)
				if performance.visible and not reduced: c.get_parent().sun.light_energy+=.86
			6070: performance.get_child(-1).position=Vector3(17*sin(phase*1.6),13+3*cos(phase),0)
			7210:
				c.mats.crane.set_shader_parameter("motion",.26+.74*opt.get("Animation",1))
				for bird in performance.get_children():
					var j=bird.get_index()
					bird.position=Vector3(phase*42+sin(j*8.)*17,10+sin(j)*6+phase*9,-j*.64)
			8860:
				var order=[]
				for j in 5: order.append([race._ai_s[j],race.NAMES[j]])
				order.append([s,"YOU"])
				order.sort_custom(func(a,b):return a[0]>b[0])
				tickers[0].text="01  %s     02  %s     03  %s"%[order[0][1],order[1][1],order[2][1]]
			10185:
				performance.transform=base.translated_local(Vector3(phase*31,14,6)).rotated_local(Vector3.UP,.24)
				tickers[1].text=["A U R O R A","FLY   /   62"][int(clock)%2]
			11230: performance.transform=base.translated_local(Vector3(phase*69,16+phase*4,13)).rotated_local(Vector3.BACK,-phase*.24)
			12890:
				for burst in performance.get_children():
					var p=fposmod(clock*.42+burst.get_index()*.37,1.35)
					burst.set_instance_shader_parameter("age",p)
					burst.visible=p<.99 and not reduced
	sounds[0].position=race.player.position+Vector3.UP*8
	sounds[0].volume_db=-31+14*s/13000.
	sounds[1].position=fleet[6].position
	sounds[2].position=track.frame(s+12).origin
	sounds[2].volume_db=-11 if active in ["Sky arena","Finale"] else -36
	sounds[3].position=shows[485].get_child(0).global_position
	sounds[4].position=fleet[9].position

var industry=[]
var announcement=""
func infrastructure():
	# Parallel expressways with opposing lanes. Each vehicle and lamp shares
	# the same travel phase, regardless of mesh scale.
	c.kinetic("commuters",7)
	c.kinetic("falls",8)
	for at in [384,1540,2790,4120,5030,6040,6870,8910,9570,10400,11780,12550]:
		var deck=track.frame(at).translated_local(Vector3(-21,3.7,0))
		c.box("alloy",deck,Vector3(0,-.5,0),Vector3(14,1,13))
		for edge in [-1,1]:
			c.box("amber",deck,Vector3(edge*5.7,.04,0),Vector3(.17,.09,11))
		var craft=mesh(self,c.models.Shuttle,"",Vector3.ZERO,Vector3.ONE)
		deliveries.append([craft,deck,at])
		var wall=deck.translated_local(Vector3(-6.5,4,0)).rotated_local(Vector3.UP,PI/2)
		c.box("alloy",wall,Vector3.ZERO,Vector3(12,8,.52))
		for j in range(-3,4):
			c.box("dark",wall,Vector3(0,j,.28),Vector3(11.7,.88,.1))
		var bot=Node3D.new()
		add_child(bot)
		mesh(bot,c.models.Drone,"",Vector3.ZERO,Vector3.ONE)
		block(bot,"ice",Vector3(0,0,-.7),Vector3(.064,.064,.78))
		block(bot,"amber",Vector3(0,0,-1.08),Vector3(.66,.12,.1))
		service.append([bot,wall.translated_local(Vector3(0,0,1.46)),at])
		var walk=track.frame(at+52).translated_local(Vector3(0,11,0))
		c.span(walk,-.7,66,4,1.3)
		for side in [-1,1]:
			c.box("ice",walk,Vector3(0,-.21,2*side),Vector3(66,.13,.14))
			c.box("alloy",walk,Vector3(28*side,-12,0),Vector3(2,24,4))
			c.box("alloy",walk,Vector3(0,.89,2*side),Vector3(66,.075,.075))
			for j in range(-32,33,4):
				c.box("alloy",walk,Vector3(j,.43,2*side),Vector3(.08,.9,.08))
			for j in 4:
				var foot=walk.translated_local(Vector3(10*side-5+j*3,0,side*.72)).rotated_local(Vector3.UP,PI/2)
				var walker="Fan9" if (j+(1 if side>0 else 0))%2==0 and c.models.has("Fan9") else "Fan6"
				c.batch(walker,foot,Color(.18+j*.16,.31,.63,-1.17-j*.22-side*.09))
		c.flush_batches()
	for s in [160,810,1260,1920,2510,3400,4070,4550,5200,5720,6410,7190,8520,9100,9960,10400,11180,11970,12520]:
		for side in [-1,1]:
			var t=track.frame(s).translated_local(Vector3(side*26,-10 if side==1 else -4,0))
			if s in [9100,11180,8520,4070,7190,12520]: t=track.frame(s).translated_local(Vector3(0,-42 if s in [9100,11180] else 19,0)).rotated_local(Vector3.UP,side*1.27)
			if on_road(t,Vector3(12,4,196)): continue
			c.box("dark",t,Vector3.ZERO,Vector3(12,1.5,196))
			for lane in [-1,1]:
				c.box("ice",t,Vector3(5.8*lane,1,0),Vector3(.1,.1,196))
				for j in 14:
					var car=t.translated_local(Vector3(2.6*lane,1.55,0))
					var phase=(1+j*14+side*2)*lane
					c.batch("commuters",car.scaled_local(Vector3(2.1,.95,4.6)),Color(.14,.16,.21,phase))
					c.batch("commuters",car.translated_local(Vector3.UP*.66).scaled_local(Vector3(1.78,.58,2.68)),Color(.024,.057,.091,phase))
					for end in [-1,1]:
						var lamp=car.translated_local(Vector3(0,.12,end*2.31))
						c.batch("commuters",lamp.scaled_local(Vector3(1.85,.24,.2)),Color(3,.03,.02,phase) if end!=lane else Color(1,2,3,phase))
		c.flush_batches()
	for s in [1370,2390,4710,6610,8720,9320,10480,12090]:
		var t=track.frame(s).translated_local(Vector3(-24,8,0))
		c.batch("Garden",t)
		c.box("alloy",t,Vector3(0,-1,0),Vector3(18,2,12))
		for i in 40:
			var p=t.translated_local(Vector3(8.9,-.2,i*.23-4.5))
			c.batch("falls",p.scaled_local(Vector3(.18,.8+i%5,.16)),Color(.1,.62,1.2,i*1.41))
		c.mist(t.translated_local(Vector3(9,-14,0)),Vector3(6,12,12),.07)
		c.flush_batches()
	for s in [860,2910,4780,5900,6170,6790,9490,10810]:
		var t=track.frame(s).translated_local(Vector3(25,0,0))
		c.box("dark",t,Vector3(0,0,0),Vector3(2,56,2))
		var root=Node3D.new()
		add_child(root)
		root.transform=t.translated_local(Vector3(0,27,0))
		block(root,"amber",Vector3.ZERO,Vector3(19,.8,1.4))
		var elbow=Node3D.new()
		root.add_child(elbow)
		elbow.position=Vector3(-9,0,0)
		block(elbow,"alloy",Vector3(0,-4,0),Vector3(.8,8,.8))
		block(elbow,"ice",Vector3(0,-8,0),Vector3(2,.8,1.3))
		mesh(root,SphereMesh.new(),"alloy",Vector3(5,2,0),Vector3(7,1,7)).rotation.z=.63
		industry.append([root,elbow,t])
		c.flush_batches()
func animate_industry(s):
	for part in industry:
		if part[0].position.distance_squared_to(race.player.position)>190000: continue
		part[0].transform=part[2].translated_local(Vector3(0,27,0)).rotated_local(Vector3.UP,clock*.61)
		part[1].rotation.x=.87*sin(clock*1.7)
	var line=""
	for point in SHOWS:
		if s>point-175 and s<point+65: line=SHOWS[point]+" ahead"
	if line!=announcement:
		announcement=line

var pods=[]
var carrier
var venue_audio=[]
var fins=[]
var sculpture=[]
func vistas():
	# Bioluminescent medusae above a row of tide pools.
	var bell=SphereMesh.new()
	bell.radial_segments=32
	bell.rings=14
	bell.is_hemisphere=true
	bell.material=ShaderMaterial.new()
	bell.material.shader=preload("res://medusa.gdshader")
	c.models.Bell=bell
	for j in 9:
		var t=track.frame(1370+j*11)
		var d=1 if j%2 else -1
		var jelly=t.translated_local(Vector3(9*d,14+5*sin(j*1.3),0))
		c.batch("Bell",jelly.scaled_local(Vector3(14,8,14)))
		c.hoop(jelly.rotated_local(Vector3.RIGHT,PI/2),6.8,"pink",.24)
		for k in 14:
			var tendril=jelly.rotated_local(Vector3.UP,TAU*k/14)
			var dye=Color(.13,1.42,2.8,k) if k%3 else Color(2.9,.14,.92,k)
			c.batch("Ribbon",tendril.scaled_local(Vector3(1,5.4+2.2*cos(k),1)),dye)
		c.box("water",t,Vector3(19*d,.45,0),Vector3(13,.9,23))
		if j%3==0: c.flood(t,Color("a439ff"))
	c.flush_batches()
	# Mirror-side open-air stage. Animated equalizer reflected across the road.
	stands(3260)
	for j in 50:
		var t=track.frame(3220+j*2)
		c.box("dark",t,Vector3(23.4,-4.6,0),Vector3(1,10.6,2.1))
		c.louvres(t.translated_local(Vector3(22.7,.8,0)),16,2.)
		if j%8==4 and j<44: c.truss(t,-16.6,22.8,24.2,"pink" if j%16==4 else "ice")
		if j%20==0: c.flood(t,Color("bf2683"))
	# The rings hang on rods from their own pair of trusses.
	var hung=track.frame(3280)
	for z in [0.,6.8]:
		c.truss(hung.translated_local(Vector3(0,0,z)),-16.6,22.8,25.6,"ice")
		for x in [-1.6,7.6]: c.beam("Duct",hung*Vector3(x,25.6,z),hung*Vector3(x,(18.4 if z==0. else 21.6),z),.12,.12)
	var stage=track.frame(3280).translated_local(Vector3(3,15,0))
	for k in 5: c.hoop(stage.translated_local(Vector3.BACK*k*1.7),6+k*.7,"pink" if k%2 else "ice",.43)
	label(self,"E C H O",Vector3.ZERO,.042).transform=stage.translated_local(Vector3.BACK*4)
	c.flush_batches()
	# Pneumatic freight crossings, with transparent pressure tubes.
	var pipe=CylinderMesh.new()
	pipe.top_radius=3.7
	pipe.bottom_radius=3.7
	pipe.height=196
	pipe.material=StandardMaterial3D.new()
	pipe.material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	pipe.material.albedo_color=Color(.15,.67,.86,.19)
	pipe.material.roughness=.18
	for at in [850,2010,4850,4880,4910,6000,7380,9460,10430,12310]:
		var t=track.frame(at).translated_local(Vector3(0,13+at%3*4,0)).rotated_local(Vector3.UP,.24-at%3*.23)
		mesh(self,pipe,"",Vector3.ZERO,Vector3.ONE).transform=t.rotated_local(Vector3.BACK,PI/2)
		for i in range(-8,9):
			var cuff=t.translated_local(Vector3(i*12,0,0)).rotated_local(Vector3.UP,PI/2)
			c.hoop(cuff,3.8,"alloy",.54)
			c.hoop(cuff.translated_local(Vector3.BACK*.45),3.8,"amber",.19)
		for d in [-1,1]:
			c.box("alloy",t,Vector3(d*66,-31,0),Vector3(5,58,7))
			c.box("ice",t,Vector3(0,d*3.7,0),Vector3(196,.21,.4))
		for j in 5:
			var pod=mesh(self,c.models.Train,"",Vector3.ZERO,Vector3.ONE)
			pod.transform=t
			pods.append([pod,t,j,1 if at%4 else -1])
		c.flush_batches()
	# A heavy lift carrier descends to a pair of runway lights.
	carrier=Node3D.new()
	add_child(carrier)
	mesh(carrier,c.models.Shuttle,"",Vector3.ZERO,Vector3.ONE*4)
	for d in [-1,1]:
		block(carrier,"dark",Vector3(d*16,0,0),Vector3(6,4,30))
		for k in 5:
			block(carrier,"amber",Vector3(d*16,k*.58-1.3,15.1),Vector3(4.8,.22,.18))
		block(carrier,"red",Vector3(d*16,2.2,13),Vector3(1,.6,2))
		block(carrier,"ice",Vector3(d*16,-2.1,0),Vector3(2,.28,12))
		for z in [-10,10]:
			var engine=Vector3(d*16,-2,z)
			mesh(carrier,CylinderMesh.new(),"alloy",engine,Vector3(3.7,1.4,3.7))
			mesh(carrier,CylinderMesh.new(),"ice",engine-Vector3.UP*1.5,Vector3(3,.23,3))
		for j in 16:
			var t=track.frame(6340+j*7)
			c.box("amber",t,Vector3(d*13,1.8,0),Vector3(2,.25,3))
			c.box("dark",t,Vector3(d*16,0,0),Vector3(8,3,7.1))
			if j%4==0: c.mist(t.translated_local(Vector3(d*14,3,0)),Vector3(8,9,26),.107)
	c.flush_batches()
	# A wave of hinged bridge leaves locks overhead.
	for j in 25:
		var at=9940+j*5
		var t=track.frame(at)
		for d in [-1,1]:
			var hinge=Node3D.new()
			add_child(hinge)
			fins.append([hinge,t.translated_local(Vector3(14*d,9,0)),at,d])
			block(hinge,"alloy",Vector3(-7*d,0,0),Vector3(14,1,3))
			block(hinge,"amber" if j%4 else "ice",Vector3(-7*d,-.6,1.42),Vector3(14,.31,.36))
			c.box("dark",t,Vector3(14*d,1,0),Vector3(3,18,3))
			c.box("ice",t,Vector3(12.4*d,5,0),Vector3(.33,8,.53))
	c.flush_batches()
	# Reflecting plaza, orbital sculpture and fans of water.
	var jets=SurfaceTool.new()
	jets.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in 6:
		var t=track.frame(11630+j*17)
		for d in [-1,1]:
			c.box("water",t,Vector3(d*21,.62,0),Vector3(17,1,17.2))
			c.batch("Garden",t.translated_local(Vector3(d*29,1,0)))
			for k in range(-3,4):
				var arc=[]
				for h in 19:
					var u=h/18.
					arc.append(t*Vector3(d*(24-10*u),1+(33-k*k*2)*u*(1-u),k*1.4))
				_jet(jets,arc,j*.37+k*.13+d*.5)
			c.mist(t.translated_local(Vector3(d*14.5,1.5,0)),Vector3(6,5,15),.05)
		var crown=t.translated_local(Vector3(0,18,0))
		var ring=TorusMesh.new()
		ring.inner_radius=8.2
		ring.outer_radius=9
		sculpture.append([mesh(self,ring,"amber" if j%2 else "ice",Vector3.ZERO,Vector3.ONE),crown,j])
	var fans=MeshInstance3D.new()
	fans.mesh=jets.commit()
	fans.material_override=ShaderMaterial.new()
	fans.material_override.shader=preload("res://fountain.gdshader")
	fans.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fans.extra_cull_margin=2.
	fans.visibility_range_end=420.
	add_child(fans)
	c.flush_batches()
	for cue in [[632,"crowd",.82],[1540,"drive",.86],[2780,"crowd",1.24],[3920,"plasma",.39],[10960,"air",.75],[12210,"air",.69],[1410,"air",1.72],[3260,"crowd",1.02],[4870,"drive",1.5],[6390,"plasma",.52],[10000,"drive",.68],[11670,"air",2.1]]:
		var sound=AudioStreamPlayer3D.new()
		sound.stream=race.sound._read(cue[1],true)
		sound.pitch_scale=cue[2]
		sound.bus="SFX"
		sound.unit_size=36
		sound.max_distance=185
		sound.volume_db=-9
		sound.position=track.frame(cue[0])*Vector3(5,12,0)
		add_child(sound)
		venue_audio.append(sound)
	quays()

func animate_vistas(s):
	for cue in venue_audio:
		var near=cue.position.distance_squared_to(race.player.position)<40000
		if near!=cue.playing: cue.playing=near
	var cam=get_viewport().get_camera_3d()
	var cam_pos=cam.global_position if cam else Vector3.ZERO
	for p in pods:
		if cam and p[1].origin.distance_squared_to(cam_pos)>722500.: continue
		var x=fposmod(clock*39+p[2]*39,195)-97.5
		p[0].transform=p[1].translated_local(Vector3(x*p[3],0,0)).rotated_local(Vector3.UP,-PI*.5*p[3])
	carrier.transform=track.frame(6410).translated_local(Vector3(0,34-20*smoothstep(6160.,6390.,s),0)).rotated_local(Vector3.UP,.27).rotated_local(Vector3.RIGHT,-.14)
	for f in fins:
		f[0].visible=abs(s-f[2])<520
		if f[0].visible: f[0].transform=f[1].rotated_local(Vector3.BACK,-f[3]*1.44*smoothstep(25.,91.,f[2]-s))
	for part in sculpture:
		part[0].transform=part[1].rotated_local(Vector3.BACK,clock*.56+part[2]*.67).rotated_local(Vector3.RIGHT,.61)

func quays():
	for at in [620,1520,2780,3950]:
		for d in [-1,1]:
			var t=track.frame(at).translated_local(Vector3(d*17,0,0))
			c.box("dark",t,Vector3(0,-1,0),Vector3(10,3,38))
			c.batch("Shuttle",t.translated_local(Vector3(-.3*d,1.36,9)).scaled_local(Vector3.ONE*.45))
			for j in 5:
				var unit=t.translated_local(Vector3(0,2,j*-2))
				c.box("alloy",unit,Vector3.ZERO,Vector3(2,3,1.9))
				c.box("pink" if j%2 else "ice",unit,Vector3(-d,0,0),Vector3(.15,1.8,1.46))
				for k in 4: c.box("dark",unit,Vector3(-1.1*d,k*.39-.89,0),Vector3(.18,.08,1.6))
			for k in 4: c.box("alloy",t,Vector3(d*4,k*.6+1,0),Vector3(.54,.54,38))
		c.flush_batches()
	for at in [9390,10960,12210]:
		var t=track.frame(at)
		for d in [-1,1]:
			c.box("water",t,Vector3(72*d,-5,0),Vector3(118,1,160)) # longer, and the bend before 10960 runs into it
			for j in 4:
				var ship=t.translated_local(Vector3(d*(27+14*j),-3,j*49-75))
				if on_road(ship.translated_local(Vector3(0,3,0)),Vector3(9,10,36)): continue
				c.box("dark",ship,Vector3.ZERO,Vector3(9,4,36))
				c.box("alloy",ship,Vector3(0,4,9),Vector3(7,6,7))
				c.box("amber",ship,Vector3(0,5,9),Vector3(7.2,.74,7.3))
				for k in 5: c.box("red" if k%2 else "alloy",ship,Vector3(0,3.5,k*4-14),Vector3(8,3,3.8))
		c.flush_batches()

# Approach strobes converge on the high docks. The front of each storm
# lies hundreds of metres beyond the foreground crossing.
# A firework shell: 120 stars spread evenly over a sphere, each a ribbon that firework.gdshader lays along its path.
func _shell()->ArrayMesh:
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 120:
		var y=1.-(i+.5)/60.
		var a=i*2.39996
		st.set_normal(Vector3(cos(a)*sqrt(1.-y*y),y,sin(a)*sqrt(1.-y*y)))
		st.set_uv2(Vector2(fposmod(i*.618,1.),fposmod(i*.755,1.)))
		for k in 12:
			for uv in [Vector2(-1,0),Vector2(1,0),Vector2(-1,1),Vector2(-1,1),Vector2(1,0),Vector2(1,1)]:
				st.set_uv(Vector2(uv.x,(k+uv.y)/12.))
				st.add_vertex(Vector3.ZERO)
	var mat=ShaderMaterial.new()
	mat.shader=preload("res://firework.gdshader")
	st.set_material(mat)
	return st.commit()

# One ribbon along a jet's arc; fountain.gdshader turns it to the camera.
func _jet(st:SurfaceTool,arc:Array,seed_value:float):
	var last=arc.size()-1
	for i in last:
		for k in [[0,-1],[0,1],[1,-1],[1,-1],[0,1],[1,1]]:
			var at=i+k[0]
			st.set_normal((arc[mini(at+1,last)]-arc[maxi(at-1,0)]).normalized())
			st.set_uv(Vector2(k[1],float(at)/last))
			st.set_uv2(Vector2(seed_value,0))
			st.add_vertex(arc[at])

# Does the racing road pass through a box of this size? Placed off one stretch, a long piece can meet the
# next bend, and which bends do depends on the course seed.
func on_road(t:Transform3D,size:Vector3)->bool:
	var inv:=t.affine_inverse()
	for s in range(0,13200,4):
		var f:Transform3D=track.frame(s)
		if f.origin.distance_squared_to(t.origin)>size.length_squared()+900.: continue
		for x in [-11.5,0.,11.5]:
			for y in [0.,2.5,5.]:
				var q:Vector3=(inv*(f*Vector3(x,y,0))).abs()
				if q.x<size.x*.5+1. and q.y<size.y*.5+1. and q.z<size.z*.5+2.: return true
	return false

func road_near(p:Vector3,reach:float)->bool:
	for s in range(0,13200,20):
		var q=track.frame(s).origin
		if Vector2(q.x-p.x,q.z-p.z).length()<reach: return true
	return false

func horizon():
	for at in [1190,3960,5580,8340,9710,11900]:
		var t=track.frame(at)
		var sky=Transform3D(Basis.IDENTITY,t.origin)
		for d in [-1,1]:
			# Stand the cluster off until no stretch of road comes near its crossbar.
			var off=386
			while off<1200 and road_near(sky*Vector3(d*off,36,-425),165.): off+=40
			var tower=sky.translated_local(Vector3(d*off,36,-425))
			for k in range(-2,3):
				var f=tower.translated_local(Vector3(37*k,19*sin(k*2.),0))
				c.box("dark",f,Vector3(0,-118,0),Vector3(25,310,55))
				c.box("alloy",f,Vector3(0,42,0),Vector3(14,24,32))
				c.box("red",f,Vector3(0,56,0),Vector3(5,4,8))
			c.box("alloy",tower,Vector3(0,20,0),Vector3(233,12,74))
			for h in [15,25]: c.box("amber",tower,Vector3(0,h,38),Vector3(228,2,1))
			for j in 18:
				var b=tower.translated_local(Vector3(-d*j*6,29+j*2,11*j+42))
				c.batch("pulse",b.scaled_local(Vector3(2.5,1.5,2.5)),Color(.32,1.45,2.7,j))
		c.flush_batches()
	for at in [2010,3900,7080,11700]:
		var base=track.frame(at).origin
		for i in 3:
			var p=base+Vector3(-138+i*53,160,-484)
			for j in 14:
				var q=p+Vector3(14*sin(i*7+j*3.9),-10,3*cos(j))
				c.beam("storm",p,q,1.65,1.65)
				p=q
		c.flush_batches()
