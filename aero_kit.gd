extends RefCounted
# Sections in model coordinates (half-span, elevation, tail distance, half chord,
# half thickness). Loft both sides together, with a recessed luminous trailing edge.
const SPAN := 6
const SECTION: Array[Vector2] = [Vector2(1.,0.),Vector2(.97,.3),Vector2(.88,.6),Vector2(.72,.84),Vector2(.5,.97),Vector2(.24,1.),
	Vector2(-.15,.82),Vector2(-.55,.5),Vector2(-.93,.18),Vector2(-1.,-.22),Vector2(-.5,-.5),Vector2(0.,-.68),Vector2(.52,-.72),Vector2(.82,-.5),Vector2(.96,-.25)]
const LAMP := 8 # the section face that glows along the trailing edge
var shell: SurfaceTool
var light: SurfaceTool

var parts := []
var pivot := Vector3.ZERO

# Rows are splined along the span and the tip is drawn in, so no station shows as a kink.
func foil(rows: Array,side: float):
	var last := []
	var ends := maxi(rows.size()-1,1)
	for k in ends*SPAN+1:
		var t := k/float(ends*SPAN)
		var i := mini(k/SPAN,ends-1)
		var row := []
		for c in 5: row.append(cubic_interpolate(rows[i][c],rows[i+1][c],rows[maxi(i-1,0)][c],rows[mini(i+2,ends)][c],k/float(SPAN)-i))
		var taper := sqrt(1.-pow(clampf((t-.8)/.2,0.,.985),2.))
		var center := Vector3(row[0]*side,row[1],-row[2])-pivot
		var ring := []
		for p in SECTION: ring.append(center+Vector3(0,p.y*row[4],p.x*row[3])*taper)
		if last.is_empty():
			for j in range(1,SECTION.size()-1): face(shell,ring[0],ring[j+1],ring[j],side)
		else:
			for j in SECTION.size():
				var n := (j+1)%SECTION.size()
				var surface := light if j==LAMP else shell
				face(surface,last[j],last[n],ring[n],side)
				face(surface,last[j],ring[n],ring[j],side)
		last=ring
	for j in range(1,SECTION.size()-1): face(shell,last[0],last[j],last[j+1],side)

func face(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,side: float):
	st.add_vertex(a)
	st.add_vertex(b if side>0 else c)
	st.add_vertex(c if side>0 else b)

# Rolled fender lips with a luminous reveal above the tyre.
func fairings(wide: bool):
	for side in [-1.,1.]:
		for axle in [-1.48,1.49]:
			var last := []
			for i in 29:
				var t := i/28.
				var a := lerpf(-1.33,1.33,t)
				var taper := sin(t*PI)
				var x := (1.39 if wide else 1.31)-.18*(1.-taper)
				var ring := []
				for profile in [Vector2(-.45,.46),Vector2(-.32,.54),Vector2(-.105,.565),Vector2(-.018,.545),Vector2(0,.515),Vector2(0,.499),Vector2(-.05,.479),Vector2(-.4,.471)]:
					var r: float = profile.y-.052*(1.-taper)
					ring.append(Vector3(side*(x+profile.x),.45+r*cos(a),axle+r*sin(a)))
				if i>0:
					for j in 8:
						var n := (j+1)%8
						var st := light if j==4 and i>3 and i<26 else shell
						face(st,last[j],last[n],ring[n],side)
						face(st,last[j],ring[n],ring[j],side)
				last=ring

func _begin():
	shell=SurfaceTool.new()
	light=SurfaceTool.new()
	shell.begin(Mesh.PRIMITIVE_TRIANGLES)
	light.begin(Mesh.PRIMITIVE_TRIANGLES)

func build(root: Node3D,kit: int,paint: Material,ion: Material,wide: bool):
	_begin()
	fairings(wide)
	if kit==3: # Ground-effect skirts remain fixed to the chassis.
		for side in [-1.,1.]: foil([[.89,.17,0.,1.04,.09],[1.16,.13,.04,.97,.074],[1.32,.24,.14,.71,.046],[1.36,.39,.45,.34,.035]],side)
	_commit(root,paint,ion)
	if kit==0: return
	for side in [1.,-1.]:
		_begin()
		match kit:
			1:
				pivot=Vector3(.68*side,.69,-1.46)
				foil([[.68,.69,1.46,.60,.09],[.86,.98,1.79,.49,.073],[1.08,1.32,2.23,.26,.042],[1.13,1.37,2.34,.13,.02]],side)
			2:
				# One continuous shaft across the Vesper's tail.
				pivot=Vector3(0,.74,-2.15)
				for half in [1.,-1.]: foil([[0.,.74,2.15,.23,.064],[.51,.93,2.31,.32,.064],[1.08,1.03,2.45,.25,.044],[1.32,1.17,2.58,.14,.031]],half)
			3:
				pivot=Vector3(.77*side,.66,-1.72)
				foil([[.77,.66,1.72,.56,.12],[1.12,.92,1.87,.41,.081],[1.32,.96,2.13,.26,.048]],side)
			4:
				pivot=Vector3(.59*side,.36,2.31)
				for i in 2: foil([[.59,.29+i*.13,-2.41+i*.16,.23,.05],[.98,.33+i*.14,-2.32+i*.16,.19,.04],[1.32,.43+i*.18,-2.18+i*.12,.12,.025]],side)
			5:
				pivot=Vector3(.48*side,.71,-1.32)
				foil([[.48,.71,1.32,.61,.1],[.61,.99,1.86,.47,.083],[.85,1.33,2.21,.28,.048],[1.26,1.39,2.33,.22,.038],[1.51,1.28,2.44,.13,.021]],side)
				foil([[.28,.79,1.69,.39,.056],[.61,1.01,2.02,.23,.044],[1.33,1.12,2.37,.13,.02]],side)
		parts.append(_commit(root,paint,ion))
		if kit==2: break

func _commit(root: Node3D,paint: Material,ion: Material) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	for st in [shell,light]:
		st.generate_normals()
		st.set_material(paint if st==shell else ion)
		st.commit(mesh)
	var blades := MeshInstance3D.new()
	blades.mesh=mesh
	root.add_child(blades)
	blades.position=pivot
	blades.set_instance_shader_parameter("panel_origin",pivot)
	return blades

func pose(kit: int,left: float,right: float,brake: float,drag_cut: float,lock: Vector2):
	for i in parts.size():
		var side := 1. if i==0 else -1.
		var load_amount := left if i==0 else right
		var capture := lock[i]
		var angles := Vector3.ZERO
		match kit:
			1: # Stabilizers fold inboard for the incoming clamp.
				angles.z=side*(.32*capture-.19*load_amount)
				angles.y=side*.12*brake
			2:
				angles.x=.55*left-.095*drag_cut+.25*lock.x
			3: # Outboard flaps follow the main plane at a lower incidence.
				angles.x=.32*left-.06*drag_cut+.22*capture
			4: # Forward surfaces pitch opposite the rear airbrake.
				angles.x=-.28*load_amount-.14*capture
				angles.z=side*.12*capture
			5:
				angles.z=side*(.25*capture-.15*load_amount)
				angles.x=.18*load_amount-.08*drag_cut
		parts[i].rotation=angles
