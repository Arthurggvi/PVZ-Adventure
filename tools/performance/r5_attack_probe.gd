## Full 45-cell lawn, actual shooting and tier-five crowd. No runtime flags or gameplay values overridden.
extends Node

const Metrics = preload("res://tools/performance/metrics.gd")
const TYPES: Array[int] = [1,6,8,19,33,40]
const ZOMBIES: Array[int] = [1,3,5,7,8,6]
var _metrics := Metrics.new()
var _game: MainGameManager
var _zombies: Array[Zombie000Base] = []
var _plants: Array[Plant000Base] = []
var _spawned: int = 0
var _hits: int = 0
var _peak_bullets: int = 0
var _start_hp: int = 0

func _ready() -> void:
	get_tree().current_scene = null
	_run.call_deferred()

func _frames(n: int) -> void:
	for i: int in n:
		await get_tree().process_frame

func _run() -> void:
	assert(OS.get_user_data_dir().contains("r5-attack"))
	assert(DisplayServer.get_name() != "headless")
	var g: Node = get_tree().root.get_node("Global")
	g.save_service.stop_autosave()
	g.config_service.display_zombie_HP_label = false
	seed(20261202)
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var level: ResourceLevelData = load("res://resources/adventure/island_lawn.tres").duplicate(true)
	level.is_day = false
	level.look_show_zombie = false
	level.can_choosed_card = false
	level.monster_mode = ConstLevelData.E_MonsterMode.Null
	level.is_day_sun = false
	level.init_tombstone_num = 0
	level.start_sun = 5000
	level.prechosen_cards.clear()
	level.prechosen_cards.append(ResourceCardReference.create(ResourceCardReference.CardType.Plant,CharacterRegistry.PlantType.P002SunFlower))
	g.game_para = level
	assert(get_tree().change_scene_to_file("res://scenes/main/MainGame01Front.tscn") == OK)
	var deadline: int = Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline and (not is_instance_valid(g.main_game) or g.main_game.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME):
		await get_tree().process_frame
	_game = g.main_game
	assert(is_instance_valid(_game) and _game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME)
	var manager: ZombieManager = _game.zombie_manager
	var maker = manager.zombie_wave_manager.zombie_wave_create_manager
	# Establish the entire roster before any physical attack. Position reset uses the original crowd fixture convention.
	for i: int in 150:
		var zombie: Zombie000Base = maker.wave_create_zombie(ZOMBIES[i%6],i%5,-1,Callable(),false,AdventureZombieTierBinding.new(&"tier5"))
		assert(is_instance_valid(zombie))
		zombie.global_position.x = 800.0 + float((i*19)%160)
		_zombies.append(zombie)
		if i%6==5:
			await get_tree().process_frame
	await _frames(65)
	get_tree().paused = true
	for i: int in _zombies.size():
		var zombie: Zombie000Base = _zombies[i]
		zombie.global_position.x = 800.0 + float((i*19)%160)
		_start_hp += zombie.hp_component.get_all_hp()
		zombie.hp_component.received_attack.connect(_on_hit)
	assert(manager.curr_zombie_num == 150)
	# 9 columns x 5 rows. The final two columns are defensive walls; all others use native ranged attacks.
	for row: int in 5:
		for col: int in 9:
			var cell: PlantCell = _game.board.cell_at(Vector2i(row,col))
			assert(is_instance_valid(cell),"full lawn cell")
			var species: int = 4 if col >= 7 else TYPES[(row+col)%6]
			var plant: Plant000Base = cell.create_plant(species,false,false)
			assert(is_instance_valid(plant),"native plant "+str(Vector2i(row,col)))
			_plants.append(plant)
	assert(_plants.size()==45)
	_game.bullets.child_entered_tree.connect(_on_bullet)
	get_tree().paused = false
	# Include two actual fixed-duration windows of live attacks, record surviving actors rather than forcing them alive.
	var report: Dictionary = {"initial_plants":45,"initial_zombies":150,"initial_hp":_start_hp}
	for window: int in 2:
		var initial_step: int = Engine.get_physics_frames()
		var initial_hits: int = _hits
		var initial_bullets: int = _spawned
		var start: int = Time.get_ticks_usec()
		_metrics.begin()
		while Time.get_ticks_usec()-start < 5000000:
			await get_tree().process_frame
			_metrics.tick()
			_peak_bullets = maxi(_peak_bullets,_game.bullets.get_child_count())
		var result: Dictionary = _metrics.finish()
		result["physics_steps"] = Engine.get_physics_frames()-initial_step
		result["hits"] = _hits-initial_hits
		result["bullets_created"] = _spawned-initial_bullets
		result["alive_plants"] = _alive_plants()
		result["alive_zombies"] = manager.curr_zombie_num
		report["window_%d"%window] = result
	assert(_spawned > 30 and _hits > 30,"actual ranged combat")
	var hp_left: int = 0
	for zombie: Zombie000Base in _zombies:
		if is_instance_valid(zombie) and not zombie.is_death:
			hp_left += zombie.hp_component.get_all_hp()
	report["remaining_hp"] = hp_left
	report["peak_bullets"] = _peak_bullets
	report["total_hits"] = _hits
	report["total_bullets"] = _spawned
	_game.bullets.child_entered_tree.disconnect(_on_bullet)
	_zombies.clear()
	_plants.clear()
	var retired: Node = get_tree().current_scene
	get_tree().current_scene = null
	retired.queue_free()
	await _frames(60)
	assert(not is_instance_valid(retired))
	var args: PackedStringArray = OS.get_cmdline_user_args()
	assert(args.size()==1)
	var f: FileAccess = FileAccess.open(args[0],FileAccess.WRITE)
	assert(f!=null)
	f.store_string(JSON.stringify(report))
	f.close()
	print("R5_ATTACK_PASS hits=",_hits," bullets=",_spawned," peak=",_peak_bullets)
	get_tree().quit(0)

func _alive_plants() -> int:
	var count: int = 0
	for plant: Plant000Base in _plants:
		if is_instance_valid(plant) and not plant.is_death:
			count+=1
	return count

func _on_bullet(child: Node) -> void:
	if child is Bullet000Base:
		_spawned+=1

func _on_hit(_damage: int) -> void:
	_hits+=1
