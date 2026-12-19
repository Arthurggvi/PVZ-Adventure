## 路灯花即时防护：按真实光照和占格选择来源，单次爆炸只收费一次。
extends RefCounted

## 献祭无敌使用已有独立战斗时钟，不随献祭者销毁。
const Immunity = preload("res://scripts/adventure/skills/clockmaker_rewind_immunity.gd")

## [param lamp] 和 [param victim] 的真实占格是否在同平台3×3内。
static func _in_guard_range(lamp: Plant000Base, victim: Plant000Base) -> bool:
	if not is_instance_valid(lamp.plant_cell):
		return false
	var origin: PlantCell = lamp.plant_cell # 加护与光照半径独立。
	var cells: Array[PlantCell] = HpComponentPlant._explosion_cells(origin) # 与高坚果爆炸防护共用棋盘拓扑。
	for cell: PlantCell in victim.battle_placement_cells:
		if cell in cells:
			return true
	return victim.plant_cell in cells

## [param runtime] 为本局权威灯名单；[param victim] 是原受击者，[param scope] 同一爆炸共用。
static func absorb(runtime: Node, victim: Plant000Base, scope: CombatHitScope) -> bool:
	if scope == null or scope.plant_impact != CombatHitScope.PlantImpact.EXPLOSION or not runtime.active():
		return false
	var identity: int = victim.get_instance_id() # 同次爆炸已冻结的保护，即使灯在本击死亡也保持。
	if scope.aura_explosion_protected.has(identity):
		return true
	var selected: Plant000Base = null # 选择最近的实际守护者。
	var best: float = INF # 平手取较早实例。
	for lamp: Plant000Base in runtime.sources_for("plantern_guard"):
		if not _in_guard_range(lamp, victim):
			continue
		var distance: float = lamp.global_position.distance_squared_to(victim.global_position)
		if selected == null or distance < best or (is_equal_approx(distance, best) and lamp.get_instance_id() < selected.get_instance_id()):
			selected = lamp
			best = distance
	if selected == null:
		return false
	var lamp_id: int = selected.get_instance_id() # 单次爆炸对同一灯只扣一次5%。
	if scope.aura_explosion_paid.has(lamp_id):
		scope.aura_explosion_protected[identity] = true
		return true
	scope.aura_explosion_paid[lamp_id] = true
	runtime.record_visual(&"guard", selected, victim) # 本次真实扣费对应一次折面收光。
	# 先冻结本灯真正覆盖的所有活体，再扣血，避免爆炸结算顺序决定同一光环保护资格。
	for cell: PlantCell in HpComponentPlant._explosion_cells(selected.plant_cell):
		for plant: Plant000Base in cell.living_plants():
			scope.aura_explosion_protected[plant.get_instance_id()] = true
	scope.aura_explosion_protected[identity] = true
	var hp := selected.hp_component as HpComponentPlant # 费用为实际最大生命比例，不被普通护甲抵消。
	var rule: Dictionary = runtime.rule_for(selected, "plantern_guard")
	var cost: int = maxi(1, roundi(float(hp.max_hp) * float(rule.fraction)))
	var payment: CombatHitScope = CombatHitScope.for_plant_attack(null) # 独立本体流失，不能再次被加护吸收。
	payment.attacker_id = scope.attacker_id
	payment.direct_health_loss = true
	payment.allow_plant_transfer = false
	hp._receive_plant_hit(cost, BulletRegistry.AttackMode.Real, false, false, true, 0, -1, null, payment)
	return true

## [param perform] 为 false 只检查可献祭来源，供原生即死路径判断。
## 执行时先授予独立无敌并写入10%生命，再由灯执行强制死亡，防止连锁献祭。
static func sacrifice(runtime: Node, victim: Plant000Base, perform: bool, notify: bool) -> bool:
	if not runtime.active() or not is_instance_valid(victim) or victim.is_death or victim.hp_component.is_damage_immune():
		return false
	var selected: Plant000Base = null # 排除原目标自身，避免灯替自己死亡却免伤。
	var best: float = INF # 按实际世界距离稳定选最近灯。
	for lamp: Plant000Base in runtime.sources_for("plantern_sacrifice"):
		if lamp == victim or not runtime.covers_plant(lamp, victim):
			continue
		var distance: float = lamp.global_position.distance_squared_to(victim.global_position)
		if selected == null or distance < best or (is_equal_approx(distance, best) and lamp.get_instance_id() < selected.get_instance_id()):
			selected = lamp
			best = distance
	if selected == null:
		return false
	if not perform:
		return true
	var shot := RepeaterShotContext.from_plant(selected) # 只保留战局身份，无敌不依赖活着的母株。
	if shot == null:
		return false
	var rule: Dictionary = runtime.rule_for(selected, "plantern_sacrifice")
	var hp: HpComponent = victim.hp_component # 本击被完全拦截，护甲也不被消耗。
	var restored: int = clampi(ceili(float(hp.max_hp) * float(rule.fraction)), hp.death_hp + 1, hp.max_hp)
	var protected: Array[Plant000Base] = [victim] # 独立无敌节点不会跟随献祭者退出。
	shot.game.add_child(Immunity.new(shot, protected, float(rule.seconds)))
	hp.curr_hp = restored
	if notify:
		hp.signal_hp_loss.emit(hp.curr_hp, false)
	runtime.record_visual(&"sacrifice", selected, victim) # 死亡前冻结真实灯罩的位置。
	selected.character_death_disappear() # 明确代死，绕过其他献祭、无敌、护甲及伤害分担。
	return true
