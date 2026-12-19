## 树脂投手：真实选卡、投掷、落地、地表生命周期与移速。
extends "res://tests/adventure/test_squash_promotions.gd"

## 正式植物枚举，覆盖真实目录身份。
const SAP = CharacterRegistry.PlantType.P062Sapfling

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
			var reference := ResourceCardReference.create(ResourceCardReference.CardType.Plant, SAP) # 查找新物种的实际选卡引用。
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
			print("SAP_CHOSEN")
		if is_instance_valid(_game) and _game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME:
			var slots: CardSlotBattle = _game.card_manager.card_slot_battle # 正式卡栏准备完成后返回。
			if slots != null and not slots.curr_cards.is_empty() and slots.curr_cards[0].card_context == Card.CardContext.Battle:
				_card = slots.curr_cards[0]
				return true
	return _check(false, "battle card ready")







const Field = preload("res://scripts/battle/sapfling_puddle_field.gd")
var _shots: int = 0
func _on_bullet_entered(node: Node) -> void:
	if node is Bullet000NormBase and node.bullet_type == BulletRegistry.BulletType.Bullet022Sap:
		_shots += 1

func _run() -> void:
	print("SAP_AUDIT user_dir=", OS.get_user_data_dir())
	if not _check(OS.get_user_data_dir().contains("sapfling-audit"),"isolated directory"):
		get_tree().quit(1)
		return
	Global.save_service.stop_autosave()
	if not _check(AdventureRecipeCatalog.recipe_id(SAP) == "recipe_p062" and ItemRegistry.has_item("recipe_p062"),"recipe catalog"):
		get_tree().quit(1)
		return
	if not await _open_board():
		get_tree().quit(1)
		return
	var cell: PlantCell = _at(2,1)
	_card.judge_card_ready()
	_game.hand_manager._click_card(_card)
	await get_tree().create_timer(0.35).timeout
	var ok: bool = _game.hand_manager.hm_character.click_cell(cell)
	_game.hand_manager._cancel_selection()
	if not _check(ok,"real card placement"):
		get_tree().quit(1)
		return
	var plant := cell.plant_in_cell[CharacterRegistry.PlacePlantInCell.Norm] as Plant000Base
	_check(plant.hp_component.curr_hp == 300,"plant HP")
	_check(_game.card_manager.card_slot_battle.sun_value == 4925,"75 sun actual payment")
	_game.bullets.child_entered_tree.connect(_on_bullet_entered)
	Global.config_service.display_zombie_HP_label = true
	var target: Zombie000Base = _spawn(_at(2,5),5000)
	var other: Zombie000Base = _spawn(_at(1,5),5000)
	for zombie: Zombie000Base in [target,other]:
		zombie.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	var field: Node2D
	for frame: int in range(360):
		await get_tree().physics_frame
		field = _game.bombs.get_node_or_null(^"SapflingPuddles")
		if is_instance_valid(field) and not field._puddles.is_empty():
			break
	if not _check(is_instance_valid(field) and field._puddles.size() == 1,"one real puddle after landing"):
		print("SAP_FAILED shots=",_shots)
		get_tree().quit(1)
		return
	await get_tree().create_timer(0.2).timeout
	print("SAP_LAND shots=",_shots," hp=",target.hp_component.curr_hp," move_rate=",target.move_component.effective_move_rate()," pos=",target.global_position)
	_check(_shots == 1 and target.hp_component.curr_hp == 5000,"zero direct damage")
	_check(is_equal_approx(target.move_component.effective_move_rate(),0.5),"actual ground contact halves movement")
	_check(is_equal_approx(other.move_component.effective_move_rate(),1.0),"adjacent row unaffected")
	if OS.get_cmdline_user_args().has("--record"):
		await _record(plant,target,other,field)
		return
	# Remove source before the next shot; existing ground effect remains.
	plant.be_shovel_kill()
	var zone: Variant = field._puddles.values()[0]
	var landing: PlantCell = zone.cell
	var previous_age: float = zone.age
	_check(zone.visual.global_position.distance_to(landing.get_spawn_global_position()+Vector2(0,-4)) < 1.0,"puddle follows real ground anchor")
	_check(zone.visual.global_scale.y < zone.visual.global_scale.x,"foreshortened ground projection")
	_check(Field.deposit(_game,landing),"refresh existing puddle")
	await get_tree().physics_frame
	_check(field._puddles.size() == 1 and zone.remaining > 6.8,"refresh same instance, no stack")
	_check(zone.age >= previous_age,"refresh preserves original ground appearance time")
	_check(is_equal_approx(target.move_component.effective_move_rate(),0.5),"refresh still half")
	target.be_ice_decelerate(12.0)
	await get_tree().physics_frame
	_check(is_equal_approx(target.move_component.effective_move_rate(),1.0),"cold already supplies half speed")
	_check(is_equal_approx(target.raw_cold_rate(),0.5),"cold not modified")
	target.cancel_ice()
	await get_tree().physics_frame
	_check(is_equal_approx(target.move_component.effective_move_rate(),0.5),"thaw restores surface slow")
	target.global_position = _at(2,6).get_spawn_global_position()
	await get_tree().create_timer(0.1).timeout
	_check(is_equal_approx(target.move_component.effective_move_rate(),1.0),"leave clears surface immediately")
	target.global_position = landing.get_spawn_global_position()
	await get_tree().create_timer(0.1).timeout
	_check(is_equal_approx(target.move_component.effective_move_rate(),0.5),"reenter reapplies surface")
	await get_tree().create_timer(7.0).timeout
	_check(field._puddles.is_empty(),"puddle expires")
	_check(is_equal_approx(target.move_component.effective_move_rate(),1.0),"expiry restores speed")
	_check(target.hp_component.curr_hp == 5000 and other.hp_component.curr_hp == 5000,"no hidden damage")
	print("SAP_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)

## 录像让僵尸恢复实际移动，展示松果爆散、脚下地表及自然减速，不采用模拟效果。
func _record(plant: Plant000Base,target: Zombie000Base,other: Zombie000Base,field: Node2D) -> void:
	target.move_component.update_move_factor(false, MoveComponent.E_MoveFactor.IsDisable)
	other.move_component.update_move_factor(false, MoveComponent.E_MoveFactor.IsDisable)
	await get_tree().create_timer(8.0).timeout
	_check(_shots >= 2,"continuous native volleys")
	_check(target.hp_component.curr_hp == 5000 and other.hp_component.curr_hp == 5000,"zero damage")
	if is_instance_valid(plant):
		plant.be_shovel_kill()
	await get_tree().create_timer(8.5).timeout
	_check(field._puddles.is_empty(),"all puddles expire after source removal")
	print("SAP_RECORD_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)
