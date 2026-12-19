## 阳光蓓蕾：正式选卡、零费、三次真实产出、拾取、冷却与一次性退场。
extends "res://tests/adventure/test_squash_promotions.gd"

## 正式植物枚举，覆盖真实目录身份。
const GOLD = CharacterRegistry.PlantType.P060GoldBloom

## 通过普通选卡页打开真实草坪战场，隔离无关天降资源和自动出怪。
func _open_board() -> bool:
	var level: ResourceLevelData = load("res://resources/level_date_resource/mode_adventure/adventure_01_day.tres").duplicate(true) # 独立关卡副本，不改正式资源。
	level.is_day = true
	level.look_show_zombie = true
	level.can_choosed_card = true
	level.monster_mode = ConstLevelData.E_MonsterMode.Null
	level.is_day_sun = false
	level.start_sun = 0
	level.prechosen_cards = []
	level.max_choosed_card_num = 6
	Global.game_para = level
	if not _check(get_tree().change_scene_to_file("res://scenes/main/MainGame01Front.tscn") == OK, "open board"):
		return false
	var chosen: bool = false # 只提交一次实际选卡。
	for _frame: int in range(1800): # 限定备战和开战的等待步数。
		await get_tree().physics_frame
		_game = Global.main_game
		if not chosen and is_instance_valid(_game) and _game.main_game_progress == MainGameManager.E_MainGameProgress.CHOOSE_CARD and _game.card_manager.is_norm_appeared:
			var chooser: CardSlotNorm = _game.card_manager.card_slot_norm # 正式选卡页。
			var reference := ResourceCardReference.create(ResourceCardReference.CardType.Plant, GOLD) # 查找新物种的实际选卡引用。
			var candidate: CardCandidateContainer = chooser.card_slot_candidate.get_candidate(reference) # 普通卡目录构造的候选。
			if not _check(is_instance_valid(candidate) and candidate.visible, "actual candidate registered and unlocked"):
				return false
			var pages: CardSlotCandidate = chooser.card_slot_candidate # 通过真实分页 API 打开植物所在页。
			var page: int = pages.all_show_page.find(candidate.get_parent().get_parent()) # 对应的真实候选页。
			if not _check(page >= 0, "candidate page"):
				return false
			pages.change_page(page - pages.curr_page)
			await get_tree().create_timer(0.8).timeout
			candidate.card._on_button_pressed()
			await get_tree().create_timer(0.8).timeout
			if not _check(chooser.card_slot_battle.curr_cards.has(candidate.card), "actual chooser selection"):
				return false
			chooser._on_texture_button_pressed()
			chosen = true
			print("GOLD_CHOSEN")
		if is_instance_valid(_game) and _game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME:
			var slots: CardSlotBattle = _game.card_manager.card_slot_battle # 正式卡栏准备完成后返回。
			if slots != null and not slots.curr_cards.is_empty() and slots.curr_cards[0].card_context == Card.CardContext.Battle:
				_card = slots.curr_cards[0]
				return true
	return _check(false, "battle card ready")





## 入树真实阳光价值与每次原生生产事件，互相验证不凭视觉猜测。
var _produced: Array[int] = []
var _drops: Array[int] = []
func _on_sun_entered(node: Node) -> void:
	if node is Sun:
		_drops.append(node.sun_value)

## 通过实际手持卡牌提交，不强制清除冷却。
func _place(cell: PlantCell) -> Plant000Base:
	_card.judge_card_ready()
	_game.hand_manager._click_card(_card)
	await get_tree().create_timer(0.35).timeout
	var ok: bool = _game.hand_manager.hm_character.click_cell(cell)
	_game.hand_manager._cancel_selection()
	if not _check(ok, "real card placement"):
		return null
	return cell.plant_in_cell[CharacterRegistry.PlacePlantInCell.Norm] as Plant000Base

## 录制完整源动作、自然消耗及三份原生阳光的拾取；逻辑验收同时验证禁止额外生产。
func _run() -> void:
	print("GOLD_AUDIT user_dir=", OS.get_user_data_dir())
	if not _check(OS.get_user_data_dir().contains("goldbloom-audit"), "isolated directory"):
		get_tree().quit(1)
		return
	Global.save_service.stop_autosave()
	if not _check(AdventureRecipeCatalog.recipe_id(GOLD) == "recipe_p060" and ItemRegistry.has_item("recipe_p060"), "recipe catalog"):
		get_tree().quit(1)
		return
	if not await _open_board():
		get_tree().quit(1)
		return
	var slots: CardSlotBattle = _game.card_manager.card_slot_battle
	_check(slots.sun_value == 0 and _card.sun_cost == 0, "opening zero cost")
	_check(_card.battle_remaining_cooldown() > 5.7 and _card.battle_remaining_cooldown() <= 6.0, "six second opening cooldown")
	await get_tree().create_timer(6.1).timeout
	_game.suns.child_entered_tree.connect(_on_sun_entered)
	var cell: PlantCell = _at(2, 4)
	var plant: Plant000Base = await _place(cell)
	if not is_instance_valid(plant):
		get_tree().quit(1)
		return
	_check(plant.hp_component.curr_hp == 100, "100 base hp")
	_check(_card.battle_remaining_cooldown() > 74.0 and _card.battle_remaining_cooldown() <= 75.0, "75 second actual card cooldown")
	var producer: CreateSunComponent = CreateSunComponent.for_plant(plant)
	producer.production_created.connect(func(value: int): _produced.append(value))
	_check(not producer.produce_for_skill(), "extra skill cannot duplicate consumable production")
	await get_tree().create_timer(0.8).timeout
	_check(_produced == [75], "first source pulse exactly 75")
	var saved: Dictionary = plant.gat_save_game_data_plant()
	_check(plant.accepts_save_state(saved), "save exact source event progress")
	_check(not producer.produce_for_skill(), "no repeat on intermediate pulse")
	await get_tree().create_timer(2.0).timeout
	print("GOLD_PULSES=",_produced," drops=",_drops," hp slot=",cell.plant_in_cell[CharacterRegistry.PlacePlantInCell.Norm])
	_check(_produced == [75,75,50], "three native production events")
	_check(_drops == [75,75,50], "three native pickup values")
	_check(not is_instance_valid(plant) or plant.is_death, "natural plant consumption")
	_check(not is_instance_valid(cell.plant_in_cell[CharacterRegistry.PlacePlantInCell.Norm]), "cell released")
	_check(not PlantRevivalArchive.can_revive(cell), "consumable leaves no revival record")
	# 无论自动拾取配置如何，最终使用原生收集入口；已拾取阳光不再重复增收。
	for node: Node in _game.suns.get_children():
		if node is Sun:
			node.collect()
	await get_tree().create_timer(1.0).timeout
	_check(slots.sun_value == 200, "actual collected total exactly 200")
	await get_tree().create_timer(1.5).timeout
	_check(_drops.size() == 3 and slots.sun_value == 200, "no post-consumption production")
	print("GOLD_COLLECTED=",slots.sun_value," cooldown=",_card.battle_remaining_cooldown())
	if OS.get_cmdline_user_args().has("--edge-cases"):
		await _edge_cases(cell)

	print("GOLD_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)

## 验证冰冻、提前铲除及真实保存恢复事务；使用隔离战场，不修改正式卡槽冷却。
func _edge_cases(cell: PlantCell) -> void:
	_drops.clear()
	var plant: Plant000Base = cell.create_plant(GOLD,false,false,false,false,null,PlantCell.PlacementOrigin.LevelSetup)
	if not _check(is_instance_valid(plant), "edge fixture"):
		return
	plant.apply_ice_freeze_control(20.0,0.0)
	await get_tree().create_timer(1.0).timeout
	_check(_drops.is_empty(), "frozen bloom cannot produce")
	plant.cancel_ice()
	await get_tree().create_timer(0.8).timeout
	_check(_drops == [75], "resume only first bloom")
	var state: Dictionary = plant.gat_save_game_data_plant()
	plant.is_can_death_language = false
	plant.character_death_disappear()
	await get_tree().process_frame
	var plan: PlantPlacement = PlantPlacement.prepare(cell,GOLD,false,false,false,false,null,PlantCell.PlacementOrigin.SaveRestore)
	if not _check(plan != null and plan.prepare_saved_state(state), "restore saved bloom placement"):
		return
	var restored: Plant000Base = plan.commit()
	if not _check(is_instance_valid(restored), "restore same consumed event cursor"):
		return
	await get_tree().create_timer(2.0).timeout
	_check(_drops == [75,75,50], "actual restore produces only remaining two pulses")
	_check(not is_instance_valid(restored) or restored.is_death, "restored consumable retires")
	print("GOLD_RESTORE drops=",_drops)
	_drops.clear()
	var canceled: Plant000Base = cell.create_plant(GOLD,false,false,false,false,null,PlantCell.PlacementOrigin.LevelSetup)
	if not _check(is_instance_valid(canceled), "cancel fixture"):
		return
	await get_tree().create_timer(0.20).timeout
	canceled.be_shovel_kill()
	await get_tree().create_timer(2.7).timeout
	_check(_drops.is_empty(), "shovel before first pulse has no delayed payout")
	_check(not PlantRevivalArchive.can_revive(cell), "canceled consumable leaves no revival")
	print("GOLD_CANCEL drops=",_drops)
