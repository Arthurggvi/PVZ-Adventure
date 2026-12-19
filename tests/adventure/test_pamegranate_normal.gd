## 机枪石榴普通攻击：真实选卡、种植、六枚散射种子与距离差。
extends "res://tests/adventure/test_squash_promotions.gd"

## 正式植物枚举，覆盖真实目录身份。
const PAME = CharacterRegistry.PlantType.P058Pamegranate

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
			var reference := ResourceCardReference.create(ResourceCardReference.CardType.Plant, PAME) # 查找新物种的实际选卡引用。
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
			print("PAME_CHOSEN")
		if is_instance_valid(_game) and _game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME:
			var slots: CardSlotBattle = _game.card_manager.card_slot_battle # 正式卡栏准备完成后返回。
			if slots != null and not slots.curr_cards.is_empty() and slots.curr_cards[0].card_context == Card.CardContext.Battle:
				_card = slots.curr_cards[0]
				return true
	return _check(false, "battle card ready")



## 通过真实子弹容器的入树信号计数；不干预子弹的实际发射和伤害。
var _seeds: int = 0
func _on_bullet_entered(node: Node) -> void:
	if node is Bullet000NormBase and node.bullet_type == BulletRegistry.BulletType.Bullet019PamegranateSeed:
		_seeds += 1

func _run() -> void:
	print("PAME_AUDIT user_dir=", OS.get_user_data_dir())
	if not _check(OS.get_user_data_dir().contains("pamegranate-audit"), "isolated directory"):
		get_tree().quit(1)
		return
	Global.save_service.stop_autosave()
	if not _check(AdventureRecipeCatalog.recipe_id(PAME) == "recipe_p058" and ItemRegistry.has_item("recipe_p058"), "recipe catalog"):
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
	await get_tree().create_timer(0.6).timeout
	Global.config_service.display_zombie_HP_label = true
	if OS.get_cmdline_user_args().has("--record-pamegranate"):
		await _record_actual_battle()
		return
	var near: Zombie000Base = _spawn(_at(2, 3), 5000)
	var back: Zombie000Base = _spawn(_at(2, 0), 5000)
	var out_of_range: Zombie000Base = _spawn(_at(2, 6), 5000)
	for target: Zombie000Base in [near, back, out_of_range]:
		target.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	print("PAME_POS plant=",plant.global_position," pitch=",_game.board.local_pitch(cell)," near=",near.global_position)
	await get_tree().create_timer(1.85).timeout
	var near_damage: int = 5000-near.hp_component.curr_hp
	print("PAME_FIRST seeds=",_seeds," near=",near_damage)
	_check(_seeds == 6, "six separate seeds per volley")
	_check(near_damage >= 60 and near_damage % 60 == 0, "near target physical seed hits")
	_check(back.hp_component.curr_hp == 5000, "no rear damage")
	_check(out_of_range.hp_component.curr_hp == 5000, "no long range damage")
	for target: Zombie000Base in [near, back, out_of_range]:
		target.queue_free()
	await get_tree().create_timer(0.5).timeout
	_seeds=0
	var far: Zombie000Base = _spawn(_at(2, 4), 5000)
	far.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	await get_tree().create_timer(1.85).timeout
	var far_damage: int = 5000-far.hp_component.curr_hp
	print("PAME_FAR seeds=",_seeds," damage=",far_damage)
	_check(_seeds == 6, "six seeds at far range")
	_check(far_damage >= 60 and far_damage % 60 == 0, "far target physical seed hits")
	_check(near_damage > far_damage, "distance changes aggregate damage through actual trajectories")
	# 隔离相邻行：同排敌人不再抢先截获侧射子弹。
	far.queue_free()
	await get_tree().create_timer(0.5).timeout
	_seeds=0
	var upper: Zombie000Base = _spawn(_at(1, 4), 5000)
	var lower: Zombie000Base = _spawn(_at(3, 4), 5000)
	for target: Zombie000Base in [upper, lower]:
		target.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	await get_tree().create_timer(1.85).timeout
	var upper_damage: int = 5000-upper.hp_component.curr_hp
	var lower_damage: int = 5000-lower.hp_component.curr_hp
	print("PAME_SIDES seeds=",_seeds," upper=",upper_damage," lower=",lower_damage)
	_check(_seeds == 6, "side targets trigger six real seeds")
	_check(upper_damage > 0 and lower_damage > 0, "both adjacent rows have genuine collision coverage")
	_check((upper_damage + lower_damage) % 60 == 0, "side damage from seed contacts")
	upper.queue_free()
	lower.queue_free()
	await get_tree().create_timer(0.5).timeout
	_seeds=0
	var behind: Zombie000Base = _spawn(_at(2, 0), 5000)
	var distant: Zombie000Base = _spawn(_at(2, 6), 5000)
	for target: Zombie000Base in [behind, distant]:
		target.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	await get_tree().create_timer(2.2).timeout
	_check(_seeds == 0, "behind and distant targets alone cannot trigger attack")
	_check(behind.hp_component.curr_hp == 5000 and distant.hp_component.curr_hp == 5000, "outside targets untouched")
	print("PAME_OUTSIDE seeds=",_seeds)
	print("PAME_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)

## 实际录像使用正常僵尸实体与自然伤害，不用调试图形或手动删敌模拟命中。
func _record_actual_battle() -> void:
	var near: Zombie000Base = _spawn(_at(2, 3), 1200)
	var far: Zombie000Base = _spawn(_at(2, 4), 1200)
	var upper: Zombie000Base = _spawn(_at(1, 4), 600)
	var lower: Zombie000Base = _spawn(_at(3, 4), 600)
	var rear: Zombie000Base = _spawn(_at(2, 0), 300)
	var outside: Zombie000Base = _spawn(_at(2, 6), 300)
	for target: Zombie000Base in [near, far, upper, lower, rear, outside]:
		target.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	await get_tree().create_timer(13.0).timeout
	_check(rear.hp_component.curr_hp == 300 and outside.hp_component.curr_hp == 300, "record range boundaries")
	_check(_seeds >= 12, "record multiple real volleys")
	print("PAME_RECORD_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)
