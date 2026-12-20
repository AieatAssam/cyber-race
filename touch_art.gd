extends RefCounted
# Local coordinates are percentages of the control radius.
const ICE=Color("63f6ff")
const LIME=Color("dcff41")
const PINK=Color("ff7188")
var canvas
var alpha=1.
func arc(rad,start,end,c,line=3.):
	canvas.draw_arc(Vector2.ZERO,rad,start,end,80,Color(c,c.a*alpha),line,true)
func disc(p,rad,c):
	canvas.draw_circle(p,rad,Color(c,c.a*alpha),true,-1,true)
func stroke(points,c,line=7.):
	var path=PackedVector2Array()
	for i in range(0,points.size(),2): path.append(Vector2(points[i],points[i+1]))
	canvas.draw_polyline(path,Color(c,c.a*alpha),line,true)

func paint(ui,editing):
	canvas=ui
	var pad=ui.pad
	var r=ui.r
	var opt=ui.opt
	var fade=1.-.66*smoothstep(3.,4.,pad.idle) if r.speed>12 else 1.
	for a in pad.layout:
		var p=pad.center(a)
		var radius=pad.layout[a].z
		var press=pad.pressure.get(a,0.)
		var wave=pad.ripple.get(a,0.)
		var top=a in ["Pause","Camera"]
		var tint=Color.WHITE if top else ICE
		if a=="Boost":
			if r.boosting: tint=ICE
			elif r.boost_ready: tint=LIME
			else: tint=Color("7aa8ba")
		if a=="Brake": tint=PINK
		if a=="Drift": tint=ui.hud.TURBO[r.drift_tier]
		alpha=1. if editing else lerpf((.3+.05*opt.Opacity)*fade,1.,press)
		if a=="Wheel" and not editing:
			# Idle: drawn at its home spot so players can see where to steer; it follows the thumb once touched.
			if pad.wheel_id>=0 or press>0.: p=pad.anchor
			# Keep the wheel visible even for touches on an edge or over telemetry.
			var margin=Vector2.ONE*radius*1.03
			p=p.clamp(pad.bounds.position+margin+Vector2(0,250),pad.bounds.end-margin)
		if a=="Boost" and not r.boost_ready and not r.boosting: alpha*=.30
		var zoom=radius*.01*ui.k*(1.-.08*press*(1-opt["Reduced motion"]))
		ui.draw_set_transform(p*ui.k,0,Vector2.ONE*zoom)
		disc(Vector2.ZERO,99,Color("041328a9"))
		for i in 5:
			arc(96-i*4,0,TAU,Color(tint,(5-i)*(.019+.03*press)),5)
		arc(99,0,TAU,Color(tint,.69),3 if top else 2)
		arc(91,-2.6,-.84,Color(Color.WHITE,.6),2)
		if wave>0 and not opt["Reduced motion"]: arc(103+28*(1-wave),0,TAU,Color(tint,wave*.7),4)
		if editing and a==ui.selected: arc(110,0,TAU,LIME,4)
		match a:
			"Boost","Drift":
				var boost=a=="Boost"
				var count=r.segments if boost else 3
				var tiers=[0.,.9,1.9,3.]
				for j in count:
					var start=-PI/2+TAU*j/count+.055
					var length=TAU/count-.11
					var fill=clampf(r.boost-j if boost else inverse_lerp(tiers[j],tiers[j+1],r.drift_charge),0,1)
					var color=tint if boost else ui.hud.TURBO[j+1]
					arc(103,start,start+length,Color(color,.22),8)
					if fill>0: arc(103,start,start+length*fill,color,7)
					if boost and (fill>=1 or (j==0 and r.boost_ready)) and not opt["Reduced flash"]:
						arc(105,start,start+length,Color(tint,.24+.16*sin(Time.get_ticks_msec()*.007)),18)
				if boost:
					var bolt=PackedVector2Array([Vector2(8,-55),Vector2(-42,8),Vector2(-6,8),Vector2(-17,56),Vector2(43,-13),Vector2(8,-13),Vector2(25,-55)])
					ui.draw_colored_polygon(bolt,Color(tint,alpha))
					bolt.append(bolt[0])
					ui.draw_polyline(bolt,Color(tint,alpha),2,true)
				else:
					stroke([-28,-2,-21,-35,-8,-46,33,-34,39,-19,30,13,-28,-2],Color.WHITE,7)
					stroke([-21,-22,36,-6],Color.WHITE,6)
					for x in [-18,19]: stroke([x,12,x-16,24,x-3,36,x-23,51],tint,6)
			"Gas","Brake":
				var gas=a=="Gas"
				var b=30 if gas else 51
				var h=54 if gas else 31
				ui.draw_set_transform(p*ui.k,.18 if gas else -.12,Vector2.ONE*zoom)
				stroke([-b,-h+10,-b+10,-h,b-10,-h,b,-h+10,b,h-10,b-10,h,-b+10,h,-b,h-10,-b,-h+8],tint,6)
				for y in range(-h+16,h-8,15): stroke([-b+12,y,b-12,y],Color.WHITE,5)
			"Pause":
				for x in [-20,20]: stroke([x,-36,x,36],Color.WHITE,15)
			"Camera":
				stroke([-50,-25,-25,-25,-14,-39,14,-39,25,-25,50,-25,50,34,-50,34,-50,-29],Color.WHITE,9)
				arc(17,0,TAU,Color.WHITE,8)
			"Left","Right","Hop":
				ui.draw_set_transform(p*ui.k,{"Left":-PI/2,"Right":PI/2,"Hop":0}[a],Vector2.ONE*zoom)
				for y in [-7,26]: stroke([-42,y,0,y-33,42,y],Color.WHITE if y<0 else ICE,10)
			"Wheel","Tilt":
				var angle=pad.steer()*.93
				for j in range(-5,6):
					var v=Vector2.UP.rotated(j*.186)
					var radius_inner=74 if j==0 else 80
					stroke([v.x*radius_inner,v.y*radius_inner,v.x*94,v.y*94],Color.WHITE if j==0 else Color(ICE,.62),3 if j==0 else 2)
				arc(87,-2.5,-.64,Color(ICE,.28),7)
				arc(87,-PI/2,-PI/2+angle,LIME,7)
				disc(Vector2.UP.rotated(angle)*87,8,LIME)
				ui.draw_set_transform(p*ui.k,angle,Vector2.ONE*zoom)
				if a=="Wheel":
					arc(65,0,TAU,Color(Color.WHITE,.65),5)
					for i in 3:
						var v=Vector2.DOWN.rotated(i*TAU/3)
						stroke([0,0,v.x*64,v.y*64],ICE,6)
					disc(Vector2.ZERO,20,ICE)
				else:
					stroke([-70,0,-22,0,0,16,22,0,70,0],Color.WHITE,5)
					disc(Vector2.ZERO,6,ICE)
	ui.draw_set_transform(Vector2.ZERO,0,Vector2.ONE*ui.k)
	canvas=null
