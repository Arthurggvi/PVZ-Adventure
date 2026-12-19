## 苹果迫击炮的一轮离手快照。三路共享攻击归属，各自冻结弹种，相位储弹后沿用原结果。
extends RepeaterShotContext

## 普通弹占未转职的份额，四阶分别恰占四分之一。
const SLOTS := 4
## 状态统一交给战斗负面效果入口。
const Status = preload("res://scripts/adventure/adventure_plant_negative_effects.gd")
## 物理查询后仍要按阵营、离场和受击状态过滤。
const Query = preload("res://scripts/battle/plant_target_query.gd")
## 同一轮每行只有一颗炮弹，以离手行取回原弹种，追踪换行不再查询。
var _rounds: Dictionary[int, Dictionary] = {}

## 从 [param pool] 为 [param row] 独立抽取一次，返回仅参与直击的伤害倍率。
func roll(row: int, pool: Array[Dictionary]) -> float:
	if pool.is_empty():
		return 1.0
	var slot := randi_range(0, SLOTS - 1) # 四个等宽区间，没有先后覆盖。
	if slot >= pool.size():
		return 1.0
	_rounds[row] = pool[slot]
	return float(pool[slot].damage)

## 取得 [param row] 离手时的效果参数，普通弹没有宝石状态。
func round_for(row: int) -> Dictionary:
	return _rounds.get(row, {})

## [param gem] 的直击只交给 [param receipt] 确认的承伤者。[param contact] 为原碰撞对象，避免护卫转伤时重复添加。
## 按 [param point]、[param row] 的实际格距向一格内 [param states] 允许的敌人扩散状态，返回溅射接触位置供碎晶落点使用。
func resolve(gem: Dictionary, contact: Character000Base, receipt: Variant, point: Vector2, row: int, states: int) -> PackedVector2Array:
	var splashes := PackedVector2Array() # 不向视觉层转交角色引用。
	if gem.is_empty() or gem.gem == &"diamond" or not is_active():
		return splashes
	var recipient: Character000Base # 原目标和实际承伤者分别排除，致死直击仍能溅射。
	if contact != null:
		if not receipt is Dictionary or receipt.get("duplicate_hit", false) or int(receipt.get("actual_loss", 0)) <= 0:
			return splashes
		recipient = HpComponent.hit_recipient(receipt)
	var targets: Array[Zombie000Base] = [] # 先冻结候选，再施加可能切换阵营或引爆的状态。
	if recipient is Zombie000Base:
		targets.append(recipient)
	var radius := pitch_at(point, row) # 不同棋盘按宽高各一格计算椭圆。
	for area: Area2D in RepeaterFieldQueries.area(self, point, row, 2.0): # 只查敌方真实受击层。
		var enemy := area.owner as Zombie000Base # 多个受击框共用一个主体。
		if enemy == null or enemy == contact or targets.has(enemy) or not Query.eligible(enemy, states):
			continue
		var rect := Query.bounds(enemy) # 取距离撞击点最近的受击框边缘。
		var offset := point.clamp(rect.position, rect.end) - point # 先做宽相查找，再裁去方形四角。
		if (offset / radius).length_squared() <= 1.0:
			targets.append(enemy)
			if splashes.size() < 8: # 密集重叠时限制微光数量，所有状态仍独立结算。
				splashes.append(-offset)
	for target: Zombie000Base in targets: # 同一颗宝石每个目标独立结算一次。
		if not is_active():
			break
		if is_instance_valid(target) and not target.is_death and not target.is_hypno and not target.is_queued_for_deletion():
			_apply(target, gem)
	return splashes

## 对 [param target] 施加 [param gem] 的同一组状态。跳伤和引爆引用战局快照，不回查母株或弹体。
func _apply(target: Zombie000Base, gem: Dictionary) -> void:
	match gem.gem:
		&"gold":
			Status.apply(target, Status.Kind.STUN, source_id, gem.stun)
		&"jade", &"agate":
			var source := self # 闭包保留离手归属直到最后一跳，弹体可立即回收。
			var ticks := {"on_kill": func(dead: Character000Base) -> void: source.on_kill(dead)} # 只回报实际造成击杀的来源。
			if gem.gem == &"jade":
				Status.apply(target, Status.Kind.POISON, source_id, gem.poison, 0.0, ticks)
			else:
				Status.apply(target, Status.Kind.BURN, source_id, gem.burn, 0.0, ticks)
				Status.apply(target, Status.Kind.DETONATION_CHARGE, source_id, gem.charge, 0.0,
					{"on_detonate": RepeaterAreaEffects.detonate.bind(self)})
		&"obsidian":
			Status.apply(target, Status.Kind.DEGRADATION, source_id, gem.degradation)
		&"aquamarine":
			Status.apply(target, Status.Kind.ICE_SLOW, source_id, gem.slow)
			Status.apply(target, Status.Kind.FREEZE_CHARGE, source_id, gem.freeze)
		&"violet":
			var runtime := game.bullets.get_node_or_null(^"CactusBattleEffects") # 与仙人掌共用全场感电与连锁预算。
			if runtime == null:
				runtime = load("res://scripts/adventure/research/cactus_battle_effects.gd").new(game)
				game.bullets.add_child(runtime)
			Status.apply(target, Status.Kind.CACTUS_SHOCK, source_id, 1.0, 0.0, {"cactus_runtime": runtime, "shot": self})
			Status.apply(target, Status.Kind.SILENCE, source_id, gem.silence)
		&"opal":
			if target.hp_component.living_health_fraction() <= gem.hp_limit and randf() < gem.charm:
				Status.apply(target, Status.Kind.CHARM, source_id)
