## 玩家截图阵形的真实战场负载。保留原生检测、出手、生产、受击与动画，只有敌人位置和血量固定。
extends "res://tests/adventure/test_threepeater_promotions.gd"

## 所有分位数复用同一套单调墙钟和引擎资源计数。
const Metrics := preload("res://tools/performance/metrics.gd")
## 六株三线中第一行两株，其余每行一株。每株的发射时刻由正常攻击组件决定。
const SOURCE_CELLS: Array[Vector2i] = [Vector2i(0,0), Vector2i(0,1), Vector2i(1,0), Vector2i(2,0), Vector2i(3,0), Vector2i(4,0)]
## 计时窗口内由物理引擎实际推进的步数。
const STEPS: int = 720
## 当场的实体伤害靶，用于核对原生攻击是否真的运转。
var _targets: Array[Zombie000Base] = []
## 正式采样窗口里实际过火的已发布弹数。
var _fire_births: int = 0
## 呈现帧记录与物理计时窗口独立，允许自由帧率与补步。
var _metrics := Metrics.new()
## 连续窗口内允许采样。
var _sampling: bool = false

func _process(_delta: float) -> void:
	if _sampling:
		_metrics.tick()

## 打开截图所对应的安息平原棋盘，关闭自然刷新以便不同运行使用同一组目标。
func _open_plain() -> bool:
	var level: ResourceLevelData = load("res://resources/level_date_resource/mode_adventure/adventure_01_day.tres").duplicate(true) # 使用本进程的独立配置。
	level.look_show_zombie = false
	level.can_choosed_card = false
	level.monster_mode = ConstLevelData.E_MonsterMode.Null
	level.is_day_sun = false
	level.start_sun = 7290
	level.prechosen_cards = [ResourceCardReference.create(ResourceCardReference.CardType.Plant, PLANT)]
	level.board_definition = load("res://resources/adventure/stages/boards/wonderland_resting_plain.tres")
	level.terrain_rows.clear()
	Global.game_para = level
	if get_tree().change_scene_to_file("res://scenes/adventure/resting_plain_battle.tscn") != OK:
		return false
	for step: int in range(360): # 只在战斗系统和棋盘可用后布阵。
		await get_tree().physics_frame
		_game = Global.main_game
		if is_instance_valid(_game) and _game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME:
			return true
	return false

## [param kind] 和 [param rank] 对应画面上的植物与星数；[param torch] 启用用于压力对照的感电/引爆。
func _profile_for(kind: int, rank: int, torch: bool = false) -> PlantSpawnProfile:
	var card := PlantCardInstance.new() # 通过正式种植档案应用星级及转职。
	card.uid = "PC%06d" % kind
	card.plant_type = kind
	card.stars = rank
	if torch:
		card.promotion_1 = "promotion_torchwood_electrocute"
		card.promotion_2 = "promotion_torchwood_detonate"
	return PlantSpawnProfile.create(card.to_dict(), AdventureResearchBattleEffects.new())

## [param cell] 为零起始行列。使用与关卡预置相同的原生种植事务。
func _place(cell: Vector2i, kind: int, profile: PlantSpawnProfile) -> Plant000Base:
	return _game.board.cell_at(cell).create_plant(kind, false, false, false, false, profile, PlantCell.PlacementOrigin.LevelSetup)

## [param child] 为测量窗口真实入树的节点，只记录过火出生数，避免逐帧枚举整棵场景树。
func _count_fire(child: Node) -> void:
	if child is Bullet000NormBase and child.bullet_type == BulletRegistry.BulletType.Bullet006PeaFire:
		_fire_births += 1

func _run() -> void:
	if not OS.get_user_data_dir().contains("flood-native-test"):
		push_error("Independent flood-native-test profile required")
		get_tree().quit(2)
		return
	if not Global.start_profile_services():
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	var user := "flood-field-%s" % Time.get_ticks_usec() # 独立的档案名称。
	if not Global.user_manager.add_user(user).is_empty() or not Global.user_manager.set_current_user(user) or not Global.reload_session_for_current_user():
		get_tree().quit(2)
		return
	seed(121207)
	if not await _open_plain():
		get_tree().quit(2)
		return
	var idle: bool = OS.get_cmdline_user_args().has("--field-idle") # 仅用于测出同阵容静置开销。
	var source := _advanced_card(FLOOD, ASSAULT, SIEGE, FINISHER) # 截图无法确定转职及叠层，采用已知高负载组合。
	var profile := PlantSpawnProfile.create(source.to_dict(), AdventureResearchBattleEffects.new()) # 六株共享只读模板。
	for cell: Vector2i in SOURCE_CELLS: # 允许原生攻击组件正常搜索与换靶。
		var plant := _place(cell, PLANT, profile) as Plant019ThreePeater # 同一 UID 叠层，沿用真实的上限。
		if not _check(plant != null, "threepeater"):
			get_tree().quit(1)
			return
		if idle:
			plant.attack_component.detect_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
		while plant.can_reinforce(source.uid):
			if not plant.reinforce(source.uid):
				get_tree().quit(1)
				return
	var sunflower := _profile_for(2, 5) # 五行，每行五株。
	var torch := _profile_for(23, 3, true) # 第三列。
	var nut := _profile_for(24, 3) # 第九列。
	for row: int in range(5): # 10 个独立目标，允许原生物理与伤害。
		_check(_place(Vector2i(row, 2), 23, torch) != null, "torchwood")
		_check(_place(Vector2i(row, 8), 24, nut) != null, "tall nut")
		for column: int in range(3,8):
			_check(_place(Vector2i(row, column), 2, sunflower) != null, "sunflower")
		for index: int in range(2):
			var victim := _zombie(row, 8, 70.0 + 24.0 * index) # 高血量使十二秒内维持相同目标数。
			if not is_instance_valid(victim):
				get_tree().quit(1)
				return
			victim.hp_component.set_spawn_max_health(1000000)
			_targets.append(victim)
	var initial: int = 0 # 暖机结束后才记录计时窗口的真实损血。
	Engine.max_fps = 0
	if OS.get_cmdline_user_args().has("--fast"):
		_game._toggle_battle_speed()
	await _wait(120)
	for victim: Zombie000Base in _targets:
		initial += victim.hp_component.get_all_hp()
	_game.bullets.child_entered_tree.connect(_count_fire)
	_metrics.begin()
	_sampling = true
	await _wait(STEPS)
	_sampling = false
	var damage: int = initial # 所有目标按实际 HP 合计。
	for victim: Zombie000Base in _targets:
		damage -= victim.hp_component.get_all_hp()
	var result: Dictionary = _metrics.finish() # 排序在测量窗口外进行。
	result["damage"] = damage
	result["fire_births"] = _fire_births
	result["steps"] = STEPS
	result["field_idle"] = idle
	if idle:
		_check(_fire_births == 0, "idle reference")
	else:
		_check(_fire_births > 0 and damage > 0, "natural firing and real damage")
	result["failures"] = _failures
	print("PROJECTILE_FIELD_RESULT ", JSON.stringify(result))
	_game._reset_battle_speed()
	_game.queue_free()
	await _wait(6)
	get_tree().quit(0 if _failures == 0 else 1)
