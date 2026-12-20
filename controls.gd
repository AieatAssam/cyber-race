extends RefCounted
var fingers={}
var touch=DisplayServer.is_touchscreen_available()
var keys={"Left":KEY_A,"Right":KEY_D,"Gas":KEY_W,"Brake":KEY_S,"Boost":KEY_SHIFT,"Drift":KEY_SPACE,"Hop":KEY_E}
const EXTRA={"Left":KEY_LEFT,"Right":KEY_RIGHT,"Gas":KEY_UP,"Brake":KEY_DOWN}
const BUTTONS={"Boost":JOY_BUTTON_RIGHT_SHOULDER,"Drift":JOY_BUTTON_A,"Hop":JOY_BUTTON_X}
var options={}
func held(action):
	return fingers.values().has(action) or Input.is_key_pressed(keys[action]) or (action in EXTRA and Input.is_key_pressed(EXTRA[action])) or (action in BUTTONS and Input.is_joy_button_pressed(0,BUTTONS[action]))
func gas():
	if held("Gas") or (touch and options.get("Auto accelerate",0) and not brake()): return 1.
	return Input.get_joy_axis(0,JOY_AXIS_TRIGGER_RIGHT)
func brake():
	return held("Brake") or Input.get_joy_axis(0,JOY_AXIS_TRIGGER_LEFT)>.3
func steer():
	var axis=Input.get_joy_axis(0,JOY_AXIS_LEFT_X)
	if touch and options.get("Steering",0)==2: axis=Input.get_accelerometer().x*(.10+.024*options.Sensitivity)
	return clampf(float(held("Right"))-float(held("Left"))+turn+(axis if absf(axis)>.12 else 0.),-1.,1.)

var sliding={}
var wheel_id=-1
var anchor=Vector2.ZERO
var turn=0.
var idle=0.
var pressure={}
var ripple={}
var layout={}
var custom={}
var bounds=Rect2()
var scale_factor=1.

func reset():
	fingers.clear()
	sliding.clear()
	wheel_id=-1
	turn=0.
	pressure.clear()
	ripple.clear()
	idle=0.

func tick(dt):
	if wheel_id<0: turn=move_toward(turn,0.,dt*6.)
	idle=idle+dt if fingers.is_empty() else 0.
	for a in layout:
		pressure[a]=move_toward(pressure.get(a,0.),float(a in fingers.values()),dt*9.)
		ripple[a]=maxf(0,ripple.get(a,0.)-dt*3.)

func arrange(area,dpi_scale):
	bounds=area
	var requested=clampf(dpi_scale,.78,1.)*(.75+.05*options.Size)
	var s=minf(requested,minf(area.size.x/1224.,(area.size.y-255.)/490.))
	scale_factor=s
	layout.clear()
	var right=area.end
	var left=Vector2(area.position.x,right.y)
	place("Pause",area.position+Vector2(68,68)*s,48)
	place("Camera",Vector2(right.x,area.position.y)+Vector2(-68,68)*s,48)
	match options.Steering:
		0: place("Wheel",left+Vector2(227,-198)*s,141)
		1:
			place("Left",left+Vector2(126,-174)*s,89)
			place("Right",left+Vector2(332,-174)*s,89)
		2: place("Tilt",left+Vector2(197,-174)*s,111)
	if not options["Auto accelerate"]: place("Gas",right-Vector2(145,164)*s,116)
	place("Brake",right-(Vector2(212,166) if options["Auto accelerate"] else Vector2(373,126))*s,126 if options["Auto accelerate"] else 84)
	place("Boost",right-Vector2(112,393)*s,79)
	place("Drift",right-Vector2(303,346)*s,75)
	place("Hop",right-Vector2(465,269)*s,66)

func place(a,p,radius):
	var s=scale_factor
	if options["Left handed"] and a in ["Left","Right"]: a="Left" if a=="Right" else "Right"
	var data=custom.get(a,Vector3(0,0,1))
	var rad=radius*s*data.z
	if a in ["Pause","Camera"]: rad=maxf(40.,rad)
	p+=Vector2(data.x,data.y)*s
	if options["Left handed"]: p.x=bounds.get_center().x*2-p.x
	var low=bounds.position+Vector2.ONE*rad
	var high=bounds.end-Vector2.ONE*rad
	if a in ["Pause","Camera"]:
		rad=minf(rad,72.)
		low=bounds.position+Vector2.ONE*rad
		high=bounds.end-Vector2.ONE*rad
		if (a=="Pause")!=bool(options["Left handed"]): high.x=bounds.position.x+150-rad
		else: low.x=bounds.end.x-150+rad
		high.y=bounds.position.y+250-rad
	else:
		low.y+=255
	var clamped=p.clamp(low,high)
	if custom.has(a):
		var excess=(clamped-p)/s
		custom[a]=data+Vector3(-excess.x if options["Left handed"] else excess.x,excess.y,0.)
	p=clamped
	layout[a]=Vector3(p.x,p.y,rad)

func center(a):
	var v=layout[a]
	return Vector2(v.x,v.y)

func adjust(a,delta,zoom=0.):
	var v=custom.get(a,Vector3(0,0,1))
	var d=delta/scale_factor
	custom[a]=Vector3(v.x+(-d.x if options["Left handed"] else d.x),v.y+d.y,clampf(v.z+zoom,.65,1.4))

func hit(p,editing=false):
	var best=""
	var distance=1.07
	for a in layout:
		if not editing and a in ["Wheel","Tilt"]: continue
		var d=p.distance_to(center(a))/layout[a].z
		if d<distance:
			best=a
			distance=d
	return best

func drive(id,p,down,release):
	idle=0.
	if release:
		sliding.erase(id)
		fingers.erase(id)
		if wheel_id==id: wheel_id=-1
		return ""
	if id==wheel_id and "Wheel" in layout: # the steering mode can change under a held finger
		# Let the origin follow overtravel so reversing never costs a long drag.
		var reach=layout.Wheel.z*.82/(.5+.1*options.get("Sensitivity",5))
		var dead=layout.Wheel.z*.06
		anchor.x=clampf(anchor.x,p.x-reach-dead,p.x+reach+dead)
		var dx=p.x-anchor.x
		var amount=clampf((absf(dx)-dead)/reach,0.,1.)
		turn=signf(dx)*amount*(.68+.32*amount)
		return ""
	if not down and not fingers.has(id) and id not in sliding: return ""
	if down: sliding[id]=true
	var a=hit(p)
	# Retain a held pedal in the gap between targets, but allow direct slides.
	var previous=fingers.get(id,"")
	if not down and a=="" and previous in layout and previous in ["Gas","Brake","Drift","Boost","Left","Right"]:
		if p.distance_to(center(previous))<layout[previous].z*1.32: return ""
	if down and a=="" and "Wheel" in layout and wheel_id<0:
		var x=(p.x-bounds.position.x)/bounds.size.x
		if (1.-x if options["Left handed"] else x)<.334 or p.distance_to(center("Wheel"))<layout.Wheel.z:
			a="Wheel"
			anchor=p
			wheel_id=id
			turn=0.
	if fingers.get(id,"")==a: return ""
	fingers.erase(id)
	if a=="" or (not down and a in ["Camera","Pause"]): return ""
	fingers[id]=a
	ripple[a]=1.
	Input.vibrate_handheld(16)
	return a
