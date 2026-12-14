extends Node3D
# Camera-space monocoque, recessed digital binnacle and steering yoke.
var wheel=Node3D.new()
var readout=Label3D.new()
func _ready():
	var city=get_parent().get_parent().get_parent().get_node("City")
	add_child(wheel)
	wheel.position=Vector3(0,-.338,-.42)
	for key in ["Cabin","Yoke"]:
		var n=MeshInstance3D.new()
		n.mesh=city.models[key]
		n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(wheel if key=="Yoke" else self).add_child(n)
	readout.position=Vector3(0,-.342,-.51)
	readout.font_size=60
	readout.pixel_size=.001
	readout.modulate=Color("afffff")
	add_child(readout)


func _process(_dt):
	var race=get_parent().get_parent()
	visible=race.bonnet and not race.finished
	if visible:
		scale.y=tan(deg_to_rad(get_parent().fov*.5))*.92
		wheel.rotation.z=-race._steer*.39
		readout.text="%03d"%roundi(race.speed*3.6)

