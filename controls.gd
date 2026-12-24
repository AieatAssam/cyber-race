extends RefCounted
var fingers={}
var touch=DisplayServer.is_touchscreen_available()
var keys={"Left":KEY_A,"Right":KEY_D,"Gas":KEY_W,"Brake":KEY_S,"Boost":KEY_SHIFT,"Drift":KEY_SPACE,"Hop":KEY_E}
const EXTRA={"Left":KEY_LEFT,"Right":KEY_RIGHT,"Gas":KEY_UP,"Brake":KEY_DOWN}
const BUTTONS={"Boost":JOY_BUTTON_RIGHT_SHOULDER,"Drift":JOY_BUTTON_A,"Hop":JOY_BUTTON_X}
var options={}
# Every speed and distance on screen goes through these: metric inside, the player's units outside.
var miles: bool:
	get: return options.get("Units",0)==1
func speed(ms:float)->int: return roundi(ms*(2.236936 if miles else 3.6))
func speed_unit()->String: return "MPH" if miles else "KM/H"
func far(m:float)->String: return "%.2f %s"%([m/1609.344,"MI"] if miles else [m/1000.,"KM"])
func near(m:float)->String: return "%d %s"%([ceili(m*1.093613/10.)*10,"YD"] if miles else [ceili(m/10.)*10,"M"])
func height(m:float)->String: return "%04d %s"%([roundi(m*3.28084),"FT"] if miles else [roundi(m),"M"])
var gamepad=false # last input came from a pad: prompts name pad buttons
# Any connected pad drives, so a second or reconnected controller works.
static func axis(a:int)->float:
	var best:=0.
	for id in Input.get_connected_joypads():
		var v:=Input.get_joy_axis(id,a)
		if absf(v)>absf(best): best=v
	return best
static func button(b:int)->bool:
	return Input.get_connected_joypads().any(func(id): return Input.is_joy_button_pressed(id,b))
func held(action):
	return fingers.values().has(action) or Input.is_key_pressed(keys[action]) or (action in EXTRA and Input.is_key_pressed(EXTRA[action])) or (action in BUTTONS and button(BUTTONS[action]))
func gas():
	if held("Gas") or (touch and options.get("Auto accelerate",0) and not brake()): return 1.
	return axis(JOY_AXIS_TRIGGER_RIGHT)
func brake():
	return held("Brake") or axis(JOY_AXIS_TRIGGER_LEFT)>.3
func steer():
	var x=eased(axis(JOY_AXIS_LEFT_X),.1,1.3)
	if touch and options.get("Steering",0)==2:
		# The angle the device is turned like a wheel, the same whether it is held upright or leant back. Full at 22 degrees.
		var g=Input.get_gravity()
		if g==Vector3.ZERO: g=Input.get_accelerometer()
		x=eased(rad_to_deg(atan2(g.x,Vector2(g.y,g.z).length()))/22.*(.5+.1*options.Sensitivity),.08,1.15)
	return clampf(float(held("Right"))-float(held("Left"))+turn+x,-1.,1.)
# Nothing inside the dead zone, then a smooth rise from zero rather than a jump.
static func eased(x:float,dead:float,power:float)->float:
	return signf(x)*pow(clampf((absf(x)-dead)/(1.-dead),0.,1.),power)

var sliding={}
var wheel_id=-1
var resting={} # other fingers down in the steering zone, ready to take over
var mm=0. # layout units in a millimetre of glass, on phones and tablets
var anchor=Vector2.ZERO
var turn=0.
var idle=0.
var pressure={}
var ripple={}
var layout={}
var custom={}
var bounds=Rect2()
var scale_factor=1.
var edge=1600. # the right-hand side of the glass, in layout units

func reset():
	fingers.clear()
	sliding.clear()
	resting.clear()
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

func steers(p)->bool:
	var x=(p.x-bounds.position.x)/bounds.size.x
	return (1.-x if options["Left handed"] else x)<.334 or p.distance_to(center("Wheel"))<layout.Wheel.z

func take_wheel(id,p):
	if wheel_id>=0:
		fingers.erase(wheel_id)
		resting[wheel_id]=anchor
	resting.erase(id)
	wheel_id=id
	anchor=p
	turn=0.
	fingers[id]="Wheel"
	ripple.Wheel=1.
	Input.vibrate_handheld(16)
	return "Wheel"

func drive(id,p,down,release):
	idle=0.
	if release:
		sliding.erase(id)
		fingers.erase(id)
		resting.erase(id)
		if wheel_id==id:
			wheel_id=-1
			if resting: take_wheel(resting.keys()[0],resting.values()[0])
		return ""
	if id==wheel_id and "Wheel" in layout: # the steering mode can change under a held finger
		# Full lock is the same short thumb movement on every screen, whatever size the wheel is drawn.
		var unit=mm if mm>0. else layout.Wheel.z*.078
		var reach=10.*unit/(.5+.1*options.get("Sensitivity",5))
		var dead=.6*unit
		# A thumb that landed near the side of the screen gets full lock in the room it has.
		var side=minf(reach,maxf(anchor.x-dead-1.5*unit,reach*.35)) if p.x<anchor.x and not options["Left handed"] else reach
		if options["Left handed"] and p.x>anchor.x: side=minf(reach,maxf(edge-anchor.x-dead-1.5*unit,reach*.35))
		# Let the origin follow overtravel so reversing never costs a long drag.
		anchor.x=clampf(anchor.x,p.x-side-dead,p.x+side+dead)
		var dx=p.x-anchor.x
		var amount=clampf((absf(dx)-dead)/side,0.,1.)
		turn=signf(dx)*amount*(.85+.15*amount)
		return ""
	if "Wheel" in layout and not fingers.has(id) and not (down and hit(p)) and steers(p):
		# Also a thumb already resting there when the race starts, or one that slides in. A grip or palm that landed
		# first and is not steering gives way to a new thumb.
		if wheel_id<0 or (down and absf(turn)<.05): return take_wheel(id,p)
		resting[id]=p
		return ""
	if not down and not fingers.has(id) and id not in sliding: return ""
	if down: sliding[id]=true
	var a=hit(p)
	# Retain a held pedal in the gap between targets, but allow direct slides.
	var previous=fingers.get(id,"")
	if not down and a=="" and previous in layout and previous in ["Gas","Brake","Drift","Boost","Left","Right"]:
		if p.distance_to(center(previous))<layout[previous].z*1.32: return ""
	if fingers.get(id,"")==a: return ""
	fingers.erase(id)
	if a=="" or (not down and a in ["Camera","Pause"]): return ""
	fingers[id]=a
	ripple[a]=1.
	Input.vibrate_handheld(16)
	return a
