## 过载使用原 565 次发射事件和同一解析弹道，每弹只伤最先接触的植物。
extends RefCounted

## 主线狂暴的单弹伤害配置。
const MainlineBalance = preload("res://scripts/character/zombie_boss/shared/furnace_mainline_balance.gd")
## 按起手阶段确定的单弹闪电伤害。
var _damage: int = 20
## 当前动作使用的正式战局门禁。
const Context = preload("res://scripts/character/zombie_boss/john/john_combat_context.gd")
## 接收真实首个接触点的原弹幕表现。
const BarrageFX = preload("res://scripts/character/zombie_boss/john/barrage_fx.gd")
## 只在弹幕实际命中植物时使用的本体紫光。
const PlantBurn = preload("res://scripts/character/zombie_boss/john/barrage_plant_burn.gd")
## 原生植物真实受击区位于物理第九层。
const PLANT_HURT_LAYER: int = 256
## 与原弹体一致的有效寿命，单位真实动作秒。
const LIFETIME: float = 1.15
## 当前动作的世界身份。
var _context: Context
## 原表现弹幕节点，世界变换和发射表均从这里读取。
var _effect: BarrageFX
## 原事件表的只读引用，停止时仅解除引用，禁止 clear 污染表现。
var _shots: Array = []
## 已出生且还未接触前排目标的事件索引。
var _live: Array[int] = []
## 下一枚尚未出生的事件索引，只单向推进。
var _next: int = 0
## 上次真实动作采样，低帧率时覆盖整段传播距离。
var _previous: float = 0.0
## 单个可复用的原生物理射线查询，不逐弹逐帧分配查询对象。
var _ray: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.new()
## 仅排除非植物代理或已经退出的碰撞区，单次查询后清空。
var _excluded: Array[RID] = []
## 每弹仍各自结算，但共享不去重的来源和电击语义。
var _scope: CombatHitScope
## 供真实验收读取的已经确认命中的光弹数。
var hits: int = 0

## [param context] 已通过门禁；[param presentation] 持有唯一的原弹幕节点和事件表。
func begin(context: Context, presentation: Node2D) -> void:
	stop()
	_context = context
	_damage = 20
	if bool(context.boss.get("phase_two_overloaded")):
		_damage = MainlineBalance.BARRAGE_DAMAGE if MainlineBalance.active(context.game) else 40
	var extended: Node = presentation.get("_extended") as Node # 不另外加载事件资源。
	_effect = extended.get("_effect") as BarrageFX if is_instance_valid(extended) else null
	if not is_instance_valid(_effect):
		return
	var schedule: RefCounted = _effect.get("_schedule") as RefCounted # 原生固定出生锚点已在资源里。
	_shots = schedule.get("shots") if schedule != null else []
	_scope = CombatHitScope.for_plant_attack(context.boss)
	_scope.hit_tags = CombatHitScope.HitTag.ELECTRIC
	_ray.collision_mask = PLANT_HURT_LAYER
	_ray.collide_with_areas = true
	_ray.collide_with_bodies = false
	_ray.hit_from_inside = true

## [param time] 与表现同一时钟；在姿态采样后扫掠出生点到当前弹头，绝不按帧重复伤害。
func sample(time: float) -> void:
	var context: Context = _context # 原生命中可同步结束施放者，使用稳定的本栈门禁。
	if context == null or not context.is_active() or not is_instance_valid(_effect):
		return
	while _next < _shots.size() and float(_shots[_next][0]) <= time:
		_live.append(_next)
		_next += 1
	var trajectory: Variant = _effect.get("_projectiles") # 原解析函数，同时供视觉尾迹使用。
	for slot: int in range(_live.size() - 1, -1, -1): # 删除已命中/过期事件不影响未处理索引。
		var shot_index: int = _live[slot] # 战斗与绘制共用的发射事件索引，删除游标后仍能定位该弹。
		var row: Array = _shots[shot_index] # 同一发的出生时间、方向、速度、种子和冻结原点。
		var age: float = minf(LIFETIME, time - float(row[0])) # 本帧终点限定在原始有效寿命内。
		var old_age: float = clampf(_previous - float(row[0]), 0.0, LIFETIME) # 新生弹从原冻结发射点开始。
		var direction: Vector2 = Vector2(float(row[2]), float(row[3])).normalized() # 原前方扇区单位方向。
		var normal: Vector2 = Vector2(-direction.y, direction.x) # 与原电浆横向波动一致的法线。
		var origin: Vector2 = Vector2(float(row[8]), float(row[9])) # 不追踪之后移动的掌心。
		var start: Vector2 = trajectory._position(origin, direction, normal, float(row[4]), old_age, float(row[6])) # 历史弹头。
		var finish: Vector2 = trajectory._position(origin, direction, normal, float(row[4]), age, float(row[6])) # 当前弹头。
		var world_start: Vector2 = _effect.to_global(start) # 本帧扫掠起点，单位世界像素。
		var world_finish: Vector2 = _effect.to_global(finish) # 本帧扫掠终点，单位世界像素。
		var contact: Dictionary = _first_contact(world_start, world_finish) # 原生受击形状负责前后遮挡。
		if not contact.is_empty():
			var target: Plant000Base = contact["target"] # 本弹唯一交给原生伤害入口的承伤植物。
			var position: Vector2 = contact["position"] # 射线与实际受击区的首次接触位置，单位世界像素。
			var progress: float = clampf(world_start.distance_to(position) / world_start.distance_to(world_finish), 0.0, 1.0) # 接触点在本帧线段内的归一化位置。
			var impact_time: float = float(row[0]) + lerpf(old_age, age, progress) # 沿扫掠线段插值所得的命中动作秒数。
			# 先记录碰撞，原生承伤回调可能同步结束动作并释放特效。
			_effect.record_impact(shot_index, impact_time, position)
			PlantBurn.flash(target)
			_live.remove_at(slot)
			hits += 1
			if hits==1:print("JOHN_BARRAGE_FIRST_HIT damage=",_damage," target=",target.get_instance_id())
			target.be_attacked_bullet(_damage, BulletRegistry.AttackMode.Norm, true, false, 0, -1, null, _scope)
			if not context.is_active():
				return
		elif time - float(row[0]) >= LIFETIME:
			_live.remove_at(slot)
	_previous = time

## [param start] 到 [param finish] 为本帧真实世界弹道；返回首个有效植物的受击身份和碰撞数据，未接触时返回空字典。
func _first_contact(start: Vector2, finish: Vector2) -> Dictionary:
	if start.is_equal_approx(finish):
		return {}
	_ray.from = start
	_ray.to = finish
	_excluded.clear()
	var space: PhysicsDirectSpaceState2D = _effect.get_world_2d().direct_space_state # 复用当前战场的物理索引。
	for _attempt: int in range(8): # 只跳过少量失效碰撞代理，禁止无界重试。
		_ray.exclude = _excluded
		var hit: Dictionary = space.intersect_ray(_ray) # 原生查询已按沿射线最近距离排序。
		if hit.is_empty():
			return hit
		var area: Area2D = hit.get("collider") as Area2D # 植物 HurtBoxReal 的场景所有者是角色。
		var character: Character000Base = area.owner as Character000Base if is_instance_valid(area) else null # 附属受击代理仍走原 owner。
		var plant: Plant000Base = character.combat_hit_owner() as Plant000Base if character != null else null # 真实承伤身份。
		if plant != null and _context.valid_target(plant) and is_instance_valid(plant.hurt_box_component) \
				and plant.hurt_box_component.is_enabling \
				and not plant.battle_hidden_from_zombies:
			hit["target"] = plant
			return hit
		_excluded.append(hit["rid"])
	return {}

## 取消时丢弃本次事件引用和扫掠记录；不改原 565 发/11 雷的数量或视觉节拍。
func stop() -> void:
	_context = null
	_effect = null
	_shots = []
	_live = []
	_next = 0
	_previous = 0.0
	_scope = null
	hits = 0
	_excluded.clear()
