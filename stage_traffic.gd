extends Node3D
## Independent patrols and transfers. Distances identify the centre of a work area.
## The elapsed race clock keeps movement independent of car speed and resets on restart.
const STATIONS = {
	"preserve": {
		"Seeder":[460,1240,2020,3050,4070,5270,6180,7010,8310,9190,10090,11580,12560],
		"Lift":[860,2620,4450,5840,7430,8880,10250,12080],
	},
	"ocean": {
		"Lift":[560,1630,2490,3170,10800,11640,12590],
		"Survey":[3880,4890,5620,6330,7300,8070,8920,9440],
	},
	"moon": {
		"Hopper":[580,1540,2290,3230,4050,4960,5780,6690,7200,8220,9160,10040,11270,12070,12780],
		"Tug":[1040,2860,4550,6140,7910,9470,10570,11830],
	},
	"hekla": {
		"Lift":[570,1320,2060,5580,6090,6900,7590,7990,11220,11980,12750],
		"Inspector":[3110,3640,4110,4530,4980,8520,9060,9610],
	},
	"orbit": {
		"Lift":[490,1320],
		"Tug":[3800,4690,5490,6260,7130,8050,8830,9700,10420,11920,12600],
	},
}
var patrols := []
var detailed := true

func part(parent:Node3D, mesh:Mesh, offset:=Vector3.ZERO) -> MeshInstance3D:
	var body:=MeshInstance3D.new()
	body.mesh=mesh
	body.position=offset
	body.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(body)
	return body

func build(route, world):
	var fleet:=preload("res://fleet.glb").instantiate()
	var meshes:={}
	for body in fleet.find_children("*","MeshInstance3D",true,false):
		meshes[body.name]=body.mesh
	var native:={"Seeder":"Drone_Seeder","Hopper":"Drone_Hopper"}
	for kind in STATIONS[route.stage]:
		var id:String=native.get(kind,kind)
		var model:Mesh=world.models[id] if native.has(kind) else meshes["Survey" if kind=="Inspector" else id]
		var index:=0
		for station in STATIONS[route.stage][kind]:
			var base:Transform3D=route.frame(station)
			var height:float=route.air_height(station)
			var span:=55.
			var speed:=.56
			var size:=1.
			var count:=1
			match kind:
				"Seeder":
					height+=11.
					span=27.
					size=2.5
					count=5
				"Hopper":
					height+=16.
					span=29.
					size=2.
					count=3
				"Lift":
					height+=24. if route.stage!="hekla" else 29.
					span=75.
					count=2 if index%3==0 else 1
				"Survey":
					height+=20.
					speed=.24
					size=.83
				"Inspector":
					height+=9.
					span=10.
					size=.23
					speed=.73
				"Tug":
					height+=44. if route.stage=="moon" else 32.
					span=132.
					speed=.46
					size=1.4
			var group:=Node3D.new()
			add_child(group)
			group.transform=base.translated_local(Vector3.UP*height)
			group.visible=false
			var fans:=[]
			for i in count:
				var craft:=Node3D.new()
				group.add_child(craft)
				part(craft,model)
				if world.models.has(id+"_glass"): part(craft,world.models[id+"_glass"])
				if kind=="Lift":
					for side in [-1,1]:
						fans.append(part(craft,meshes.Fan,Vector3(side*8,1.2,1)))
				craft.scale=Vector3.ONE*size
			patrols.append({"at":station,"node":group,"kind":kind,"span":span,"speed":speed,
				"side":1 if index%2 else -1,"fans":fans})
			index+=1
	make_escorts(route,world,meshes)
	fleet.free()

func update(distance:float,seconds:float):
	pass_flight(distance,seconds)
	for p in patrols:
		var group:Node3D=p.node
		var ahead:float=p.at-distance
		group.visible=ahead > -220. and ahead < (870. if detailed else 480.)
		if not group.visible: continue
		var angle:float=p.speed*seconds+p.at*.084
		for i in group.get_child_count():
			var craft:Node3D=group.get_child(i)
			craft.visible=detailed or i==0
			if not craft.visible: continue
			var a:=angle-i*(.52 if p.kind=="Lift" else .39)
			var x:float=p.side*p.span
			var z:float=p.span*.54
			var rise:=2.3*sin(2.*a+i)
			var roll:float=-p.side*.22
			match p.kind:
				"Inspector":
					rise=1.1*sin(2.*a)
				"Seeder":
					z+=i*2.
					rise+=i*.65
				"Hopper":
					# Alternating low-gravity survey hops stay outside the transport tube.
					x*=.25
					rise=17.*absf(sin(a)) + i*2.
				"Tug":
					roll=.42*sin(a*.5)
					rise=5.*sin(a)
			var lateral:=x*sin(a)
			if p.kind=="Hopper": lateral+=p.side*28.
			craft.position=Vector3(lateral,rise,z*cos(a))
			craft.rotation=Vector3(.07*cos(2.*a),atan2(-x*cos(a),z*sin(a)),roll)
		for fan in p.fans: fan.rotation.y=seconds*17.*signf(fan.position.x)

# The player catches up with each flight, passes it and leaves it behind.
# Reuse one pair per route. The travel windows are separated by empty track.
const PASSES = {
	"preserve":["Drone_Seeder",3.1,16.,10.5,[1060,3270,5560,7410,9240,11960]],
	"ocean":["Survey",.67,22.,8.,[4210,5960,7710,9390]],
	"moon":["Drone_Hopper",2.6,22.,12.,[1080,3170,5410,7470,9470,12200]],
	"hekla":["Survey",.42,16.,9.,[1220,3900,5880,7690,12100]],
	"orbit":["Tug",.67,35.,16.,[4820,6780,8660,10480,12510]],
}
var route_path
var escorts: Array[Node3D]=[]

func make_escorts(route, world, meshes):
	route_path=route
	var spec:Array=PASSES[route.stage]
	var id:String=spec[0]
	for i in 2:
		var craft:=Node3D.new()
		add_child(craft)
		craft.visible=false
		part(craft,meshes[id] if meshes.has(id) else world.models[id])
		if world.models.has(id+"_glass"): part(craft,world.models[id+"_glass"])
		escorts.append(craft)

func pass_flight(distance:float,seconds:float):
	var spec:Array=PASSES[route_path.stage]
	var marks:Array=spec[4]
	var leg:=-1
	for j in marks.size():
		if distance>marks[j]-1040. and distance<marks[j]+430.:
			leg=j
			break
	for i in escorts.size():
		var craft:=escorts[i]
		craft.visible=leg>=0 and (i==0 or detailed)
		if not craft.visible: continue
		var remaining:float=marks[leg]-distance
		var at:=distance+remaining*.41+i*33.
		var f:Transform3D=route_path.frame(at)
		var side:=1. if (leg+i)%2==0 else -1.
		var bank:=sin(seconds*1.3+i*PI)
		var x:float=spec[2]+2.*bank
		var y:float=spec[3]+i*4.+1.2*cos(seconds*1.3+i*PI)
		# The glacier maintenance lane runs inside the ribs.
		if route_path.stage=="hekla" and marks[leg]==3900:
			x=9.+bank
			y=7.5+i*1.8
		else:
			y+=smoothstep(550.,1040.,remaining)*85.
		y+=route_path.air_height(at)
		craft.transform=f.translated_local(Vector3(side*x,y,0)).rotated_local(
			Vector3.BACK,bank*.18*side).scaled_local(Vector3.ONE*spec[1])
