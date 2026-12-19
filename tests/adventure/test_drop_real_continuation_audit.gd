## 实际末旗自然出怪、奖励收取、原生续战确认与落盘；不改生产代码。
extends "res://tests/adventure/test_battle_drop_spatial.gd"

var _normal_drop: BattlePickup
var _key: String
var _dim: DIM_BattleDrop

func _geometry_and_death() -> void:
	_dim=_game.drop_item_manager.dim_battle_drop
	var center: Vector2=_game.board.cell_at(Vector2i(2,5)).get_spawn_global_position()
	_key=str(AdventureSession.active_stage.nightmare_key_id)
	_check(Global.adventure_inventory.add_item(_key,1),"test key stocked")
	seed(20261209)
	for attempt: int in range(250):
		_dim.create_material_drop(center)
		if not _active_pickups().is_empty():
			_normal_drop=_active_pickups()[0]
			break
	_check(is_instance_valid(_normal_drop) and _dim.reserved_count()==1,"normal drop reserved before actual final wave")

func _wait_for(test: Callable, frames: int=1500) -> bool:
	for i: int in range(frames):
		if test.call():
			return true
		await get_tree().process_frame
	return false

func _native_final() -> bool:
	var manager: ZombieManager=_game.zombie_manager
	var waves: ZombieWaveManager=manager.zombie_wave_manager
	var runtime: AdventureBattleRuntime=_game.adventure_runtime
	var final: int=runtime.phase.wave_profile.wave_count
	waves.curr_wave=final-2 # 仅缩短前置波次；实际末波从原生生成器启动，不手工发波次信号。
	waves.start_next_wave()
	if not _check(await _wait_for(func(): return runtime._started_waves.has(final)), "actual final wave launched"):
		return false
	var ordinary: int=0
	for z: Zombie000Base in manager.all_zombies_1d.duplicate():
		if z.is_death or z.is_hypno:
			continue
		var cell: PlantCell=_game.board.cell_at(Vector2i(z.lane,_game.board.extent.y-2))
		z.global_position=cell.get_spawn_global_position()
		z.move_component.update_move_factor(true,MoveComponent.E_MoveFactor.IsDisable)
		z.drop_item_component.drop_coin_rate=1.0
		ordinary+=1
		z.be_attack_to_death(false)
	_check(ordinary>0,"actual final wave enemies eliminated")
	if runtime.has_pending_grave_wave(final):
		_check(not _game._round_end_claimed,"pending graves prevent actual premature victory")
	if not _check(await _wait_for(func(): return not runtime.has_pending_grave_wave(final)), "actual grave batch drained"):
		return false
	for z: Zombie000Base in manager.all_zombies_1d.duplicate():
		if not z.is_death and not z.is_hypno:
			z.move_component.update_move_factor(true,MoveComponent.E_MoveFactor.IsDisable)
			z.drop_item_component.drop_coin_rate=1.0
			z.be_attack_to_death(false)
	for i: int in range(3):
		await get_tree().process_frame
	_check(runtime._cleared_waves.has(final),"actual last flag clear recorded")
	_check(_game._round_end_claimed,"actual final kill claims round")
	var recipes: int=0
	var coins: int=0
	for p: BattlePickup in _active_pickups():
		if p is Coin:
			coins+=1
		elif p is MaterialPickup and str(ItemRegistry.get_item_definition(str(p.item_id)).get("category",""))=="recipe":
			recipes+=1
	print("NATIVE_FINAL phase=",AdventureSession.active_phase_kind," ordinary=",ordinary," recipes=",recipes," coins=",coins)
	_check(recipes>=1 and coins>0,"real final recipe and death coins created")
	return _game._round_end_claimed

func _grave_waves() -> void:
	var stage: StageDefinition=AdventureSession.active_stage
	var state: AdventureState=Global.global_game_state.adventure_state
	# 已隔离开局等待，直接启动真实末波，保留所有胜利、墓碑与存档路径。
	if not await _native_final():
		return
	if not _check(await _wait_for(func(): return is_instance_valid(_game.adventure_continuation.dialog)), "actual continuation confirmation appears"):
		print("CONTINUATION_ERROR ",AdventureSession.error_message)
		return
	_check(AdventureStageCatalog.is_cleared(state,stage.stage_id,StagePhaseDefinition.Kind.NORMAL),"normal clear persisted")
	var old_runtime_id: int=_game.adventure_runtime.get_instance_id()
	var original_key: int=Global.adventure_inventory.get_item_count(_key)
	_game.adventure_continuation.dialog._confirm_button.pressed.emit()
	if not _check(await _wait_for(func(): return AdventureSession.active_phase_kind==StagePhaseDefinition.Kind.NIGHTMARE and is_instance_valid(_game.adventure_runtime) and _game.adventure_runtime.get_instance_id()!=old_runtime_id and not _game._round_end_claimed), "real continuation switches same battle to nightmare"):
		print("CONTINUATION_ERROR ",AdventureSession.error_message)
		return
	_check(Global.adventure_inventory.get_item_count(_key)==original_key-1,"key consumed by real transaction")
	_check(_dim.collected_count()==0 and _dim.reserved_count()==0,"nightmare starts with independent allowance")
	if _check(is_instance_valid(_normal_drop),"old material survived actual continuation"):
		var item: String=str(_normal_drop.item_id)
		var qty: int=_normal_drop.quantity
		var balance: int=Global.adventure_inventory.get_item_count(item)
		_normal_drop.collect_now()
		_check(Global.adventure_inventory.get_item_count(item)==balance+qty,"old actual pickup credited after continuation")
		_check(_dim.collected_count()==0 and _dim.reserved_count()==0,"old pickup does not charge new allowance")
	_game.zombie_manager.zombie_wave_manager.stop_wave_refresh()
	# 收取正常阶段已经存在的其他物品，不给下一阶段末波的掉落检测制造假阳性。
	for p: BattlePickup in _active_pickups():
		p.collect_now()
	await get_tree().process_frame
	if not await _native_final():
		return
	_check(AdventureStageCatalog.is_cleared(state,stage.stage_id,StagePhaseDefinition.Kind.NIGHTMARE),"nightmare clear persisted")
	var trophy: Trophy=null
	for child: Node in _game.canvas_layer_temp.get_children():
		if child is Trophy:
			trophy=child
	if not is_instance_valid(trophy):
		await _wait_for(func(): return _game.canvas_layer_temp.get_children().any(func(n: Node)->bool: return n is Trophy))
		for child: Node in _game.canvas_layer_temp.get_children():
			if child is Trophy:
				trophy=child
	if not _check(is_instance_valid(trophy),"actual nightmare trophy created"):
		return
	var expected_coins: int=0
	for p: BattlePickup in _active_pickups():
		if p is Coin:
			expected_coins+=p.coin_value
	var balance: int=Global.global_game_state.coin_value
	trophy.trophy_button.pressed.emit()
	_check(await _wait_for(func(): return not is_instance_valid(_game),2400),"actual trophy completes return to map")
	_check(Global.global_game_state.coin_value>=balance+expected_coins,"trophy collects all outstanding coins")
	print("ACTUAL_CONTINUATION_RESULT failures=",_failures)
