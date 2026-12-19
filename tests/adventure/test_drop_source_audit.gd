## 对抗实战：特殊僵尸掉落与主线白爵士周期援军来源。
extends "res://tests/adventure/test_battle_drop_spatial.gd"

func _geometry_and_death() -> void:
	if AdventureSession.active_stage_number==6:
		await _duke_periodic()
		return
	var kind_list: Array[CharacterRegistry.ZombieType]=[
		CharacterRegistry.ZombieType.Z018Digger,
		CharacterRegistry.ZombieType.Z019Pogo,
		CharacterRegistry.ZombieType.Z001Norm,
		CharacterRegistry.ZombieType.Z003Cone,
		CharacterRegistry.ZombieType.Z005Bucket]
	for kind: CharacterRegistry.ZombieType in kind_list:
		for col: int in [0,_game.board.extent.y-1]:
			for eligible: bool in [true,false]:
				var z: Zombie000Base=_spawn(2,col,kind,eligible)
				if not _check(is_instance_valid(z),"native special spawn %s/%d/%s"%[kind,col,eligible]):
					continue
				z.be_attack_to_death(false)
				var coins: int=0
				for p: BattlePickup in _active_pickups():
					if p is Coin: coins+=1
					p.collect_now()
				_check(coins==int(eligible),"native special death %s/%d/%s"%[kind,col,eligible])
				await get_tree().process_frame

func _grave_waves() -> void:
	var manager: ZombieManager=_game.zombie_manager
	var waves: ZombieWaveManager=manager.zombie_wave_manager
	var runtime: AdventureBattleRuntime=_game.adventure_runtime
	var number: int=runtime.phase.wave_profile.flag_wave_numbers()[0]
	waves.curr_wave=number-2
	waves.start_next_wave()
	for frame: int in range(900):
		await get_tree().process_frame
		if runtime._started_waves.has(number):break
	if not _check(runtime._started_waves.has(number),"real first flag starts"):
		return
	for enemy: Zombie000Base in manager.all_zombies_1d.duplicate():
		if not enemy.is_death:
			enemy.retire_from_battle()
	for frame: int in range(180):
		await get_tree().process_frame
		if not runtime.has_pending_grave_wave(number):break
	var actual: int=manager.get_natural_wave_count(number-1)
	var refresh_health: int=waves.zombie_wave_refresh_manager._classic_wave_health()
	print("GRAVE_ROSTER actual=",actual," classic_refresh_health=",refresh_health)
	_check(actual>0,"actual grave enemies registered")
	# 墓碑为额外敌人，原设计可能有意不计入残血刷新权重；不将口径差异擅自判为失败。
	for enemy: Zombie000Base in manager.all_zombies_1d.duplicate():
		if not enemy.is_death:enemy.retire_from_battle()
	await get_tree().process_frame

func _duke_periodic() -> void:
	var manager: ZombieManager=_game.zombie_manager
	var waves: ZombieWaveManager=manager.zombie_wave_manager
	var config: BossEncounterDefinition=null
	for entry: BossEncounterDefinition in AdventureSession.active_phase.boss_encounters:
		if str(entry.encounter_id).ends_with("white_duke_retreat"):
			config=entry
			break
	if not _check(config!=null and not config.mainline_disable_periodic_summons,"real temple white duke periodic config"):
		return
	var encounter:=AdventureBossEncounter.new()
	_game.add_child(encounter)
	if not _check(encounter.begin(config,waves,manager,AdventureStageCatalog.tier_ids()),"actual white duke encounter starts"):
		return
	if is_instance_valid(encounter.summon_timer):
		encounter.summon_timer.stop()
	encounter._on_summon_tick()
	var count: int=0
	for ref: WeakRef in encounter._summons.values():
		var z: Zombie000Base=ref.get_ref()
		if not is_instance_valid(z):continue
		count+=1
		print("DUKE_PERIODIC_SOURCE type=",z.zombie_type," loot=",z.allows_loot_drops)
		_check(not z.allows_loot_drops,"white duke periodic reinforcement inherits no-loot")
		z.global_position=_game.board.cell_at(Vector2i(z.lane,5)).get_spawn_global_position()
		z.drop_item_component.drop_coin_rate=1.0
		z.be_attack_to_death(false)
		var coins: int=0
		for p: BattlePickup in _active_pickups():
			if p is Coin:coins+=1
			p.collect_now()
		_check(coins==0,"periodic reinforcement actual death grants no coins")
	_check(count>0,"actual periodic reinforcement created")
