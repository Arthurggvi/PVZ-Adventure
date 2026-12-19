## 恒星姿态交接：保证首帧使用当前待机网格，收势末帧回到同一原始站姿。
extends RefCounted

## 新的恒星负荷曲线以真实蓄力秒数编排，和重烘焙的骨骼反压峰值一致。
const TIMES := [0.,.5,1.05,2.15,3.7,4.95,5.33,6.55,7.85,8.35,9.65,10.7,11.22,12.35,13.45,14.15,14.27,14.4]
const VALUES := [0.,0.,.065,.18,.37,.68,.54,.95,1.25,1.09,1.56,1.75,1.55,1.9,1.97,2.,1.84,2.]
const STOMP_CHARGE := 8.4 # 仅蓄能阶段延长，单位秒。
const STELLAR_CHARGE := 14.4 # 不含 1.5 秒起手。
## [param elapsed] 是真实蓄力时钟；返回旧事件坐标，仅供瞬发及收势阶段定位。
static func event_time(elapsed:float,charge:float,extra:float)->float:
	return elapsed*.5 if elapsed<charge else elapsed-extra
## [param kind] 是动作类型，保持旧版所有非蓄力片段时长。
static func duration(kind:StringName)->float:
	return 14.4 if kind==&"stomp" else 21.7

var _mesh:Node2D # 主数值网格。
var _transition:Node2D # 遮挡合成过渡。
var _phase:=0 # 0 未开始、1 起手、2 蓄力、3 收势、4 复位。

func configure(mesh_pose:Node2D,transition:Node2D)->void:
	_mesh=mesh_pose
	_transition=transition

func reset()->void:
	_phase=0
	_mesh.z_index=0
	_mesh.self_modulate.a=1.
	_transition.release()
	_transition.hide()

## 起手接管时保留当前网格；尾端将准确蓄力首帧盖到已对齐裁片上。
func entry(time:float)->void:
	if _phase!=1:
		_transition.begin(_mesh,true)
		_phase=1
	_transition.show()
	_transition.sample(time,true,0.,smoothstep(0.,.10,time))
	if time<.10:
		_mesh.show()
	elif time<1.34:
		_mesh.hide()
	else:
		_mesh.select_clip("stellar","charge")
		_mesh.sample(0.)
		_mesh.z_index=1
		_mesh.self_modulate.a=smoothstep(1.34,1.5,time)
		_mesh.show()

## 蓄力至释放保持原始数值轨，不修改已经验收的身体颤振。
func charge(t:float)->void:
	if _phase!=2:
		_transition.release();_transition.hide()
		_mesh.z_index=0;_mesh.self_modulate.a=1.
		_mesh.show();_phase=2
	_mesh.position=Vector2.ZERO
	_mesh.select_clip("stellar","charge")
	_mesh.sample(t)

## 真实反冲末帧接入恢复；精确原始站姿作为最终覆盖。
func recover(t:float)->void:
	if _phase!=3:
		_transition.begin(_mesh,false)
		_phase=3
	_transition.show()
	_transition.sample(smoothstep(8.3,11.,t),false,1.-smoothstep(9.5,11.,t),smoothstep(8.3,8.44,t))
	if t<8.44:
		_mesh.show()
	elif t<10.80:
		_mesh.hide()
	else:
		_mesh.select_clip("idle","stand")
		_mesh.sample(0.)
		_mesh.z_index=1
		_mesh.self_modulate.a=smoothstep(10.80,11.,t)
		_mesh.show()

func finish()->void:
	if _phase==4:return
	_transition.release();_transition.hide()
	_mesh.select_clip("idle","stand")
	_mesh.sample(0.);_mesh.z_index=0;_mesh.self_modulate.a=1.
	_mesh.show();_phase=4

## 平滑虚拟载荷曲线与批准版本一致。
static func profile(t:float)->float:
	if t>=STELLAR_CHARGE:return 2.
	for i in range(TIMES.size()-1):
		if t<=TIMES[i+1]:return lerpf(VALUES[i],VALUES[i+1],smoothstep(TIMES[i],TIMES[i+1],t))
	return 0.
static func travel(a:float)->float:
	a=maxf(0.,a);return (255.*a-255.*.27*(1.-exp(-a/.27))+20.*a*a)*550./218.

## 只绘制实际可见画布及少量震屏余量，不让固定矩形裁掉光效。
static func fit_field(owner:Node2D,field:ColorRect)->void:
	var inv:=owner.get_global_transform_with_canvas().affine_inverse()
	var view:=owner.get_viewport_rect()
	var bounds:=Rect2(inv*view.position,Vector2.ZERO)
	for p:Vector2 in [view.end,Vector2(view.end.x,view.position.y),Vector2(view.position.x,view.end.y)]:
		bounds=bounds.expand(inv*p)
	bounds=bounds.grow(70.)
	field.position=bounds.position;field.size=bounds.size
	field.material.set_shader_parameter("rect_origin",bounds.position)
	field.material.set_shader_parameter("rect_size",bounds.size)
