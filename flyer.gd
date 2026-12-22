extends RefCounted
## Cranes and manta rays, nose along -Z. UV2.x is how far out along the wing a vertex sits
## (0 at the shoulder), which flyer.gdshader turns into the wing beat.
var st := SurfaceTool.new()

# Rows of points joined into a smooth skin; `ink` colours a vertex from (row, column).
func _skin(rows: Array, ink: Callable, wing := Callable()):
	for i in rows.size()-1:
		for j in rows[i].size()-1:
			for c in [[0,0],[0,1],[1,0],[1,0],[0,1],[1,1]]:
				var a: int = i+c[0]
				var b: int = j+c[1]
				st.set_color(ink.call(a,b))
				st.set_uv(Vector2(float(b)/(rows[i].size()-1),float(a)/(rows.size()-1)))
				st.set_uv2(Vector2(wing.call(rows[a][b]) if wing.is_valid() else 0.,0))
				st.add_vertex(rows[a][b])

# Rings round a spine: each entry is [z, y, half width, half height].
func _loft(spine: Array, ink: Callable, sides := 14):
	var rows := []
	for i in (spine.size()-1)*4+1:
		var k := mini(i/4,spine.size()-2)
		var t := i/4.-k
		var v := []
		for c in 4: v.append(cubic_interpolate(spine[k][c],spine[k+1][c],spine[maxi(k-1,0)][c],spine[mini(k+2,spine.size()-1)][c],t))
		var ring := []
		for j in sides+1:
			var a := TAU*j/sides
			ring.append(Vector3(cos(a)*maxf(v[2],.001),v[1]+sin(a)*maxf(v[3],.001),v[0]))
		rows.append(ring)
	_skin(rows,ink)

func crane() -> ArrayMesh:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var white := Color(.86,.85,.81)
	var black := Color(.035,.035,.04)
	_loft([[-1.12,.05,.003,.003],[-.95,.055,.012,.014],[-.88,.06,.035,.04],[-.8,.055,.04,.043],[-.7,.03,.026,.028],[-.5,.01,.028,.032],[-.32,0.,.06,.07],[-.1,-.01,.11,.12],[.15,0.,.115,.12],[.4,.02,.06,.065],[.56,.03,.02,.02]],
		func(i,_j): return Color(.42,.36,.26) if i<7 else Color(.5,.05,.04) if i<10 else black if i<21 else white)
	_loft([[.36,-.02,.03,.016],[.75,0.,.02,.009],[1.02,-.005,.018,.008],[1.2,-.02,.028,.004]],func(_i,_j): return black,8) # legs trailing together
	for side in [-1.,1.]:
		var reach := func(p: Vector3): return clampf((absf(p.x)-.07)/1.1,0.,1.)
		# Arm and hand: a cambered section, thick at the leading edge.
		var rows := []
		for i in 19:
			var f := i/18.
			var x: float = side*(.05+f*.74)
			var lead := -.13-.13*sin(f*2.5)+.05*f
			var chord := lerpf(.40,.27,f)
			var ring := []
			for j in 13:
				var a := TAU*j/12.
				var c := .5-.5*cos(a)
				ring.append(Vector3(x,.04*sin(f*PI)+.05*sin(c*PI)*(1.-.4*f)+sin(a)*.026*(1.-c*.85)*(1.-.5*f),lead+c*chord))
			rows.append(ring)
		_skin(rows,func(i,j): return white.lerp(black,smoothstep(.72,.95,.5-.5*cos(TAU*j/12.))*smoothstep(.1,.5,i/18.)),reach)
		# Secondaries along the trailing edge, then nine separate primaries fanning at the hand.
		for k in 20:
			var hand := k>=11
			var u := (k-11)/8. if hand else k/11.
			var f := lerpf(.8,1.,u) if hand else lerpf(.06,.84,u)
			var root := Vector3(side*(.05+f*.72),.035,.0 if not hand else lerpf(.08,-.13,u))
			var turn := lerpf(1.25,.22,u) if hand else lerpf(1.62,1.35,u) # 0 straight out, PI/2 straight back
			var dir := Vector3(side*cos(turn),0,sin(turn))
			var across := Vector3(-dir.z,0,dir.x)
			var length := lerpf(.36,.52,sin(u*2.2)) if hand else .26
			var width := .026 if hand else .045
			var blade := []
			for i in 9:
				var t := i/8.
				var w := width*(1.-pow(t,5.))*(.6+.4*minf(1.,t*5.))
				var p := root+dir*length*t+Vector3.UP*(.05*t*t if hand else 0.)
				blade.append([p-across*w,p+Vector3.UP*.006,p+across*w])
			_skin(blade,func(_i,_j): return black if hand else white.lerp(black,.55),reach)
	for k in 7:
		var a := (k-3)*.11
		var dir := Vector3(sin(a),0,cos(a))
		var blade := []
		for i in 5:
			var t := i/4.
			var p := Vector3(0,.03,.42)+dir*.34*t
			var w := Vector3(cos(a),0,-sin(a))*.03*(1.-pow(t,5.))
			blade.append([p-w,p+Vector3.UP*.005,p+w])
		_skin(blade,func(_i,_j): return white)
	st.generate_normals()
	return st.commit()

func manta() -> ArrayMesh:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# One skin from wing tip to wing tip, dark above and white below, with gill slits.
	var rows := []
	for i in 49:
		var x := i/24.-1.
		var f := absf(x)
		var lead := -1.15+1.75*pow(f,1.7)-.12*exp(-pow((f-.13)*14.,2.))
		var tail := 1.25-1.05*pow(f,.55)+.42*pow(f,3.)
		var thick := .34*pow(1.-f,1.8)+.012
		var ring := []
		for j in 25:
			var a := TAU*j/24.
			var c := .5-.5*cos(a)
			ring.append(Vector3(x*3.3,sin(a)*thick*(1.-c*.55)+.1*sin(f*PI),lerpf(lead,maxf(tail,lead+.03),c)))
		rows.append(ring)
	var ink := func(i,j):
		var f := absf(i/24.-1.)
		var c := .5-.5*cos(TAU*j/24.)
		var top := smoothstep(-.12,.12,sin(TAU*j/24.))
		var back := Color(.022,.03,.04).lerp(Color(.32,.36,.38),.75*exp(-pow((f-.2)*9.,2.))*exp(-pow((c-.25)*7.,2.)))
		var belly := Color(.6,.64,.64).lerp(Color(.05,.06,.07),smoothstep(.6,1.,f))
		if f>.05 and f<.14 and c>.25 and c<.5 and j%2: belly=Color(.12,.12,.13)
		return belly.lerp(back,top)
	_skin(rows,ink,func(p): return clampf((absf(p.x)-.4)/2.9,0.,1.))
	_loft([[1.05,0.,.07,.05],[1.8,0.,.022,.022],[3.,.02,.012,.012],[4.2,.05,.003,.003]],func(_i,_j): return Color(.03,.035,.045),8)
	# Cephalic lobes curl forward either side of the mouth.
	for side in [-1.,1.]:
		var lobe := []
		for i in 9:
			var t := i/8.
			var ring := []
			for j in 9:
				var a := TAU*j/8.
				ring.append(Vector3(side*(.44-.1*t)+cos(a)*.045*(1.-t*.6),-.08*t+sin(a)*.12*(1.-t*.75),-.95-.5*t))
			lobe.append(ring)
		_skin(lobe,func(_i,_j): return Color(.03,.035,.045))
	st.generate_normals()
	return st.commit()
