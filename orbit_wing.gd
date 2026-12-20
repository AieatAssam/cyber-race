extends RefCounted
## A spanwise loft for the aerofoils and a longitudinal loft for the ion ducts.
## Rows give station, centre height, centre depth or span, and two half-extents.
const WHITE=0
const BLACK=1
const ALLOY=2
const CYAN=3
const RED=4
const HOT=5
const PROFILE = [
	Vector2(-1,0),Vector2(-.85,.56),Vector2(-.46,1),Vector2(.61,.76),
	Vector2(.93,.39),Vector2(1,0),Vector2(.82,-.56),Vector2(-.36,-.74),
	Vector2(-.86,-.42)]
const DUCT = [
	Vector2(-1,0),Vector2(-.85,.61),Vector2(-.48,1),Vector2(.47,1),
	Vector2(.88,.62),Vector2(1,0),Vector2(.74,-.72),Vector2(.43,-1),
	Vector2(-.48,-1),Vector2(-.82,-.62)]

var st := SurfaceTool.new()
var hand:float
var shape: Array
var elevon := false

func _triangle(a:Vector3,b:Vector3,c:Vector3,out:Vector3,finish:int):
	var n := (b-a).cross(c-a).normalized()
	var reverse := n.dot(out)>0.
	if n.dot(out)<0.: n = -n
	st.set_normal(n)
	for vertex in [a,c if reverse else b,b if reverse else c]:
		# Keep common seams welded while sweeping the entire wing, including ducts.
		var t:=clampf(absf(vertex.x)/1.97,0.,1.)
		var shift: float=shape[1]*t*t
		var hinge: float=1.58+.47*t+shift if elevon else 0.
		st.set_uv(Vector2(finish,hinge))
		st.add_vertex(Vector3(vertex.x*shape[0],vertex.y+shape[2]*t*t*t,vertex.z+shift))

func _loft(rows:Array, finishes:Array, duct:=false, cap:=BLACK):
	var section:=DUCT if duct else PROFILE
	var previous:=PackedVector3Array()
	for r in rows:
		var center:=Vector3(hand*r[2],r[1],r[0]) if duct else Vector3(hand*r[0],r[1],r[2])
		var points:=PackedVector3Array()
		for p in section:
			var across:=Vector3.RIGHT*hand if duct else Vector3.BACK
			points.append(center+across*p.x*r[3]+Vector3.UP*p.y*r[4])
		for i in points.size():
			var j:=(i+1)%points.size()
			if not previous.is_empty():
				var outward:Vector3=(points[i]+points[j]-2.*center).normalized()
				var finish:int=finishes[i%finishes.size()]
				_triangle(previous[i],points[i],points[j],outward,finish)
				_triangle(previous[i],points[j],previous[j],outward,finish)
			if r==rows.front() or r==rows.back():
				var axis:=Vector3.BACK if duct else Vector3.RIGHT*hand
				_triangle(center,points[i],points[j],-axis if r==rows.front() else axis,cap)
		previous=points

func build(side:int,profile:Array) -> ArrayMesh:
	hand=side
	shape=profile
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Cranked delta with a thin, swept titanium leading edge.
	_loft([[-.24,.03,.13,1.55,.145],[.14,.04,.31,1.46,.16],
		[.47,.06,.61,1.22,.14],[.94,.07,1.03,.86,.11],
		[1.13,.08,1.21,.66,.082],[1.62,.135,1.68,.33,.05],
		[1.91,.2,1.94,.14,.032],[1.97,.23,2.04,.045,.018]],
		[ALLOY,WHITE,WHITE,BLACK,ALLOY,BLACK,BLACK,BLACK,ALLOY])
	# The titanium locking shoe engages the side intake as the door retracts.
	_loft([[-.33,.0,.05,.46,.065],[-.16,.0,.05,.62,.17],[.12,.0,.05,.55,.16]],
		[ALLOY,BLACK,CYAN,ALLOY,BLACK,ALLOY,BLACK,BLACK,BLACK])
	elevon=true
	# Separate carbon elevon with an inset light tracing the tail.
	_loft([[-.09,.05,1.77,.19,.066],[.44,.061,1.91,.17,.063],
		[.99,.07,1.97,.14,.053],[1.54,.135,2.025,.083,.04],
		[1.94,.218,2.064,.02,.018]],[BLACK,ALLOY,BLACK,BLACK,RED,RED,BLACK,BLACK,BLACK])
	elevon=false
	# Twin-bypass nacelle. The ceramic lip steps down to a dark throat.
	_loft([[-.43,.07,.32,.025,.015],[.12,.12,.46,.22,.12],
		[.96,.14,.67,.32,.20],[1.58,.12,.75,.34,.17],
		[2.06,.085,.78,.32,.13]],[BLACK,ALLOY,WHITE,WHITE,ALLOY,BLACK,BLACK,ALLOY,BLACK,BLACK],true)
	_loft([[2.059,.085,.78,.314,.125],[2.14,.085,.78,.28,.105],
		[2.21,.085,.78,.294,.113]],[ALLOY,BLACK,ALLOY,BLACK],true)
	for x in [.66,.90]:
		_loft([[2.21,.085,x,.104,.044],[2.22,.085,x,.096,.033]],[CYAN],true,CYAN)
		_loft([[2.22,.085,x,.076,.018],[2.224,.085,x,.076,.018]],[HOT],true,HOT)
	st.index()
	return st.commit()
