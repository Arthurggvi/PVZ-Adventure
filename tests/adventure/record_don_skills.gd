## 正式战场的堂吉诃德验证：真实血马、三次血枪、生命流失与战后成长。
extends Node

## 独立测试目录标识。
const MARKER := "don-review-user"
## 录制的技能等级。
var _rank: int = 1
## 当前正式战场及原生运行时。
var _battle: MainGameManager
var _runtime: CharacterSkillRuntime
## 本次观察的普通僵尸。
var _actors: Array[Zombie000Base] = []
## 已真实提交的主动槽。
var _commits: Array[int] = []
## 实际命中回执与时序。
var _justice_frames: Array[int] = []
var _ticks: Array[int] = []
var _blood_loss: int = 0

## 换场后保留观察入口及限时失败门禁。
func _ready() -> void:
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(90.0,true,false,true).timeout.connect(func(): push_error("DON TIMEOUT"); get_tree().quit(1))
	_run.call_deferred()

## 创建隔离档案，使用正式选卡与技能运行时。
func _run() -> void:
	assert(OS.get_user_data_dir().contains(MARKER))
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--rank="):
			_rank = clampi(int(argument.trim_prefix("--rank=")),1,7)
	Global.save_service.stop_autosave()
	var username: String = "don-preview-%s" % Time.get_ticks_usec()
	assert(Global.user_manager.add_user(username).is_empty())
	assert(Global.user_manager.set_current_user(username) and Global.reload_session_for_current_user())
	assert(AdventureSession.prepare_adventure() and AdventureSession.complete_intro())
	var state: AdventureState = Global.global_game_state.adventure_state
	state.tutorial_steps["character_skill_desktop"] = true
	state.tutorial_steps["character_skill_mobile"] = true
	var equipment := PlayerEquipmentService.new(state.equipment)
	var uid: String = equipment.grant(&"don_quixote_lancer")
	assert(not uid.is_empty() and equipment.equip(uid))
	for spec: Dictionary in CharacterSkillRoster.skills_for(&"don_quixote_lancer"):
		while state.character_skills.rank_for(spec) < _rank:
			assert(state.character_skills.advance_from_victory(spec) > 0)
		var info: Dictionary = CharacterSkillCatalog.presentation(spec,_rank,CharacterSkillCatalog.original_for(&"don_quixote_lancer"))
		assert(not info.is_empty())
		print("DON RANK ",_rank," ",info)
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
	_battle.zombie_manager.zombie_wave_manager.suspend_advancement(&"don_review")
	_runtime = _battle.character_skill_runtime
	for slot: int in range(3):
		var definition: CharacterSkillDefinition = _runtime.definition(slot)
		assert(definition != null and definition.rank == _rank)
		assert(is_equal_approx(definition.cooldown_seconds,CharacterSkillRoster.rank_value(120.0,90.0,_rank)))
		assert(_runtime.remaining_seconds(slot) == 0.0)
	_runtime.cast_committed.connect(func(slot: int,_definition: CharacterSkillDefinition): _commits.append(slot))
	_runtime.don_justice_impact.connect(_on_justice)
	_runtime.don_bloodlust_tick.connect(_on_bloodlust)
	Global.config_service.display_zombie_HP_label=true
	Global.config_service.display_plant_HP_label=true
	var cell: PlantCell=_battle.board.cell_at(Vector2i(2,1))
	var plant: Plant000Base=cell.create_plant(CharacterRegistry.PlantType.P004WallNut,false,false,false,false,null,PlantCell.PlacementOrigin.LevelSetup)
	assert(is_instance_valid(plant))
	var heal: int=roundi(CharacterSkillRoster.rank_value(1.0,10.0,_rank))
	assert(_runtime._don_heal_per_packet==heal)
	await _spawn(CharacterRegistry.ZombieType.Z001Norm)
	plant.hp_component.curr_hp=100
	var before: int=_total_body()
	print("DON CAPTURE START frame=",Engine.get_process_frames())
	assert(_runtime.try_activate(0))
	var charge: Node=_find_cast("don_quixote_charge.gd")
	assert(is_instance_valid(charge) and charge._damage==roundi(CharacterSkillRoster.rank_value(400.0,1600.0,_rank)))
	await _wait(4.0)
	var charge_loss: int=before-_total_body()
	assert(charge_loss>0)
	assert(plant.hp_component.curr_hp==mini(plant.hp_component.max_hp,100+(charge_loss/10)*heal))
	print("DON PASS charge actual body loss=",charge_loss," heal=",plant.hp_component.curr_hp-100)
	await _spawn(CharacterRegistry.ZombieType.Z001Norm)
	var positions: Dictionary[int,float]={}
	for actor: Zombie000Base in _actors:
		positions[actor.get_instance_id()]=actor.global_position.x
	before=_total_body()
	assert(_runtime.try_activate(1))
	var justice: Node=_find_cast("don_justice_cast.gd")
	assert(is_instance_valid(justice) and justice._strikes.size()==3)
	assert(justice._damage==roundi(CharacterSkillRoster.rank_value(600.0,1800.0,_rank)))
	assert(is_equal_approx(justice._push_cells,CharacterSkillRoster.rank_value(1.0,2.0,_rank)))
	await _wait(3.8)
	assert(_justice_frames.size()==3)
	assert(_justice_frames[1]-_justice_frames[0]>=8 and _justice_frames[2]-_justice_frames[1]>=8)
	assert(_total_body()<before)
	var moved: int=0
	for actor: Zombie000Base in _actors:
		if is_instance_valid(actor) and not actor.is_death and actor.global_position.x>positions[actor.get_instance_id()]+4.0:
			moved+=1
	assert(moved>0,"No original forced motion")
	print("DON PASS justice actual damage=",before-_total_body()," push count=",moved," impact frames=",_justice_frames)
	await _spawn(CharacterRegistry.ZombieType.Z005Bucket)
	var expected: int=0
	var armor: Dictionary[int,int]={}
	for actor: Zombie000Base in _actors:
		var hp: HpComponentZombie=actor.hp_component as HpComponentZombie
		expected+=roundi(hp.max_hp*CharacterSkillRoster.rank_value(0.2,0.5,_rank))
		armor[actor.get_instance_id()]=hp.curr_hp_armor1
	plant.hp_component.curr_hp=100
	_runtime._don_blood_credit=0 # 隔离本段治疗统计；正常战场保留余数。
	before=_total_body()
	assert(_runtime.try_activate(2))
	await _wait(6.8)
	assert(_ticks==[1,2,3,4,5])
	assert(_blood_loss==expected and before-_total_body()==expected,"Percent loss mismatch")
	for actor: Zombie000Base in _actors:
		assert(actor.hp_component.curr_hp_armor1==armor[actor.get_instance_id()])
	assert(plant.hp_component.curr_hp==mini(plant.hp_component.max_hp,100+expected/10*heal))
	print("DON PASS bloodlust expected=",expected," actual=",_blood_loss," armor intact, healing=",plant.hp_component.curr_hp-100)
	assert(_commits==[0,1,2])
	print("DON CAPTURE END frame=",Engine.get_process_frames())
	_check_progress(state)
	print("DON CAPTURE PASS rank=",_rank)
	get_tree().quit(0)

## 三个互不重叠的实际攻击行，原生装备和等阶规则不变。
func _spawn(species: CharacterRegistry.ZombieType) -> void:
	for actor: Zombie000Base in _actors:
		if is_instance_valid(actor) and not actor.is_death:
			actor.queue_free()
	_actors.clear()
	await get_tree().process_frame
	for row: int in [0,2,4]:
		var cell: PlantCell=_battle.board.cell_at(Vector2i(row,5))
		var actor: Zombie000Base=_battle.zombie_manager.create_skill_zombie(species,row,cell.get_spawn_global_position().x,&"tier5")
		assert(is_instance_valid(actor))
		actor.move_component.set_move_rate_source(get_instance_id(),0.0)
		_actors.append(actor)
	await _wait(0.4)

func _total_body() -> int:
	var total: int=0
	for actor: Zombie000Base in _actors:
		if is_instance_valid(actor) and not actor.is_death:
			total+=actor.hp_component.curr_hp
	return total

func _find_cast(file: String) -> Node:
	for child: Node in _battle.bombs.get_children():
		if child.get_script()!=null and str(child.get_script().resource_path).ends_with(file):
			return child
	return null

func _on_justice(center: PlantCell,cells: Array[PlantCell]) -> void:
	assert(cells.has(center) and cells.size()<=9)
	_justice_frames.append(Engine.get_process_frames())

func _on_bloodlust(tick: int,loss: int,_points: PackedVector2Array) -> void:
	_ticks.append(tick)
	_blood_loss+=loss
	print("DON BLOOD TICK ",tick," loss=",loss)

## 纯档案复制验证六胜随机升级、存档往返及同一失败事务恢复。
func _check_progress(state: AdventureState) -> void:
	var copy: AdventureState=AdventureState.from_dict(state.to_dict())
	assert(copy!=null)
	copy.character_skills=CharacterSkillProgress.new()
	for skill: Dictionary in CharacterSkillRoster.skills_for(DonVictoryProgress.ROLE):
		assert(copy.character_skills.rank_for(skill)==1)
		assert(copy.character_skills.advance(skill)==0)
	var loadout: CharacterSkillLoadout=CharacterSkillLoadout.capture(copy.equipment,copy.character_skills)
	assert(loadout.character_id()==DonVictoryProgress.ROLE)
	var original: Dictionary=copy.character_skills.to_dict()
	for i: int in range(5):
		assert(DonVictoryProgress.record(copy,loadout,i).is_empty())
		assert(copy.don_victory_progress==i+1)
	var restored: AdventureState=AdventureState.from_dict(copy.to_dict())
	assert(restored!=null and restored.don_victory_progress==5)
	assert(DonVictoryProgress.record(restored,null,99).is_empty() and restored.don_victory_progress==5)
	var snapshot: Dictionary=DonVictoryProgress.snapshot(restored,loadout)
	var result: Dictionary=DonVictoryProgress.record(restored,loadout,123456)
	assert(not result.is_empty() and restored.don_victory_progress==0 and result.rank==2)
	DonVictoryProgress.restore(restored,snapshot)
	assert(restored.don_victory_progress==5 and restored.character_skills.to_dict()==original)
	assert(DonVictoryProgress.record(restored,loadout,123456)==result)
	var persisted: AdventureState=AdventureState.from_dict(restored.to_dict())
	assert(persisted!=null and persisted.don_victory_progress==0)
	print("DON PASS progression 6 wins, reload, rollback, deterministic retry: ",result)

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds,false).timeout
