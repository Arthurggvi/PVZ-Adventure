## 魔术菇普通攻击：真实选卡、种植、前后目标优先级和单发伤害。
extends "res://tests/adventure/test_squash_promotions.gd"

## 正式植物枚举，覆盖真实目录身份。
const MAGIC = CharacterRegistry.PlantType.P057MagicShroom

## 通过普通选卡页打开真实泳池战场，隔离无关天降资源和自动出怪。
func _open_board() -> bool:
	var level: ResourceLevelData = load("res://resources/level_date_resource/mode_adventure/adventure_03_pool.tres").duplicate(true) # 独立关卡副本，不改正式资源。
	level.is_day = true
	level.look_show_zombie = true
	level.can_choosed_card = true
	level.monster_mode = ConstLevelData.E_MonsterMode.Null
	level.is_day_sun = false
	level.start_sun = 5000
	level.prechosen_cards = []
	level.max_choosed_card_num = 6
	Global.game_para = level
	if not _check(get_tree().change_scene_to_file("res://scenes/main/MainGame02Back.tscn") == OK, "open board"):
		return false
	var chosen: bool = false # 只提交一次实际选卡。
	for _frame: int in range(1800): # 限定备战和开战的等待步数。
		await get_tree().physics_frame
		_game = Global.main_game
		if not chosen and is_instance_valid(_game) and _game.main_game_progress == MainGameManager.E_MainGameProgress.CHOOSE_CARD and _game.card_manager.is_norm_appeared:
			var chooser: CardSlotNorm = _game.card_manager.card_slot_norm # 正式选卡页。
			var reference := ResourceCardReference.create(ResourceCardReference.CardType.Plant, MAGIC) # 查找新物种的实际选卡引用。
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
			print("MAGIC_CHOSEN")
		if is_instance_valid(_game) and _game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME:
			var slots: CardSlotBattle = _game.card_manager.card_slot_battle # 正式卡栏准备完成后返回。
			if slots != null and not slots.curr_cards.is_empty() and slots.curr_cards[0].card_context == Card.CardContext.Battle:
				_card = slots.curr_cards[0]
				return true
	return _check(false, "battle card ready")


## 实测同一行前后都有敌人时先后顺序，以及邻行隔离。
func _run() -> void:
	print("MAGIC_AUDIT user_dir=", OS.get_user_data_dir())
	if not _check(OS.get_user_data_dir().contains("magicshroom-audit"), "isolated directory"):
		get_tree().quit(1)
		return
	Global.save_service.stop_autosave()
	if not _check(AdventureRecipeCatalog.recipe_id(MAGIC) == "recipe_p057" and ItemRegistry.has_item("recipe_p057"), "recipe catalog"):
		get_tree().quit(1)
		return
	if not await _open_board():
		get_tree().quit(1)
		return
	var cell: PlantCell = _at(0, 4) # 真实中间列，前后均有有效射程。
	_card.set_card_cool_end()
	_card.judge_card_ready()
	_game.hand_manager._click_card(_card)
	await get_tree().create_timer(0.6).timeout
	var planted: bool = _game.hand_manager.hm_character.click_cell(cell) # 使用正式手持扣费和占格。
	_game.hand_manager._cancel_selection()
	if not _check(planted, "actual card placement"):
		get_tree().quit(1)
		return
	var plant := cell.plant_in_cell[CharacterRegistry.PlacePlantInCell.Norm] as Plant000Base # 实际植株。
	_check(plant.hp_component.curr_hp == 300, "base health")
	await get_tree().create_timer(0.8).timeout
	if OS.get_cmdline_user_args().has("--record-magicshroom"):
		await _record_actual_battle()
		return
	var rear: Zombie000Base = _spawn(_at(0, 1), 2000) # 后方保持完整血池，避免原生掉头后流血干扰。
	var front: Zombie000Base = _spawn(_at(0, 7), 2000) # 以高血池精确验收每一击。
	var adjacent: Zombie000Base = _spawn(_at(1, 7), 2000) # 邻行不得被本行索敌。
	if not is_instance_valid(rear) or not is_instance_valid(front) or not is_instance_valid(adjacent):
		get_tree().quit(1)
		return
	for i: Zombie000Base in [rear, front, adjacent]: # 原生生命及碰撞仍有效，仅冻结移动和攻击。
		i.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	print("MAGIC_POS plant=", plant.global_position, " rear=", rear.global_position, " front=", front.global_position, " adjacent=", adjacent.global_position)
	await get_tree().create_timer(1.25).timeout
	_check(rear.hp_component.curr_hp == 1965, "rear priority first shot, got %d" % rear.hp_component.curr_hp)
	_check(front.hp_component.curr_hp == 2000, "no simultaneous front shot, got %d" % front.hp_component.curr_hp)
	_check(adjacent.hp_component.curr_hp == 2000, "no adjacent hit")
	print("MAGIC_REAR_DONE rear=",rear.hp_component.curr_hp," front=",front.hp_component.curr_hp)
	# 真实退役移除后方目标，下一轮自然选择前方；不用掉头流血判伤害。
	rear.queue_free()
	await get_tree().create_timer(1.4).timeout
	_check(front.hp_component.curr_hp == 1965, "single 35 forward hit, got %d" % front.hp_component.curr_hp)
	print("MAGIC_FRONT_HIT hp=",front.hp_component.curr_hp)
	await get_tree().create_timer(2.8).timeout
	_check(front.hp_component.curr_hp == 1895, "continuous forward hits, got %d" % front.hp_component.curr_hp)
	_check(adjacent.hp_component.curr_hp == 2000, "adjacent survives")
	print("MAGIC_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)

## 实机录制采用自然伤害击杀的敌人，不使用测试阶段的手动退役。
func _record_actual_battle() -> void:
	Global.config_service.display_zombie_HP_label = true
	var rear: Zombie000Base = _spawn(_at(0, 1), 250) # 后方完整生命，真实逐次攻击。
	var front: Zombie000Base = _spawn(_at(0, 7), 250) # 后方死亡之后才攻击前方。
	var adjacent: Zombie000Base = _spawn(_at(1, 7), 300) # 对照行持续存活。
	if not is_instance_valid(rear) or not is_instance_valid(front) or not is_instance_valid(adjacent):
		get_tree().quit(1)
		return
	for zombie: Zombie000Base in [rear, front, adjacent]: # 保持真实受击与自然死亡，固定站位便于看清投射物。
		zombie.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	await get_tree().create_timer(24.0).timeout
	_check(not is_instance_valid(rear) or rear.is_death or rear.hp_component.curr_hp <= 0, "record rear naturally killed")
	_check(not is_instance_valid(front) or front.is_death or front.hp_component.curr_hp <= 0, "record front naturally killed")
	_check(adjacent.hp_component.curr_hp == 300, "record neighboring row unchanged")
	print("MAGIC_RECORD_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)
