extends MeshInstance3D
# One road decal per car, batched into a single surface.
var lights := ShaderMaterial.new()

func _init():
	lights.shader=preload("res://launch_grid.gdshader")
	material_override=lights
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func build(race):
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var field=[race.player] if race.trial else [race.player]+race.opponents
	for i in field.size():
		var car=field[i]
		var pose: Transform3D=car.transform
		var hue: Color=race.trail_color if i==0 else car.accent
		st.set_color(Color(hue.r,hue.g,hue.b,float(i)/5.))
		for corner in [0,1,2,0,2,3]:
			var x:=1.84 if corner==1 or corner==2 else -1.84
			var z:=3.3 if corner>=2 else -3.3
			st.set_uv(Vector2(x,z))
			st.add_vertex(pose*Vector3(x,.025,z))
	mesh=st.commit()
	update(race)

func update(race):
	visible=race.elapsed<.75 and not race.finished
	if not visible: return
	lights.set_shader_parameter("clock_s",race.countdown if race.countdown>0. else -race.elapsed)
	lights.set_shader_parameter("motion",1.-race.controls.options.get("Reduced motion",0))
	lights.set_shader_parameter("pulse",1.-race.controls.options.get("Reduced flash",0))
