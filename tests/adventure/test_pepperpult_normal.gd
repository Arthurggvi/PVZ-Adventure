## 辣椒投手普通攻击与温暖：正式选卡、原生抛射、固定溅射、抗寒与真实冰壳耐久。
extends "res://tests/adventure/test_squash_promotions.gd"

## 正式植物枚举，覆盖真实目录身份。
const PEPPER = CharacterRegistry.PlantType.P059PepperPult

## 通过普通选卡页打开真实草坪战场，隔离无关天降资源和自动出怪。
func _open_board() -> bool:
	var level: ResourceLevelData = load("res://resources/level_date_resource/mode_adventure/adventure_01_day.tres").duplicate(true) # 独立关卡副本，不改正式资源。
	level.is_day = true
	level.look_show_zombie = true
	level.can_choosed_card = true
	level.monster_mode = ConstLevelData.E_MonsterMode.Null
	level.is_day_sun = false
	level.start_sun = 5000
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
			var reference := ResourceCardReference.create(ResourceCardReference.CardType.Plant, PEPPER) # 查找新物种的实际选卡引用。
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
			print("PEPPER_CHOSEN")
		if is_instance_valid(_game) and _game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME:
			var slots: CardSlotBattle = _game.card_manager.card_slot_battle # 正式卡栏准备完成后返回。
			if slots != null and not slots.curr_cards.is_empty() and slots.curr_cards[0].card_context == Card.CardContext.Battle:
				_card = slots.curr_cards[0]
				return true
	return _check(false, "battle card ready")




## 实际离手的辣椒数；只观察原生弹体入树。
var _shots: int = 0
func _on_bullet_entered(node: Node) -> void:
	if node is Bullet000NormBase and node.bullet_type == BulletRegistry.BulletType.Bullet020Pepper:
		_shots += 1

## 创建原生冻结植物供3×3热源测试使用，不修改正常出战数值。
func _frozen_plant(row: int, column: int) -> Plant000Base:
	var cell: PlantCell = _at(row, column)
	var plant: Plant000Base = cell.create_plant(CharacterRegistry.PlantType.P001PeaShooterSingle, false, false, false, false, null, PlantCell.PlacementOrigin.LevelSetup)
	if is_instance_valid(plant):
		plant.apply_hunter_ice_shell(3000)
	return plant

## 实际攻击由植物本身推进；固定位置僵尸只作为验证几何与伤害的受击对象。
func _run() -> void:
	print("PEPPER_AUDIT user_dir=", OS.get_user_data_dir())
	if not _check(OS.get_user_data_dir().contains("pepperpult-audit"), "isolated directory"):
		get_tree().quit(1)
		return
	Global.save_service.stop_autosave()
	if not _check(AdventureRecipeCatalog.recipe_id(PEPPER) == "recipe_p059" and ItemRegistry.has_item("recipe_p059"), "recipe catalog"):
		get_tree().quit(1)
		return
	if not await _open_board():
		get_tree().quit(1)
		return
	var cell: PlantCell = _at(2, 2)
	_card.set_card_cool_end()
	_card.judge_card_ready()
	_game.hand_manager._click_card(_card)
	await get_tree().create_timer(0.6).timeout
	var planted: bool = _game.hand_manager.hm_character.click_cell(cell)
	_game.hand_manager._cancel_selection()
	if not _check(planted, "actual card placement"):
		get_tree().quit(1)
		return
	var plant := cell.plant_in_cell[CharacterRegistry.PlacePlantInCell.Norm] as Plant000Base
	_check(plant.hp_component.curr_hp == 300, "base health")
	_game.bullets.child_entered_tree.connect(_on_bullet_entered)
	Global.config_service.display_zombie_HP_label = true
	Global.config_service.display_plant_HP_label = true
	plant.be_ice_freeze(30.0, 2.0)
	plant.be_ice_decelerate(30.0)
	_check(not plant.has_stored_cold() and plant.hp_component.curr_hp == 300 and not plant.apply_hunter_ice_shell(3000), "self frost immunity")
	var warm: Plant000Base = _frozen_plant(1, 2)
	var cold: Plant000Base = _frozen_plant(0, 2)
	if not _check(is_instance_valid(warm) and is_instance_valid(cold), "warming fixture"):
		get_tree().quit(1)
		return
	var warm_hp: HpComponentPlant = warm.hp_component as HpComponentPlant
	var cold_hp: HpComponentPlant = cold.hp_component as HpComponentPlant
	_check(warm_hp.ice_shell_hp == 3000 and cold_hp.ice_shell_hp == 3000, "actual ice shells")
	await get_tree().create_timer(0.6).timeout
	var direct: Zombie000Base = _spawn(_at(2, 6), 5000)
	var upper: Zombie000Base = _spawn(_at(1, 6), 5000)
	var lower: Zombie000Base = _spawn(_at(3, 6), 5000)
	var right: Zombie000Base = _spawn(_at(2, 7), 5000)
	var diagonal: Zombie000Base = _spawn(_at(3, 7), 5000)
	var outside: Zombie000Base = _spawn(_at(0, 6), 5000)
	var far: Zombie000Base = _spawn(_at(1, 8), 5000)
	for target: Zombie000Base in [direct, upper, lower, right, diagonal, outside, far]:
		target.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
		target.be_ice_decelerate(45.0)
	upper.apply_ice_freeze_control(45.0, 2.0)
	await get_tree().create_timer(2.55).timeout
	print("PEPPER_HIT shots=",_shots," direct=",5000-direct.hp_component.curr_hp," upper=",5000-upper.hp_component.curr_hp," lower=",5000-lower.hp_component.curr_hp," right=",5000-right.hp_component.curr_hp," diagonal=",5000-diagonal.hp_component.curr_hp)
	_check(_shots == 1 and direct.hp_component.curr_hp == 4940, "one native lob, 60 direct damage")
	for target: Zombie000Base in [upper, lower, right, diagonal]:
		_check(target.hp_component.curr_hp == 4980, "fixed 20 splash per target")
		_check(not target.is_cold_slowed(), "fire removes ordinary cold on splash")
	_check(not direct.is_cold_slowed(), "fire removes ordinary cold on direct")
	_check(outside.hp_component.curr_hp == 5000 and far.hp_component.curr_hp == 5000, "3x3 boundary")
	_check(outside.is_cold_slowed() and far.is_cold_slowed(), "cold beyond splash unchanged")
	# 冷却测试不依赖手动伤害；场上保持真实出手与落地。
	await get_tree().create_timer(3.0).timeout
	print("PEPPER_WARM1 near=",warm_hp.ice_shell_hp," far=",cold_hp.ice_shell_hp)
	_check(warm_hp.ice_shell_hp == 2000 and cold_hp.ice_shell_hp == 3000, "first heat pulse melts one third")
	await get_tree().create_timer(6.0).timeout
	print("PEPPER_WARM2 near=",warm_hp.ice_shell_hp," far=",cold_hp.ice_shell_hp)
	_check(warm_hp.ice_shell_hp == 1000 and cold_hp.ice_shell_hp == 3000, "second heat pulse")
	await get_tree().create_timer(6.0).timeout
	print("PEPPER_WARM3 near=",warm_hp.ice_shell_hp," far=",cold_hp.ice_shell_hp)
	_check(warm_hp.ice_shell_hp == 0 and not warm.is_cold_frozen(), "third heat pulse unfreezes")
	_check(cold_hp.ice_shell_hp == 3000 and cold.is_cold_frozen(), "outside heat unchanged")
	_check(warm_hp.curr_hp == 300 and cold_hp.curr_hp == 300, "warming never damages plant HP")
	print("PEPPER_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)
