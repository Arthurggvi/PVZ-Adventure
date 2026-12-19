## 密集弹幕真实战场基准：相同地图、种子、模拟步数；不使用固定录屏步长。
extends Node

const Metrics = preload("res://tools/performance/metrics.gd")
const ROW_TYPES: Array[int] = [1,6,8,41,8,41,1,4,4]
const CROWD: int = 120
const STEPS: int = 480
var _game: MainGameManager
var _plants: Array[Plant000Base] = []
var _enemies: Array[Zombie000Base] = []
var _shots: int = 0
var _hits: int = 0
var _damage: int = 0
var _peak: int = 0
var _metrics := Metrics.new()

func _ready() -> void:
	get_tree().current_scene = null
	process_mode=Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _steps(n: int) -> void:
	for i: int in n:
		await get_tree().physics_frame

func _run() -> void:
	assert(OS.get_user_data_dir().to_lower().contains("speed-dense"))
	assert(Global.start_profile_services())
	Global.save_service.stop_autosave()
	var user: String="speed-dense-"+str(Time.get_ticks_usec())
	assert(Global.user_manager.add_user(user).is_empty() and Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user())
	Global.config_service.display_zombie_HP_label=false
	var args: PackedStringArray=OS.get_cmdline_user_args()
	var speed: int=3 if args.has("--fast") else 1
	seed(20261206)
	assert(await _open())
	get_tree().paused=true
	_populate()
	_game.bullets.child_entered_tree.connect(_on_shot)
	get_tree().paused=false
	await _steps(60)
	if speed==3:
		assert(_game._toggle_battle_speed())
	# 60 real FPS in a normal presentation; allow actual overload rather than forcing a step.
	Engine.max_fps=60
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await _steps(30)
	_shots=0
	_hits=0
	_damage=0
	_peak=0
	var begin: int=Time.get_ticks_usec()
	var initial: int=Engine.get_physics_frames()
	_metrics.begin()
	while Engine.get_physics_frames()-initial<STEPS:
		await get_tree().process_frame
		_metrics.tick()
		_peak=maxi(_peak,_game.bullets.get_child_count())
	var report: Dictionary=_metrics.finish()
	report.merge({"speed":speed,"physics_steps":Engine.get_physics_frames()-initial,"wall_ms":(Time.get_ticks_usec()-begin)/1000.0,"shots":_shots,"hits":_hits,"damage":_damage,"peak_bullet_children":_peak,"zombies":_game.zombie_manager.curr_zombie_num})
	print("SPEED_DENSE_REPORT ",JSON.stringify(report))
	_game._reset_battle_speed()
	get_tree().quit(0 if _shots>30 and _hits>30 else 1)

func _open() -> bool:
	var level: ResourceLevelData=load("res://resources/level_date_resource/mode_adventure/adventure_01_day.tres").duplicate(true)
	level.is_day=true
	level.look_show_zombie=false
	level.can_choosed_card=false
	level.monster_mode=ConstLevelData.E_MonsterMode.Null
	level.is_day_sun=false
	level.start_sun=50000
	level.prechosen_cards=[ResourceCardReference.create(ResourceCardReference.CardType.Plant,CharacterRegistry.PlantType.P001PeaShooterSingle)]
	Global.game_para=level
	assert(get_tree().change_scene_to_file("res://scenes/main/MainGame01Front.tscn")==OK)
	for i: int in 600:
		await get_tree().physics_frame
		_game=Global.main_game
		if is_instance_valid(_game) and _game.main_game_progress==MainGameManager.E_MainGameProgress.MAIN_GAME:
			return true
	return false

func _populate() -> void:
	for row: int in 5:
		for col: int in 9:
			var cell: PlantCell=_game.board.cell_at(Vector2i(row,col))
			var plant: Plant000Base=cell.create_plant(ROW_TYPES[col],false,false,false,false,null,PlantCell.PlacementOrigin.LevelSetup)
			assert(is_instance_valid(plant))
			_plants.append(plant)
			plant.update_speed_factor(1.0,Character000Base.E_Influence_Speed_Factor.InitRandomSpeed)
			var attack:=plant.get_node_or_null("AttackComponent") as AttackComponentBulletBase
			if attack!=null:
				attack.set_attack_rate_source(get_instance_id(),2.0)
	for i: int in CROWD:
		var lane: int=i%5
		var cell: PlantCell=_game.board.cell_at(Vector2i(lane,8))
		var manager: ZombieManager=_game.zombie_manager
		var at: Vector2=cell.get_spawn_global_position()+Vector2(25.0+float(i/5)*5.0,0.0)
		var zombie: Zombie000Base=manager.create_norm_zombie(CharacterRegistry.ZombieType.Z001Norm,manager.all_zombie_rows[lane],{
			Zombie000Base.E_ZInitAttr.Lane:lane,
			Zombie000Base.E_ZInitAttr.CurrZombieRowType:cell.get_spawn_terrain_type(),
			Zombie000Base.E_ZInitAttr.ParticipatesNaturalRefresh:false,
		},at)
		assert(is_instance_valid(zombie))
		zombie.move_component.update_move_factor(true,MoveComponent.E_MoveFactor.IsDisable)
		zombie.hp_component.max_hp=10000000
		zombie.hp_component.curr_hp=10000000
		zombie.hp_component.received_attack.connect(_on_hit)
		_enemies.append(zombie)

func _on_shot(child: Node) -> void:
	if child is Bullet000Base:
		_shots+=1

func _on_hit(amount: int) -> void:
	_hits+=1
	_damage+=amount
