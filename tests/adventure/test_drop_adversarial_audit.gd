## 对抗回归：实际材料名额、阶段交接、合法入屏边界、墓碑来源和自然时钟。
extends "res://tests/adventure/test_battle_drop_spatial.gd"

func _material_drop(dim: DIM_BattleDrop, center: Vector2) -> BattlePickup:
	var previous: int = _active_pickups().size()
	for attempt: int in range(200):
		dim.create_material_drop(center)
		var pickups: Array[BattlePickup] = _active_pickups()
		if pickups.size() > previous:
			return pickups.back()
	return null

func _geometry_and_death() -> void:
	var dim: DIM_BattleDrop = _game.drop_item_manager.dim_battle_drop
	var center: Vector2 = _game.board.cell_at(Vector2i(2,5)).get_spawn_global_position()
	var phase: StagePhaseDefinition = AdventureSession.active_phase
	dim.max_collected=2 # 在独立阶段首次发奖前配置，生产默认20。
	seed(20261209)
	var a: BattlePickup = _material_drop(dim,center)
	var b: BattlePickup = _material_drop(dim,center)
	if not _check(is_instance_valid(a) and is_instance_valid(b),"two real material reservations"):
		return
	_check(dim.collected_count()==0 and dim.reserved_count()==2,"both reservations recorded")
	_check(_material_drop(dim,center)==null,"no third in-flight drop above cap")
	a.collect_now()
	_check(dim.collected_count()==1 and dim.reserved_count()==1,"commit consumes exact reservation")
	b.fade_and_delete()
	await get_tree().create_timer(1.2,false).timeout
	_check(not is_instance_valid(b) and dim.collected_count()==1 and dim.reserved_count()==0,"expiry releases reservation without consuming quota")
	var old_drop: BattlePickup = _material_drop(dim,center)
	if not _check(is_instance_valid(old_drop) and dim.reserved_count()==1,"released slot can be reused"):
		return
	# 用实际阶段对象模拟同场续战，并保留正常阶段已授权的材料。
	var next_phase: StagePhaseDefinition=AdventureStageCatalog.find_phase(AdventureSession.active_stage,StagePhaseDefinition.Kind.NORMAL if phase.kind==StagePhaseDefinition.Kind.NIGHTMARE else StagePhaseDefinition.Kind.NIGHTMARE)
	AdventureSession.active_phase=next_phase
	_check(dim.collected_count()==0 and dim.reserved_count()==0,"new phase has independent allowance")
	var fresh: BattlePickup=_material_drop(dim,center)
	if not _check(is_instance_valid(fresh) and dim.reserved_count()==1,"new phase reserves independently"):
		return
	var old_item: String=str(old_drop.item_id)
	var old_quantity: int=old_drop.quantity
	var count: int=Global.adventure_inventory.get_item_count(old_item)
	old_drop.collect_now()
	_check(Global.adventure_inventory.get_item_count(old_item)==count+old_quantity,"old phase authorized material still grants")
	_check(dim.collected_count()==0 and dim.reserved_count()==1,"old stage cannot consume new allowance")
	fresh.collect_now()
	fresh.collect_now()
	_check(dim.collected_count()==1 and dim.reserved_count()==0,"new phase commits own ticket once")
	await get_tree().process_frame
	# 故意制造入账失败；票据必须在实体释放时回收，不能计为已成功拾取。
	var failed: BattlePickup=_material_drop(dim,center)
	if _check(is_instance_valid(failed) and dim.reserved_count()==1,"failed grant reservation"):
		failed.item_id=&""
		failed.collect_now()
		await get_tree().process_frame
		_check(dim.collected_count()==1 and dim.reserved_count()==0,"failed grant releases without charging quota")
		var replacement: BattlePickup=_material_drop(dim,center)
		if _check(is_instance_valid(replacement),"failed grant slot reusable"):
			replacement.collect_now()
			_check(dim.collected_count()==2,"replacement consumes remaining ticket")
	AdventureSession.active_phase=phase
	_check(dim.collected_count()==2 and dim.reserved_count()==0,"original allowance preserved on phase identity revisit")
	_check(_material_drop(dim,center)==null,"full allowance blocks further generation")
	await get_tree().process_frame

	# 离屏但仍在场景清退边界内的强制死亡。
	var z: Zombie000Base=_spawn(0,_game.board.extent.y-1,CharacterRegistry.ZombieType.Z001Norm)
	z.global_position.x=_game.zombie_manager.zombie_range_pos_x.y-1.0
	var view: Rect2=z.get_viewport_rect()
	_check(not z.hurt_box_component.is_in_battle_view() and not view.has_point(z.get_global_transform_with_canvas().origin),"offscreen enemy inside cleanup boundary")
	z.be_attack_to_death(false)
	_check(_active_pickups().is_empty(),"offscreen forced death produces nothing")
	await get_tree().process_frame
	# 本体中心出屏、实际受击框仍可见时仍属于合法击杀。
	z=_spawn(2,_game.board.extent.y-1,CharacterRegistry.ZombieType.Z001Norm)
	var partial: bool=false
	for step: int in range(200):
		z.global_position.x+=1.0
		if not view.has_point(z.get_global_transform_with_canvas().origin) and z.hurt_box_component.is_in_battle_view():
			partial=true
			break
	_check(partial,"partially visible real hurtbox boundary")
	if partial:
		z.be_attack_to_death(false)
		_check(_active_pickups().any(func(p: BattlePickup)->bool: return p is Coin),"partially visible valid enemy still drops")
	else:
		z.retire_from_battle()
	for pickup: BattlePickup in _active_pickups():
		pickup.collect_now()
	await get_tree().process_frame

func _grave_waves() -> void:
	var runtime: AdventureBattleRuntime=_game.adventure_runtime
	var manager: ZombieManager=_game.zombie_manager
	var waves: ZombieWaveManager=manager.zombie_wave_manager
	var graves: Array[TombStone]=_game.plant_cell_manager.tomb_stone_manager.spawn_boss_graves(1)
	if not _check(graves.size()==1,"boss grave factory"):
		return
	var stone: TombStone=graves[0]
	var number: int=runtime.phase.wave_profile.flag_wave_numbers()[0]
	waves.curr_wave=number-1
	runtime._on_wave_started(number)
	await get_tree().create_timer(0.25,false).timeout
	waves.suspend_advancement(&"audit_mid_delay")
	await get_tree().create_timer(1.25,false).timeout
	_check(runtime.has_pending_grave_wave(number) and manager.get_natural_wave_count(number-1)==0 and not is_instance_valid(stone.new_zombie),"mid-delay suspension freezes actual spawn")
	waves.resume_advancement(&"audit_mid_delay")
	for frame: int in range(180):
		await get_tree().process_frame
		if not runtime.has_pending_grave_wave(number):
			break
	_check(not runtime.has_pending_grave_wave(number),"resume completes original batch")
	var member: Zombie000Base=stone.new_zombie
	if _check(is_instance_valid(member) and not member.allows_loot_drops,"boss-owned grave cannot bypass no-loot policy"):
		member.drop_item_component.drop_coin_rate=1.0
		member.be_attack_to_death(false)
		_check(not _active_pickups().any(func(p: BattlePickup)->bool: return p is Coin),"boss-owned grave actual death grants no coins")
	var ordinary: bool=false
	for enemy: Zombie000Base in manager.all_zombies_1d.duplicate():
		if enemy.curr_wave==number-1:
			ordinary=ordinary or enemy.allows_loot_drops
			enemy.retire_from_battle()
	_check(ordinary,"ordinary flag graves retain loot eligibility")
	for pickup: BattlePickup in _active_pickups():
		pickup.collect_now()
	await get_tree().process_frame

	# 停止自然刷新时，旧批次等待不得在后续时间恢复或伪造清波。
	var later: int=runtime.phase.wave_profile.flag_wave_numbers()[1]
	waves.curr_wave=later-1
	runtime._on_wave_started(later)
	_check(runtime.has_pending_grave_wave(later),"later batch registered")
	waves.stop_wave_refresh()
	await get_tree().create_timer(1.3,false).timeout
	_check(not runtime.has_pending_grave_wave(later) and not runtime._cleared_waves.has(later) and manager.get_natural_wave_count(later-1)==0,"stopped generation cancels old batch without rewards")
