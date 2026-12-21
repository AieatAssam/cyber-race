extends MeshInstance3D
# A suspended magnetic guide follows the same flight arc as the cars. All
# ribbons, launch marks and surrounding sculptures share one draw per gap.
const THEMES={
	"city":["SKYLINE SLING","ff268c","41ddff"],
	"preserve":["LOTUS SKIPS","43ffae","f4fa76"],
	"ocean":["STORM SURGE","39dfff","6960ff"],
	"hekla":["MAGMA CASCADE","ff360b","ffc354"],
	"moon":["ECLIPSE RUN","9581ff","b2edff"],
	"orbit":["GRAVITY SPIRAL","ff9d28","56ffdc"]
}
var st:=SurfaceTool.new()
var local: Transform3D
var material:=ShaderMaterial.new()

func band(a: Vector3,b: Vector3,wa: Vector3,wb: Vector3,t: float,kind: float):
	for j in [0,1,2,0,2,3]:
		var x:=1. if j==1 or j==2 else -1.
		st.set_uv(Vector2(x,t))
		st.set_uv2(Vector2(kind,float(j>=2)))
		st.add_vertex(local*(a+wa*x if j<2 else b+wb*x))

func build(track,h):
	transform=track.frame(h[0])
	local=transform.affine_inverse()
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visibility_range_end=850.
	visibility_range_end_margin=130.
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var length_m: float=h[1]-h[0]
	for j in range(-8,int(length_m/4)+3):
		var s: float=h[0]+4.*j
		var a: Transform3D=track.frame(s)
		var b: Transform3D=track.frame(s+4.)
		for side in [-1.,1.]:
			var low:=Vector3(side*10.,.09+track.air_height(s),0)
			var high:=Vector3(side*10.,.09+track.air_height(s+4.),0)
			band(a*low,b*high,a.basis.x*.26,b.basis.x*.26,s*.038,0.)
			if j<0 or s>=h[1]:
				band(a*Vector3(side*7.,.08,0),b*Vector3(side*2.,.08,0),a.basis.z*.46,b.basis.z*.46,s*.038,1.)
	# Sculptures are outside the racing line, including the deployed wing span.
	for j in 13:
		var t:=j/12.
		var s: float=h[0]+length_m*t
		var f: Transform3D=track.frame(s).translated_local(Vector3.UP*(track.air_height(s)+2.))
		for side in [-1.,1.]:
			match track.stage:
				"city":
					var foot:=Vector3(side*14.,-6,0)
					var elbow:=Vector3(side*16.,8.,-4.)
					var tip:=Vector3(side*(3.+5.*t),16.,-9.)
					band(f*foot,f*elbow,f.basis.x*.34,f.basis.x*.42,t,2.)
					band(f*elbow,f*tip,f.basis.y*.5,f.basis.y*.06,t,2.)
				"preserve":
					for k in 12:
						var u:=k/12.
						var v:=(k+1)/12.
						var p:=Vector3(side*(14.+8.*sin(u*PI)),u*23.-7.,-8.*u)
						var q:=Vector3(side*(14.+8.*sin(v*PI)),v*23.-7.,-8.*v)
						band(f*p,f*q,f.basis.x*2.5*sin(u*PI),f.basis.x*2.5*sin(v*PI),t,2.)
				"hekla":
					# Two segmented induction rails follow the jump instead of filling the sightline.
					if j==12: continue
					var end_s:float=s+length_m/12.
					var end_f:Transform3D=track.frame(end_s).translated_local(Vector3.UP*(track.air_height(end_s)+2.))
					for y in [-2.2,-1.4]:
						var p:=Vector3(side*14.,y,0)
						band(f*p,end_f*p,f.basis.y*.15,end_f.basis.y*.15,t,2.)
				"ocean","moon","orbit":
					for k in 16:
						var a: float=PI*k/16.
						var b: float=PI*(k+.96)/16.
						var twist:=0.
						var radius:=16.
						if track.stage=="moon":
							if j%4!=2: continue
							radius+=absf(j-6.)*.8
						else:
							twist=t*TAU*(1. if track.stage=="ocean" else 1.6)
							if k>8: continue
							radius+=2.*sin(a*3.) if track.stage=="ocean" else 0.
						var p: Vector3=Vector3(cos(a+twist),sin(a+twist),0)*side
						var q: Vector3=Vector3(cos(b+twist),sin(b+twist),0)*side
						var breadth:=.72 if track.stage=="moon" else .42
						band(f*(p*radius),f*(q*radius),f.basis*p*breadth,f.basis*q*breadth,t,2.)
	mesh=st.commit()
	material.shader=preload("res://flux_span.gdshader")
	material.set_shader_parameter("base",Color(THEMES[track.stage][1]))
	material.set_shader_parameter("tip",Color(THEMES[track.stage][2]))
	material_override=material
	st=null
