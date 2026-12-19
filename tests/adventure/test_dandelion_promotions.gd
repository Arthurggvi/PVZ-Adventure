## 蒲公英在正式草坪的出生、索敌、连发、弹体及联动回归。
extends "res://tests/adventure/test_squash_promotions.gd"

const DANDELION := CharacterRegistry.PlantType.P054Dandelion
const BLOVER := CharacterRegistry.PlantType.P028Blover
const BALLOON := CharacterRegistry.ZombieType.Z017Balloon
const SUFFIXES := [["first_wind","all_wind"],["spring","petals"],["glow","lantern"],["skyline","dust"]]
const PlantScript = preload("res://scripts/character/plant/plant_054_dandelion.gd")
const SeedScene = preload("res://scenes/bullet/dandelion_seed.tscn")

func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("dandelion-audit"),"isolated user directory"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	_check_books()
	if await _open_board():
		await _matrix()
		await _impact_cases()
		await _wind_case()
	print("DANDELION_RESULT=", "PASS" if _failures == 0 else "FAIL"," failures=",_failures)
	get_tree().quit(0 if _failures == 0 else 1)

func _open_board() -> bool:
	var level: ResourceLevelData = load("res://resources/level_date_resource/mode_adventure/adventure_01_day.tres").duplicate(true)
	level.is_day = true
	level.look_show_zombie = false
	level.can_choosed_card = false
	level.monster_mode = ConstLevelData.E_MonsterMode.Null
	level.is_day_sun = false
	level.start_sun = 50000
	level.prechosen_cards = [ResourceCardReference.create(ResourceCardReference.CardType.Plant,DANDELION),ResourceCardReference.create(ResourceCardReference.CardType.Plant,BLOVER)]
	Global.game_para = level
	if not _check(get_tree().change_scene_to_file("res://scenes/main/MainGame01Front.tscn") == OK,"open lawn"):
		return false
	for _frame: int in range(480):
		await get_tree().physics_frame
		_game = Global.main_game
		if is_instance_valid(_game) and _game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME:
			var slots: CardSlotBattle = _game.card_manager.card_slot_battle
			if slots != null and not slots.curr_cards.is_empty() and slots.curr_cards[0].card_context == Card.CardContext.Battle:
				_card = slots.curr_cards[0]
				return true
	return _check(false,"battle ready")

func _record_for(route: int, tiers: int = 4) -> PlantCardInstance:
	var record := PlantCardInstance.new()
	record.uid = "PC000054"
	record.plant_type = DANDELION
	record.stars = 10
	for tier: int in range(tiers):
		record.set_promotion(tier+1,"promotion_dandelion_"+SUFFIXES[tier][(route>>tier)&1])
	return record

func _check_books() -> void:
	for tier: int in range(4):
		var record: PlantCardInstance = _record_for(0,tier)
		var expected: Array[String] = []
		for suffix: String in SUFFIXES[tier]:
			var id: String = "promotion_dandelion_"+suffix
			expected.append(id)
			_check(ItemRegistry.has_item(id),"registered "+id)
		var found: Array[String] = []
		for book: Dictionary in AdventurePromotionCatalog.options(record):
			found.append(book.id)
		_check(found==expected and LibraryRules.pool(tier+1,DANDELION)==expected,"library "+str(tier+1))

func _dandelion(row: int, col: int, route: int, tiers: int = 4) -> PlantScript:
	var record: PlantCardInstance = _record_for(route,tiers)
	var profile: PlantSpawnProfile = PlantSpawnProfile.create(record.to_dict(),AdventureResearchBattleEffects.new())
	var plant: PlantScript = _at(row,col).create_plant(DANDELION,false,false,false,false,profile) as PlantScript
	_check(is_instance_valid(plant),"actual planted route "+str(route))
	return plant

func _enemy(row: int, col: int, airborne: bool = false) -> Zombie000Base:
	var cell: PlantCell = _at(row,col)
	var manager: ZombieManager = _game.zombie_manager
	var z: Zombie000Base = manager.create_norm_zombie(BALLOON if airborne else CharacterRegistry.ZombieType.Z001Norm,manager.all_zombie_rows[row],{
		Zombie000Base.E_ZInitAttr.Lane: row,
		Zombie000Base.E_ZInitAttr.CurrZombieRowType: cell.get_spawn_terrain_type(),
		Zombie000Base.E_ZInitAttr.ParticipatesNaturalRefresh: false,
	},cell.get_spawn_global_position())
	if _check(is_instance_valid(z),"actual zombie"):
		z.move_component.update_move_factor(true,MoveComponent.E_MoveFactor.IsDisable)
		z.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
		z.drop_item_component.disable_component(ComponentNormBase.E_IsEnableFactor.Death)
		z.hp_component.max_hp=10000
		z.hp_component.curr_hp=10000
	return z

func _seeds() -> Array[DandelionSeed]:
	var result: Array[DandelionSeed] = []
	for node: Node in _game.bullets.get_children():
		if node is DandelionSeed and not node.is_queued_for_deletion():
			result.append(node)
	return result

func _clear() -> void:
	for node: Node in _game.bullets.get_children():
		if node is DandelionSeed or node is BulletEffect000Base:
			node.queue_free()
	await super()

func _matrix() -> void:
	for route: int in range(16):
		var plant: PlantScript = _dandelion(2,1,route)
		if plant == null:
			continue
		plant.set_physics_process(false)
		var all_lanes: bool = (route&1)!=0
		var spring: bool = (route&2)==0
		var skyline: bool = (route&8)==0
		var expected_targets: int = (1 if all_lanes else 2)+(2 if skyline else 0)
		var expected_rounds: int = 1+(1 if spring else 0)+(2 if skyline else 0)
		var expected_contacts: int = 1+(0 if spring else 1)+(0 if skyline else 4)
		for row: int in [1,2,3]:
			_enemy(row,5)
			_enemy(row,7)
		var distant: Zombie000Base = _enemy(0,6,true)
		await _frames(8)
		var targets: Array[Dictionary] = plant._rules.select(plant,_game,plant._launch)
		_check(targets.size()==expected_targets,"distinct target count "+str(route))
		var ids: Dictionary = {}
		for target: Dictionary in targets:
			if target.id != 0:
				_check(not ids.has(target.id),"no duplicate locks "+str(route))
				ids[target.id]=true
		_check(plant._rules.volleys==expected_rounds and plant._rules.contacts==expected_contacts,"rounds and penetration "+str(route))
		_check(plant._rules.wide==((route&4)==0) and plant._rules.split==((route&4)!=0),"splash or split "+str(route))
		_check(plant._rules.burn==spring and plant._rules.stun==not skyline,"status rules "+str(route))
		var rate: float=plant.influence_speed_factors.get(Character000Base.E_Influence_Speed_Factor.AdventurePromotionAttackRate,1.0)
		_check(is_equal_approx(rate,1.2 if spring else 1.7),"attack rate "+str(route))
		var emitted: Array[Vector2i] = []
		var listen := func(node: Node) -> void:
			if node is DandelionSeed and not node._child:
				emitted.append(Vector2i(Engine.get_physics_frames(),node.lane))
		_game.bullets.child_entered_tree.connect(listen)
		plant._cooldown=0.0
		plant.set_physics_process(true)
		# Observe first full actual volley, including staggered sub-rounds.
		for frame: int in range(180):
			await get_tree().physics_frame
			if emitted.size()>=expected_targets*expected_rounds:
				break
		plant.set_physics_process(false)
		_game.bullets.child_entered_tree.disconnect(listen)
		_check(emitted.size()==expected_targets*expected_rounds,"actual launches route %d got %d expected %d"%[route,emitted.size(),expected_targets*expected_rounds])
		print("DANDELION_ROUTE ",route," shots=",emitted.size()," rounds=",expected_rounds," pierce=",expected_contacts)
		await _clear()

func _fire_at(plant: PlantScript, target: Zombie000Base) -> DandelionSeed:
	var shot: RepeaterShotContext = RepeaterShotContext.from_plant(plant)
	var bullet: DandelionSeed = SeedScene.instantiate() as DandelionSeed
	bullet.init_bullet({
		Bullet000NormBase.E_InitParasAttr.BulletLane:target.lane,
		Bullet000NormBase.E_InitParasAttr.Position:_game.bullets.to_local(target.global_position-Vector2(0,48)),
		Bullet000NormBase.E_InitParasAttr.Direction:Vector2.RIGHT,
		Bullet000NormBase.E_InitParasAttr.CanAttackZombieState:plant._rules.states(),
		Bullet000NormBase.E_InitParasAttr.AttackContext:shot.attack_context,
	})
	bullet.configure(shot,plant.battle_damage(50),false,plant._rules)
	_game.bullets.add_child(bullet)
	bullet.set_physics_process(false)
	return bullet

func _impact_cases() -> void:
	for wide: bool in [false,true]:
		var plant: PlantScript = _dandelion(2,1,0 if wide else 4)
		plant.set_physics_process(false)
		var primary: Zombie000Base = _enemy(2,5)
		var same: Zombie000Base = _enemy(2,5)
		var near: Zombie000Base = _enemy(1,6)
		var far: Zombie000Base = _enemy(0,7)
		await _frames(8)
		var bullet: DandelionSeed = _fire_at(plant,primary)
		var damage: int = bullet.attack_value
		bullet.attack_once(primary)
		_check(primary.hp_component.curr_hp==10000-damage,"direct only once")
		_check(same.hp_component.curr_hp==10000-damage,"same cell splash")
		_check((near.hp_component.curr_hp<10000)==wide,"wide diagonal boundary")
		_check(far.hp_component.curr_hp==10000,"far boundary")
		await _frames(2)
		var children: Array[DandelionSeed] = _seeds()
		_check(children.size()==(0 if wide else 2),"split count")
		for child: DandelionSeed in children:
			_check(child._child and child.attack_value==roundi(damage*0.5),"half damage child")
		await _clear()

func _wind_case() -> void:
	var plant: PlantScript = _dandelion(0,2,0)
	plant.set_physics_process(false)
	await _frames(4)
	_check(plant.start_blover_seed_burst(_game),"wind starts")
	_check(not plant.start_blover_seed_burst(_game),"cannot repeat wind")
	plant.set_physics_process(true)
	await _frames(60)
	_check(_seeds().size()==12,"wind fixed 12")
	for bullet: DandelionSeed in _seeds():
		_check(bullet.lane==0 or bullet.lane==1,"edge wind valid row")
	await _clear()
