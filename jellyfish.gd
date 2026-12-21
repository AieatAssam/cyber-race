extends RefCounted
## A moon jelly: a thin bell, four ruffled oral arms and hair-fine tentacles in one mesh.
## UV.y runs from the crown to the lip and down each limb; UV2.x is 0 bell, 1 arm, 2 tentacle.
static func mesh(radius: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quad := func(a: Array, b: Array, part: float): # each row: [left, right, u0, u1, v]
		for c in [[a,0],[a,1],[b,0],[b,0],[a,1],[b,1]]:
			st.set_uv(Vector2(c[0][2+c[1]],c[0][4]))
			st.set_uv2(Vector2(part,0))
			st.add_vertex(c[0][c[1]]*radius)
	for i in 28:
		var last := []
		for j in 12:
			var v := j/11.
			var row := []
			for k in 2:
				var a := TAU*(i+k)/28.
				var bend := v*1.95 # past the widest point, so the lip tucks under
				row.append(Vector3(cos(a)*sin(bend),.66*cos(bend),sin(a)*sin(bend)))
			row.append_array([i/28.,(i+1)/28.,v])
			if last: quad.call(last,row,0.)
			last=row
	for i in 4:
		var out := Vector3.RIGHT.rotated(Vector3.UP,TAU*(i+.5)/4.)
		var side := out.cross(Vector3.UP)
		var last := []
		for j in 22:
			var v := j/21.
			var p := out*(.16+.12*sin(v*5.+i))+Vector3.UP*(.35-v*2.3)
			var w := .2*(1.-v*.8)
			var frill := out*.09*sin(j*.95+i*2.)
			var row := [p-side*w+frill,p+side*w-frill,0.,1.,v]
			if last: quad.call(last,row,1.)
			last=row
	for i in 24:
		var out := Vector3.RIGHT.rotated(Vector3.UP,TAU*i/24.)
		var side := out.cross(Vector3.UP)*.011
		var last := []
		for j in 12:
			var v := j/11.
			var p := out*(.95-.25*v)+Vector3.DOWN*(.22+v*(2.1+.9*sin(i*2.4)))
			var row := [p-side*(1.-.6*v),p+side*(1.-.6*v),0.,1.,v]
			if last: quad.call(last,row,2.)
			last=row
	st.generate_normals()
	var mat := ShaderMaterial.new()
	mat.shader=load("res://jellyfish.gdshader")
	st.set_material(mat)
	return st.commit()
