## 每次真实吹风的独立结算；退场后的余程仅持有战局快照，不依赖母株存活。
extends RefCounted

const WindField = preload("res://scripts/adventure/research/blover_wind_field.gd")
const Negative = AdventurePlantNegativeEffects.Kind

var _battle: RepeaterShotContext
var _rules: Dictionary[String, Dictionary] = {}
var _rewarded: Dictionary[int, bool] = {}

## 使用同一原生吹风入口处理零转与已转职三叶草。
static func perform(plant: Plant000Base, rules: Dictionary[String, Dictionary]) -> void:
	var game: MainGameManager = Global.main_game
	if not is_instance_valid(game) or not game.is_ancestor_of(plant):
		return
	var cast := new()
	cast._battle = RepeaterShotContext.new()
	cast._battle.game = game
	cast._battle.board = game.board
	cast._battle.round_index = game.curr_game_round
	cast._battle.phase = AdventureSession.get_active_phase(game.game_para)
	cast._battle.source_id = plant.get_instance_id()
	if not cast._battle.is_active():
		return
	cast._rules = rules.duplicate(true)
	cast._resolve()

func _resolve() -> void:
	var extra: int = int(_rules.get("blover_breath", {}).get("extra_cells", 0))
	extra += int(_rules.get("blover_gale", {}).get("extra_cells", 0))
	# 位移完成可能晚于一次性母株退场；闭包显式持有本次 RefCounted 快照。
	var cast := self
	var solar: Callable = Callable()
	if _rules.has("blover_solar"):
		solar = func(target: Zombie000Base) -> void: cast._on_exit(target)
	var status: Callable = _on_target if _rules.has("blover_cold_front") or _rules.has("blover_north_wind") else Callable()
	AdventureZombieWindGust.blow_all(_battle.game.zombie_manager, extra, status, solar)
	if not _battle.is_active():
		return
	if _rules.has("blover_space_glide"):
		WindField.start(_battle, float(_rules["blover_space_glide"].seconds))
	if _rules.has("blover_spring"):
		_reduce_cards(float(_rules["blover_spring"].seconds))
	if _rules.has("blover_tailwind"):
		var rule: Dictionary = _rules["blover_tailwind"]
		AdventureBoardAttackRate.apply_to_board(_battle, _battle.source_id, float(rule.seconds),
			0.0, float(rule.rate), Character000Base.E_Influence_Speed_Factor.BloverTailwind)

## 同步调用公共负面入口；所有物种免控、冻结恢复窗、劣化最强值均由原状态拥有。
func _on_target(target: Zombie000Base) -> void:
	if not _battle.is_active() or not AdventureZombieWindGust.is_live_hostile(target):
		return
	if _rules.has("blover_cold_front"):
		AdventurePlantNegativeEffects.apply(target, Negative.ICE_SLOW, _battle.source_id,
			float(_rules["blover_cold_front"].seconds))
	if _rules.has("blover_north_wind"):
		var north: Dictionary = _rules["blover_north_wind"]
		AdventurePlantNegativeEffects.apply(target, Negative.FREEZE_CHARGE, _battle.source_id,
			float(north.freeze_points))
		AdventurePlantNegativeEffects.apply(target, Negative.DEGRADATION, _battle.source_id,
			float(north.degradation))

## 实际从屏内吹到屏外才奖励；同一施放、同一敌人仅兑现一次。
func _on_exit(target: Zombie000Base) -> void:
	if not _battle.is_active() or not AdventureZombieWindGust.is_live_hostile(target):
		return
	var id: int = target.get_instance_id()
	if _rewarded.has(id):
		return
	_rewarded[id] = true
	var seen: Dictionary[int, bool] = {}
	for cell: PlantCell in _battle.board.cells():
		for plant: Plant000Base in cell.living_plants():
			if not _battle.is_active():
				return
			if not is_instance_valid(plant) or plant.is_hypno or plant.is_death or plant.is_queued_for_deletion():
				continue
			if not plant.spawn_species_id() in [CharacterRegistry.PlantType.P002SunFlower, CharacterRegistry.PlantType.P042TwinSunFlower]:
				continue
			var identity: int = plant.get_instance_id()
			if seen.has(identity):
				continue
			seen[identity] = true
			var producer: CreateSunComponent = CreateSunComponent.for_plant(plant)
			if is_instance_valid(producer):
				producer.spawn_specific_sun(int(_rules["blover_solar"].sun_value))

## 按实际剩余秒数缩短所有植物卡，排除每一张三叶草，而不仅排除本次来源UID。
func _reduce_cards(seconds: float) -> void:
	if not is_instance_valid(_battle.game.card_manager):
		return
	var slots: CardSlotBattle = _battle.game.card_manager.card_slot_battle
	if not is_instance_valid(slots):
		return
	for card: Card in slots.curr_cards:
		if not is_instance_valid(card) or card.is_queued_for_deletion() or card.card_reference == null:
			continue
		if card.card_context == Card.CardContext.Battle and card.card_reference.card_type == ResourceCardReference.CardType.Plant \
				and card.card_reference.content_id != CharacterRegistry.PlantType.P028Blover:
			card.adventure_adjust_remaining_cooldown(-seconds)
