## 大蒜毒气仅在真实叠层事件后展示；绿色身体滤镜仍是唯一持续状态标记。
extends Node2D

## 复用项目的共享64px软光纹理，不为每只僵尸创建粒子系统或材质。
const Mist=preload("res://scripts/adventure/skills/tiramisu_silk_art.gd")
## 单次扩散最多表现八条真实传播轨迹。
const MAX_TRAILS:int=8
## 当前战局身份，跨阶段立即退出。
var _shot:RepeaterShotContext
## 本次实际叠层的位置，相对来源坐标；不保留僵尸节点。
var _targets:PackedVector2Array=[]
## 当前事件时间，以有效战斗秒计。
var _age:float=0.0
## 普通脉冲短暂扩散，死神加长消散时间。
var _duration:float=0.8
## 死神事件的浓度与散射范围更明显。
var _reaper:bool=false

## [param shot] 是真实来源，[param origin] 为大蒜脚点，[param targets] 为成功叠层位置。
## [param reaper] 只影响本次短时表现，不更改伤害、范围或跳伤节拍。
static func emit_pulse(shot:RepeaterShotContext,origin:Vector2,targets:PackedVector2Array,reaper:bool)->void:
	if DisplayServer.get_name()=="headless" or targets.is_empty() or not shot.is_active():
		return
	var fx:=new() # 一次脉冲共用一个画布。
	fx._shot=shot
	fx._reaper=reaper
	fx._duration=1.15 if reaper else 0.78
	for point:Vector2 in targets:
		if fx._targets.size()>=MAX_TRAILS:
			break
		fx._targets.append(point-origin)
	fx.top_level=true
	fx.z_as_relative=false
	fx.z_index=shot.lane*50+39
	shot.game.bombs.add_child(fx)
	fx.global_position=origin
	fx.queue_redraw()

## [param delta] 为暂停感知的战斗时间；到期释放所有表现。
func _process(delta:float)->void:
	_age+=delta
	if _age>=_duration or not _shot.is_active():
		queue_free()
		return
	queue_redraw()

## 从大蒜向真实被感染者卷出轻薄气流，而非画一层不透明的3×3覆盖块。
func _draw()->void:
	var t:float=clampf(_age/_duration,0.0,1.0) # 本次扩散的归一化时刻。
	var strength:float=1.0 if _reaper else 0.64 # 亡语短时更浓。
	var entrance:float=sin(clampf(t*1.9,0,1)*PI)
	Mist.mist(self,Vector2(0,-24),Vector2(88,76)*(0.6+t*0.75),Color(0.65,0.92,0.37,entrance*0.44*strength))
	for index:int in range(_targets.size()):
		var target:Vector2=_targets[index] # 冻结的成功施加点。
		var origin:=Vector2(0,-23)
		var axis:Vector2=target-origin
		var normal:Vector2=axis.normalized().orthogonal()
		for mote:int in range(4): # 错峰烟团随扩散逐步变宽和上浮。
			var q:float=clampf(t*1.54-float(mote)*0.12,0.0,1.0)
			if q<=0.0 or q>=1.0:
				continue
			var travel:float=1.0-pow(1.0-q,1.8)
			var center:Vector2=origin.lerp(target,travel)+normal*sin(q*PI*1.8+index*1.21)*8.0*sin(q*PI)+Vector2(0,-15.0*sin(q*PI))
			var fade:float=sin(q*PI)*strength
			var extent:Vector2=Vector2(27,23)*(0.72+q*0.95)
			Mist.mist(self,center,extent,Color(0.35,0.73,0.18,fade*0.51))
			Mist.mist(self,center+Vector2(0,-3),extent*0.55,Color(0.78,1.0,0.49,fade*0.50))
		var arrival:float=sin(clampf((t-0.35)*1.55,0,1)*PI) # 真正接触位置的淡绿回执。
		if arrival>0.01:
			Mist.mist(self,target,Vector2(62,72),Color(0.55,0.89,0.29,arrival*strength*0.39))
