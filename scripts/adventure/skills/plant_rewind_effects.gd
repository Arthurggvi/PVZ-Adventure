## 逆转时间的植物状态快照。限时效果按剩余战斗秒重建，持续光环由当前棋盘上的来源维护。
extends RefCounted

## 加速与无敌来自同一时钟，必须由原效果统一续接。
const Haste = preload("res://scripts/adventure/research/thymewarp_haste.gd")
## 南瓜牺牲效果属于被保护的宿主。
const Pumpkin = preload("res://scripts/adventure/research/pumpkin_death_buff.gd")
## 多个短暂无敌窗口取并集，复用战局级的到期和退场清理。
const Immunity = preload("res://scripts/adventure/skills/clockmaker_rewind_immunity.gd")
## 悲寒有独立层数、行动封锁和调色板，满层时不能再重复登记封锁。
const Grief = AdventurePlantNegativeEffects.CailleachGrief

## 记录 [param plant] 的可回溯状态，不持有植物、攻击者、计时器或旧来源的引用。
static func capture(plant: Plant000Base) -> Dictionary:
	var hp := plant.hp_component # 附属植物也能记录共同的血池和侵蚀。
	var state := {"health": hp.copy_persistent_health_effects(), "erosion": hp.damage_reduction._erosion,
		"immune": hp.damage_immune, "guard": _timed_immunity(hp, false), "haste": Haste.capture(plant)} # 常规状态。
	var slow := plant.all_timer.get(Character000Base.E_TimerType.IceDecelerate) as Timer # 独立于冰冻的减速。
	var freeze := plant.all_timer.get(Character000Base.E_TimerType.IceFreeze) as Timer # 持久冰壳无融化计时。
	if is_instance_valid(slow) and slow.time_left > 0.0:
		state["slow"] = slow.time_left
	if plant.has_stored_freeze():
		state["freeze"] = Vector2(freeze.time_left if is_instance_valid(freeze) else 0.0,
			plant.ice_followup_duration())
		if hp is HpComponentPlant:
			state["shell"] = hp._ice_shell.rewind_durability()
	for child: Node in plant.get_children(): # 只保留原株自己持有的活动状态。
		if child.is_queued_for_deletion():
			continue
		if child is AdventurePeriodicDamageEffect and child.is_effect_active():
			if not state.has("periodic"):
				state["periodic"] = []
			state.periodic.append(child.rewind_state())
		elif child is AdventurePlantNullification and is_instance_valid(child._stun_timer):
			state["stun"] = child._stun_timer.time_left
		elif child.name == Grief.NODE_NAME:
			state["grief"] = child._stacks
		elif child.name == &"PumpkinDeathBuff":
			state["pumpkin"] = Vector2(child._duration, child._rate)
	return state

## 读取 [param hp] 所有可接续的短暂无敌。只有 [param revoke] 为真时撤回当前株的旧登记。
static func _timed_immunity(hp: HpComponent, revoke: bool) -> float:
	var left := 0.0 # 取最晚失效的窗口，不叠加持续时间。
	for id: int in hp._immunity_sources.keys(): # 无敌按来源结算，不移除仍在覆盖的外部光环。
		if not is_instance_id_valid(id):
			continue
		var source := instance_from_id(id) # 只在当前调用中查询，不写入历史。
		if source.has_method(&"rewind_immunity_seconds"):
			left = maxf(left, source.rewind_immunity_seconds())
			if revoke:
				hp.set_immunity_source(id, false)
	return left

## 在 [param battle] 完成全部差异占位后，将 [param plant] 的独立效果替换为 [param state]。
static func restore(plant: Plant000Base, battle: RepeaterShotContext, state: Dictionary) -> void:
	var hp := plant.hp_component # 复生时始终使用新实例的组件。
	_timed_immunity(hp, true)
	var pumpkin := plant.get_node_or_null(^"PumpkinDeathBuff") # 同帧摘除旧增益，使其先释放原有倍率。
	if is_instance_valid(pumpkin):
		plant.remove_child(pumpkin)
		pumpkin.queue_free()
	for child: Node in plant.get_children(): # 只撤回短时眩晕，保留梯子等存活来源的封锁。
		if child is AdventurePeriodicDamageEffect:
			child.clear()
		elif child is AdventurePlantNullification and is_instance_valid(child._stun_timer):
			child._stun_timer.stop()
			AdventurePlantNullification.release(plant, AdventurePlantNullification.STUN_SOURCE, false)
	Grief.clear_from(plant)
	plant.clear_cold()
	hp.restore_persistent_health_effects(state.health)
	hp.damage_reduction.clear_erosion()
	hp.damage_reduction.erode(state.erosion)
	hp.damage_immune = state.immune
	if state.guard > 0.0:
		var targets: Array[Plant000Base] = [plant] # 临时保护在战斗时钟下独立到期。
		battle.game.add_child(Immunity.new(battle, targets, state.guard))
	if state.has("pumpkin"):
		Pumpkin.grant(plant, state.pumpkin.x, state.pumpkin.y)
	Haste.restore(plant, battle, state.haste)
	for effect: Dictionary in state.get("periodic", []): # 每种跳伤保留各自节拍。
		AdventurePeriodicDamageEffect.restore_on_plant(plant, effect)
	if state.has("grief"):
		Grief.apply_to(plant, state.grief)
	if state.get("stun", 0.0) > 0.0:
		AdventurePlantNullification.grant_stun(plant, state.stun)
	_restore_cold(plant, hp, state)

## 用 [param state] 的已结算秒数复原 [param plant] 的原生寒冷和 [param hp] 的冰壳，不再次施加攻击或关卡倍率。
static func _restore_cold(plant: Plant000Base, hp: HpComponent, state: Dictionary) -> void:
	var freeze: Vector2 = state.get("freeze", Vector2.ZERO) # 已结算的冻结余量和冻后减速秒数。
	plant.restore_cold_clocks(state.get("slow", 0.0), freeze.x, freeze.y)
	if hp is HpComponentPlant and state.has("shell"):
		if freeze.x <= 0.0:
			plant._begin_ice_freeze_control() # 持久冰壳没有到期时钟。
		hp._ice_shell.restore_durability(state.shell)
