## 普通僵尸先保留短暂原生死亡动作，再由无脚本的精灵代理跌入炉膛。
extends Node2D
const Pose := preload("res://scripts/adventure/garden_airship/garden_airship_death_pose.gd") # 原项目的纯视觉快照工具。
const FALL_SHADER := preload("res://shaders/adventure/wonderland/john_furnace_fall.gdshader") # 真实桥面遮挡。
const CAP := 12 # 并发代理上限。
var _pending: Array[Dictionary] = [] # 已死亡、等待原生动作。
var _active: Array[Dictionary] = [] # 视觉代理，独立于玩法。
var _material: ShaderMaterial # 全部代理共享遮挡材质。
var _failure := 0.0 # 噩梦引力表现权重。
var captured := 0 # 验收计数。

## [param platform] 使用既有前景 alpha，不创建遮罩图。
func configure(platform: Texture2D) -> void:
	_material = ShaderMaterial.new()
	_material.shader = FALL_SHADER
	_material.set_shader_parameter("platform",platform)

## [param zombie] 已由真实死亡信号确认，不接管专用爆炸与 Boss。
func schedule(zombie: Zombie000Base) -> void:
	if _pending.size()+_active.size()>=CAP or not is_instance_valid(zombie.body):
		return
	if zombie.zombie_type in [CharacterRegistry.ZombieType.Z013Zamboni,CharacterRegistry.ZombieType.Z034Fighter,CharacterRegistry.ZombieType.Z038ArbiterX,CharacterRegistry.ZombieType.Z039CannonTurret,CharacterRegistry.ZombieType.Z040TransportAirship,CharacterRegistry.ZombieType.Z041RocketImp]:
		return
	if zombie.hp_component.death_cause != CombatHitScope.DeathCause.NORMAL:
		return
	_pending.append({"id":zombie.get_instance_id(),"delay":.34 if _failure>.45 else .52})

## [param delta] 战斗时间；所有代理只改变纯视觉节点。
func advance(delta: float, failure: float) -> void:
	_failure = failure
	for i in range(_pending.size()-1,-1,-1): # 等待原生死亡动作。
		var p: Dictionary = _pending[i] # 延时快照。
		p.delay -= delta
		if p.delay<=0.0:
			var zombie := instance_from_id(p.id) as Zombie000Base # 只查仍在场的身体。
			_pending.remove_at(i)
			if is_instance_valid(zombie) and zombie.is_death and not zombie.is_queued_for_deletion():
				_capture(zombie)
	for i in range(_active.size()-1,-1,-1): # 回收跌落代理。
		var a: Dictionary = _active[i] # 已捕捉的姿态。
		a.age += delta
		var q: float = a.age/a.life # 归一化坠落时间。
		if q>=1.0:
			a.node.queue_free()
			_active.remove_at(i)
			continue
		var p: Vector2 = a.start # 起点脚下。
		var drift := smoothstep(.12,1.0,q) # 先下落、后偏转。
		var goal := Vector2(670.0,322.5) # 实际黑洞中心。
		a.node.position = p.lerp(goal,drift*.96)+Vector2(sin(q*PI)*55.0*a.sign,sin(q*PI)*86.0)+a.get("velocity",Vector2.ZERO)*minf(a.age,.3)*(1.0-q)
		a.node.scale = a.scale*maxf(.08,1.0-q*.94)
		a.node.rotation = a.rot+a.sign*(q*.36+q*q*2.0)
		a.node.modulate.a = 1.0-smoothstep(.66,1.0,q)
		if q>.20 and not a.masked:
			a.masked = true
			for part in a.node.find_children("*","CanvasItem",true,false): # 下沉到主栈桥之后。
				if (part is Sprite2D or part is AnimatedSprite2D) and part.material == null and not part.use_parent_material:
					part.material = _material

## [param zombie] 仍存活于死亡动画树时复制纯绘制姿态。
func _capture(zombie: Zombie000Base) -> void:
	if not zombie.body.is_visible_in_tree() or zombie.retiring_from_battle:
		return
	var pose := Pose.capture(zombie.body,get_parent() as CanvasItem) # 不复制战斗组件。
	if pose == null:
		return
	var transform := zombie.body.global_transform # 初始变换完全匹配。
	add_child(pose)
	pose.global_transform = transform
	pose.z_index = 0
	_active.append({"node":pose,"start":pose.position,"scale":pose.scale,"rot":pose.rotation,"sign":1.0 if zombie.global_position.x<670.0 else -1.0,"age":0.0,"life":lerpf(2.0,1.48,_failure),"masked":false})
	zombie.body.hide()
	if is_instance_valid(zombie.shadow):
		zombie.shadow.hide()
	captured += 1

## [param visual] 原生已经脱落的装备/灰烬；不接管原节点生命周期。
func capture_residue(visual: Node2D, velocity: Vector2) -> void:
	if _active.size()+_pending.size()>=CAP or not is_instance_valid(visual) or not visual.is_visible_in_tree():
		return
	var pose := Pose.capture(visual,get_parent() as CanvasItem) # 仅已有纹理。
	if pose == null:
		return
	var transform := visual.global_transform # 原生脱落位置。
	add_child(pose)
	pose.global_transform = transform
	_active.append({"node":pose,"start":pose.position,"scale":pose.scale,"rot":pose.rotation,"sign":1.0 if pose.position.x<670.0 else -1.0,"age":0.0,"life":1.20,"masked":false,"velocity":velocity})
	visual.hide()

func reset() -> void:
	_pending.clear()
	for a in _active:
		if is_instance_valid(a.node):
			a.node.queue_free()
	_active.clear()
