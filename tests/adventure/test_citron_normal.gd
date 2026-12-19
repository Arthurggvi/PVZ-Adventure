## 充能柚子普通攻击：真实卡槽、扣费、满能等待、命中和再次充能。
extends "res://tests/adventure/test_squash_promotions.gd"

## 正式植物枚举，覆盖真实目录身份。
const CITRON = CharacterRegistry.PlantType.P056Citron
## 验证机械周期与实际动画共用的组件。
const Weapon = preload("res://scripts/character/components/attack_behavior_component/charged_plasma_weapon.gd")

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
			var reference := ResourceCardReference.create(ResourceCardReference.CardType.Plant, CITRON) # 查找新物种的实际选卡引用。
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
			print("CITRON_CHOSEN")
		if is_instance_valid(_game) and _game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME:
			var slots: CardSlotBattle = _game.card_manager.card_slot_battle # 正式卡栏准备完成后返回。
			if slots != null and not slots.curr_cards.is_empty() and slots.curr_cards[0].card_context == Card.CardContext.Battle:
				_card = slots.curr_cards[0]
				return true
	return _check(false, "battle card ready")

## 验收普通攻击两个完整周期；实际录像由 Godot Movie Maker 输出。
func _run() -> void:
	print("CITRON_AUDIT user_dir=", OS.get_user_data_dir())
	if not _check(OS.get_user_data_dir().contains("isolated-appdata"), "isolated directory"):
		get_tree().quit(1)
		return
	Global.save_service.stop_autosave()
	if not _check(AdventureRecipeCatalog.recipe_id(CITRON) == "recipe_p056" and ItemRegistry.has_item("recipe_p056"), "recipe catalog"):
		get_tree().quit(1)
		return
	if not await _open_board():
		get_tree().quit(1)
		return
	var cell: PlantCell = _at(0, 2) # 真实上排陆地格。
	_card.set_card_cool_end()
	_card.judge_card_ready()
	_game.hand_manager._click_card(_card)
	await get_tree().create_timer(0.6).timeout
	var planted: bool = _game.hand_manager.hm_character.click_cell(cell) # 走正常扣费与占格。
	_game.hand_manager._cancel_selection()
	if not _check(planted, "actual card placement"):
		get_tree().quit(1)
		return
	var plant := cell.plant_in_cell[CharacterRegistry.PlacePlantInCell.Norm] as Plant000Base # 实际种下的植物。
	var weapon := plant.get_node("ChargedPlasmaWeapon") as Weapon # 本株的真实攻击组件。
	var animation := plant.get_node("Body/BodyCorrect/CitronVisual/AnimationPlayer") as AnimationPlayer # 实际渲染的源时间轴。
	print("CITRON_PLANTED hp=", plant.hp_component.curr_hp)
	_check(plant.hp_component.curr_hp == 300, "base health")
	await get_tree().create_timer(4.0).timeout
	_check(weapon.charge_progress() > 0.35 and weapon.charge_progress() < 0.65, "half charge")
	await get_tree().create_timer(4.5).timeout
	_check(weapon.charge_progress() == 1.0 and weapon._state == Weapon.State.READY, "hold full charge in empty lane")
	_check(animation.current_animation == &"idle", "charged animation")
	print("CITRON_CHARGED")
	var zombie: Zombie000Base = _spawn(_at(0, 6), 1600) # 固定血量的真实僵尸，检验原生碰撞和两次攻击。
	if not is_instance_valid(zombie):
		get_tree().quit(1)
		return
	await get_tree().create_timer(3.4).timeout
	_check(zombie.hp_component.curr_hp == 800, "actual first hit 800, got %d" % zombie.hp_component.curr_hp)
	print("CITRON_HIT hp=", zombie.hp_component.curr_hp)
	_check(weapon._state == Weapon.State.CHARGING, "starts next charge after recovery")
	await get_tree().create_timer(10.5).timeout
	_check(not is_instance_valid(zombie) or zombie.hp_component.curr_hp <= 0, "second hit kills target")
	print("CITRON_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)
