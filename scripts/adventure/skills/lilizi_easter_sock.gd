## 原画风格的程序化针织袜。实体落点、拾取和真正的冷却刷新共用生命周期。
extends CanvasLayer

class Sock extends Button:
	var clock: float=0.0
	var angle: float=0.0
	var squash: float=1.0
	var opacity: float=1.0
	var glow: float=0.0
	var picked: bool=false
	var _outline:=PackedVector2Array([Vector2(-8,-26),Vector2(12,-26),Vector2(15,-23),Vector2(14,-9),Vector2(14,2),Vector2(9,15),Vector2(1,22),Vector2(-13,22),Vector2(-23,18),Vector2(-26,12),Vector2(-23,7),Vector2(-14,5),Vector2(-8,0),Vector2(-9,-17)])
	func _draw() -> void:
		var center: Vector2=size*0.5
		if not picked:
			draw_set_transform(center+Vector2(0,25),0,Vector2(1,0.30))
			draw_circle(Vector2.ZERO,22,Color(0.12,0.09,0.07,0.23*opacity),true,-1,true)
		draw_set_transform(center,angle,Vector2(1.0/sqrt(squash),squash))
		var ivory:=Color(0.99,0.96,0.87,opacity)
		var shade:=Color(0.77,0.77,0.73,opacity)
		draw_colored_polygon(_outline,ivory)
		draw_colored_polygon(PackedVector2Array([Vector2(11,-24),Vector2(14,-9),Vector2(14,2),Vector2(9,15),Vector2(1,22),Vector2(-13,22),Vector2(-23,18),Vector2(-25,12),Vector2(-15,16),Vector2(-3,17),Vector2(5,10),Vector2(8,0)]),shade)
		draw_colored_polygon(PackedVector2Array([Vector2(-9,-25),Vector2(12,-25),Vector2(14,-21),Vector2(13,-14),Vector2(-9,-14)]),Color(0.86,0.86,0.81,opacity))
		for i: int in range(5):
			var x: float=-7.0+i*4.1
			draw_line(Vector2(x,-24),Vector2(x,-15),Color(0.63,0.64,0.62,opacity*0.53),1.2,true)
			draw_line(Vector2(x+0.8,-13),Vector2(x+0.6,-3),Color(0.72,0.72,0.67,opacity*0.5),0.8,true)
		draw_arc(Vector2(-15,13),8.0,-0.9,1.9,15,Color(0.67,0.66,0.63,opacity*0.66),1.1,true)
		draw_arc(Vector2(4,9),8.0,-2.1,0.3,15,Color(0.73,0.73,0.68,opacity*0.85),1.1,true)
		var edge: PackedVector2Array=_outline.duplicate()
		edge.append(_outline[0])
		draw_polyline(edge,Color(0.30,0.28,0.26,opacity),1.5,true)
		draw_set_transform(Vector2.ZERO)
		# 少量四角星只在掉落与拾取时存在；使用同一真实物体坐标。
		for i: int in range(4):
			var phase: float=fposmod(clock*0.8+i*0.25,1.0)
			var p: Vector2=center+Vector2.from_angle(i*TAU/4.0+clock*0.7)*(29.0+glow*9.0)
			var r: float=2.0+3.0*sin(phase*PI)*glow
			var points:=PackedVector2Array([p+Vector2(0,-r),p+Vector2(r*0.30,0),p+Vector2(0,r),p+Vector2(-r*0.30,0)])
			draw_colored_polygon(points,Color(1,0.88,0.52,opacity*sin(phase*PI)*0.78))

var _context: CharacterSkillContext
var _point: Vector2
var _collected: Callable
var _target: WeakRef
var _button: Sock
var _elapsed: float=0.0
var _picked_at: float=-1.0
var _pickup_start: Vector2
func _init(context: CharacterSkillContext, point: Vector2, collected: Callable, target: Control = null) -> void:
	_context=context
	_point=point
	_collected=collected
	if is_instance_valid(target): _target=weakref(target)
func _ready() -> void:
	layer=69
	_button=Sock.new()
	_button.size=Vector2(66,66)
	_button.custom_minimum_size=_button.size
	_button.focus_mode=Control.FOCUS_NONE
	_button.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	for state: StringName in [&"normal",&"hover",&"pressed",&"focus",&"disabled"]:
		_button.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	add_child(_button)
	_button.pressed.connect(_collect,CONNECT_ONE_SHOT)
	_present_ground()
	SoundManager.play_other_SFX(&"chime")

func _present_ground() -> void:
	var viewport_size: Vector2=get_viewport().get_visible_rect().size
	var at: Vector2=_context.game.get_canvas_transform()*_point
	var u: float=clampf(_elapsed/0.60,0.0,1.0)
	var arc: float=sin(u*PI)*48.0 if u<1.0 else 2.8*sin((_elapsed-0.6)*3.6)
	var position: Vector2=at-Vector2(33,55+arc)
	_button.position=position.clamp(Vector2(4,91),viewport_size-Vector2(70,70))
	_button.angle=lerpf(-0.48,0.07,smoothstep(0,0.6,_elapsed))+0.06*sin(_elapsed*3)
	_button.squash=1.0-0.17*exp(-pow((_elapsed-0.59)/0.10,2))
	_button.glow=0.35+0.65*exp(-_elapsed*2.0)
	_button.opacity=1.0-smoothstep(12.25,13.0,_elapsed)

func _collect() -> void:
	if _picked_at>=0.0 or not _context.is_active(): return
	_picked_at=_elapsed
	_pickup_start=_button.position
	_button.picked=true
	_button.disabled=true
	_button.mouse_filter=Control.MOUSE_FILTER_IGNORE
	if _collected.is_valid(): _collected.call()

func _process(delta: float) -> void:
	if not _context.is_active(): queue_free();return
	_elapsed+=delta
	if _picked_at<0.0:
		_present_ground()
		if _elapsed>=13.0: queue_free();return
	else:
		var age: float=_elapsed-_picked_at
		var u: float=clampf(age/0.55,0.0,1.0)
		var target: Control=_target.get_ref() as Control if _target!=null else null
		var at: Vector2=Vector2(45,50)
		if is_instance_valid(target): at=target.get_global_transform_with_canvas()* (target.size*0.5)
		_button.position=_pickup_start.lerp(at-_button.size*0.5,smoothstep(0,1,u))+Vector2(0,-sin(PI*u)*82)
		_button.pivot_offset=_button.size*0.5
		_button.scale=Vector2.ONE*lerpf(1.0,0.22,u*u)
		_button.angle=0.12+u*TAU
		_button.squash=1.0
		_button.opacity=1.0-smoothstep(0.72,1.0,u)
		_button.glow=1.0
		if age>=0.55: queue_free();return
	_button.clock=_elapsed
	_button.queue_redraw()
