## 大嘴花冻结转职的群体攻击、邻行残影、击杀减时及吞咽治疗。
extends RefCounted
## 只渲染原株姿态的临时残影。
const EchoVisual = preload("res://scripts/adventure/research/chomper_echo_visual.gd")
const EchoPlan = preload("res://scripts/adventure/research/chomper_echo_plan.gd")
## 实际格范围和落地回调交给独立的空间模块。
const ChomperGrid = preload("res://scripts/adventure/research/chomper_grid.gd")
## 本株冻结词条，不读取后续卡牌修改。
var _rules: Dictionary = {}
## 本次咬合的临时残影视图。
var _echoes: Array[Node2D] = []
## 本次咬合允许的残影地块，攻击时重新核对有效性。
var _echo_cells: Array[PlantCell] = []
## 当前消化周期中成功消化的残影来源格。
var _heal_origins: Array[PlantCell] = []
## 原株消化成功时按吞咽完成瞬间的实际位置治疗。
var _heal_main: bool = false
## 当前同步咬合已经发生的击杀数，启动咀嚼时一次消费。
var _pending_kills: int = 0
## 同步咬合尚未完成，击杀暂记而非修改旧时钟。
var _settling: bool = false
## 同时咬合的三个来源共享抛飞去重账本，防止同一僵尸一帧内被连续抛飞六格。
var _launched: Dictionary[int, bool] = {}
## [param event] 是冻结的本物种书目事件。
func configure(event: Dictionary) -> void:
	_rules[str(event.kind)] = event.duplicate(true)
## [param base] 是原生消化秒数，两项减半独立相乘。
func chew_duration(base: float) -> float:
	return base * float(_rules.get("chomper_rapid_chew", {}).get("multiplier", 1.0)) \
		* float(_rules.get("chomper_ksksk", {}).get("multiplier", 1.0))
## 余孽解除巨人限制，保留大型融合、石像及僵王限制。
func can_swallow_gargantuar() -> bool:
	return _rules.has("chomper_remnant")
## 残影起手和命中由同一组真实格及原生咬合形状决定。
func has_echoes() -> bool:
	return _rules.has("chomper_ksksk")

func has_echo_target(plant: Plant000Base, detect: DetectComponent) -> bool:
	if not has_echoes():
		return false
	for cell: PlantCell in EchoPlan.cells(plant):
		if is_instance_valid(EchoPlan.target(plant,detect,cell)):
			return true
	return false

func begin_bite(plant: Plant000Base) -> void:
	clear_echoes()
	if not has_echoes():
		return
	for cell: PlantCell in EchoPlan.cells(plant):
		var echo := EchoVisual.new()
		plant.add_child(echo)
		echo.configure(plant,cell)
		if is_instance_valid(plant.battle_phase_policy):
			plant.battle_phase_policy.register_execution_participant(echo)
		_echoes.append(echo)
		_echo_cells.append(cell)
## 咬合动画结束时移除残影，不保留独立植株或计时器。
func clear_echoes() -> void:
	for echo: Node2D in _echoes: # 立即隐藏，延迟释放安全退出动画回调。
		if is_instance_valid(echo):
			echo.finish_bite()
	_echoes.clear()
	_echo_cells.clear()
## [param plant] 的原生咬合关键帧；[param detect] 保留攻击状态位与碰撞范围。
## [param primary] 是原行首敌，[param base_damage] 为原生撕咬基础伤害，[param can_swallow] 为物种吞噬门禁。
## 返回本轮是否应进入统一咀嚼状态。
func attack(plant: Plant000Base, detect: DetectComponent, primary: Character000Base,
		base_damage: int, can_swallow: Callable) -> bool:
	var shot := RepeaterShotContext.from_plant(plant) # 落地回调冻结同一战局及原始来源。
	if shot == null:
		return false
	_pending_kills = 0
	_launched.clear()
	_settling = true
	_heal_origins.clear()
	_heal_main = false
	# 各残影先冻结同一关键帧的首敌，随后各自结算；真实死亡目标不会重复吞噬。
	var origins: Array[PlantCell] = [plant.plant_cell] # 原株与最多两处残影来源。
	var targets: Array[Character000Base] = [primary] # 与来源一一对应。
	for cell: PlantCell in _echo_cells:
		if CharacterSkillTargetQuery.is_live_grid_cell(shot.board, cell):
			origins.append(cell)
			targets.append(_echo_target(plant, detect, cell))
	var chewing := false # 任一实际吞噬或钢牙命中均启动共用消化。
	for index: int in origins.size():
		if not shot.is_active():
			break
		var origin: PlantCell = origins[index] # 本轮独立咬合位置。
		var target: Character000Base = targets[index] # 首敌可能已被前一处巨口吞掉。
		if index > 0 and not _eligible(target, detect.can_attack_zombie_status):
			target = _echo_target(plant, detect, origin)
		if not _eligible(target, detect.can_attack_zombie_status):
			continue
		if _resolve_origin(shot, origin, target, detect.can_attack_zombie_status,
				plant.battle_damage(base_damage), can_swallow):
			chewing = true
			if index == 0:
				_heal_main = true
			else:
				_heal_origins.append(origin)
	_settling = false
	return chewing
## 消费同步击杀的减时值（正常动作时间秒数），不会跨空闲轮次积攒。
func take_chew_reduction() -> float:
	var reduction: float = _pending_kills * float(_rules.get("chomper_remnant", {}).get("seconds", 0.0)) # 单次周期扣减。
	_pending_kills = 0
	return reduction
## [param plant] 原株完成真实吞咽动画后治疗；残影成功消化也在此时兑现继承的富饶。
func finish_swallow(plant: Plant000Base) -> void:
	if _rules.has("chomper_abundance") and is_instance_valid(plant.plant_cell):
		var board: BoardRuntime = plant.plant_cell.board # 当前战场，不治疗其他棋盘。
		if board != null:
			if _heal_main:
				_heal_origins.append(plant.plant_cell)
			ChomperGrid.heal_front(board, _heal_origins, int(_rules["chomper_abundance"].heal))
	_heal_origins.clear()
	_heal_main = false
## 保留残影的关键帧查询入口；空间计划与起手共用。
func _echo_target(plant: Plant000Base, detect: DetectComponent, cell: PlantCell) -> Character000Base:
	return EchoPlan.target(plant,detect,cell)
## [param target] 仍须为存活敌方且具备原生受击资格；不绕过退场或受击窗口。
static func _eligible(target: Character000Base, statuses: int) -> bool:
	return CombatExplosion.can_hit_plant_blast(target, -1, -1, statuses) \
		and (not target is Zombie000Base or not target.retiring_from_battle)
## [param shot] 为本轮战局，[param origin] 为攻击来源格，[param target] 为首敌。
## 吞噬成功或钢牙撕咬均记入消化；巨口对不能吞噬者保留原生撕咬。
func _resolve_origin(shot: RepeaterShotContext, origin: PlantCell, target: Character000Base,
		statuses: int, base_damage: int, can_swallow: Callable) -> bool:
	var targets: Array[Character000Base] = [target] # 首敌必定尝试，盘外也保留原生攻击。
	if _rules.has("chomper_giant_mouth"):
		var center: PlantCell = CharacterSkillTargetQuery.grid_target_cell(shot.board, target) # 首敌所在真实格。
		var cells: Array[PlantCell] = CharacterSkillTargetQuery.grid_footprint(shot.board, center,
			int(_rules["chomper_giant_mouth"].radius)) # 目标格及周围一格。
		for zombie: Zombie000Base in ChomperGrid.zombies(shot, cells, statuses):
			if not targets.has(zombie):
				targets.append(zombie)
	ChomperGrid.bite_flash(shot, origin, targets, _rules.has("chomper_giant_mouth"), _rules.has("chomper_steel_teeth") and not (target is Zombie000Base and can_swallow.call(target)))
	var chewing := false # 单来源本轮是否真正进入咀嚼。
	for enemy: Character000Base in targets:
		if not shot.is_active() or not _eligible(enemy, statuses):
			continue
		var steel: bool = _rules.has("chomper_steel_teeth") # 钢牙固定伤害，不再乘星级。
		if enemy is Zombie000Base and can_swallow.call(enemy):
			if enemy.be_chomper_eat():
				_credit(shot, enemy)
				chewing = true
				continue
			if not steel or not _eligible(enemy, statuses):
				continue # 仅钢牙对仍存活的不可吞噬目标走原生受击门禁。
		_damage(shot, enemy, int(_rules["chomper_steel_teeth"].damage) if steel else base_damage)
		chewing = chewing or steel
	if _rules.has("chomper_impulse") and shot.is_active():
		ChomperGrid.launch(shot, origin, statuses, _rules["chomper_impulse"], _damage, self, _launched)
	return chewing
## [param target] 承受 [param amount] 穿透伤害；记录真实死者（含保护者代伤）。
func _damage(shot: RepeaterShotContext, target: Character000Base, amount: int) -> void:
	if not shot.is_active() or not is_instance_valid(target) or target.is_death or target.is_hypno:
		return
	var scope := CombatHitScope.new() # 单击独立归因，代伤共用该命中身份。
	scope.attacker_id = shot.source_id
	var victims: Array[Character000Base] = [] # 最终承伤者的致死候选，伤害后再次核实。
	scope.before_death = func(victim: Character000Base) -> void:
		if is_instance_valid(victim) and not victims.has(victim):
			victims.append(victim)
	var receipt: Dictionary = {} # Boss及普通伤害统一实际结果。
	target.be_attacked_bullet(amount, BulletRegistry.AttackMode.Penetration, false, false, 0, -1, receipt, scope)
	var casualty := receipt.get("casualty") as Character000Base # 普通直接致死回执。
	if is_instance_valid(casualty) and not victims.has(casualty):
		victims.append(casualty)
	for victim: Character000Base in victims:
		if is_instance_valid(victim) and victim.is_death:
			_credit(shot, victim)
## [param casualty] 是本株确切击杀的单位；落地击杀仅扣当前仍运行的消化时钟。
func _credit(shot: RepeaterShotContext, casualty: Character000Base) -> void:
	shot.on_kill(casualty)
	if not _rules.has("chomper_remnant"):
		return
	if _settling:
		_pending_kills += 1
		return
	var plant: Plant000Base = shot.source_plant(false) # 已死亡或换场的原株不能继续减时。
	var timer: SpeedTimer = plant.get_node_or_null("ChewTimer") as SpeedTimer if plant != null else null # 原生变速时钟。
	if timer != null and not timer.is_stopped():
		timer.start_scaled(maxf(0.001, timer.get_base_time_left() - float(_rules["chomper_remnant"].seconds)))
