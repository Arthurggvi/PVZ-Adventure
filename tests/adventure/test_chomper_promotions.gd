## 大嘴花真实战场回归：走卡槽、索敌、动画方法轨、位移、死亡与吞咽时钟。
extends "res://tests/adventure/test_squash_promotions.gd"

const CHOMPER := CharacterRegistry.PlantType.P007Chomper
const IDS := ["rapid_chew", "cheap_crop", "giant_mouth", "steel_teeth", "impulse", "abundance", "remnant", "ksksk"]

func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("chomper-audit"), "isolated user directory"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	seed(70012)
	if await _open_board():
		if OS.get_cmdline_user_args().has("--record-preview"):
			await _preview()
		else:
			_catalog_check()
			await _basic()
			await _giant()
			await _steel_impulse()
			await _rich()
			await _echo()
			await _edge()
	print("CHOMPER_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)

func _open_board() -> bool:
	var level: ResourceLevelData = load("res://resources/level_date_resource/mode_adventure/adventure_01_day.tres").duplicate(true)
	level.look_show_zombie = false
	level.can_choosed_card = false
	level.monster_mode = ConstLevelData.E_MonsterMode.Null
	level.is_day_sun = false
	level.start_sun = 50000
	level.prechosen_cards = [ResourceCardReference.create(ResourceCardReference.CardType.Plant, CHOMPER)]
	Global.game_para = level
	if not _check(get_tree().change_scene_to_file("res://scenes/main/MainGame01Front.tscn") == OK, "native lawn"):
		return false
	for i: int in range(420):
		await get_tree().physics_frame
		_game = Global.main_game
		if is_instance_valid(_game) and _game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME:
			var slots: CardSlotBattle = _game.card_manager.card_slot_battle
			if slots != null and not slots.curr_cards.is_empty() and slots.curr_cards[0].card_context == Card.CardContext.Battle:
				_card = slots.curr_cards[0]
				return true
	return _check(false, "native card ready")

func _record(choices: Array[int]) -> PlantCardInstance:
	var card := PlantCardInstance.new()
	card.uid = "PC000007"
	card.plant_type = CHOMPER
	card.stars = 10
	for i: int in choices.size():
		card.set_promotion(i + 1, "promotion_chomper_" + IDS[choices[i]])
	return card

func _catalog_check() -> void:
	var card := _record([])
	for tier: int in range(1, 5):
		var expected: Array[String] = []
		for i: int in [tier * 2 - 2, tier * 2 - 1]:
			var id: String = "promotion_chomper_" + IDS[i]
			expected.append(id)
			_check(ItemRegistry.has_item(id), "item " + id)
		_check(LibraryRules.pool(tier, CHOMPER) == expected, "library tier " + str(tier))
		_check(AdventurePromotionCatalog.options(card).map(func(b: Dictionary): return b.id) == expected, "research tier " + str(tier))
		card.set_promotion(tier, expected[0])
	for mask: int in range(16):
		var choices: Array[int] = []
		for tier: int in range(4):
			choices.append(tier * 2 + ((mask >> tier) & 1))
		_check(AdventurePromotionCatalog.is_valid_chain(_record(choices)), "route " + str(mask))
	var stats: Dictionary = AdventureResearchBattleEffects.new().card_stats(_record([1]).to_dict(), 150, 7.5)
	_check(stats.sun_cost == 100 and is_equal_approx(stats.cooldown, 3.75), "cheap stats")
	print("CHOMPER_CATALOG_DONE")

func _chomper(row: int, col: int, choices: Array[int]) -> Plant007Chomper:
	var cell: PlantCell = _at(row, col)
	_card.plant_spawn_profile = PlantSpawnProfile.create(_record(choices).to_dict(), AdventureResearchBattleEffects.new())
	_card.set_card_cool_end()
	_card.judge_card_ready()
	_game.hand_manager._click_card(_card)
	var placed: bool = _game.hand_manager.hm_character.click_cell(cell)
	_game.hand_manager._cancel_selection()
	var plant := cell.plant_in_cell[CharacterRegistry.PlacePlantInCell.Norm] as Plant007Chomper
	_check(placed and is_instance_valid(plant), "plant " + str(choices))
	return plant

func _enemy(row: int, col: int, kind: int = CharacterRegistry.ZombieType.Z001Norm, hp: int = 5000, shift: float = 0.0) -> Zombie000Base:
	var cell: PlantCell = _at(row, col)
	var manager: ZombieManager = _game.zombie_manager
	var zombie: Zombie000Base = manager.create_norm_zombie(kind, manager.all_zombie_rows[row], {
		Zombie000Base.E_ZInitAttr.Lane: row,
		Zombie000Base.E_ZInitAttr.CurrZombieRowType: cell.get_spawn_terrain_type(),
		Zombie000Base.E_ZInitAttr.ParticipatesNaturalRefresh: false,
	}, cell.get_spawn_global_position() + Vector2(shift, 0))
	if _check(is_instance_valid(zombie), "spawn enemy"):
		zombie.move_component.update_move_factor(true, MoveComponent.E_MoveFactor.IsDisable)
		zombie.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
		zombie.hp_component.set_spawn_max_health(hp)
		zombie.drop_item_component.disable_component(ComponentNormBase.E_IsEnableFactor.Death)
	return zombie

func _dead(z: Variant) -> bool:
	return not is_instance_valid(z) or z.is_death or z.is_queued_for_deletion()

func _dead_ref(ref: WeakRef) -> bool:
	return _dead(ref.get_ref())

func _basic() -> void:
	var plant := _chomper(2, 2, [0])
	var z := _enemy(2, 3, CharacterRegistry.ZombieType.Z001Norm, 5000, -12)
	_check(await _until(_dead_ref.bind(weakref(z)), 150), "rapid swallow")
	_check(plant.is_chewing and plant.chew_timer.get_base_time_left() > 18 and plant.chew_timer.get_base_time_left() <= 20, "rapid 20s")
	await _clear()

func _giant() -> void:
	var plant := _chomper(2, 2, [0, 2, 5, 6])
	var primary := _enemy(2, 3, CharacterRegistry.ZombieType.Z024Gargantuar, 30000, -12)
	var neighbor := _enemy(1, 4)
	var below := _enemy(3, 3)
	var outside := _enemy(0, 3)
	_check(await _until(_dead_ref.bind(weakref(primary)), 150), "remnant eats gargantuar")
	_check(_dead(neighbor) and _dead(below) and not _dead(outside), "giant mouth target square")
	_check(plant.is_chewing and absf(plant.chew_timer.get_base_time_left() - 17.0) < 1.0, "three kills deduct 3 seconds")
	await _clear()

func _steel_impulse() -> void:
	var plant := _chomper(2, 2, [1, 3, 4])
	var giant := _enemy(2, 3, CharacterRegistry.ZombieType.Z024Gargantuar, 10000, -12)
	var other := _enemy(3, 4, CharacterRegistry.ZombieType.Z001Norm, 5000)
	var outside := _enemy(0, 4)
	var start: float = other.global_position.x
	_check(await _until(func(): return plant.is_chewing, 150), "steel triggers chewing")
	print("STEEL_HP=", giant.hp_component.curr_hp, " IMPULSE_HP_BEFORE=", other.hp_component.curr_hp)
	_check(giant.hp_component.curr_hp == 8200, "steel 1800")
	_check(other.hp_component.curr_hp == 5000, "no damage before landing")
	await _frames(45)
	print("IMPULSE_LANDED_HP=", other.hp_component.curr_hp, " SHIFT=", other.global_position.x - start)
	_check(other.hp_component.curr_hp == 4100 and other.global_position.x > start + 100.0, "impulse landing 900")
	_check(outside.hp_component.curr_hp == 5000, "outside untouched")
	await _clear()

func _rich() -> void:
	var plant := _chomper(2, 2, [0, 3, 5])
	var target: Plant000Base = _at(2, 3).create_plant(CharacterRegistry.PlantType.P004WallNut, false, false, false, false)
	target.hp_component.set_spawn_max_health(6000)
	target.hp_component.curr_hp = 1000
	var z := _enemy(2, 3, CharacterRegistry.ZombieType.Z001Norm, 5000, -12)
	_check(await _until(_dead_ref.bind(weakref(z)), 150), "rich swallow")
	_check(target.hp_component.curr_hp == 1000, "no early heal")
	plant.chew_timer.start_scaled(0.001)
	_check(await _until(func(): return target.hp_component.curr_hp == 4000, 360), "heal after swallow")
	print("HEAL_STATE=", target.hp_component.curr_hp, " chewing=", plant.is_chewing, " state=", plant.get_node("AnimationTree").get("parameters/StateMachine/playback").get_current_node())
	await _clear()

func _echo() -> void:
	var plant := _chomper(2, 2, [0, 3, 5, 7])
	var top := _enemy(1, 3, CharacterRegistry.ZombieType.Z001Norm, 5000, -12)
	var middle := _enemy(2, 3, CharacterRegistry.ZombieType.Z001Norm, 5000, -12)
	var bottom := _enemy(3, 3, CharacterRegistry.ZombieType.Z024Gargantuar, 10000, -12)
	_check(await _until(func(): return plant._promotions._echoes.size() == 2, 90), "two echoes")
	_check(await _until(func(): return plant.is_chewing, 150), "echo attack")
	_check(_dead(top) and _dead(middle) and bottom.hp_component.curr_hp == 8200, "echo inherits steel")
	_check(absf(plant.chew_timer.get_base_time_left() - 10.0) < 1.0, "quarter chew")
	await _frames(60)
	_check(plant._promotions._echoes.is_empty(), "echo cleared after bite")
	await _clear()

func _edge() -> void:
	var plant := _chomper(0, 2, [1, 3, 4, 7])
	var z := _enemy(0, 3, CharacterRegistry.ZombieType.Z001Norm, 5000, -12)
	_check(await _until(func(): return plant._promotions._echoes.size() == 1, 90), "edge one echo")
	_check(await _until(_dead_ref.bind(weakref(z)), 150), "edge eats")
	await _clear()

func _preview() -> void:
	await _frames(25)
	var a := _chomper(1, 2, [0, 3, 4, 7])
	var b := _chomper(4, 2, [0, 2, 5, 6])
	var wall: Plant000Base = _at(4, 3).create_plant(CharacterRegistry.PlantType.P004WallNut, false, false, false, false)
	wall.hp_component.set_spawn_max_health(6000)
	wall.hp_component.curr_hp = 1000
	print("PREVIEW_START frame=", Engine.get_process_frames())
	_enemy(0, 3, CharacterRegistry.ZombieType.Z001Norm, 5000, -12)
	_enemy(1, 3, CharacterRegistry.ZombieType.Z024Gargantuar, 10000, -12)
	_enemy(2, 3, CharacterRegistry.ZombieType.Z001Norm, 5000, -12)
	_enemy(1, 4, CharacterRegistry.ZombieType.Z005Bucket, 7000)
	_enemy(0, 5)
	_enemy(2, 4)
	_enemy(4, 3, CharacterRegistry.ZombieType.Z024Gargantuar, 30000, -12)
	_enemy(3, 3)
	_enemy(4, 4)
	await _frames(720)
	_enemy(1, 3, CharacterRegistry.ZombieType.Z001Norm, 5000, -12)
	_enemy(0, 3, CharacterRegistry.ZombieType.Z001Norm, 5000, -12)
	_enemy(2, 3, CharacterRegistry.ZombieType.Z001Norm, 5000, -12)
	await _frames(600)
	_check(is_instance_valid(a) and is_instance_valid(b) and wall.hp_component.curr_hp == 4000, "preview heal and plants alive")
	print("PREVIEW_END frame=", Engine.get_process_frames())
