## 真实隔离冒险战场，验证扩展棋盘死亡掉落、跨画布拾取与旗帜墓碑清场。
extends Node

const Geometry = preload("res://scripts/battle/drops/battle_drop_geometry.gd")
var _failures: int = 0
var _game: MainGameManager
var _parent: Node2D

func _ready() -> void:
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _check(ok: bool, label: String) -> bool:
	if ok:
		print("DROP PASS ", label)
	else:
		_failures += 1
		printerr("DROP FAIL ", label)
	return ok

func _run() -> void:
	if not OS.get_user_data_dir().contains("drop-spatial-audit"):
		get_tree().quit(2)
		return
	get_tree().create_timer(45.0, true, false, true).timeout.connect(func(): get_tree().quit(3))
	if not _check(Global.start_profile_services(),"isolated profile services"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	var name: String = "drop-audit-%d" % Time.get_ticks_usec()
	if not _check(Global.user_manager.add_user(name).is_empty() and Global.user_manager.set_current_user(name) and Global.reload_session_for_current_user(),"isolated profile"):
		get_tree().quit(2)
		return
	_check(AdventureSession.prepare_adventure() and AdventureSession.complete_intro(),"adventure intro")
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var index: int = 6 if "--temple" in args else (AdventureStageRegistry.FROZEN_TUNDRA if "--tundra" in args else (AdventureStageRegistry.RESTING_PLAIN if "--plain" in args else AdventureStageRegistry.BADLANDS))
	var kind: int = StagePhaseDefinition.Kind.NIGHTMARE if "--nightmare" in args else StagePhaseDefinition.Kind.NORMAL
	var stage: StageDefinition = AdventureStageRegistry.resolve(index)
	if not _check(stage != null,"stage resolves"):
		get_tree().quit(1)
		return
	var phase: StagePhaseDefinition = AdventureStageCatalog.find_phase(stage,kind)
	var state: AdventureState = Global.global_game_state.adventure_state
	state.tutorial_steps["character_skill_desktop"] = true
	state.tutorial_steps["character_skill_mobile"] = true
	var selected: Array[String] = []
	for snapshot: Dictionary in Global.adventure_inventory.list_cards():
		selected.append(str(snapshot.uid))
	_check(Global.adventure_inventory.set_deck(selected),"test deck")
	if not _check(AdventureSession._start_battle_attempt(index,stage,phase),"native battle entry"):
		get_tree().quit(1)
		return
	while not is_instance_valid(Global.main_game):
		await get_tree().process_frame
	_game = Global.main_game
	while _game.main_game_progress != MainGameManager.E_MainGameProgress.CHOOSE_CARD or not _game.card_manager.is_norm_appeared:
		await get_tree().process_frame
	var chooser: CardSlotNorm = _game.card_manager.card_slot_norm
	for uid: String in state.selected_card_uids:
		var candidate: CardCandidateContainer = chooser.card_slot_candidate.get_adventure_candidate(uid)
		if candidate != null:
			candidate.card._on_button_pressed()
	chooser._on_texture_button_pressed()
	while _game.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME:
		await get_tree().process_frame
	if TreePauseManager.is_paused_for(TreePauseManager.E_PauseFactor.CharacterSkillTutorial):
		TreePauseManager.end_tree_pause(TreePauseManager.E_PauseFactor.CharacterSkillTutorial)
	_game.zombie_manager.zombie_wave_manager.stop_wave_refresh() # 隔离自然开局，具体墓碑等待由各对抗用例自行控制。
	_parent = _game.drop_item_manager.dim_coin.all_drop_coin_parent
	await _geometry_and_death()
	if index == AdventureStageRegistry.BADLANDS:
		await _grave_waves()
	print("DROP_SPATIAL_RESULT failures=",_failures)
	get_tree().quit(int(_failures>0))

func _spawn(row: int, col: int, kind: int, loot: bool = true) -> Zombie000Base:
	var cell: PlantCell = _game.board.cell_at(Vector2i(row,col))
	var manager: ZombieManager = _game.zombie_manager
	var zombie: Zombie000Base = manager.create_norm_zombie(kind,manager.all_zombie_rows[row],{
		Zombie000Base.E_ZInitAttr.Lane:row,
		Zombie000Base.E_ZInitAttr.CurrZombieRowType:cell.get_spawn_terrain_type(),
		Zombie000Base.E_ZInitAttr.ParticipatesNaturalRefresh:false,
		Zombie000Base.E_ZInitAttr.AllowsLootDrops:loot
	},cell.get_spawn_global_position())
	if is_instance_valid(zombie):
		zombie.move_component.update_move_factor(true,MoveComponent.E_MoveFactor.IsDisable)
		zombie.drop_item_component.drop_coin_rate = 1.0
	return zombie

func _active_pickups() -> Array[BattlePickup]:
	var result: Array[BattlePickup] = []
	for node: Node in _parent.get_children():
		if node is BattlePickup and not node.is_queued_for_deletion() and not node.is_get:
			result.append(node)
	return result

func _geometry_and_death() -> void:
	var view: Rect2 = _game.get_viewport().get_visible_rect()
	var canvas: Transform2D = _parent.get_canvas_transform()
	var col: int = _game.board.extent.y - 1
	var wallet: GlobalGameState = Global.global_game_state
	var kills: int = 0
	var materials: int = 0
	seed(20261209)
	for sample: int in range(48):
		var zombie: Zombie000Base = _spawn(sample%5,col,CharacterRegistry.ZombieType.Z001Norm)
		if not _check(is_instance_valid(zombie),"spawn on right edge"):
			continue
		if sample == 0:
			_check(zombie.global_position.x>900,"right edge exceeds legacy limit")
		var before: int = wallet.coin_value
		zombie.be_attack_to_death(false)
		if sample == 0:
			await get_tree().create_timer(0.75,false).timeout
			_check(_active_pickups().size()>0,"actual landed pickup")
			for pickup: BattlePickup in _active_pickups():
				_check(view.has_point(canvas*pickup.global_position),"landing remains inside viewport")
		var gained: int = 0
		for pickup: BattlePickup in _active_pickups():
			_check(view.has_point(canvas*pickup.global_position),"spawn visible")
			if pickup is Coin:
				gained += pickup.coin_value
			elif pickup is MaterialPickup:
				var count: int = Global.adventure_inventory.get_item_count(str(pickup.item_id))
				var qty: int = pickup.quantity
				pickup.collect_now()
				_check(Global.adventure_inventory.get_item_count(str(pickup.item_id))==count+qty,"material inventory addition")
				materials+=1
				continue
			pickup.collect_now()
		_check(gained>0 and wallet.coin_value==before+gained,"right edge coin reaches wallet")
		kills+=1
		await get_tree().process_frame
	_check(kills==48 and materials>0,"actual coin and material path exercised")
	for mode: int in [0,1]:
		var zombie: Zombie000Base = _spawn(0,col,CharacterRegistry.ZombieType.Z001Norm,mode==1)
		if mode==0:
			zombie.be_attack_to_death(false)
		else:
			zombie.retire_from_battle()
		_check(_active_pickups().is_empty(),"no reward for restricted revival or retreat")
		await get_tree().process_frame
	var projected: Vector2 = Geometry.origin(Vector2(1250,700),Transform2D(0.0,Vector2(0.8,0.8),0.0,Vector2(-100,-50)),canvas,view)
	_check(view.has_point(canvas*projected),"offset zoom and different canvas")

func _grave_waves() -> void:
	var runtime: AdventureBattleRuntime = _game.adventure_runtime
	var manager: ZombieManager = _game.zombie_manager
	var waves: ZombieWaveManager = manager.zombie_wave_manager
	var final: int = runtime.phase.wave_profile.wave_count
	# 末波不在显式旗帜数组中，也必须在实际批次登记前阻止胜利。
	waves.curr_wave=final-1
	manager.is_end_wave=true
	_check(runtime.has_pending_grave_wave(final),"implicit final flag pending before start")
	_check(AdventureSession.victory_blocker()==&"bonus_spawns_pending","real victory rejects unstarted grave batch")
	runtime._on_natural_count(final,0)
	_check(not runtime._cleared_waves.has(final),"early zero cannot emit flag reward")
	runtime._on_wave_started(final)
	_check(runtime.has_pending_bonus_spawns() and not runtime._cleared_waves.has(final),"no premature clear during emergence delay")
	_check(AdventureSession.victory_blocker()==&"bonus_spawns_pending","real victory rejects delayed grave batch")
	manager.is_end_wave=false
	# 模拟计时推进，延迟批次仍必须绑定原波而非读取实时 curr_wave。
	waves.curr_wave=final
	for frame: int in range(180):
		await get_tree().process_frame
		if not runtime.has_pending_grave_wave(final):
			break
	_check(not runtime.has_pending_grave_wave(final),"grave batch completes")
	var members: Array[Zombie000Base] = []
	for zombie: Zombie000Base in manager.all_zombies_1d:
		if zombie.curr_wave==final-1:
			members.append(zombie)
			_check(zombie.allows_loot_drops,"ordinary grave member retains loot")
	_check(not members.is_empty() and manager.get_natural_wave_count(final-1)==members.size(),"actual natural wave accounting")
	_check(not runtime._cleared_waves.has(final),"reward waits for actual grave enemies")
	for zombie: Zombie000Base in members:
		zombie.retire_from_battle()
	_check(manager.get_natural_wave_count(final-1)==0 and runtime._cleared_waves.has(final),"clear after final grave member")
	var recipes: int=0
	for pickup: BattlePickup in _active_pickups():
		if pickup is MaterialPickup and str(ItemRegistry.get_item_definition(str(pickup.item_id)).get("category",""))=="recipe":
			recipes+=1
	_check(recipes==1,"flag recipe issued exactly once")
	runtime._on_natural_count(final,0)
	_check(_active_pickups().size()==recipes,"duplicate clear cannot issue again")
	for pickup: BattlePickup in _active_pickups():
		pickup.collect_now()
	runtime._on_wave_started(final)
	_check(not runtime.has_pending_grave_wave(final),"duplicate start cannot schedule a second grave batch")
	# 无可用召唤物种时，等待结束后也必须释放原波次并且只发一次配方。
	var types: Array[CharacterRegistry.ZombieType] = waves.zombie_type_candidate_tombstone.duplicate()
	waves.zombie_type_candidate_tombstone.clear()
	var empty_wave: int = runtime.phase.wave_profile.flag_wave_numbers()[0]
	waves.curr_wave=empty_wave-1
	runtime._on_wave_started(empty_wave)
	_check(runtime.has_pending_grave_wave(empty_wave),"empty batch still registers delay")
	for frame: int in range(180):
		await get_tree().process_frame
		if not runtime.has_pending_grave_wave(empty_wave):
			break
	_check(not runtime.has_pending_grave_wave(empty_wave) and runtime._cleared_waves.has(empty_wave),"empty batch releases clear")
	_check(manager.get_natural_wave_count(empty_wave-1)==0,"empty batch never creates phantom enemies")
	waves.zombie_type_candidate_tombstone.assign(types)
	for pickup: BattlePickup in _active_pickups():
		pickup.collect_now()
	# 白爵士的复生入口使用非自然、无掉落来源。用真实墓碑实例核查该参数没有被改写。
	var grave: TombStone = null
	for candidate: TombStone in manager.main_game.plant_cell_manager.tombstone_list:
		if is_instance_valid(candidate) and not is_instance_valid(candidate.new_zombie):
			grave=candidate
			break
	if _check(is_instance_valid(grave),"real grave available for no-loot revival"):
		var revived: Zombie000Base = grave.spawn_from_grave(CharacterRegistry.ZombieType.Z001Norm,null,0.5,Callable(),false,1.0,false)
		if _check(is_instance_valid(revived) and revived.curr_wave==-1 and not revived.allows_loot_drops,"boss-style revival preserves no-loot and no-wave"):
			revived.drop_item_component.drop_coin_rate=1.0
			revived.be_attack_to_death(false)
			_check(_active_pickups().is_empty(),"actual boss-style revival death grants nothing")
