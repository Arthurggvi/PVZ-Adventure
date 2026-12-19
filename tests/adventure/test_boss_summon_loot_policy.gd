## 真实神殿 Boss 召唤来源回归：周期、额外周期、技能、普通/专属墓碑及子代。
extends "res://tests/adventure/test_battle_drop_spatial.gd"

func _living() -> Array[Zombie000Base]:
	var result: Array[Zombie000Base] = []
	for z: Zombie000Base in _game.zombie_manager.all_zombies_1d:
		if is_instance_valid(z) and not z.is_death:
			result.append(z)
	return result

func _new_since(before: Array[Zombie000Base]) -> Array[Zombie000Base]:
	var result: Array[Zombie000Base] = []
	for z: Zombie000Base in _living():
		if not before.has(z):
			result.append(z)
	return result

## 测试仅把击杀金币概率设为1，保留真实死亡信号、材料池和拾取事务。
func _kill_and_check(z: Zombie000Base, allowed: bool, label: String) -> void:
	if not _check(is_instance_valid(z) and not z.is_death, label+" spawned"):
		return
	_check(z.allows_loot_drops==allowed,label+" source permission")
	z.global_position=_game.board.cell_at(Vector2i(z.lane,4)).get_spawn_global_position()
	z.move_component.update_move_factor(true,MoveComponent.E_MoveFactor.IsDisable)
	z.drop_item_component.drop_coin_rate=1.0
	var materials: DIM_BattleDrop=_game.drop_item_manager.dim_battle_drop
	var reserved: int=materials.reserved_count()
	z.be_attack_to_death(false)
	var coins: int=0
	var drops: Array[BattlePickup]=_active_pickups()
	for p: BattlePickup in drops:
		if p is Coin:coins+=1
	_check(z.is_death and coins==int(allowed),label+" real death coin path")
	if not allowed:
		_check(drops.is_empty() and materials.reserved_count()==reserved,label+" no material or coin reward")
	for p: BattlePickup in drops:
		p.collect_now()

func _find_config(suffix: String) -> BossEncounterDefinition:
	for entry: BossEncounterDefinition in AdventureSession.active_phase.boss_encounters:
		if str(entry.encounter_id).ends_with(suffix):
			return entry
	return null

func _geometry_and_death() -> void:
	var manager: ZombieManager=_game.zombie_manager
	var waves: ZombieWaveManager=manager.zombie_wave_manager
	var creator: ZombieWaveCreateManager=waves.zombie_wave_create_manager
	var general: bool="--general" in OS.get_cmdline_user_args()
	var config: BossEncounterDefinition=_find_config("black_general_retreat" if general else "white_duke_retreat")
	if not _check(config!=null and not config.mainline_disable_periodic_summons,"actual registered periodic encounter"):
		return
	var encounter:=AdventureBossEncounter.new()
	_game.add_child(encounter)
	if not _check(encounter.begin(config,waves,manager,AdventureStageCatalog.tier_ids()),"actual encounter starts"):
		return
	if not _check(is_instance_valid(encounter.summon_timer),"native periodic timer installed"):
		return
	encounter.summon_timer.stop()
	var boss: ZB000Base=encounter.boss
	await get_tree().process_frame
	boss.set_physics_process(false)
	var duke:=boss as ZB003WhiteDuke
	if is_instance_valid(duke) and is_instance_valid(duke._graves):
		duke._graves.set_process(false)
	_check(boss.summon_allows_loot_drops()==general,"boss source policy")
	var before: Array[Zombie000Base]=_living()
	encounter.summon_timer.timeout.emit()
	var periodic: Array[Zombie000Base]=_new_since(before)
	_check(periodic.size()==config.resolve_periodic_summon_count(boss.boss_phase,true),"real configured periodic count preserved")
	for z: Zombie000Base in periodic:
		_kill_and_check(z,general,"periodic")
	await get_tree().process_frame

	# 测试专用副本覆盖现有关卡未启用的额外周期入口，不改变生产资源。
	var fixture: BossEncounterDefinition=config.duplicate(true)
	fixture.extra_summon_every=1
	fixture.extra_summon_type=CharacterRegistry.ZombieType.Z001Norm
	encounter.config=fixture
	before=_living()
	encounter.summon_timer.timeout.emit()
	var extra: Array[Zombie000Base]=_new_since(before)
	_check(extra.size()==fixture.resolve_periodic_summon_count(boss.boss_phase,true)+1,"extra and regular periodic both emitted")
	_check(encounter._pending_extra_summons==0,"extra batch reservation consumed")
	for z: Zombie000Base in extra:
		_kill_and_check(z,general,"periodic extra fixture")
	encounter.config=config
	await get_tree().process_frame

	# 同一战场出现禁止来源时，正常自然波和其他 Boss 不受全局屏蔽。
	var ordinary: Zombie000Base=creator.wave_create_zombie(CharacterRegistry.ZombieType.Z001Norm,2,1,Callable(),true,AdventureZombieTierBinding.new(&"veteran"))
	_kill_and_check(ordinary,true,"ordinary natural wave with boss present")
	_check(creator.spawn_boss_support(null,CharacterRegistry.ZombieType.Z001Norm,&"base")==null,"missing source rejected")
	await get_tree().process_frame
	if general:
		return
	if not _check(is_instance_valid(duke) and is_instance_valid(duke._graves),"white duke skill and grave services ready"):
		return
	await _check_duke_skills(duke,manager)
	await _check_duke_graves(duke)

func _check_duke_skills(duke: ZB003WhiteDuke,manager: ZombieManager) -> void:
	var before: Array[Zombie000Base]=_living()
	duke.skills.perform(WhiteDukeBehaviorTree.Action.COMMAND)
	var command: Array[Zombie000Base]=_new_since(before)
	_check(command.size()==2,"command fixed lanes unchanged")
	var leader: Zombie009Jackson=null
	for z: Zombie000Base in command:
		_check(not z.allows_loot_drops and z.lane in [1,3],"command fixed-row source")
		if leader==null and z is Zombie009Jackson:
			leader=z as Zombie009Jackson
	if _check(is_instance_valid(leader),"native dance leader from command"):
		leader.global_position=_game.board.cell_at(Vector2i(leader.lane,4)).get_spawn_global_position()
		before=_living()
		leader.jackson_manager.call_zombie_dancer()
		var children: Array[Zombie000Base]=_new_since(before)
		_check(not children.is_empty(),"actual dancer children spawned")
		for z: Zombie000Base in children:
			_kill_and_check(z,false,"dancer child")
	for z: Zombie000Base in command:
		_kill_and_check(z,false,"command skill")
	await get_tree().process_frame
	before=_living()
	duke.skills.perform(WhiteDukeBehaviorTree.Action.BREACH)
	var breach: Array[Zombie000Base]=_new_since(before)
	_check(breach.size()==manager.all_zombie_rows.size(),"breach fixed lane count preserved")
	for z: Zombie000Base in breach:
		_kill_and_check(z,false,"breach skill")
	await get_tree().process_frame

func _check_duke_graves(duke: ZB003WhiteDuke) -> void:
	var ordinary: TombStone=null
	for cell: PlantCell in _game.board.cells():
		if cell.row_col.y>=duke.config.minimum_grave_column and not is_instance_valid(cell.tombstone):
			ordinary=cell.create_tombstone(TombStoneManager.scene_for_kind(&"pvz2"))
			if is_instance_valid(ordinary):break
	if not _check(is_instance_valid(ordinary),"ordinary grave fixture"):
		return
	var records: Array[Dictionary]=[{"type":CharacterRegistry.ZombieType.Z001Norm,"tier":&"veteran"}]
	var stones: Array[TombStone]=[ordinary]
	duke._graves.queue_corpses(records,stones)
	_kill_and_check(ordinary.new_zombie,false,"duke revival from ordinary grave")
	await get_tree().process_frame
	var special: Array[TombStone]=duke._graves.create_graves(1)
	if not _check(special.size()==1,"duke special grave factory"):
		return
	# 普通旗帜入口无 Boss 参数时，专属墓碑仍不可恢复掉落权限。
	var spawned: Zombie000Base=special[0].spawn_from_grave(CharacterRegistry.ZombieType.Z001Norm,null,1.0,Callable(),true,1.0,true,0)
	_kill_and_check(spawned,false,"white duke grave source guard")
	await get_tree().process_frame
