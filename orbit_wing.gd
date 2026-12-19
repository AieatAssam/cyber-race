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

func _triangle(a:Vector3,b:Vector3,c:Vector3,out:Vector3,finish:int):
	var n := (b-a).cross(c-a).normalized()
	var reverse := n.dot(out)>0.
	if n.dot(out)<0.: n = -n
	st.set_normal(n)
	st.set_uv(Vector2(finish,0))
	st.add_vertex(a)
	st.add_vertex(c if reverse else b)
	st.add_vertex(b if reverse else c)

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

func build(side:int) -> ArrayMesh:
	hand=side
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Main swept wing, cropped trailing edge and a blade curling up outboard.
	_loft([[-.22,.02,.13,1.63,.16],[.22,.08,.25,1.52,.20],
		[.84,.13,.68,1.26,.17],[1.44,.12,1.17,1.05,.13],
		[1.82,.16,1.56,.88,.11],[2.08,.25,1.86,.68,.09],
		[2.27,.43,2.23,.46,.07],[2.42,.74,2.65,.25,.048],
		[2.49,.97,2.96,.033,.012]],
		[ALLOY,WHITE,BLACK,WHITE,CYAN,ALLOY,BLACK,ALLOY,WHITE])
	# Floating leading edge with a dark channel between the two skins.
	_loft([[.03,.12,-1.20,.47,.10],[.5,.21,-.86,.47,.10],
		[1.05,.24,-.31,.38,.088],[1.68,.26,.46,.26,.062],
		[2.03,.32,1.21,.10,.04],[2.23,.46,1.85,.025,.018]],
		[CYAN,WHITE,WHITE,ALLOY,BLACK,BLACK,BLACK,ALLOY,ALLOY])
	# Unbroken rear signature, with a red inboard blade echoing the tail lamp.
	_loft([[-.08,.08,1.61,.15,.06],[.48,.11,1.75,.14,.071],
		[1.03,.12,2.02,.12,.06],[1.38,.12,2.24,.056,.04]],
		[BLACK,ALLOY,BLACK,RED,RED,RED,BLACK,BLACK,BLACK])
	_loft([[1.69,.19,2.40,.12,.05],[2.03,.27,2.53,.085,.05],
		[2.27,.44,2.69,.067,.04],[2.42,.75,2.90,.04,.026],
		[2.49,.97,3.0,.012,.01]],[CYAN])
	# Blended intake and a flattened, stepped exhaust throat.
	_loft([[-.86,.11,.86,.035,.03],[-.15,.16,1.13,.23,.14],
		[.72,.18,1.38,.39,.255],[1.43,.18,1.46,.47,.27],
		[2.04,.15,1.49,.46,.205],[2.39,.13,1.49,.415,.16]],
		[BLACK,ALLOY,WHITE,WHITE,ALLOY,BLACK,BLACK,ALLOY,BLACK,BLACK],true)
	_loft([[2.37,.13,1.49,.397,.157],[2.47,.13,1.49,.37,.139],
		[2.54,.13,1.49,.39,.15]],[BLACK,ALLOY,BLACK,ALLOY,BLACK],true)
	_loft([[2.54,.13,1.49,.34,.099],[2.556,.13,1.49,.336,.096]],[CYAN],true,CYAN)
	_loft([[2.556,.13,1.49,.31,.065],[2.566,.13,1.49,.31,.065]],[BLACK],true)
	_loft([[2.566,.13,1.49,.25,.029],[2.575,.13,1.49,.25,.029]],[HOT],true,HOT)
	st.index()
	return st.commit()
