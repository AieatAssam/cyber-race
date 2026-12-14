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
	if touch and options.get("Tilt steering",0): axis=Input.get_accelerometer().x*.22
	return clampf(float(held("Right"))-float(held("Left"))+(axis if absf(axis)>.12 else 0.),-1.,1.)
