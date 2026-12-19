## 苹果迫击炮的选卡、开局冷却、三路齐射和无眩晕的普通单体伤害。
extends "res://tests/adventure/test_squash_promotions.gd"

## 正式植物枚举，覆盖真实目录身份。
const APPLE = CharacterRegistry.PlantType.P063AppleMortar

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
			var reference := ResourceCardReference.create(ResourceCardReference.CardType.Plant, APPLE) # 查找新物种的实际选卡引用。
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
			print("APPLE_CHOSEN")
		if is_instance_valid(_game) and _game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME:
			var slots: CardSlotBattle = _game.card_manager.card_slot_battle # 正式卡栏准备完成后返回。
			if slots != null and not slots.curr_cards.is_empty() and slots.curr_cards[0].card_context == Card.CardContext.Battle:
				_card = slots.curr_cards[0]
				return true
	return _check(false, "battle card ready")








## 只观察实际原生炮弹入树及攻击行，不创建替代弹体。
var _shots: Array[int] = []
func _on_bullet_entered(node: Node) -> void:
	if node is Bullet000NormBase and node.bullet_type == BulletRegistry.BulletType.Bullet023AppleCore:
		_shots.append(node.lane)
		var sprite := node.get_node_or_null(^"Body/AppleMortarProjectileVisual/Apple") as Sprite2D
		_check(is_instance_valid(sprite) and sprite.texture != null and sprite.texture.resource_path.ends_with("whole_apple.png"),"actual flying whole apple art")

func _run() -> void:
	print("APPLE_AUDIT user_dir=",OS.get_user_data_dir())
	if not _check(OS.get_user_data_dir().contains("applemortar-audit"),"isolated directory"):
		get_tree().quit(1)
		return
	Global.save_service.stop_autosave()
	if not _check(AdventureRecipeCatalog.recipe_id(APPLE) == "recipe_p063" and ItemRegistry.has_item("recipe_p063"),"recipe catalog"):
		get_tree().quit(1)
		return
	if not await _open_board():
		get_tree().quit(1)
		return
	var slots: CardSlotBattle = _game.card_manager.card_slot_battle
	var initial: float = _card.battle_remaining_cooldown()
	print("APPLE_OPEN_COOLDOWN=",initial)
	_check(initial > 9.7 and initial <= 10.0,"actual starting cooldown 10s")
	# 测试完整真实冷却，不强制刷新卡片。
	await get_tree().create_timer(10.1).timeout
	_check(_card.battle_remaining_cooldown() <= 0.01,"initial cooldown expires")
	var cell: PlantCell = _at(2,2)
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
	_check(slots.sun_value == 4675,"325 actual cost")
	_check(_card.battle_remaining_cooldown() > 7.7 and _card.battle_remaining_cooldown() <= 8.0,"normal card cooldown 8s")
	_game.bullets.child_entered_tree.connect(_on_bullet_entered)
	Global.config_service.display_zombie_HP_label = true
	Global.config_service.display_plant_HP_label = true
	var upper: Zombie000Base = _spawn(_at(1,5),5000)
	var center: Zombie000Base = _spawn(_at(2,5),5000)
	var lower: Zombie000Base = _spawn(_at(3,5),5000)
	var extra: Zombie000Base = _spawn(_at(2,6),5000)
	var outside1: Zombie000Base = _spawn(_at(0,5),5000)
	var outside2: Zombie000Base = _spawn(_at(4,5),5000)
	var behind: Zombie000Base = _spawn(_at(2,0),5000)
	var enemies: Array[Zombie000Base] = [upper,center,lower,extra,outside1,outside2,behind]
	for zombie: Zombie000Base in enemies:
		zombie.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	# 观察首轮实际碰撞；记录每只目标自己的硬控时钟，不以特效判定伤害。
	for frame: int in range(360):
		await get_tree().physics_frame
		if upper.hp_component.curr_hp < 5000 and center.hp_component.curr_hp < 5000 and lower.hp_component.curr_hp < 5000:
			break
	print("APPLE_HITS shots=",_shots," hp=",[upper.hp_component.curr_hp,center.hp_component.curr_hp,lower.hp_component.curr_hp])
	_check(_shots == [1,2,3],"one physical projectile per eligible lane")
	for zombie: Zombie000Base in [upper,center,lower]:
		_check(zombie.hp_component.curr_hp == 4970,"exactly 30 single target damage")
		_check(not zombie.is_stunned(),"plain apple does not stun")
		_check(not zombie.body.change_color.has(BodyCharacter.E_ChangeColors.Stun),"plain apple has no stun tint")
		_check(zombie.speed_factor_product() > 0.0,"plain apple keeps action clock running")
	for zombie: Zombie000Base in [extra,outside1,outside2,behind]:
		_check(zombie.hp_component.curr_hp == 5000 and not zombie.is_stunned(),"no splash, rear, or out of row effects")
	await get_tree().create_timer(0.82).timeout
	for zombie: Zombie000Base in [upper,center,lower]:
		_check(not zombie.is_stunned(),"plain apple has no delayed stun")
		_check(not zombie.body.change_color.has(BodyCharacter.E_ChangeColors.Stun),"plain apple keeps original tint")
		_check(zombie.speed_factor_product() > 0.0,"movement and action stay active")
	if OS.get_cmdline_user_args().has("--record"):
		for zombie: Zombie000Base in enemies:
			zombie.move_component.update_move_factor(false,MoveComponent.E_MoveFactor.IsDisable)
		await get_tree().create_timer(8.0).timeout
		_check(_shots.size() >= 9,"continuous real volleys")
		print("APPLE_RECORD_RESULT=","PASS" if _failures==0 else "FAIL"," failures=",_failures)
		get_tree().quit(0 if _failures==0 else 1)
		return
	# 清除本测试的真实夹具，等待上一轮已经离手的原生炮弹正常退役。
	plant.be_shovel_kill()
	for zombie: Zombie000Base in enemies:
		if is_instance_valid(zombie):
			zombie.queue_free()
	await get_tree().create_timer(1.6).timeout
	_shots.clear()
	# 顶行无 -1 行；只有第二行合法敌人时不向空行或远行发射。
	var edge: Plant000Base = _at(0,2).create_plant(APPLE,false,false,false,false,null,PlantCell.PlacementOrigin.LevelSetup)
	if not _check(is_instance_valid(edge),"edge fixture"):
		get_tree().quit(1)
		return
	var adjacent: Zombie000Base = _spawn(_at(1,5),5000)
	var distant: Zombie000Base = _spawn(_at(2,5),5000)
	var rear: Zombie000Base = _spawn(_at(0,0),5000)
	for zombie: Zombie000Base in [adjacent,distant,rear]:
		zombie.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	for frame: int in range(360):
		await get_tree().physics_frame
		if adjacent.hp_component.curr_hp < 5000:
			break
	_check(_shots == [1] and adjacent.hp_component.curr_hp == 4970,"edge only fires to eligible adjacent row")
	_check(distant.hp_component.curr_hp == 5000 and rear.hp_component.curr_hp == 5000,"edge does not wrap or attack behind")
	print("APPLE_EDGE shots=",_shots," adjacent=",adjacent.hp_component.curr_hp)
	print("APPLE_RESULT=","PASS" if _failures==0 else "FAIL"," failures=",_failures)
	get_tree().quit(0 if _failures==0 else 1)
