## 安息平原真实火豆、双形状靶和同帧换位的回归。按物理步记录实际伤害与原生通知顺序。
extends "res://tests/adventure/test_threepeater_promotions.gd"

## 来源为同一 Godot 4.7.2 原生双 Area 物理路径的独立重复运行。
const NATIVE_TRACE: String = "cfcb9f6b04849702326123acb70cc52e0ff8dccaa7207bd0c09f18f43d0eab77"
## 每步共同的参考时钟，不使用运行速度或实例 ID。
var _step: int = -1
## 当场的逐条事件序列。数组成员只含整数，方便找出第一处分歧。
var _events: Array = []
## 所有原生弹在进入场景树的顺序编号，火炬换形也登记新序号。
var _serial: int = 0

## 启用隔离档案后创建正式草坪，整个采集期间使用正常物理回调。
func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("projectile-contact-audit"), "isolated user directory"):
		get_tree().quit(2)
		return
	if not Global.start_profile_services():
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	var user: String = "contact-" + str(Time.get_ticks_usec()) # 每次运行从空档案开始。
	if not _check(Global.user_manager.add_user(user).is_empty() and Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user(), "initialize profile"):
		get_tree().quit(2)
		return
	seed(121207)
	if not await _open_plain():
		get_tree().quit(2)
		return
	var record: PlantCardInstance = _advanced_card(FLOOD, ASSAULT, SIEGE, FINISHER) # 正式四转满叠三线。
	var profile: PlantSpawnProfile = PlantSpawnProfile.create(record.to_dict(), AdventureResearchBattleEffects.new()) # 同一来源配置。
	var plants: Array[Plant019ThreePeater] = [] # 六株原生发射器，按种植顺序一起发射。
	var victims: Array[Zombie000Base] = [] # 五路各六靶，多个受击形状属于同一角色。
	var origins := PackedVector2Array() # 每次移动均从原始世界坐标计算。
	for i: int in range(6): # 复刻密集火力负载的五路六株。
		var row: int = [0, 1, 2, 3, 4, 0][i] # 最后一株在第一行第二格。
		var cell: PlantCell = _game.board.cell_at(Vector2i(row, int(i == 5))) # 使用真实战场格。
		var plant := cell.create_plant(PLANT, false, false, false, false, profile) as Plant019ThreePeater # 实际卡面属性与出射组件。
		if not _check(plant != null, "create threepeater"):
			get_tree().quit(2)
			return
		for stack: int in range(12 - plant.shots_per_ray()): # 从实际初始层数补到每路十二发。
			_check(plant.reinforce(record.uid), "reinforce " + str(stack))
		plant.attack_component.detect_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
		plants.append(plant)
	for row: int in range(5): # 各行放置感电和引爆火炬。
		var torch := PlantCardInstance.new() # 正式火炬转职卡片。
		torch.uid = "PC000023"
		torch.plant_type = 23
		torch.stars = 5
		torch.promotion_1 = "promotion_torchwood_electrocute"
		torch.promotion_2 = "promotion_torchwood_detonate"
		var fire_profile := PlantSpawnProfile.create(torch.to_dict(), AdventureResearchBattleEffects.new()) # 规则按真实入场路径安装。
		_check(_game.board.cell_at(Vector2i(row, 2)).create_plant(23, false, false, false, false, fire_profile) != null, "create torch")
		for j: int in range(6): # 同行密集重叠，实际结算顺序会影响后续状态。
			var enemy := _zombie(row, 8, j * 8.0) # 保留正式伤害/防具/控制回调。
			enemy.hp_component.set_spawn_max_health(1000000)
			var hurt := enemy.hurt_box_component.hurt_box_real # 同一 Area 有两个形状，重叠不能被计作两击。
			hurt.add_child(hurt.get_child(0).duplicate())
			enemy.hp_component.received_attack.connect(_received.bind(victims.size()))
			origins.append(enemy.global_position)
			victims.append(enemy)
	await _wait(8)
	_game.bullets.child_entered_tree.connect(_projectile_entered)
	for i: int in range(360): # 四次齐射。瞬时换位构造同一物理通知批次包含进入和离开的情况。
		_step = i
		if i % 7 == 0:
			for j: int in range(victims.size()): # 按创建序号在两处受击位置之间交错切换。
				var shift: float = -230.0 if (i / 7 + j) % 2 == 1 else 0.0 # 原生监视表可能仍含上一步的接触。
				victims[j].global_position = origins[j] + Vector2(shift, 0.0)
		if i % 90 == 0:
			for plant: Plant019ThreePeater in plants: # 走正式发射和真实火炬转换。
				plant.attack_component._shoot_bullet()
		await get_tree().physics_frame
	var encoded: String = JSON.stringify(_events) # 保留完整顺序而非只比较最终血量。
	var digest: String = encoded.sha256_text() # 与原生双传感器在本引擎的参考序列比较。
	var trace := FileAccess.open("user://fire_contact_events.json", FileAccess.WRITE) # 失败后可逐事件检查。
	if trace != null:
		trace.store_string(encoded)
		trace.close()
	print("CONTACT_ORACLE events=", _events.size(), " sha256=", digest)
	_check(digest == NATIVE_TRACE, "native contact order")
	_game.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	print("FIRE_CONTACT_ORDER failures=", _failures)
	get_tree().quit(int(_failures > 0))

## [param node] 是场景引擎发布的原生子节点。允许火豆贯穿四次以观察同一 Area 的重复形状。
func _projectile_entered(node: Node) -> void:
	if not node is Bullet000NormBase:
		return
	var serial: int = _serial # 只写归一化的局内发射顺序，复测不比较引擎对象 ID。
	_serial += 1
	if node is Bullet006PeaFire:
		node.max_attack_num = 4
		node.unique_target_hits = false
		node.hit_scope = CombatHitScope.new()
		node.impact_resolved.connect(func(_target: Character000Base, _point: Vector2) -> void:
			_events.append([_step, 1, serial]))

## [param damage] 是向 [param victim] 实际发布的原生伤害。
func _received(damage: int, victim: int) -> void:
	_events.append([_step, 0, victim, damage])

## 进入与玩家过火负载一致的正式安息平原，用物理步有界等待卡栏就绪。
func _open_plain() -> bool:
	var level: ResourceLevelData = load("res://resources/level_date_resource/mode_adventure/adventure_01_day.tres").duplicate(true) # 只隔离自然出怪与天降阳光。
	level.look_show_zombie = false
	level.can_choosed_card = false
	level.monster_mode = ConstLevelData.E_MonsterMode.Null
	level.is_day_sun = false
	level.start_sun = 99999
	level.prechosen_cards = [ResourceCardReference.create(ResourceCardReference.CardType.Plant, PLANT)]
	level.board_definition = load("res://resources/adventure/stages/boards/wonderland_resting_plain.tres")
	level.terrain_rows.clear()
	Global.game_para = level
	if get_tree().change_scene_to_file("res://scenes/adventure/resting_plain_battle.tscn") != OK:
		return false
	for frame: int in range(360): # 最迟六秒游戏时间内完成战场开局。
		await get_tree().physics_frame
		_game = Global.main_game
		if is_instance_valid(_game) and _game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME:
			var slots: CardSlotBattle = _game.card_manager.card_slot_battle # 开战并装配正式卡栏后才接受样本。
			if slots != null and not slots.curr_cards.is_empty() and slots.curr_cards[0].card_context == Card.CardContext.Battle:
				return true
	return _check(false, "battle ready")
