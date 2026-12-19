## 四转电豌豆的真实高密度战场；复用第二轮性能采样器及隔离档案。
extends "res://tools/performance/speed_dense_probe.gd"

const ELECTRIC_COUNT: int = 20
const ENEMY_COUNT: int = 80
const MATRIX_STEPS: int = 360
const FlightSampler = preload("res://tools/performance/speed_matrix_flight_sampler.gd")
var _profile_flight: bool = false
var _measure_frames: bool = false
var _observe_hits: bool = true
## 旧倍速对照固定四列，五列基线复用同一布阵和出生工厂。
var _plant_columns: int = 4
## 保留旧探针的默认负载，独立基线可另选实战密度。
var _target_count: int = ENEMY_COUNT

func _run() -> void:
	assert(OS.get_user_data_dir().to_lower().contains("speed-matrix"))
	assert(Global.start_profile_services())
	Global.save_service.stop_autosave()
	var user: String="speed-matrix-"+str(Time.get_ticks_usec())
	assert(Global.user_manager.add_user(user).is_empty() and Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user())
	Global.config_service.display_zombie_HP_label=false
	var args: PackedStringArray=OS.get_cmdline_user_args()
	var fast: bool=args.has("--fast")
	_observe_hits=not args.has("--native")
	_profile_flight=args.has("--profile-flight")
	seed(20261206)
	assert(await _open())
	get_tree().paused=true
	_populate()
	_game.bullets.child_entered_tree.connect(_on_shot)
	get_tree().paused=false
	await _steps(360)
	if fast:
		assert(_game._toggle_battle_speed())
	Engine.max_fps=60
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await _steps(24)
	_shots=0
	_hits=0
	_damage=0
	_peak=0
	var hp_before: int=_total_hp()
	var hp_vector: PackedInt64Array=_hp_vector()
	var start: int=Time.get_ticks_usec()
	var tick: int=Engine.get_physics_frames()
	FlightSampler.calls.clear()
	FlightSampler.micros.clear()
	FlightSampler.enabled=_profile_flight
	_metrics.begin()
	_measure_frames=true
	get_tree().process_frame.connect(_measure_frame)
	await _steps(MATRIX_STEPS)
	_measure_frames=false
	get_tree().process_frame.disconnect(_measure_frame)
	FlightSampler.enabled=false
	var report: Dictionary=_metrics.finish()
	report["flight_profile_calls"]=FlightSampler.calls
	report["flight_profile_us"]=FlightSampler.micros
	var actual_loss: int=hp_before-_total_hp()
	var losses: PackedInt64Array=_hp_vector()
	for i: int in losses.size():
		losses[i]=hp_vector[i]-losses[i]
	report["loss_vector"]=Array(losses)
	report.merge({"speed":3 if fast else 1,"physics_steps":Engine.get_physics_frames()-tick,"wall_ms":(Time.get_ticks_usec()-start)/1000.0,"new_balls":_shots,"hits":_hits,"damage":actual_loss,"observed_damage":_damage,"observed":_observe_hits,"peak_bullet_children":_peak,"zombies":_game.zombie_manager.curr_zombie_num})
	print("SPEED_MATRIX_REPORT ",JSON.stringify(report))
	_game._reset_battle_speed()
	get_tree().quit(0 if _shots>10 and actual_loss>0 else 1)

func _profile() -> PlantSpawnProfile:
	var record := PlantCardInstance.new()
	record.uid="PC000052"
	record.plant_type=52
	record.stars=10
	for i: int in 4:
		record.set_promotion(i+1,["promotion_electric_pea_static_cling","promotion_electric_pea_spread","promotion_electric_pea_pulse_split","promotion_electric_pea_matrix"][i])
	assert(AdventurePromotionCatalog.is_valid_chain(record))
	return PlantSpawnProfile.create(record.to_dict(),AdventureResearchBattleEffects.new())

## 在 [param cell] 放置当前专项的正式攻击植物，返回已走完关卡布置的实例。
func _place_attacker(cell: PlantCell) -> Plant000Base:
	var plant := cell.create_plant(52, false, false, false, false, _profile(), PlantCell.PlacementOrigin.LevelSetup) # 默认仍用电能豌豆。
	assert(plant is Plant052ElectricPeashooter)
	return plant


## 每行先放攻击植物和前排坚果，再按目标数创建相同分布的高血量靶。
func _populate() -> void:
	for row: int in 5: # 顺序影响初始化的随机序列。
		for col: int in _plant_columns: # 从后场起连续铺满指定列数。
			var cell: PlantCell = _game.board.cell_at(Vector2i(row, col)) # 后场攻击位。
			_plants.append(_place_attacker(cell))
		assert(is_instance_valid(_game.board.cell_at(Vector2i(row,7)).create_plant(4,false,false)))
	for i: int in _target_count: # 保持既有高血量目标的行序和格内偏移。
		var lane: int=i%5
		var cell: PlantCell=_game.board.cell_at(Vector2i(lane,8))
		var manager: ZombieManager=_game.zombie_manager
		var at: Vector2=cell.get_spawn_global_position()+Vector2(float(i/5)*4.0-30.0,0.0)
		var zombie: Zombie000Base=manager.create_norm_zombie(CharacterRegistry.ZombieType.Z001Norm,manager.all_zombie_rows[lane],{
			Zombie000Base.E_ZInitAttr.Lane:lane,
			Zombie000Base.E_ZInitAttr.CurrZombieRowType:cell.get_spawn_terrain_type(),
			Zombie000Base.E_ZInitAttr.ParticipatesNaturalRefresh:false,
		},at)
		assert(is_instance_valid(zombie))
		zombie.move_component.update_move_factor(true,MoveComponent.E_MoveFactor.IsDisable)
		zombie.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
		zombie.hp_component.max_hp=10000000
		zombie.hp_component.curr_hp=10000000
		if _observe_hits:
			zombie.hp_component.received_attack.connect(_on_hit)
		_enemies.append(zombie)

func _on_shot(child: Node) -> void:
	if child is ElectricPeaProjectile:
		_shots+=1
		if _profile_flight:
			_install_sampler.call_deferred(child)

func _install_sampler(ball: ElectricPeaProjectile) -> void:
	if not is_instance_valid(ball) or ball.is_queued_for_deletion() or ball._query==null:
		return
	var scale_factor: float=ball.shot.promotions.split_size if ball.is_child_ball else 1.0
	ball._query=FlightSampler.new(scale_factor)

func _measure_frame() -> void:
	if _measure_frames:
		_metrics.tick()
		_peak=maxi(_peak,_game.bullets.get_child_count())

## Independent total HP measurement does not install a synchronous damage observer.
func _total_hp() -> int:
	var total: int=0
	for zombie: Zombie000Base in _enemies:
		if is_instance_valid(zombie):
			total+=zombie.hp_component.get_all_hp()
	return total

func _hp_vector() -> PackedInt64Array:
	var values:=PackedInt64Array()
	for zombie: Zombie000Base in _enemies:
		values.append(zombie.hp_component.get_all_hp() if is_instance_valid(zombie) else 0)
	return values
