## 真实铁器抛射；离开母株后在当前战场独立飞行，命中才扣血。
extends Node2D
const Effects=preload("res://scripts/adventure/research/magnet_combat_effects.gd")
var _shot:RepeaterShotContext
var _target:WeakRef
var _origin:Vector2
var _destination:Vector2
var _damage:int
var _visual:Node2D
var _age:float=0.0
var _duration:float=0.65
var _height:float=45.0
## 固定长度的真实运动采样；只在图形设备绘制。
var _trail:PackedVector2Array=[]

static func launch(shot:RepeaterShotContext,source:Plant000Base,visual:Node2D,damage:int)->void:
	var projectile:=new()
	projectile._shot=shot
	projectile._damage=damage
	projectile._origin=visual.global_position
	var target:Character000Base=Effects.throw_target(shot,source)
	projectile._target=weakref(target) if is_instance_valid(target) else null
	projectile._destination=target.hurt_box_component.global_position if is_instance_valid(target) else projectile._origin+Vector2(shot.cell_pitch.x*3.0,-16)
	projectile._duration=clampf(projectile._origin.distance_to(projectile._destination)/480.0,0.35,0.85)
	projectile._height=clampf(projectile._origin.distance_to(projectile._destination)*0.32,28.0,90.0)
	ProjectileRuntime.attach(shot.game.bombs, projectile)
	projectile.global_position=projectile._origin
	projectile.z_as_relative=false
	projectile.z_index=source.lane*50+42
	visual.reparent(projectile,true)
	visual.position=Vector2.ZERO
	visual.show() # 基座中收纳的原防具在正式发射时重新显示。
	projectile._visual=visual

func _physics_process(delta:float)->void:
	if not _shot.is_active():
		queue_free()
		return
	if not BattlePhasePolicy.execution_open(_shot.game):
		return
	_age+=delta
	var target:Character000Base=_target.get_ref() as Character000Base if _target!=null else null
	if Effects.eligible(target):
		_destination=target.hurt_box_component.global_position
	var progress:float=clampf(_age/_duration,0.0,1.0)
	global_position=_origin.lerp(_destination,progress)+Vector2(0,-sin(progress*PI)*_height)
	_visual.rotation+=delta*8.5
	if DisplayServer.get_name()!="headless":
		_trail.append(global_position)
		if _trail.size()>7:
			_trail.remove_at(0)
		queue_redraw()
	if progress>=1.0:
		Effects.hit(_shot,target,_damage,false)
		queue_free()

## 真实飞行尾迹由旧位置逐段衰减，保持金属旋转轮廓清晰。
func _draw()->void:
	for i:int in range(1,_trail.size()): # 从旧到新的有限轨迹。
		var alpha:float=float(i)/maxi(1,_trail.size()-1)
		var a:Vector2=to_local(_trail[i-1])
		var b:Vector2=to_local(_trail[i])
		draw_line(a,b,Color(0.40,0.70,0.92,alpha*0.34),alpha*7.0,true)
		draw_line(a,b,Color(1.0,0.92,0.66,alpha*0.70),alpha*2.0,true)
