## 第一行开放的原生证据；不重算伤害、不写动作时间、不直接调用重力结算。
extends RefCounted

## 复用已核对过的原生HP和眩晕状态读取。
const Snapshot = preload("res://tests/adventure/furnace_pair_snapshot.gd")
## 原动作的完整时长，避免验收另造缩短版时间轴。
const Timing = preload("res://scripts/character/zombie_boss/john/stellar_pose_driver.gd")
const Resolver=preload("res://scripts/character/zombie_boss/john/john_gravity_resolver.gd")
const Context=preload("res://scripts/character/zombie_boss/john/john_combat_context.gd")
## 当前正式战场，只在这次验收中持有。
var game: MainGameManager
## 有界报告，内容只有数值、文字和数组，不保留场景资源。
var report: Dictionary = {"passed": false, "scope": "native_first_row_allowed", "spawns": [], "lane_changes": [], "gravity": {}, "errors": []}
## 收到真实结束或失败信号后才允许入口结束。
var done: bool = false
## 真实约翰本体及其原表现控制器。
var _boss: ZB000Base
## 原生产演出，不可由本检查器采样或推进。
var _presentation: Node2D
## 生产重力对象，仅查询本次冻结格和阶段标志。
var _gravity: RefCounted
## 第一行原生4000HP植物，可被原结算真实杀死；访问前必须检查有效性。
var _plant: Plant000Base
## 请求的第一行同列，不从后来选择结果反推期望值。
var _expected: Vector2i
## 动作前冻结的行末横坐标。
var _home_x: float = 0.0
## 最后一个真实sampled时刻，finished前控制器会归零elapsed。
var _last_time: float = 0.0
## 原生开始与落砸cue计数，重复或漏发均失败。
var _starts: int = 0
## 单招只能有一次实际落砸。
var _impacts: int = 0
## 单次真实状态读取器，不持有额外缓存。
var _snapshot: Snapshot = Snapshot.new()

## [param condition]为实际观测；[param label]与[param evidence]有界落盘，失败不立即打断清理。
func require(condition: bool, label: String, evidence: Dictionary = {}) -> bool:
	if not condition: report.errors.append({"check": label, "evidence": evidence})
	return condition

## [param point]为第一行真实本地脚点；树外直接调用未改动的原生基类，证明公共入口仍接纳第一行。
func base_control(point: Vector2) -> void:
	var control: ZB000Base = ZB000Base.new() # 真实基类树外实例，不进入战斗、不运行缺少组件的_ready。
	control.place_boss_at_spawn(game.zombie_manager, point)
	report.base_control = {"lane": control.lane, "source_sha256": FileAccess.get_sha256("res://scripts/character/zombie_boss/z_b_000_base.gd"), "scope": "unchanged_shared_base_entry_only"}
	require(control.lane == 0, "other_boss_shared_base_still_allows_row0", report.base_control)
	control.free()

## [param actor]与[param kind]来自正式工厂；[param destination]是独立取得的第一行同列格。
func spawn(actor: ZB000Base, kind: CharacterRegistry.ZombieBossType, destination: PlantCell) -> void:
	var state: Dictionary = {"kind": int(kind), "requested_cell": [0, destination.row_col.y], "expected_cell": _address(destination.row_col), "lane": actor.lane,
		"feet": _point(actor.global_position), "expected_feet": _point(destination.get_spawn_global_position()), "distance": actor.global_position.distance_to(destination.get_spawn_global_position()),
		"hp": actor.hp_component.curr_hp, "max_hp": actor.hp_component.max_hp, "z_index": actor.z_index,
		"registered": game.zombie_manager.get_living_bosses().has(actor), "is_show": actor.is_show} # 不修改结果来迎合期望。
	report.spawns.append(state)
	require(actor.lane == 0 and float(state.distance) < .1 and actor.z_index == ZB000Base.BOSS_FIRST_ROW_Z, "first_row_spawn_" + str(kind), state)
	require(bool(state.registered) and not bool(state.is_show) and int(state.max_hp) == 300000, "native_boss_identity_" + str(kind), state)
	var default_point: Vector2 = game.zombie_manager.zombie_boss_root.to_global(actor.get_default_boss_spawn_position(game.zombie_manager, 0)) # 另核对原生默认第一行入口。
	require(default_point.distance_to(destination.get_spawn_global_position()) < .1, "default_row0_same_column_" + str(kind), {"actual": _point(default_point)})

## [param actor]与[param kind]为正式Boss；原生换行已完成，[param before]和[param home_x]冻结于请求0之前。
func lane_change(actor: ZB000Base, kind: CharacterRegistry.ZombieBossType, before: Vector2, home_x: float) -> void:
	var expected: Vector2 = Vector2(home_x, game.zombie_manager.all_zombie_rows[0].zombie_create_position.global_position.y) # 第一行原生高度。
	var state: Dictionary = {"kind": int(kind), "requested_lane": 0, "lane": actor.lane, "target_after": actor.boss_target_lane,
		"before": _point(before), "actual": _point(actor.global_position), "expected": _point(expected), "home_x_before": home_x, "home_x_after": actor.boss_home_x} # 原生结果。
	report.lane_changes.append(state)
	require(actor.lane == 0 and actor.boss_target_lane == -1 and actor.global_position.distance_to(expected) < .1 \
		and is_equal_approx(actor.boss_home_x, home_x) and not before.is_equal_approx(actor.global_position), "native_lane_target0_" + str(kind), state)

## 同一解析器供常规重力、二阶段三重重力及四次转阶段砸击使用。
func verify_target_pool(boss:ZB000Base,plant:Plant000Base)->void:
	var ctx:Context=Context.new()
	if not require(ctx.begin(boss),"target_pool_context"):return
	var used:Dictionary={};var plants:Dictionary={}
	var primary:PlantCell=Resolver.choose(ctx,used,plants)
	require(primary==plant.plant_cell,"shared_resolver_primary_row0")
	Resolver.reserve(primary,used,plants)
	var sequence:Array=[]
	for i:int in 3:
		var target:PlantCell=Resolver.choose(ctx,used,plants)
		if not require(is_instance_valid(target) and not used.has(target.get_instance_id()),"distinct_transition_target_"+str(i)):break
		sequence.append(_address(target.row_col));Resolver.reserve(target,used,plants)
	report.transition_targets=sequence
	var fallback:Array=[]
	for row:int in range(game.board.extent.x):
		var expected:PlantCell=game.board.cell_at(Vector2i(row,0))
		var exclude:Dictionary={}
		for cell:PlantCell in game.board.cells():
			if cell!=expected:exclude[cell.get_instance_id()]=true
		var actual:PlantCell=Resolver.choose(ctx,exclude,plants)
		require(actual==expected,"empty_fallback_row_"+str(row))
		if is_instance_valid(actual):fallback.append(_address(actual.row_col))
	report.fallback=fallback
	ctx.release()

## [param boss]必须为真实约翰；[param plant]是唯一第一行植物；[param expected]提前固定为第一行同列。
func observe_gravity(boss: ZB000Base, plant: Plant000Base, expected: Vector2i) -> bool:
	_boss = boss; _plant = plant; _expected = expected; _home_x = boss.boss_home_x
	_presentation = boss.get_node(^"Body/JohnPresentation") as Node2D
	_gravity = boss.get_node(^"JohnCombat").get("_gravity") as RefCounted
	var plants: Array[Plant000Base] = [] # 权威棋盘中的全部活体，确保随机选择没有其他候选。
	for cell: PlantCell in game.board.cells(): # 本验收不包含多格植物，仍按身份去重。
		for entry: Plant000Base in cell.living_plants(): # 当前格内的真实活体。
			if not plants.has(entry): plants.append(entry)
	if not require(plants.size() == 1 and plants[0] == plant and plant.plant_cell.row_col == Vector2i(0, expected.y), "only_first_row_wallnut_is_candidate"): return false
	if not require(game.board.cell_at(expected).living_plants().has(plant), "first_row_center_contains_target"): return false
	report.gravity.initial = _snapshot.character(plant)
	report.gravity.hp_events = []
	plant.hp_component.signal_hp_loss.connect(_hp_lost)
	plant.signal_character_death.connect(_plant_died)
	_presentation.connect(&"action_started", _started); _presentation.connect(&"action_cue", _cue)
	_presentation.connect(&"action_sampled", _sampled); _presentation.connect(&"action_finished", _finished)
	_presentation.connect(&"action_failed", _failed)
	return true

## [param action]来自原生产就绪信号，不以请求接纳冒充动作已开始。
func _started(action: StringName) -> void:
	_starts += 1; require(action == &"stomp" and _starts == 1, "one_native_stomp_start")

## [param action]与[param time]是原生采样后事件，只在跨过两个真实阈值时记录。
func _sampled(action: StringName, time: float) -> void:
	if action != &"stomp": return
	_last_time = time
	if time >= 8.8 and not report.gravity.has("teleport"):
		var state: Dictionary = _state(time) # 已完成根定位与视觉采样的同一帧。
		report.gravity.teleport = state
		require(bool(state.teleported) and state.cell == _address(_expected) and float(state.center_distance) < .1 and float(state.fx_distance) < .1, "gravity_8_8_first_row_same_cell", state)
		require(is_instance_valid(_plant) and not _plant.is_death and _plant.hp_component.curr_hp == 4000, "no_damage_before_native_impact", state)
	if time >= 13.35 and not report.gravity.has("return"):
		var state: Dictionary = _state(time) # 原收势瞬移后的实际世界位置。
		var expected: Vector2 = Vector2(_home_x, game.board.cell_at(Vector2i(0, 9)).get_spawn_global_position().y) # 保留第一行行末脚点。
		report.gravity["return"] = state
		require(bool(state.returned) and _boss.lane == 0 and _boss.global_position.distance_to(expected) < .1 and is_equal_approx(_boss.boss_home_x, _home_x), "gravity_13_35_returns_first_row_home", state)

## [param event]订阅晚于JohnCombat，因此读取原落砸结算后的HP与眩晕，不主动调用impact。
func _cue(event: StringName) -> void:
	if event != &"stomp_impact": return
	_impacts += 1
	var time: float = float(_presentation.get("elapsed")) # 结算信号实际秒数。
	var state: Dictionary = _state(time) # 同帧真实中心、空格与原植物状态。
	report.gravity.impact = state
	require(_impacts == 1 and time >= 9.7 - .001 and time <= 9.7 + maxf(.10, game.get_process_delta_time() + .002), "one_native_9_7_impact", state)
	require(state.cell == _address(_expected) and int(state.lane)==0 and bool(state.impacted) and float(state.center_distance)<.1 and float(state.fx_distance)<.1,"actual_first_row_center_impact",state)
	require(report.gravity.has("plant_death") or not is_instance_valid(_plant) or _plant.is_death,"first_row_center_is_crushed",state)

## 返回[param time]对应的同帧原生状态；已经死亡释放的植物明确记为失效。
func _state(time: float) -> Dictionary:
	var value: Variant = _gravity.get("_cell") # 先检查引用，再转换节点类型。
	var target: PlantCell = value as PlantCell if is_instance_valid(value) else null # 生产代码冻结的真实中心格。
	var expected: Vector2 = game.board.cell_at(_expected).get_spawn_global_position() # 期望不从生产目标反推。
	var effect: Node2D = _presentation.get("_fx") as Node2D # 原局部特效原点应与真实落地格一致。
	return {"elapsed": time, "frame": Engine.get_process_frames(), "lane": _boss.lane, "cell": _address(target.row_col) if target != null else [],
		"center_occupants": target.living_plants().size() if target != null else -1, "feet": _point(_boss.global_position), "expected_center": _point(expected),
		"center_distance": _boss.global_position.distance_to(expected), "fx_distance": effect.global_position.distance_to(expected) if effect != null else 1000000.0,
		"teleported": bool(_gravity.get("_teleported")), "impacted": bool(_gravity.get("_impacted")), "returned": bool(_gravity.get("_returned")),
		"plant": _snapshot.character(_plant) if is_instance_valid(_plant) else {"valid": false, "hp": null, "dead": true}}

## [param remaining]和[param _is_drop]来自同一原生HpComponent；只记录真实生命变更事件。
func _hp_lost(remaining: int, _is_drop: bool) -> void:
	report.gravity.hp_events.append({"elapsed": float(_presentation.get("elapsed")), "remaining": remaining})

## 第一行中心植物按原生即死规则死亡；即使节点释放仍保留事件。
func _plant_died() -> void:
	report.gravity.plant_death = {"elapsed": float(_presentation.get("elapsed"))}

## [param action]必须真实完成原14.4秒；控制器应已回idle，不能以stop冒充完成。
func _finished(action: StringName) -> void:
	report.gravity.finished = {"action": String(action), "last_sample": _last_time, "expected_duration": Timing.duration(&"stomp"), "state": String(_presentation.get("action"))}
	require(action == &"stomp" and StringName(_presentation.get("action")) == &"idle" and _last_time >= Timing.duration(&"stomp"), "complete_original_stomp_duration", report.gravity.finished)
	done = true

## 原生准备失败[param action]保留为失败，不伪造任何采样或完成。
func _failed(action: StringName) -> void:
	require(false, "native_action_failed", {"action": String(action)}); done = true

## [param reason]由入口给出；完整覆盖、原生结束与所有实测通过缺一不可。
func finish(reason: String) -> void:
	report.reason = reason
	require(report.spawns.size() == 2 and report.lane_changes.size() == 2, "both_boss_entry_coverage")
	require(_starts == 1 and _impacts == 1 and report.gravity.has_all(["teleport", "impact", "return", "finished"]), "gravity_all_natural_moments_present")
	report.passed = reason == "complete" and done and report.errors.is_empty()

## 将[param value]显式转换为JSON数字，不依赖Vector字符串格式。
func _point(value: Vector2) -> Array[float]:
	return [value.x, value.y]

## 将[param value]的逻辑地址转换为明确的行列数组。
func _address(value: Vector2i) -> Array[int]:
	return [value.x, value.y]

## 解除自身监听再清引用；被观察者的真实退出仍由入口和Stage负责。
func release() -> void:
	if is_instance_valid(_plant):
		if _plant.hp_component.signal_hp_loss.is_connected(_hp_lost): _plant.hp_component.signal_hp_loss.disconnect(_hp_lost)
		if _plant.signal_character_death.is_connected(_plant_died): _plant.signal_character_death.disconnect(_plant_died)
	if is_instance_valid(_presentation):
		var links: Dictionary = {&"action_started": _started, &"action_cue": _cue, &"action_sampled": _sampled, &"action_finished": _finished, &"action_failed": _failed} # 只断开本验收建立的五条连接。
		for event: StringName in links: # 本验收建立的信号名。
			if _presentation.is_connected(event, links[event]): _presentation.disconnect(event, links[event])
	_boss = null; _presentation = null; _gravity = null; _plant = null; game = null
