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

func mesh(parent,shape,mat,pos,dimensions):
	var n=MeshInstance3D.new()
	n.mesh=shape
	if mat!="": n.material_override=c.mats[mat]
	n.position=pos
	n.scale=dimensions
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(n)
	return n
func block(parent,mat,pos,dimensions):
	return mesh(parent,c.cube,mat,pos,dimensions)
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
	for i in 76:
		var n=Node3D.new()
		add_child(n)
		fleet.append(n)
		var kind=i%4
		if i<4:
			mesh(n,c.models.Drone,"",Vector3.ZERO,Vector3.ONE*1.35)
			block(n,"red",Vector3(0,-.16,.47),Vector3(.19,.16,.16))
		else:
			mesh(n,c.models.Shuttle if kind==0 else c.models.Train,"",Vector3.ZERO,Vector3.ONE*[.41,.29,.48,.21][kind])
			for d in [-1,1]:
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
				for d in [-1,1]:
					var p=Vector3(d*12,1,0)
					for j in 16:
						var v=Vector3(sin(j*7.1+d)*6,5,0)
						var bolt=block(node,"white",p+v*.5,Vector3(.71,v.length(),.68))
						bolt.rotation.z=-atan2(v.x,v.y)
						p+=v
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
				for j in 36:
					var bird=Node3D.new()
					node.add_child(bird)
					for d in [-1,1]:
						var wing=block(bird,"pink" if j%4==0 else "ice",Vector3(d*.69,0,0),Vector3(1.55,.13,.38))
						wing.rotation.y=d*.38
			8860:
				for j in 6:
					var t=track.frame(s+j*18)
					c.hoop(t,23+j*.9,"alloy",1.6)
					c.hoop(t,22+j*.9,"ice" if j%2 else "pink",.34)
				c.flush_batches()
				tickers.append(label(node,"LIVE",Vector3(0,10,0),.035))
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
				for i in 5:
					var burst=Node3D.new()
					node.add_child(burst)
					burst.position=Vector3((i-2)*13,12+i%2*6,6-i*5)
					for j in 32:
						var ray=block(burst,["amber","ice","pink"][i%3],Vector3.ZERO,Vector3(.14,2.3,.14))
						ray.rotation.z=j*TAU/32.
						ray.position=ray.basis.y.normalized()*(7+sin(j*23)*1.8)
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
	for d in [-1,1]:
		for j in 8:
			var t=track.frame(s+j*8)
			for h in 4:
				c.box("dark",t,Vector3(d*(15+h*2),h*1.4,0),Vector3(2.1,2,8))
				c.box("pink" if d==1 else "ice",t,Vector3(d*(13.91+h*2),h*1.4+.8,0),Vector3(.12,.18,8))
				for i in 9:
					var p=t.translated_local(Vector3(d*(15+h*2),h*1.4+1.8,i*.88-3.6))
					c.batch("fans",p.scaled_local(Vector3(.41,1.32,.38)),Color(.03+i*.025,.08,h*.095,.3+i+j+h))
					c.batch("fans",p.translated_local(Vector3(0,.83,0)).scaled_local(Vector3(.33,.34,.32)),Color(.43,.27,.22,.3+i+j+h))
					c.batch("fans",p.translated_local(Vector3(-d*.26,.69,0)).rotated_local(Vector3.RIGHT,.5).scaled_local(Vector3(.085,.83,.085)),Color(.14,.4+i*.08,1.4,.3+i+j+h))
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
	var count=[12,42,76][opt.get("Traffic",2)]
	for i in fleet.size():
		var n=fleet[i]
		n.visible=i<count
		if not n.visible: continue
		var d=1 if i%2 else -1
		if i<4:
			n.transform=track.frame(s+14+i*2+sin(clock*2+i)*4).translated_local(Vector3(d*(7+i*.78),5+sin(clock*3+i)+track.air_height(s),0))
			n.look_at(race.player.position)
		else:
			var at=fposmod(i*91.+clock*(31.+i%4*7.)*d-s,510.)-64.
			var t=track.frame(clampf(s+at,0.,13000.))
			n.transform=t.translated_local(Vector3(d*(16+i%6*4)+sin(clock+i)*3,5+i%7*3,0)).rotated_local(Vector3.UP,PI if d<0 else 0.).rotated_local(Vector3.BACK,.25*sin(clock+i))
	for pair in lights:
		var a=pair[1]
		pair[0].visible=a.origin.distance_squared_to(race.player.position)<210000
		if pair[0].visible:
			pair[0].transform=a.rotated_local(Vector3.BACK,pair[2]*(.5+.45*sin(clock+a.origin.z))).translated_local(Vector3(0,35,0)).scaled_local(Vector3(.11,70,.11))
	active=""
	var reduced=opt.get("Reduced flash",0)
	for anchor in shows:
		var show=shows[anchor]
		var phase=(s-anchor)/95.
		show.visible=phase> -4 and phase<1.3
		if not show.visible: continue
		if absf(phase)<1.: active=SHOWS[anchor]
		var base=track.frame(anchor+47)
		match anchor:
			485:
				for j in 3:
					show.get_child(j).position=Vector3(phase*29+(j-1)*12,8+abs(j-1)*3+sin(clock*5),-j*5)
					show.get_child(j).rotation.z=sin(phase)*.48
					beacons[j].visible=reduced or sin(clock*15+j)>.0
			2050:
				for dot in show.get_children():
					dot.position=dot.get_meta("home")+Vector3(sin(dot.get_index()),cos(dot.get_index()),0)*28*smoothstep(.05,.55,phase)
			3970:
				show.visible=absf(phase)<.85 and (reduced or absf(phase)<.29 or cos(phase*18)>-.35)
				if show.visible and not reduced: c.get_parent().sun.light_energy+=.86
			6070: show.get_child(-1).position=Vector3(17*sin(phase*1.6),13+3*cos(phase),0)
			7210:
				for bird in show.get_children():
					var j=bird.get_index()
					bird.position=Vector3(phase*42+sin(j*8.)*17,10+sin(j)*6+phase*9,-j*.64)
					for wing in bird.get_children(): wing.rotation.z=signf(wing.position.x)*sin(clock*11+j)*.84
			8860:
				var order=[]
				for j in 5: order.append([race._ai_s[j],race.NAMES[j]])
				order.append([s,"YOU"])
				order.sort_custom(func(a,b):return a[0]>b[0])
				tickers[0].text="01  %s     02  %s     03  %s"%[order[0][1],order[1][1],order[2][1]]
			10185:
				show.transform=base.translated_local(Vector3(phase*31,14,6)).rotated_local(Vector3.UP,.24)
				tickers[1].text=["A U R O R A","FLY   /   62"][int(clock)%2]
			11230: show.transform=base.translated_local(Vector3(phase*69,16+phase*4,13)).rotated_local(Vector3.BACK,-phase*.24)
			12890:
				for burst in show.get_children():
					var p=fposmod(phase*.87+burst.get_index()*.23+.5,1.)
					burst.scale=Vector3.ONE*maxf(.01,p*1.74)
					burst.visible=p<.98 and not reduced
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
	for s in [160,810,1260,1920,2510,3400,4070,4550,5200,5720,6410,7190,8520,9100,9960,10400,11180,11970,12520]:
		for side in [-1,1]:
			var t=track.frame(s).translated_local(Vector3(side*26,-10 if side==1 else -4,0))
			if s in [9100,11180,8520,4070,7190,12520]: t=track.frame(s).translated_local(Vector3(0,-42 if s in [9100,11180] else 19,0)).rotated_local(Vector3.UP,side*1.27)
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
						c.batch("commuters",lamp.scaled_local(Vector3(1.85,.24,.2)),Color(3,.03,.02,phase) if end==lane else Color(1,2,3,phase))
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
		if line!="" and race.controls.options.get("Announcer",0) and not race._demo and DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH):
			var voices=DisplayServer.tts_get_voices_for_language("en")
			if voices.size()>0: DisplayServer.tts_speak(line,voices[0],race.controls.options.Master*6,1.,1.12)
