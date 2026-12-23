extends Node3D
## Local X points right, +Z aft. Profiles are span, tip sweep, tip rise,
## folded cant, distance between latch events, sill position and socket height.
const PROFILES={
	"car":       [1.,   .00,.03,1.01, 24.,1.18,.44],
	"Sprint":    [.94,  .36,.16,1.17,-32.,1.18,.41],
	"Endurance": [1.10,-.28,.01, .88,  0.,1.19,.49],
	"Spectre":   [.96, -.19,.26, .96, 39.,1.19,.44],
	"Helios":    [1.09, .22,.10, .81,-19.,1.31,.46],
	1:           [1.04, .26,.36,1.12, 38.,1.18,.44],
	2:           [.97,  .48,.06,1.04,  0.,1.18,.41],
	3:           [1.12,-.34,.15, .78,  0.,1.26,.50],
	4:           [.95, -.44,.32, .98,-43.,1.19,.44],
	5:           [1.13, .34,.29, .74, 29.,1.31,.48],
}
var profile: Array
var halves: Array[MeshInstance3D]=[]
var finish := ShaderMaterial.new()
var lock := Vector2.ZERO
var deployment := 0.
var tuck := Vector2.ZERO # cant that keeps each wing clear of a neighbour
var last_color := Color.TRANSPARENT
var last_light := Color.TRANSPARENT

func build(model: String,kit: int):
	profile=PROFILES[kit] if kit else PROFILES[model]
	rotation.y=PI # imported chassis faces +Z
	finish.shader=preload("res://orbit_foil.gdshader")
	finish.set_shader_parameter("edition",kit)
	for side in [-1,1]:
		var wing:=MeshInstance3D.new()
		wing.mesh=preload("res://orbit_wing.gd").new().build(side,profile)
		wing.layers=1<<6
		wing.material_override=finish
		wing.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(wing)
		halves.append(wing)

func colorize(paint: Color,accent: Color):
	if paint!=last_color:
		finish.set_shader_parameter("tint",paint)
		last_color=paint
	if accent!=last_light:
		finish.set_shader_parameter("accent",accent)
		last_light=accent

# Absolute distance makes every latch reversible in a replay or on restart.
func dock(s: float,reduced: bool,quiet: bool):
	visible=s>=1000.
	lock=Vector2.ZERO
	deployment=smoothstep(3160.,3860.,s)
	if not visible: return
	for i in 2:
		var side:=float(i*2-1)
		var d: float=s-25.+side*profile[4]*.5
		var approach:=1.-smoothstep(980.,1295.,d)
		var gap:=1.-smoothstep(1290.,1340.,d)
		var seat:=smoothstep(1310.,1340.,d)
		var recoil:=0. if reduced else seat*(1.-smoothstep(1340.,1380.,d))
		var wake:=0. if quiet else seat*(1.-smoothstep(1340.,1440.,d))
		lock[i]=smoothstep(1160.,1300.,d)*(1.-smoothstep(1340.,1440.,d))
		var wing:=halves[i]
		wing.position=Vector3(side*(profile[5]+approach*8.5+gap*.42-recoil*.048),
			profile[6]+approach*3.6,.04-approach*15.)
		wing.rotation.z=side*(maxf(lerpf(profile[3],.02,deployment),tuck[i])+.21*gap-.075*recoil)
		# Swept wings toe out during approach. Forward-swept wings turn in.
		# Both align with the rail before the last 42 cm of translation.
		wing.rotation.y=0. if reduced else side*profile[1]*smoothstep(0.,.55,approach)
		wing.rotation.x=-.04*deployment
		wing.set_instance_shader_parameter("latch",wake)

func steer(turn: float,brake: float):
	if not visible: return
	for i in 2:
		var roll: float=turn*(1. if i==0 else -1.)
		halves[i].set_instance_shader_parameter("flap",deployment*(.44*brake+.28*roll))
