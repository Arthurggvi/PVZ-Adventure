## 用正式出战角色和原生雪坡验证弹体消费者。夹具独立观察场景树，不通过生产查询建立预期。
extends Node

const Corruption = preload("res://scripts/adventure/skills/lilizi_corruption_runtime.gd")
const Skill = preload("res://scripts/adventure/skills/lilizi_undefined_effect.gd")
const Actions = preload("res://scripts/adventure/skills/lilizi_easter_actions.gd")
const Transfer = preload("res://scripts/bullet/torchwood_projectile_transfer.gd")
const Mountain = preload("res://scripts/adventure/snow_mountain_board.gd")
const Collapse = preload("res://scripts/adventure/snow_mountain_collapse.gd")
const Attr = Bullet000NormBase.E_InitParasAttr
var _game: MainGameManager # 只使用本次实际启动的战场。
var _errors: int = 0
var _checks: int = 0
var _retired_events: int = 0 # 沉降清理不得触发命中、击杀或主动飞出。

func _ready() -> void:
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func check(value: bool, label: String) -> bool:
	_checks += 1
	if not value:
		_errors += 1
		push_error(label)
	return value

func _run() -> void:
	if not check(OS.get_user_data_dir().contains("projectile-consumers"), "isolated profile"):
		get_tree().quit(2)
		return
	if OS.get_cmdline_user_args().has("--snow"):
		await _snow()
	elif OS.get_cmdline_user_args().has("--airship"):
		await _airship()
	else:
		await _lilizi()
	if is_instance_valid(_game):
		_game.process_mode = Node.PROCESS_MODE_DISABLED
		get_tree().current_scene = null
		_game.queue_free()
	for frame: int in range(12):
		await get_tree().process_frame
	print("PROJECTILE_CONSUMERS_RESULT checks=", _checks, " failures=", _errors)
	get_tree().quit(int(_errors != 0))

## 从棋盘真实格心发布 [param kind] 的弹体，只在此夹具停止自主运动，令测量仅来自模式本身。
func _shot(kind: int, lane: int, fixed_lane: bool = true) -> Bullet000NormBase:
	var cell: PlantCell = _game.board.cell_at(Vector2i(lane, 3)) # 在格心采集实际坡面与容器坐标。
	var point: Vector2 = cell.get_global_rect().get_center()
	var obj: Bullet000NormBase = Global.bullet_registry.get_bullet_scenes(kind as BulletRegistry.BulletType).instantiate()
	var args: Dictionary[Bullet000NormBase.E_InitParasAttr, Variant] = {
		Attr.BulletLane: lane, Attr.IsActivateLane: fixed_lane, Attr.Position: _game.bullets.to_local(point),
		Attr.Direction: Vector2.RIGHT, Attr.EnemyGloPos: point + Vector2(280, 0),
	}
	obj.init_bullet(args)
	ProjectileRuntime.attach(_game.bullets, obj)
	obj.set_physics_process(false)
	return obj

func _wait_battle() -> bool:
	for frame: int in range(1200): # 首帧装配、镜头及发卡走原生入口。
		await get_tree().process_frame
		_game = Global.main_game
		if is_instance_valid(_game) and _game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME:
			return true
	return check(false, "battle reached combat")

## 独立用户装备狸狸子并通过正式主线入场、选卡以取得有权施放本技能的阶段快照。
func _open_lilizi() -> bool:
	if not check(Global.start_profile_services(), "start isolated services"):
		return false
	Global.save_service.stop_autosave()
	var username := "lilizi-projectiles-%s" % Time.get_ticks_usec()
	if not check(Global.user_manager.add_user(username).is_empty() and Global.user_manager.set_current_user(username) and Global.reload_session_for_current_user(), "owned user"):
		return false
	if not check(AdventureSession.prepare_adventure() and AdventureSession.complete_intro(), "campaign entry"):
		return false
	var state := Global.global_game_state.adventure_state
	state.tutorial_steps["character_skill_desktop"] = true
	state.tutorial_steps["character_skill_mobile"] = true
	var gear := PlayerEquipmentService.new(state.equipment)
	if not check(gear.redeem_lilizi("20261201", Global.save_service.save_now) == "granted", "redeem hidden character in isolated profile"):
		return false
	var uid: String = state.equipment.owned.find_key("lilizi") # 正式领取后按真实实例引用装备。
	if not check(not uid.is_empty() and gear.equip(uid), "equip real Lilizi"):
		return false
	var deck: Array[String] = []
	for card: Dictionary in Global.adventure_inventory.list_cards():
		deck.append(str(card.uid))
	if not check(Global.adventure_inventory.set_deck(deck) and AdventureSession.enter_stage(1), "enter real adventure"):
		return false
	for frame: int in range(1200):
		await get_tree().process_frame
		_game = Global.main_game
		if is_instance_valid(_game) and _game.main_game_progress == MainGameManager.E_MainGameProgress.CHOOSE_CARD and _game.card_manager.is_norm_appeared:
			var chooser := _game.card_manager.card_slot_norm
			for card_uid: String in state.selected_card_uids:
				var button := chooser.card_slot_candidate.get_adventure_candidate(card_uid)
				if not check(button != null, "real deck slot"):
					return false
				button.card._on_button_pressed()
			chooser._on_texture_button_pressed()
			return await _wait_battle()
	return check(false, "campaign chooser")

## 验证原有发射被扫描一次、过火后归属仍一致、倒转排除反射和退场项，最后撤回监听。
func _lilizi() -> void:
	if not await _open_lilizi():
		return
	_game.zombie_manager.zombie_wave_manager.suspend_advancement(&"projectile_observer")
	var ctx := CharacterSkillContext.new(_game, &"lilizi_undefined", false)
	var power := Skill.new() # 与技能接触时实际提交的效果相同。
	var original := _shot(2, 1) # 冰豆先解冻再过火，验证连续两次形态接管。
	if not check(power.can_execute(ctx) and power.execute(ctx), "Lilizi committed original skill"):
		return
	var host := _game.get_node("LiliziCorruption") as Corruption
	host.set_process(false) # 测试主动走真实半秒扫描时钟，不让其他帧的随机配方影响观察。
	var listener := Callable(host, "_on_impact")
	var key := ProjectileRuntime.track(_game.bullets, original)
	var before := original.attack_value
	check(original.has_meta(&"lilizi_infected") and host._projectiles.has(key) and original.impact_resolved.is_connected(listener), "existing native pea scanned and subscribed")
	host._process(0.5)
	check(original.attack_value == before, "second scan preserves existing damage")
	var initial_tint := original.modulate
	Transfer.replace(original, 2)
	await get_tree().process_frame
	var thawed := key.current() as BulletLinear000Base
	if not check(thawed != null and thawed.bullet_type == BulletRegistry.BulletType.Bullet001Pea and thawed.modulate == initial_tint and initial_tint != Color.WHITE, "first transform retains actual corruption tint"):
		return
	Transfer.replace(thawed, 3)
	await get_tree().process_frame
	var promoted := key.current() as Bullet006PeaFire # 原生工厂的真实火豆。
	if not check(is_instance_valid(promoted) and promoted.get_parent() == _game.bullets, "torch publishes same shot identity"):
		return
	promoted.set_physics_process(false)
	host._process(0.5)
	host._process(0.5)
	var listener_count := 0
	for link: Dictionary in promoted.impact_resolved.get_connections():
		if link.callable == listener:
			listener_count += 1
	var after_fire := roundi(before * (1.0 + Bullet000Base.TorchRules.BASE_DAMAGE_BONUS)) # 冰豆先恢复普通形态，只有第二次过火获得一次基础加成。
	check(promoted.attack_value == after_fire and promoted.modulate == initial_tint and listener_count == 1 and host._projectiles.has(key), "one mutation and one observer across torch")
	var reflected := _shot(1, 1)
	reflected.umbrella_reflected = true
	var queued := _shot(1, 1)
	queued.queue_free()
	var expected := 0
	for node in _game.bullets.get_children(): # 独立实树预期，含其它系统已发出的弹。
		if node is BulletLinear000Base and node.flight_binding == null and not node.umbrella_reflected and not node.is_queued_for_deletion():
			expected += 1
	var heading := promoted.direction
	var actions := Actions.new(ctx, RandomNumberGenerator.new())
	check(actions.console_command(4) == "projectiles.reverse() -> %d;" % expected and promoted.direction == -heading and reflected.direction == Vector2.RIGHT and queued.direction == Vector2.RIGHT, "reverse only eligible live shots")
	var hit_source := _shot(1, 1)
	host._process(0.5)
	var hit_key := ProjectileRuntime.track(_game.bullets, hit_source)
	Transfer.replace(hit_source, 4)
	await get_tree().process_frame
	var hit := hit_key.current() as Bullet006PeaFire # 用独立的真实火豆命中，保留上面那颗检查解绑。
	var point := _game.board.cell_at(Vector2i(1, 5)).get_spawn_global_position()
	var enemy := _game.zombie_manager.create_skill_zombie(CharacterRegistry.ZombieType.Z001Norm, 1, point.x, &"tier5")
	if not check(is_instance_valid(hit) and is_instance_valid(enemy), "materialize real hit and target"):
		return
	hit.set_physics_process(false)
	enemy.hp_component.max_hp = 10000
	enemy.hp_component.curr_hp = 10000
	check(not host._mutations.has(enemy.get_instance_id()), "late target has no prior infection")
	hit.attack_once(enemy)
	await get_tree().process_frame
	check(enemy.hp_component.curr_hp < 10000 and host._mutations.has(enemy.get_instance_id()), "actual promoted hit infects its new living target")
	var second := _shot(1, 1)
	host._process(0.5)
	var pending_key := ProjectileRuntime.track(_game.bullets, second)
	Transfer.replace(second, 3)
	var pending := pending_key.current() as Bullet006PeaFire
	check(pending != null and not pending.is_inside_tree() and pending.impact_resolved.is_connected(listener), "pending form owns listener")
	host.shutdown()
	check(not promoted.impact_resolved.is_connected(listener) and not pending.impact_resolved.is_connected(listener) and host._projectiles.is_empty(), "teardown releases live and pending forms")
	await get_tree().process_frame
	check(is_instance_valid(pending) and not pending.impact_resolved.is_connected(listener), "later publish cannot restore retired observer")
	var infusion := preload("res://scripts/adventure/research/torchwood_infusion.gd").new()
	infusion.shot = ctx.state_source() # 洛基使用有效战局快照，固定抽到原生加农炮协议。
	pending.torchwood_infusion = infusion
	var loki := preload("res://scripts/adventure/research/torchwood_loki_payload.gd")
	check(loki.morph(pending, BulletRegistry.BulletType.Bullet016CobCannon), "Loki selects nonstandard cannon")
	await get_tree().process_frame
	var cannon := pending_key.current() as Bullet016CobCannon
	check(cannon != null and cannon.modulate == Color.WHITE, "nonstandard cannon keeps native color")

func _snow() -> void:
	var level: ResourceLevelData = load("res://resources/level_date_resource/mode_adventure/adventure_01_day.tres").duplicate(true)
	level.board_definition = load("res://resources/adventure/stages/boards/wonderland_snow_mountains.tres").duplicate(true)
	level.terrain_rows.clear()
	level.can_choosed_card = false
	level.look_show_zombie = false
	level.monster_mode = ConstLevelData.E_MonsterMode.Null
	level.is_day_sun = false
	Global.game_para = level
	var stage: MainGameManager = preload("res://scenes/adventure/snow_mountains_battle.tscn").instantiate()
	if DisplayServer.get_name() == "headless":
		var snow: SnowEnvironmentController = stage.get_node("SnowEnvironment")
		snow.profile = snow.profile.duplicate() as SnowVisualProfile
		snow.profile.actor_frost_shader = null # 无图形设备时只跳过角色着色器，地形、天气和三次沉降仍走正式场景。
	if not check(get_tree().change_scene_to_node(stage) == OK, "launch snow mountain") or not await _wait_battle():
		return
	var collapse := _game.get_node("TerrainCollapse") as Collapse
	var straight := _shot(1, 0)
	var lob := _shot(9, 1) as Bullet000ParabolaBase
	var lost := _shot(1, 5)
	var lost_lob := _shot(9, 5, false)
	var free_lane := _shot(1, 5, false)
	var art := Node2D.new() # 实景效果与真实弹体处于同一层。
	_game.bullets.add_child(art)
	var world := straight.global_position
	var start := straight.start_world_position
	var local := straight.start_pos
	var bend := lob.movement_component.start_control_point
	var landing := lob.target_enemy_glo_pos_init
	var loose := free_lane.global_position
	for shot in [lost, lost_lob]:
		shot.impact_resolved.connect(func(_enemy, _point): _retired_events += 1)
		shot.projectile_exited.connect(func(_why, _point): _retired_events += 1)
		shot.combat_hit_resolved.connect(func(_receipt, _point, _contact): _retired_events += 1)
	var sunk: Array[int] = []
	collapse.row_sunk.connect(func(remaining: int): sunk.append(remaining))
	if not check(collapse.begin(null), "real snow collapse admitted"):
		return
	for frame: int in range(1000):
		await get_tree().process_frame
		if not collapse._playing:
			break
	var down := Vector2(0, Mountain.descent(3))
	check(sunk == [5, 4, 3] and _game.board.lanes.size() == 3, "three native board retirements")
	check(straight.global_position.is_equal_approx(world + down) and straight.start_world_position.is_equal_approx(start + down) and straight.start_pos.is_equal_approx(local + down), "surviving column and range origin follow snow")
	check(lob.target_enemy_glo_pos_init.is_equal_approx(landing + down) and lob.movement_component.start_control_point.is_equal_approx(bend + down), "lob landing and control point follow same column")
	check(not is_instance_valid(lost) and not is_instance_valid(lost_lob) and _retired_events == 0, "falling lane silently retires real linear and lob")
	check(free_lane.global_position == loose and art.position == Vector2.ZERO, "lane-independent flight and visual left in world")

## 启动正式飞艇的甲板、飞行导演和日照订阅；在入树、ready 后分别观察弹身乘色。
func _airship() -> void:
	var definition: StageDefinition = AdventureStageRegistry.resolve(AdventureStageRegistry.GARDEN_AIRSHIP)
	var phase := AdventureStageCatalog.find_phase(definition, StagePhaseDefinition.Kind.NORMAL)
	var level := AdventureBattleEnvironmentAdapter.build(definition, phase)
	level.can_choosed_card = false
	level.look_show_zombie = false
	level.monster_mode = ConstLevelData.E_MonsterMode.Null
	level.is_day_sun = false
	Global.game_para = level
	if not check(get_tree().change_scene_to_file("res://scenes/adventure/garden_airship_battle.tscn") == OK, "launch airship") or not await _wait_battle():
		return
	var director: Node = _game.get_node("FlightEnvironment") # 当前飞行导演的实际配置。
	var daylight: Color = director.get(&"daylight_color")
	check(not daylight.is_equal_approx(Color.WHITE), "stage supplies visible daylight")
	var entered: Array[bool] = []
	var bullet: Bullet000NormBase = Global.bullet_registry.get_bullet_scenes(BulletRegistry.BulletType.Bullet001Pea).instantiate()
	var form := bullet.get_node("Body") as Node2D
	form.modulate = Color(1, 1, 1, 0.42)
	bullet.init_bullet({Attr.BulletLane: 0, Attr.Position: Vector2(300, 240), Attr.Direction: Vector2.RIGHT})
	_game.bullets.child_entered_tree.connect(func(item: Node) -> void:
		if item == bullet:
			entered.append(not item.is_node_ready() and form.modulate.is_equal_approx(Color(1, 1, 1, 0.42)))
	, CONNECT_ONE_SHOT)
	ProjectileRuntime.attach(_game.bullets, bullet)
	check(entered == [true] and bullet.is_node_ready(), "native arrival observer runs before ready")
	check(form.modulate.is_equal_approx(Color(daylight.r, daylight.g, daylight.b, 0.42)), "airship applies RGB after ready and preserves alpha")
	var tinted: Bullet000NormBase = Global.bullet_registry.get_bullet_scenes(BulletRegistry.BulletType.Bullet001Pea).instantiate()
	var special := Color(0.6, 1.0, 0.75, 0.47)
	(tinted.get_node("Body") as Node2D).modulate = special
	tinted.init_bullet({Attr.BulletLane: 0, Attr.Position: Vector2(300, 240), Attr.Direction: Vector2.RIGHT})
	ProjectileRuntime.attach(_game.bullets, tinted)
	check(tinted.body.modulate == special, "already tinted projectile retains its RGB and alpha")
