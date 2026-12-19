## 豌豆协同的棋盘与卡牌派生属性：只读取当前已种植的真实实例。
extends Node
class_name AdventurePeaSynergyRuntime

## 同种豌豆射手的注册物种编号。
const PEA := 1
## 互不覆盖其他增伤光环的专用来源。
const AURA_KEY: StringName = &"peashooter_synergy"
## 由关卡运行时注入的战斗场景。
var game: MainGameManager
## 上一轮受光环影响的植物弱引用，撤销时不持有已销毁实例。
var _affected: Dictionary[int, WeakRef] = {}
## 一帧内多个种植/死亡事件只触发一次全盘重算。
var _pending: bool = false
## 包括被封锁的有效来源；演出暂停可能直接改变 process_mode。
var _has_potential_source: bool = false

## [param battle] 当前关卡游戏管理器，须在加入场景树前配置。
func setup(battle: MainGameManager) -> void:
	game = battle

func _ready() -> void:
	if not is_instance_valid(game) or not is_instance_valid(game.plant_cell_manager):
		return
	game.board.plant_relocated.connect(_on_board_change)
	game.board.plant_activity_changed.connect(_on_activity_changed)
	for row: Array in game.plant_cell_manager.all_plant_cells:
		for cell: PlantCell in row:
			cell.signal_plant_create.connect(_on_board_change.unbind(2))
			cell.signal_plant_free.connect(_on_board_change.unbind(2))
	_refresh()

func _on_board_change() -> void:
	if _pending:
		return
	_pending = true
	_flush_pending.call_deferred()

## 活动变更可能已经同步消费了此前的棋盘变更；不再重复刷新。
func _flush_pending() -> void:
	if _pending:
		_refresh()

## [param plant] 实际锁定变化时即时撤销/恢复该协同来源。
func _on_activity_changed(plant: Plant000Base) -> void:
	if not is_instance_valid(plant) or int(plant.plant_type) != PEA:
		return
	# 普通接收者被封锁不改变在场计数、邻接关系或任何协同来源。
	# 仍需同步消费尚未发布的种植/死亡/换格，以及合法协同来源的变化。
	if _pending or _has_potential_source or not _active(plant) or float(_synergy_rule(plant.plant_spawn_profile).get("adjacent_damage", 0.0)) > 0.0:
		_refresh()

## [param profile] 是真实冻结配方；只返回目录已验证的协同事件参数。
static func _synergy_rule(profile: PlantSpawnProfile) -> Dictionary:
	if profile == null or not profile.matches_plant_type(PEA):
		return {}
	var record: PlantCardInstance = PlantCardInstance.from_dict(profile.snapshot()) # 与实际出战数值共用合法链检查。
	for event: Dictionary in AdventurePromotionCatalog.effects(record).events:
		if event.kind == "pea_synergy":
			return event
	return {}

## 冻结配方不可变；单次刷新内同一配方只走一次合法链检查。
## 缓存仅属于本次栈帧，不额外延长战斗对象生命周期。
static func _rule_in_refresh(profile: PlantSpawnProfile, rules: Dictionary) -> Dictionary:
	if profile == null:
		return {}
	if not rules.has(profile):
		rules[profile] = _synergy_rule(profile)
	return rules[profile]

## 存活豌豆射手按实例去重，相邻双方至少一人携带有效协同才计一条关系。
func _refresh() -> void:
	_pending = false
	if not is_instance_valid(game) or not is_instance_valid(game.plant_cell_manager):
		return
	var rules: Dictionary = {}
	var has_source: bool = false
	_has_potential_source = false
	var plants: Dictionary[int, Plant000Base] = {}
	var sources: Dictionary[int, float] = {} # 有效协同来源及其冻结的邻接增伤。
	for row: Array in game.plant_cell_manager.all_plant_cells:
		for cell: PlantCell in row:
			for entry: Variant in cell.plant_in_cell.values():
				var plant: Plant000Base = entry as Plant000Base
				if not _active(plant) or int(plant.plant_type) != PEA:
					continue
				var id: int = plant.get_instance_id()
				if plants.has(id):
					continue
				plants[id] = plant
				var rule: Dictionary = _rule_in_refresh(plant.plant_spawn_profile, rules) # 目录参数与卡牌费用同源。
				sources[id] = 0.0 if plant.is_activity_blocked() else float(rule.get("adjacent_damage", 0.0))
				_has_potential_source = _has_potential_source or float(rule.get("adjacent_damage", 0.0)) > 0.0
				has_source = has_source or float(sources[id]) > 0.0
	var buffs: Dictionary[int, float] = {}
	# 没有任何有效来源时，边集合必为空；仍按原规则清理旧光环和刷新卡牌。
	if has_source:
		var ids: Array = plants.keys()
		for i: int in range(ids.size()):
			var left: Plant000Base = plants[ids[i]]
			var neighbors: Array[PlantCell] = game.board.neighbors(left.plant_cell) # 每个来源只查询一次拓扑。
			for j: int in range(i + 1, ids.size()):
				var right: Plant000Base = plants[ids[j]]
				var bonus: float = maxf(sources[ids[i]], sources[ids[j]]) # 相邻关系只结算一次。
				if bonus <= 0.0 or not neighbors.has(right.plant_cell):
					continue
				buffs[ids[i]] = float(buffs.get(ids[i], 0.0)) + bonus
				buffs[ids[j]] = float(buffs.get(ids[j], 0.0)) + bonus
	for id: int in _affected:
		if buffs.has(id):
			continue
		var former: Plant000Base = _affected[id].get_ref() as Plant000Base
		if is_instance_valid(former):
			former.set_battle_aura_damage_source(AURA_KEY, 0.0)
	_affected.clear()
	for id: int in buffs:
		var plant: Plant000Base = plants[id]
		plant.set_battle_aura_damage_source(AURA_KEY, buffs[id])
		_affected[id] = weakref(plant)
	_refresh_cards(plants.size(), rules)

## 本卡的价格和下一次冷却按场上同种总数修正，最多叠加五层。
func _refresh_cards(plant_count: int, rules: Dictionary) -> void:
	if not is_instance_valid(game.card_manager):
		return
	var slots: CardSlotBattle = game.card_manager.card_slot_battle
	if not is_instance_valid(slots):
		return
	for card: Card in slots.curr_cards:
		if card == null or int(card.battle_card_data.get("plant_type", 0)) != PEA:
			continue
		var rule: Dictionary = _rule_in_refresh(card.plant_spawn_profile, rules) # 仅本卡合法协同享受持续减费。
		var count: int = clampi(plant_count, 0, maxi(0, int(rule.get("maximum", 0)))) # 目录声明的最大有效株数。
		card.set_pea_synergy_modifiers(count * int(rule.get("cost_per_plant", 0)),
			count * float(rule.get("cooldown_per_plant", 0.0)))

## 只有仍属于本场景且存活的植物参与邻接与数量计算。
func _active(plant: Plant000Base) -> bool:
	return is_instance_valid(plant) and plant.is_inside_tree() and not plant.is_queued_for_deletion() and not plant.is_death

func _exit_tree() -> void:
	for id: int in _affected:
		var plant: Plant000Base = _affected[id].get_ref() as Plant000Base
		if is_instance_valid(plant):
			plant.set_battle_aura_damage_source(AURA_KEY, 0.0)
	_affected.clear()
	if is_instance_valid(game) and is_instance_valid(game.card_manager):
		var slots: CardSlotBattle = game.card_manager.card_slot_battle
		if is_instance_valid(slots):
			for card: Card in slots.curr_cards:
				if is_instance_valid(card):
					card.set_pea_synergy_modifiers(0, 0.0)
