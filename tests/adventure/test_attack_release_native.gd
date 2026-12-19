## 真实战场回归：相同模拟步数、不同真实 FPS 和倍速；原生及四转双发释放。
extends Node

const SPECIES: Array[int] = [1,6,8,9,11,14,25,41,43]
const CELLS: Array[Vector2i] = [Vector2i(0,1),Vector2i(0,2),Vector2i(0,3),Vector2i(1,5),Vector2i(1,4),Vector2i(1,1),Vector2i(2,5),Vector2i(5,1),Vector2i(4,5)]
const EXPECTED: Array[int] = [1,1,6,1,1,1,1,4,4]
var _game: MainGameManager
var _weapons: Array[AttackComponentBulletBase] = []
var _plants: Array[Plant000Base] = []
var _targets: Array[Zombie000Base] = []
var _counts: Array[int] = []
var _failures: int = 0
var _started: bool = false

func _ready() -> void:
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()
func _check(ok: bool, message: String) -> bool:
	if not ok:
		_failures += 1
		printerr("RELEASE_NATIVE_FAIL ",message)
	return ok
func _steps(count: int) -> void:
	for tick: int in count:
		await get_tree().physics_frame
func _run() -> void:
	if not _check(OS.get_user_data_dir().to_lower().contains("speed-native"), "isolated profile"):
		get_tree().quit(2)
		return
	if not Global.start_profile_services():
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	var user: String = "speed-native-" + str(Time.get_ticks_usec())
	if not _check(Global.user_manager.add_user(user).is_empty() and Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user(),"profile setup"):
		get_tree().quit(2)
		return
	seed(20261206)
	if not await _open():
		get_tree().quit(1)
		return
	if not await _populate():
		get_tree().quit(1)
		return
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.has("--continuous"):
		var fast: bool = args.has("--fast")
		var counts: Vector2i = await _continuous_case(3 if fast else 1,10 if fast else 60)
		_check(counts==Vector2i(8,48),"continuous attack exact counts "+str(counts))
	else:
		await _case(1,60,false)
		await _case(3,60,false)
		await _case(3,10,false)
		await _case(3,10,true)
	_game._reset_battle_speed()
	Engine.max_fps = 60
	await _cancel_case()
	print("RELEASE_NATIVE_RESULT ", "PASS" if _failures == 0 else "FAIL", " failures=",_failures)
	get_tree().quit(0 if _failures == 0 else 1)
func _open() -> bool:
	var level: ResourceLevelData = load("res://resources/level_date_resource/mode_adventure/adventure_03_pool.tres").duplicate(true)
	level.is_day=false
	level.look_show_zombie=false
	level.can_choosed_card=false
	level.monster_mode=ConstLevelData.E_MonsterMode.Null
	level.is_day_sun=false
	level.start_sun=50000
	level.prechosen_cards=[ResourceCardReference.create(ResourceCardReference.CardType.Plant,CharacterRegistry.PlantType.P001PeaShooterSingle)]
	Global.game_para=level
	if not _check(get_tree().change_scene_to_file("res://scenes/main/MainGame02Back.tscn")==OK,"actual board"):
		return false
	for index: int in 600:
		await get_tree().physics_frame
		_game=Global.main_game
		if is_instance_valid(_game) and _game.main_game_progress==MainGameManager.E_MainGameProgress.MAIN_GAME:
			return true
	return _check(false,"battle ready")
func _profile() -> PlantSpawnProfile:
	var record := PlantCardInstance.new()
	record.uid="PC000008"
	record.plant_type=CharacterRegistry.PlantType.P008PeaShooterDouble
	record.stars=10
	for index: int in 4:
		record.set_promotion(index+1,["promotion_repeater_deep_blue","promotion_repeater_pride","promotion_repeater_poor_star","promotion_repeater_nyx"][index])
	return PlantSpawnProfile.create(record.to_dict(),AdventureResearchBattleEffects.new())

func _populate() -> bool:
	_counts.resize(SPECIES.size())
	_counts.fill(0)
	for index: int in SPECIES.size():
		var cell: PlantCell = _game.board.cell_at(CELLS[index])
		var profile: PlantSpawnProfile = _profile() if index==2 else null
		var plant: Plant000Base = cell.create_plant(SPECIES[index],false,false,false,false,profile,PlantCell.PlacementOrigin.LevelSetup)
		if not _check(is_instance_valid(plant),"plant "+str(SPECIES[index])):
			return false
		plant.update_speed_factor(1.0,Character000Base.E_Influence_Speed_Factor.InitRandomSpeed)
		var attack: AttackComponentBulletBase = plant.get_node("AttackComponent")
		if not _check(attack._release_clock != null and attack.bullet_attack_cd_timer.process_callback == Timer.TIMER_PROCESS_PHYSICS,"fixed clock "+str(SPECIES[index])):
			return false
		attack.bullet_attack_cd_timer.manual_paused=true
		attack.signal_shoot_bullet.connect(_record.bind(index))
		_weapons.append(attack)
		_plants.append(plant)
	# Durable targets across the five occupied lanes, with a close target for gloom.
	for lane: int in [0,1,2,4,5]:
		var cell: PlantCell = _game.board.cell_at(Vector2i(lane,6 if lane==4 else 7))
		var manager: ZombieManager = _game.zombie_manager
		var zombie: Zombie000Base=manager.create_norm_zombie(CharacterRegistry.ZombieType.Z001Norm,manager.all_zombie_rows[lane],{
			Zombie000Base.E_ZInitAttr.Lane:lane,
			Zombie000Base.E_ZInitAttr.CurrZombieRowType:cell.get_spawn_terrain_type(),
			Zombie000Base.E_ZInitAttr.ParticipatesNaturalRefresh:false,
		},cell.get_spawn_global_position())
		if not _check(is_instance_valid(zombie),"target lane "+str(lane)):
			return false
		zombie.move_component.update_move_factor(true,MoveComponent.E_MoveFactor.IsDisable)
		zombie.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
		zombie.hp_component.max_hp=1000000
		zombie.hp_component.curr_hp=1000000
		_targets.append(zombie)
		if lane==4:
			zombie.hp_component.received_attack.connect(func(_loss: int): _record(8))
	await _steps(12)
	for index: int in _weapons.size():
		_check(_weapons[index].is_attack_res,"native target "+str(SPECIES[index]))
	return _failures==0
func _record(index: int) -> void:
	if _started:
		_counts[index]+=1

func _case(speed: int, fps: int, suspend_art: bool) -> void:
	_game._reset_battle_speed()
	Engine.max_fps=fps
	if speed==3:
		_check(_game._toggle_battle_speed(),"native fast-forward toggle")
	await _steps(12)
	for attack: AttackComponentBulletBase in _weapons:
		attack.cancel_simulation_releases()
		attack.bullet_attack_cd_timer.stop()
		attack.animation_tree.active=not suspend_art
	_counts.fill(0)
	_started=true
	var start: int=Time.get_ticks_usec()
	var frames: int=Engine.get_process_frames()
	for attack: AttackComponentBulletBase in _weapons:
		attack.request_attack_animation()
	await _steps(200)
	_started=false
	print("RELEASE_NATIVE_CASE ",JSON.stringify({"speed":speed,"fps_cap":fps,"art_active":not suspend_art,"counts":_counts,"wall_ms":(Time.get_ticks_usec()-start)/1000.0,"process_frames":Engine.get_process_frames()-frames}))
	_check(_counts==EXPECTED,"exact marks speed=%d fps=%d %s"%[speed,fps,_counts])
	for attack: AttackComponentBulletBase in _weapons:
		attack.animation_tree.active=true

func _cancel_case() -> void:
	var attack: AttackComponentBulletBase=_weapons[0]
	_counts.fill(0)
	_started=true
	attack.request_attack_animation()
	attack.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	await _steps(60)
	_started=false
	_check(_counts[0]==0 and not attack.attack_animation_busy(),"disable invalidates pending release")
	attack.enable_component(ComponentNormBase.E_IsEnableFactor.Character)

## 自然冷却的高攻速持续射击，不由测试脚本逐发调用。
func _continuous_case(speed: int, fps: int) -> Vector2i:
	_game._reset_battle_speed()
	Engine.max_fps=fps
	if speed==3:
		_check(_game._toggle_battle_speed(),"continuous fast-forward")
	await _steps(12)
	_counts.fill(0)
	_started=true
	for index: int in [0,2]:
		var attack: AttackComponentBulletBase=_weapons[index]
		attack.cancel_simulation_releases()
		attack.owner.anim_component.owner_update_speed(1.0)
		attack.owner_update_speed(1.0)
		attack.set_attack_rate_source(get_instance_id(),2.0)
		attack.bullet_attack_cd_timer.manual_paused=false
		attack.bullet_attack_cd_timer.start_scaled(0.1)
		attack.bullet_attack_cd_timer.base_wait_time=attack.attack_cd
	await _steps(240)
	_started=false
	var counts:=Vector2i(_counts[0],_counts[2])
	for index: int in [0,2]:
		var attack: AttackComponentBulletBase=_weapons[index]
		attack.bullet_attack_cd_timer.manual_paused=true
		attack.bullet_attack_cd_timer.stop()
		attack.cancel_simulation_releases()
		attack.set_attack_rate_source(get_instance_id(),0.0)
	print("RELEASE_CONTINUOUS ",JSON.stringify({"speed":speed,"fps":fps,"pea":counts.x,"promoted_repeater":counts.y}))
	return counts
