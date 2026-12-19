## 向日葵战斗转职：成功用卡与在场邻接效果共享冻结配方，互不混用。
extends Node
class_name AdventureSunflowerPromotionRuntime

## 向日葵注册物种；花田历史规则不对向日葵卡互相减费。
const SUNFLOWER: int = CharacterRegistry.PlantType.P002SunFlower
## 圣战增伤的独立来源，与其他光环合成。
const AURA_KEY: StringName = &"sunflower_holy_war"

## 本阶段所属的真实战场。
var game: MainGameManager
## 当前战斗的独立卡槽。
var _slots: CardSlotBattle
## 上一轮受益目标的弱引用；不持有已释放植物。
var _affected: Dictionary[int, WeakRef] = {}


## 在入树前绑定 [param owner_game]，阶段交接时重新读取真实棋盘。
func setup(owner_game: MainGameManager) -> void:
	game = owner_game


func _ready() -> void:
	if not is_instance_valid(game) or not is_instance_valid(game.card_manager) or game.board == null:
		return
	_slots = game.card_manager.card_slot_battle
	if is_instance_valid(_slots):
		_slots.signal_card_committed.connect(_on_card_committed)
	game.board.plant_relocated.connect(_refresh_blessings)
	game.board.plant_activity_changed.connect(_on_plant_activity_changed)
	for cell: PlantCell in game.board.cells(): # 真实地块拓扑统一订阅。
		cell.signal_plant_create.connect(_refresh_blessings.unbind(2))
		cell.signal_plant_free.connect(_refresh_blessings.unbind(2))
	_refresh_blessings()


## 从 [param profile] 获取合法向日葵的已选事件；非法链和普通卡不授予转职。
static func _rules(profile: PlantSpawnProfile) -> Dictionary:
	var rules: Dictionary = {} # 当前冻结配方的事件参数。
	if profile == null or not profile.matches_plant_type(SUNFLOWER):
		return rules
	var record: PlantCardInstance = PlantCardInstance.from_dict(profile.snapshot()) # 与出生属性使用同一解析入口。
	for event: Dictionary in AdventurePromotionCatalog.effects(record).events: # 目录负责校验完整转职链。
		rules[str(event.kind)] = event
	return rules


## [param card] 已完成成功种植；[param consumed_followup] 为已消费的续种标记。
## [param paid_sun] 必须大于零才满足共鸣的付费条件；花田不要求扣费。
func _on_card_committed(card: Card, consumed_followup: bool, paid_sun: int) -> void:
	if not is_instance_valid(card) or card.is_queued_for_deletion() or not is_instance_valid(_slots) or not _slots.curr_cards.has(card):
		return
	if card.card_reference == null or card.card_reference.card_type != ResourceCardReference.CardType.Plant:
		return
	var rules: Dictionary = _rules(card.plant_spawn_profile) # 只使用本次成功提交的卡自身书目。
	if rules.has("deck_cost_discount"):
		var step: int = int(rules["deck_cost_discount"].get("step", 0)) # 目录声明的每次减免。
		for other: Card in _slots.curr_cards: # 按真实卡实例累计，各自成功使用后清空。
			if not is_instance_valid(other) or other.is_queued_for_deletion() or other.card_reference == null:
				continue
			if other.card_reference.card_type == ResourceCardReference.CardType.Plant and other.card_reference.content_id != SUNFLOWER:
				other.add_next_planting_discount(step)
				other.judge_sun_enough(_slots.sun_value)
	if rules.has("card_resonance") and paid_sun > 0 and not consumed_followup:
		card.set_card_cool_end()
		card.arm_resonance_next_free()
		card.judge_sun_enough(_slots.sun_value)
	AdventureSunShroomCardEffects.on_card_committed(card, consumed_followup, _slots)


## [param plant] 的活动状态改变；只有向日葵来源的锁定变化影响圣战覆盖。
func _on_plant_activity_changed(plant: Plant000Base) -> void:
	if is_instance_valid(plant) and plant.plant_type == SUNFLOWER:
		_refresh_blessings()


## 地块占用、移动及活动封锁变更时重建圣战覆盖；没有逐帧扫描或独立计时器。
## 同家族多个来源取最大值，单株跨格占用只结算一次。
func _refresh_blessings() -> void:
	if not is_instance_valid(game) or game.board == null or not is_inside_tree():
		return
	var next: Dictionary[int, WeakRef] = {} # 本轮真实受益植株。
	var bonuses: Dictionary[int, Vector2] = {} # 按实例归并增伤和减伤参数。
	for source_cell: PlantCell in game.board.cells(): # 当前战场真实种植点。
		if not is_instance_valid(source_cell) or source_cell.is_queued_for_deletion():
			continue
		for source: Plant000Base in source_cell.living_plants(): # 普通及伴生活株共享来源查询。
			if source.plant_type != SUNFLOWER or source.is_activity_blocked():
				continue
			var aura: Dictionary = _rules(source.plant_spawn_profile).get("adjacent_aura", {}) # 目录提供合法光环参数。
			if aura.is_empty():
				continue
			var bonus := Vector2(float(aura.get("damage_bonus", 0.0)), float(aura.get("damage_reduction", 0.0))) # 每个来源的两项贡献。
			for target_cell: PlantCell in game.board.horizontal_neighbors(source_cell): # 同排前后拓扑邻格。
				if not is_instance_valid(target_cell) or target_cell.is_queued_for_deletion():
					continue
				for target: Plant000Base in target_cell.living_plants(): # 多格目标按实际实例归并。
					var id: int = target.get_instance_id() # 单株同家族不重复叠加。
					next[id] = weakref(target)
					var previous: Vector2 = bonuses.get(id, Vector2.ZERO) # 已覆盖来源的最大贡献。
					bonuses[id] = Vector2(maxf(previous.x, bonus.x), maxf(previous.y, bonus.y))
	for id: int in _affected: # 失去最后一个来源时只撤销圣战自身效果。
		if not next.has(id):
			_set_blessing(_affected[id], Vector2.ZERO)
	for id: int in next: # 按实际来源参数幂等授予。
		_set_blessing(next[id], bonuses[id])
	_affected = next


## [param reference] 是目标弱引用；[param bonus] 分别为增伤与减伤，零表示撤销。
func _set_blessing(reference: WeakRef, bonus: Vector2) -> void:
	var plant: Plant000Base = reference.get_ref() as Plant000Base # 已释放目标不再访问。
	if not is_instance_valid(plant):
		return
	plant.set_battle_aura_damage_source(AURA_KEY, bonus.x)
	if is_instance_valid(plant.hp_component):
		plant.hp_component.damage_reduction.set_source(get_instance_id(), bonus.y)


## 阶段退场只撤销本阶段光环；下一阶段从保留的植株重新推导。
func _exit_tree() -> void:
	for reference: WeakRef in _affected.values(): # 释放前清除实际仍存活的目标。
		_set_blessing(reference, Vector2.ZERO)
	_affected.clear()
