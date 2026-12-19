extends "res://tests/adventure/test_squash_promotions.gd"
const PLAN := CharacterRegistry.PlantType.P026Plantern
const IDS := ["blessing", "contemplation", "guard", "dispel", "purify", "exorcise", "sacrifice", "true_form"]
const Neg = preload("res://scripts/adventure/adventure_plant_negative_effects.gd")
func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("plantern-audit"), "isolated profile"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	_catalog_check()
	if await _open_board():
		await _defense()
		await _offense()
	print("PLANTERN_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)

func _open_board() -> bool:
	var level: ResourceLevelData = load("res://resources/level_date_resource/mode_adventure/adventure_01_day.tres").duplicate(true)
	level.look_show_zombie = false
	level.can_choosed_card = false
	level.monster_mode = ConstLevelData.E_MonsterMode.Null
	level.is_day_sun = false
	level.start_sun = 50000
	level.prechosen_cards = [ResourceCardReference.create(ResourceCardReference.CardType.Plant, PLAN)]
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
	return _check(false, "battle card ready")

func _record(choices: Array[int]) -> PlantCardInstance:
	var card := PlantCardInstance.new()
	card.uid = "PC000026"
	card.plant_type = PLAN
	card.stars = 10
	for i: int in choices.size():
		card.set_promotion(i + 1, "promotion_plantern_" + IDS[choices[i]])
	return card

func _catalog_check() -> void:
	var card := _record([])
	for tier: int in range(1, 5):
		var expected: Array[String] = []
		for i: int in [tier * 2 - 2, tier * 2 - 1]:
			var id: String = "promotion_plantern_" + IDS[i]
			expected.append(id)
			_check(ItemRegistry.has_item(id), "item " + id)
		_check(LibraryRules.pool(tier, PLAN) == expected, "library tier " + str(tier))
		_check(AdventurePromotionCatalog.options(card).map(func(b: Dictionary): return b.id) == expected, "research tier " + str(tier))
		card.set_promotion(tier, expected[0])
	for mask: int in range(16):
		var choices: Array[int] = []
		for tier: int in range(4):
			choices.append(tier * 2 + ((mask >> tier) & 1))
		_check(AdventurePromotionCatalog.is_valid_chain(_record(choices)), "route " + str(mask))
	print("PLANTERN_CATALOG_DONE")

func _lamp(row: int, col: int, choices: Array[int]) -> Plant026Plantern:
	var cell: PlantCell = _at(row, col)
	_card.plant_spawn_profile = PlantSpawnProfile.create(_record(choices).to_dict(), AdventureResearchBattleEffects.new())
	_card.set_card_cool_end()
	_card.judge_card_ready()
	_game.hand_manager._click_card(_card)
	var placed: bool = _game.hand_manager.hm_character.click_cell(cell)
	_game.hand_manager._cancel_selection()
	var plant := cell.plant_in_cell[CharacterRegistry.PlacePlantInCell.Norm] as Plant026Plantern
	_check(placed and is_instance_valid(plant), "place lamp")
	return plant

func _wall(row: int, col: int, maximum: int, health: int) -> Plant000Base:
	var p: Plant000Base = _at(row,col).create_plant(CharacterRegistry.PlantType.P004WallNut,false,false,false,false)
	p.hp_component.set_spawn_max_health(maximum)
	p.hp_component.curr_hp = health
	return p

func _hit(p: Plant000Base, amount: int, scope: CombatHitScope = null) -> void:
	p.be_attacked_bullet(amount, BulletRegistry.AttackMode.Penetration, false,false,0,-1,null,scope)

func _defense() -> void:
	var lamp := _lamp(2,3,[0,2,4,7])
	var wall := _wall(2,4,10000,5000)
	var other := _at(1,3).create_plant(PLAN,false,false,false,false)
	other.hp_component.set_spawn_max_health(1000)
	other.hp_component.curr_hp = 500
	var outside := _wall(0,8,10000,5000)
	lamp.hp_component.set_spawn_max_health(1000)
	await _frames(70)
	print("BLESSING=",wall.hp_component.curr_hp," other=",other.hp_component.curr_hp," outside=",outside.hp_component.curr_hp)
	_check(wall.hp_component.curr_hp == 5100 and other.hp_component.curr_hp == 500 and outside.hp_component.curr_hp == 5000,"1 percent healing exclusions")
	_check(wall.negative_effects_suppressed() and not outside.negative_effects_suppressed(),"purify in range")
	wall.hp_component.apply_degradation(0.5)
	_check(is_equal_approx(wall.hp_component.total_degradation_fraction(),0.5) and is_zero_approx(wall.hp_component.effective_degradation_fraction()),"stored degradation")
	_check(Neg.apply(wall,Neg.Kind.NULLIFICATION,123),"nullification recorded")
	_check(wall.process_mode != Node.PROCESS_MODE_DISABLED,"nullification suppressed")
	_check(Neg.apply(wall,Neg.Kind.ICE_FREEZE,123,10.0),"freeze recorded")
	_check(wall.has_stored_freeze() and not wall.is_cold_frozen(),"freeze suppressed")
	var before: int = wall.hp_component.curr_hp
	var scope := CombatHitScope.for_plant_attack(null,CombatHitScope.PlantImpact.EXPLOSION)
	_hit(wall,800,scope)
	_hit(other,800,scope)
	_hit(lamp,800,scope)
	print("GUARD=",lamp.hp_component.curr_hp," wall=",wall.hp_component.curr_hp)
	_check(lamp.hp_component.curr_hp == 950 and wall.hp_component.curr_hp == before and other.hp_component.curr_hp == 500,"one cost per explosion")
	_hit(outside,800,scope)
	_check(outside.hp_component.curr_hp == 4200,"outside not guarded")
	_hit(lamp,100000)
	_check(lamp.hp_component.curr_hp == 10 and lamp.battle_hidden_from_zombies,"true form floor and hidden")
	lamp.be_hit_instantly(CombatHitScope.for_plant_attack(null,CombatHitScope.PlantImpact.CRUSH))
	_check(lamp.hp_component.curr_hp == 10,"true form crush floor")
	lamp.character_death_disappear()
	await _frames(4)
	_check(not wall.negative_effects_suppressed() and wall.is_cold_frozen() and wall.process_mode == Node.PROCESS_MODE_DISABLED and is_equal_approx(wall.hp_component.effective_degradation_fraction(),0.5),"stored effects resume")
	await _clear()

func _offense() -> void:
	var lamp := _lamp(2,3,[1,3,5,6])
	var z := _spawn(_at(2,4),30000)
	z.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	z.hp_component.apply_degradation(0.1)
	await _frames(75)
	print("OFFENSE=",z.hp_component.total_degradation_fraction()," points=",AdventureFreezeChargeEffect.active_points(z)," vuln=",z.hp_component.stacked_vulnerability_fraction)
	_check(is_equal_approx(z.hp_component.total_degradation_fraction(),0.3),"contemplation")
	_check(AdventureFreezeChargeEffect.active_points(z) >= 1.0,"freeze charge")
	_check(is_equal_approx(z.hp_component.stacked_vulnerability_fraction,0.07),"vulnerability")
	z.global_position = _at(2,8).get_spawn_global_position()
	await _frames(15)
	_check(is_equal_approx(z.hp_component.total_degradation_fraction(),0.1) and is_equal_approx(z.hp_component.stacked_vulnerability_fraction,0.07),"exit only removes temporary degradation")
	var wall := _wall(2,4,1000,200)
	await _frames(3)
	wall.hp_component.grant_bonus_armor(100)
	_hit(wall,10000)
	print("SACRIFICE=",wall.hp_component.curr_hp," immune=",wall.hp_component.is_damage_immune())
	_check((not is_instance_valid(lamp) or lamp.is_death or lamp.is_queued_for_deletion()) and wall.hp_component.curr_hp == 100 and wall.hp_component.bonus_armor == 100 and wall.hp_component.is_damage_immune(),"sacrifice")
	_hit(wall,10000)
	_check(wall.hp_component.curr_hp == 100 and not wall.is_death,"immediate immunity")
	await _frames(310)
	_check(not wall.hp_component.is_damage_immune(),"five seconds immunity expires")
	await _clear()
