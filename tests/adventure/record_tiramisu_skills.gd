## 正式战场的提拉米苏验证：真实盾、净化、保命及周期治疗。
extends Node

## 独立测试目录标识。
const MARKER := "tiramisu-review-user"
## 录制的技能等级。
var _rank: int = 1
## 当前正式战场及原生运行时。
var _battle: MainGameManager
var _runtime: CharacterSkillRuntime
## 本次观察的普通僵尸。
var _actors: Array[Zombie000Base] = []
## 已真实提交的主动槽。
var _commits: Array[int] = []
## 本次真实净化结果。
var _purified: PackedInt64Array = []

## 换场后保留观察入口及限时失败门禁。
func _ready() -> void:
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(90.0,true,false,true).timeout.connect(func(): push_error("TIRAMISU TIMEOUT"); get_tree().quit(1))
	_run.call_deferred()

## 创建隔离档案，使用正式选卡与技能运行时。
func _run() -> void:
	assert(OS.get_user_data_dir().contains(MARKER))
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--rank="):
			_rank = clampi(int(argument.trim_prefix("--rank=")),1,7)
	Global.save_service.stop_autosave()
	var username: String = "tiramisu-preview-%s" % Time.get_ticks_usec()
	assert(Global.user_manager.add_user(username).is_empty())
	assert(Global.user_manager.set_current_user(username) and Global.reload_session_for_current_user())
	assert(AdventureSession.prepare_adventure() and AdventureSession.complete_intro())
	var state: AdventureState = Global.global_game_state.adventure_state
	state.tutorial_steps["character_skill_desktop"] = true
	state.tutorial_steps["character_skill_mobile"] = true
	var equipment := PlayerEquipmentService.new(state.equipment)
	var uid: String = equipment.grant(&"tiramisu_flower_crown")
	assert(not uid.is_empty() and equipment.equip(uid))
	for spec: Dictionary in CharacterSkillRoster.skills_for(&"tiramisu_flower_crown"):
		while state.character_skills.rank_for(spec) < _rank:
			assert(state.character_skills.advance(spec) > 0)
		var info: Dictionary = CharacterSkillCatalog.presentation(spec,_rank,CharacterSkillCatalog.original_for(&"tiramisu_flower_crown"))
		assert(not info.is_empty())
		print("TIRAMISU RANK ",_rank," ",info)
	var selected: Array[String] = []
	for snapshot: Dictionary in Global.adventure_inventory.list_cards():
		selected.append(str(snapshot.uid))
	assert(Global.adventure_inventory.set_deck(selected))
	assert(AdventureSession.enter_stage(1),AdventureSession.error_message)
	while not is_instance_valid(Global.main_game):
		await get_tree().process_frame
	_battle = Global.main_game
	while _battle.main_game_progress != MainGameManager.E_MainGameProgress.CHOOSE_CARD or not _battle.card_manager.is_norm_appeared:
		await get_tree().process_frame
	var chooser: CardSlotNorm = _battle.card_manager.card_slot_norm
	for card_uid: String in state.selected_card_uids:
		var candidate: CardCandidateContainer = chooser.card_slot_candidate.get_adventure_candidate(card_uid)
		assert(candidate != null)
		candidate.card._on_button_pressed()
	chooser._on_texture_button_pressed()
	while _battle.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME:
		await get_tree().process_frame
	if TreePauseManager.is_paused_for(TreePauseManager.E_PauseFactor.CharacterSkillTutorial):
		TreePauseManager.end_tree_pause(TreePauseManager.E_PauseFactor.CharacterSkillTutorial)
	await _wait(1.3)
	_battle.zombie_manager.zombie_wave_manager.suspend_advancement(&"tiramisu_review")
	_runtime = _battle.character_skill_runtime
	for slot: int in range(3):
		var definition: CharacterSkillDefinition = _runtime.definition(slot)
		assert(definition != null and definition.rank == _rank)
		var ranges: Vector2 = [Vector2(120,90),Vector2(90,60),Vector2(150,120)][slot]
		assert(is_equal_approx(definition.cooldown_seconds,CharacterSkillRoster.rank_value(ranges.x,ranges.y,_rank)))
	_runtime.cast_committed.connect(func(slot: int, _definition: CharacterSkillDefinition): _commits.append(slot))
	_runtime.plant_purified.connect(func(ids: PackedInt64Array, _cleansed: PackedInt64Array): _purified = ids)
	assert(_runtime.remaining_seconds(0) > 0.0 and _runtime.remaining_seconds(1) == 0.0 and _runtime.remaining_seconds(2) == 0.0)
	_runtime._actives[0].remaining = 0.0 # 录制仅跳过屏障开场等待。
	_runtime.state_changed.emit(0)
	Global.config_service.display_plant_HP_label = true
	var plants: Array[Plant000Base] = [] # 15株真实植物，用于验证净化数量上限。
	for row: int in range(_battle.board.extent.x):
		for col: int in [1,2,3]:
			var cell: PlantCell = _battle.board.cell_at(Vector2i(row,col))
			var plant: Plant000Base = cell.create_plant(CharacterRegistry.PlantType.P004WallNut,false,false,false,false,null,PlantCell.PlacementOrigin.LevelSetup)
			assert(is_instance_valid(plant))
			plants.append(plant)
	assert(plants.size() >= 13)
	var small: Plant000Base = _battle.board.cell_at(Vector2i(0,0)).create_plant(CharacterRegistry.PlantType.P001PeaShooterSingle,false,false,false,false,null,PlantCell.PlacementOrigin.LevelSetup)
	assert(is_instance_valid(small))
	var scale: float = CharacterSkillRoster.rank_value(0.95,0.5,_rank)
	var health: HpComponent = plants[0].hp_component
	var before: int = health.curr_hp
	health.Hp_loss(1000,BulletRegistry.AttackMode.Norm,false,false)
	assert(before-health.curr_hp == roundi(1000.0*scale))
	assert(is_equal_approx(CharacterSkillRuntime.friendly_damage_scale_for(plants[0]),scale))
	small.hp_component.curr_hp = small.hp_component.max_hp/2
	var small_before: int = small.hp_component.curr_hp
	await _wait(4.2)
	var regen_gain: int = small.hp_component.curr_hp-small_before
	var regen_per_second: float = small.hp_component.max_hp*CharacterSkillRoster.rank_value(0.001,0.01,_rank)
	assert(regen_gain >= floori(regen_per_second*4.0+0.000001) and regen_gain <= ceili(regen_per_second*5.0))
	print("TIRAMISU PASS passive damage=",scale," regeneration actual=",regen_gain," expected per second=",regen_per_second)
	for row: int in range(_battle.board.extent.x):
		var zombie: Zombie000Base = _battle.zombie_manager.create_skill_zombie(CharacterRegistry.ZombieType.Z005Bucket,row,_battle.board.cell_at(Vector2i(row,7)).get_spawn_global_position().x,&"elite")
		assert(is_instance_valid(zombie))
		zombie.move_component.set_move_rate_source(get_instance_id(),0.0)
		_actors.append(zombie)
		assert(CharacterSkillRuntime.friendly_damage_scale_for(zombie) == 1.0)
	await _wait(0.4)
	print("TIRAMISU CAPTURE START frame=",Engine.get_process_frames())
	assert(_runtime.try_activate(0))
	var shield: TiramisuGuardBarrier
	for item: Node in get_tree().get_nodes_in_group(FriendlyBattleBarrier.GROUP):
		if item is TiramisuGuardBarrier:
			shield = item
	assert(is_instance_valid(shield))
	assert(shield.hp_component.max_hp == roundi(CharacterSkillRoster.rank_value(200000.0,800000.0,_rank)))
	assert(is_equal_approx(shield._remaining,CharacterSkillRoster.rank_value(10.0,20.0,_rank)))
	var expected_reduction: float = CharacterSkillRoster.rank_value(0.3,0.8,_rank)
	assert(is_equal_approx(health.damage_reduction.effective_reduction(),expected_reduction))
	before = health.curr_hp
	health.Hp_loss(1000,BulletRegistry.AttackMode.Norm,false,false)
	assert(before-health.curr_hp == roundi(roundi(1000.0*(1.0-expected_reduction))*scale))
	print("TIRAMISU PASS guard hp=",shield.hp_component.max_hp," seconds=",shield._remaining," plant mitigation=",expected_reduction)
	if _rank == 1:
		await _wait(10.05)
		assert(is_instance_valid(shield) and shield.is_death and is_zero_approx(health.damage_reduction.effective_reduction()))
		print("TIRAMISU PASS guard expired and reduction removed")
	else:
		await _wait(3.0)
		shield.be_attacked_bullet(2000000)
		assert(shield.is_death and is_zero_approx(health.damage_reduction.effective_reduction()))
		print("TIRAMISU PASS guard broken and reduction removed")
	await _wait(1.0)
	# 受伤和负面状态直接走原生状态门面；6株有负面，其他仅受伤。
	for index: int in range(plants.size()):
		var plant: Plant000Base = plants[index]
		plant.hp_component.curr_hp = roundi(plant.hp_component.max_hp*0.25)
		if index < 6:
			assert(AdventurePlantNegativeEffects.apply(plant,AdventurePlantNegativeEffects.Kind.DEGRADATION,0,0.25))
			assert(AdventurePlantNegativeEffects.apply(plant,AdventurePlantNegativeEffects.Kind.BURN,0,15.0))
		if index < 2:
			assert(AdventurePlantNegativeEffects.apply(plant,AdventurePlantNegativeEffects.Kind.STUN,0,15.0))
	# 同时核对持久冰封、冰壳和侵蚀确实被清掉。
	assert(plants[0].apply_hunter_ice_shell(3000))
	plants[0].hp_component.damage_reduction.erode(0.1)
	plants[0].hp_component.curr_hp = roundi(plants[0].hp_component.max_hp*0.15)
	var pre_heal: Dictionary[int,int] = {}
	for plant: Plant000Base in plants:
		pre_heal[plant.get_instance_id()] = plant.hp_component.curr_hp
	assert(_runtime.try_activate(1))
	assert(_purified.size() == roundi(CharacterSkillRoster.rank_value(4.0,12.0,_rank)))
	assert(_purified.has(plants[0].get_instance_id()) and not plants[0].has_ice_shell())
	for id: int in _purified:
		var plant: Plant000Base = instance_from_id(id) as Plant000Base
		assert(is_instance_valid(plant) and not AdventurePlantNegativeEffects.has_purgeable(plant))
		assert(plant.hp_component.curr_hp == mini(plant.hp_component.max_hp,int(pre_heal.get(id,plant.hp_component.curr_hp))+roundi(plant.hp_component.max_hp*CharacterSkillRoster.rank_value(0.3,0.6,_rank))))
	print("TIRAMISU PASS purified=",_purified.size()," fraction=",CharacterSkillRoster.rank_value(0.3,0.6,_rank))
	await _wait(2.0)
	assert(_runtime.try_activate(2))
	var floor_hp: int = roundi(CharacterSkillRoster.rank_value(1.0,200.0,_rank))
	var floor_seconds: float = CharacterSkillRoster.rank_value(3.0,9.0,_rank)
	assert(is_equal_approx(_runtime._plant_floor_remaining,floor_seconds))
	var victim: Plant000Base = plants[0]
	victim.hp_component.Hp_loss(2000000,BulletRegistry.AttackMode.Norm,false,false)
	assert(victim.hp_component.curr_hp == floor_hp and not victim.is_death)
	var new_plant: Plant000Base = _battle.board.cell_at(Vector2i(1,0)).create_plant(CharacterRegistry.PlantType.P004WallNut,false,false,false,false,null,PlantCell.PlacementOrigin.LevelSetup)
	assert(is_instance_valid(new_plant))
	new_plant.hp_component.Hp_loss(2000000,BulletRegistry.AttackMode.Norm,false,false)
	assert(new_plant.hp_component.curr_hp == floor_hp and not new_plant.is_death)
	new_plant.be_flattened()
	assert(not new_plant.is_death)
	if _rank == 7:
		victim.hp_component.curr_hp = 50
		victim.hp_component.Hp_loss(100000,BulletRegistry.AttackMode.Norm,false,false)
		assert(victim.hp_component.curr_hp == 50)
	print("TIRAMISU PASS floor=",floor_hp," seconds=",floor_seconds," includes newly placed plants")
	await _wait(1.27) # 收幕后再展示一次真实生命下限接触。
	victim.hp_component.Hp_loss(100000,BulletRegistry.AttackMode.Norm,false,false)
	await _wait(floor_seconds+0.2-1.27)
	assert(_runtime._plant_floor == 0)
	new_plant.hp_component.Hp_loss(2000000,BulletRegistry.AttackMode.Norm,false,false)
	assert(new_plant.is_death)
	assert(_commits == [0,1,2])
	print("TIRAMISU PASS floor expired and normal death restored")
	await _wait(0.62) # 收完到期花瓣和音尾再结束录制。
	print("TIRAMISU CAPTURE END frame=",Engine.get_process_frames())
	print("TIRAMISU CAPTURE PASS rank=",_rank)
	get_tree().quit(0)

## [param seconds] 为有效游戏秒。
func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds,false).timeout
