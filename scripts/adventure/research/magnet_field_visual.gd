## 磁场吸取、铁器撞击和转化护甲的短寿命批次画布。
extends Node2D

## 复用已有64px柔光纹理；不创建逐铁器材质或粒子发射器。
const Silk=preload("res://scripts/adventure/skills/tiramisu_silk_art.gd")
## 单次吸取最多8条可见尾迹，十三件仍保留真实铁器飞行。
const MAX_TRAILS:int=8
## 当前战局身份，场景结束即释放画布。
var _shot:RepeaterShotContext
## 吸取时追踪正在飞行的真实防具；弱引用不会延长节点生命周期。
var _tracks:Array[Dictionary]=[]
## 磁极挂点的弱引用。
var _anchor:WeakRef
## 事件种类与固定世界接触位置。
var _kind:StringName=&"absorb"
var _point:Vector2
var _direction:Vector2=Vector2.RIGHT
## 年龄与时长以有效战斗秒为单位。
var _age:float=0.0
var _duration:float=0.72

## [param items] 为当前真实吸取批次；尾迹直接读取原防具补间的位置。
static func absorb(shot:RepeaterShotContext,anchor:Node2D,items:Array[Dictionary])->void:
	if DisplayServer.get_name()=="headless" or not shot.is_active():
		return
	var fx:=new() # 单次吸取仅新增一个画布。
	fx._shot=shot
	fx._anchor=weakref(anchor)
	fx._point=anchor.global_position
	for index:int in range(mini(MAX_TRAILS,items.size())): # 大批次均匀采样真实轨迹。
		var slot:int=floori(float(index)*items.size()/mini(MAX_TRAILS,items.size()))
		var visual:Node2D=items[slot].visual
		if is_instance_valid(visual):
			fx._tracks.append({"ref":weakref(visual),"last":visual.global_position,"tail":visual.global_position})
	fx._install(shot.lane*50+47)

## [param point] 是真实伤害/护甲/抛飞接触点；[param axis] 是力的实际方向。
static func burst(shot:RepeaterShotContext,kind:StringName,point:Vector2,axis:Vector2,lane:int)->void:
	if DisplayServer.get_name()=="headless" or not shot.is_active():
		return
	var fx:=new() # 不读取已死亡角色的节点。
	fx._shot=shot
	fx._kind=kind
	fx._point=point
	fx._direction=axis.normalized() if not axis.is_zero_approx() else Vector2.RIGHT
	fx._duration=0.85 if kind==&"armor" else 0.48
	fx._install(lane*50+46)

## 实际战场使用独立世界坐标，不随镜头或容器变换产生两次偏移。
func _install(depth:int)->void:
	top_level=true
	z_as_relative=false
	z_index=depth
	_shot.game.bombs.add_child(self)
	global_transform=Transform2D.IDENTITY
	queue_redraw()

func _process(delta:float)->void:
	_age+=delta
	if _age>=_duration or not _shot.is_active():
		queue_free()
		return
	if _kind==&"absorb":
		var anchor:Node2D=_anchor.get_ref() as Node2D
		if is_instance_valid(anchor):
			_point=anchor.global_position
		for track:Dictionary in _tracks: # 根据真实移动采样惯性尾部。
			var visual:Node2D=track.ref.get_ref() as Node2D
			if is_instance_valid(visual) and visual.visible:
				var old_tail:Vector2=track.tail # 上一帧尾点。
				track.tail=old_tail.lerp(track.last,clampf(delta*12.0,0,1))
				track.last=visual.global_position
	queue_redraw()

## 具有渐变宽度的尖楔光条，头部对齐实际铁器、尾部沿速度方向滞后。
func _ribbon(tail:Vector2,head:Vector2,tint:Color,alpha:float,width:float)->void:
	var axis:Vector2=head-tail # 当前真实运动方向。
	if axis.length_squared()<4.0 or alpha<=0.01:
		return
	var normal:Vector2=axis.normalized().orthogonal()
	var mid:Vector2=tail.lerp(head,0.68)
	draw_polygon(PackedVector2Array([tail,mid+normal*width,head,mid-normal*width]),
		PackedColorArray([Color(tint,0),Color(tint,alpha*0.48),Color(1,0.97,0.87,alpha),Color(tint,alpha*0.30)]))
	draw_line(mid,head,Color(1,0.98,0.9,alpha*0.86),1.4,true)

func _draw()->void:
	var t:float=clampf(_age/_duration,0,1) # 当前事件相位。
	if _kind==&"absorb":
		var travel:float=1.0-smoothstep(0.58,0.96,t)
		for index:int in range(_tracks.size()): # 两极交替的双色拖尾。
			var track:Dictionary=_tracks[index]
			var tint:=Color("#88d7ff") if index%2==0 else Color("#ff836f")
			_ribbon(track.tail,track.last,tint,travel,4.8)
			Silk.mist(self,track.last,Vector2(34,28),Color(tint,travel*0.36))
		var pulse:float=sin(clampf((t-0.38)/0.62,0,1)*PI) # 铁器到达磁极才发出接触光。
		Silk.mist(self,_point,Vector2(86,61),Color(0.64,0.85,1.0,pulse*0.52))
		_sparks(_point,t,Color("#a9e8ff"),pulse,26.0,8)
		return
	var alpha:float=pow(1.0-t,1.25) # 短接触闪光后自然衰减。
	if _kind==&"armor":
		var tint:=Color("#a3d8ef")
		Silk.mist(self,_point+Vector2(0,-24),Vector2(80,102),Color(tint,sin(t*PI)*0.4))
		for side:float in [-1.0,1.0]: # 金属鳞片由脚点向上合拢，不冒充独立护盾生命。
			for i:int in range(4):
				var q:float=clampf(t*1.6-float(i)*0.12,0,1)
				var p:Vector2=_point+Vector2(side*(24-8*q),-9-53*q)
				_ribbon(p+Vector2(side*12,16),p,tint,sin(q*PI)*0.88,4.5)
		return
	var color:=Color("#ffcb7d") if _kind==&"impact" else Color("#aadfff")
	Silk.mist(self,_point,Vector2(96,72),Color(color,alpha*0.67))
	_sparks(_point,t,color,alpha,64.0 if _kind==&"gravity" else 42.0,10)

## 离散金属碎芒受重力下坠，沿碰撞方向发散而非画整屏圆圈。
func _sparks(origin:Vector2,t:float,tint:Color,alpha:float,distance:float,count:int)->void:
	for i:int in range(count):
		var angle:float=float(i)*2.39996 # 固定非规则方向，避免每帧闪烁随机。
		var ray:Vector2=(Vector2.from_angle(angle)+_direction*0.40).normalized()
		var tip:Vector2=origin+ray*distance*t+Vector2(0,22*t*t)
		_ribbon(tip-ray*(11.0*alpha+2.0),tip,tint,alpha,2.0*alpha)
