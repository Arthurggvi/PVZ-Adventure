## 双Boss验收的只读战场快照；生命、灼烧、眩晕和移速均取自原生实例，不改任何结算。
extends RefCounted

## 本次已经走正式入口的战场，结束后由入口解除引用。
var game: MainGameManager

## [param detailed] 决定是否保存逐个演员；周期样本只记计数，关键事件才展开完整证据。
func capture(detailed: bool = false) -> Dictionary:
	if not is_instance_valid(game) or not is_instance_valid(game.zombie_manager): return {"scene_alive": false}
	var result: Dictionary = {"scene_alive": true, "scene_id": game.get_instance_id(), "scene": game.scene_file_path, "progress": game.main_game_progress,
		"running": game.zombie_manager.is_game_running(), "sun": game.card_manager.card_slot_battle.sun_value,
		"plants": 0, "zombies": 0, "burning_plants": 0, "stunned_plants": 0, "burning_zombies": 0, "haste_zombies": 0,
		"plant_hp_total": 0, "zombie_hp_total": 0, "bosses": [], "plant_states": [], "zombie_states": []} # 全部为值，不把场景资源写入JSON。
	var seen: Dictionary[int, bool] = {} # 多格与伴生占位按原生身份去重。
	for cell: PlantCell in game.board.cells(): # 只遍历权威棋盘，不全树搜索。
		for plant: Plant000Base in cell.living_plants(): # 正常种植各层均可真实受击。
			if not is_instance_valid(plant) or seen.has(plant.get_instance_id()): continue
			seen[plant.get_instance_id()] = true
			var state: Dictionary = character(plant) # 同一原实例的血量与原生状态。
			result.plants += 1; result.plant_hp_total += int(state.hp)
			result.burning_plants += int(state.burn); result.stunned_plants += int(state.stun)
			if detailed: result.plant_states.append(state)
	for zombie: Zombie000Base in game.zombie_manager.all_zombies_1d: # 援军也必须已经登记到同一原生列表。
		if not is_instance_valid(zombie) or zombie.is_death or zombie.is_queued_for_deletion(): continue
		var state: Dictionary = character(zombie) # 原生最终移动速度并不等同于当前是否正在行走。
		result.zombies += 1; result.zombie_hp_total += int(state.hp)
		result.burning_zombies += int(state.burn); result.haste_zombies += int(state.haste)
		if detailed: result.zombie_states.append(state)
	for actor: ZB000Base in game.zombie_manager.get_living_bosses(): # 兄弟本体的独立登记和血量。
		result.bosses.append(boss(actor))
	var support: Node = game.zombie_manager.get_node_or_null(^"FurnaceBossReinforcements") # 同场唯一援军预算控制器。
	result.support = support.call("report") if support != null else {}
	var audio: Node = game.zombie_manager.get_node_or_null(^"FurnaceBossAudio") # 与两名Boss同场的真实混音租约。
	result.audio = audio.call("audio_snapshot") if audio != null else {}
	result.shared_light_receivers = preload("res://tests/adventure/furnace_shared_light_snapshot.gd").capture(game) # 只读同批外来光，排队发布时不下结论。
	return result

## 返回[param actor]真实状态；状态节点存在本身不算激活，植物眩晕须有原生STUN_SOURCE。
func character(actor: Character000Base) -> Dictionary:
	var burn: Node = actor.get_node_or_null(NodePath(AdventureBurnEffect.NODE_NAME)) # 原生周期灼烧节点。
	var result: Dictionary = {"id": actor.get_instance_id(), "hp": actor.hp_component.curr_hp, "max_hp": actor.hp_component.max_hp,
		"feet": [actor.global_position.x, actor.global_position.y], "dead": actor.is_death, "is_show": actor.is_show,
		"burn": burn != null and bool(burn.call("is_effect_active")), "stun": false, "stun_remaining": 0.0, "haste": false} # 不估算、回写或补满生命。
	if actor is Plant000Base:
		var plant: Plant000Base = actor as Plant000Base # 正式植物及原生种植格。
		var state: AdventurePlantNullification = plant.get_node_or_null(NodePath(AdventurePlantNullification.NODE_NAME)) as AdventurePlantNullification # 同一节点还可承载非眩晕的无效化来源。
		result.scene = plant.scene_file_path
		result.cell = [plant.plant_cell.row_col.x, plant.plant_cell.row_col.y] if is_instance_valid(plant.plant_cell) else []
		if state != null:
			result.stun = (state.get("_sources") as Dictionary).has(AdventurePlantNullification.STUN_SOURCE)
			var timer: Timer = state.get("_stun_timer") as Timer # 只读原生眩晕剩余秒数。
			if bool(result.stun) and is_instance_valid(timer): result.stun_remaining = timer.time_left
	elif actor is Zombie000Base:
		var zombie: Zombie000Base = actor as Zombie000Base # 原生普通僵尸，含巨人与公共援军。
		var haste: Node = zombie.get_node_or_null(^"JohnBurnHaste") # 来源节点休眠时不算加速激活。
		result.type = int(zombie.zombie_type); result.lane = zombie.lane
		result.haste = haste != null and bool(haste.get("_applied"))
		result.move_speed = zombie.move_component.get_speed_mode_speed() if is_instance_valid(zombie.move_component) else 0.0
	return result

## [param actor]为同场正式Boss；准备占用与Runtime的busy字段分别记录，不混淆两种状态。
func boss(actor: ZB000Base) -> Dictionary:
	if not is_instance_valid(actor): return {"alive": false}
	var presentation: Node = actor.get("presentation") as Node # 两个wrapper共用的公开表现引用。
	var runtime: Node = actor.get_node_or_null(^"FurnaceBossRuntime") # 原生产调度，仅只读。
	var result: Dictionary = {"id": actor.get_instance_id(), "alive": not actor.is_death, "hp": actor.hp_component.curr_hp,
		"max_hp": actor.hp_component.max_hp, "lane": actor.lane, "feet": [actor.global_position.x, actor.global_position.y],
		"home_x": actor.boss_home_x, "is_show": actor.is_show, "init_type": int(actor.character_init_type), "registered": game.zombie_manager.get_living_bosses().has(actor)} # 保留工厂最终定位与登记身份。
	if presentation != null:
		result.action = String(presentation.get("action")); result.elapsed = float(presentation.get("elapsed"))
		result.controller_busy = result.action != "idle"
	if runtime != null:
		result.runtime = {"busy": runtime.get("busy"), "cooldown": runtime.get("cooldown_remaining"), "accepted": runtime.get("accepted_actions"), "completed": runtime.get("completed_actions"), "failed": runtime.get("failed_actions")}
	var john: Node = actor.get_node_or_null(^"JohnCombat") # 约翰模块没有额外虚拟战果报告，读取当前真实模块游标。
	if john != null: result.john = john_state(john)
	var joe: Node = actor.get_node_or_null(^"JoeCombat") # 乔已经提供正式结算计数。
	if joe != null and joe.has_method("combat_report"): result.joe = joe.call("combat_report")
	return result

## [param combat]是正式JohnCombat；只读游标用于和相同帧的实际植物HP、数量交叉核对。
func john_state(combat: Node) -> Dictionary:
	var gravity: RefCounted = combat.get("_gravity") as RefCounted # 原生瞬移落点和回位状态。
	var stellar: RefCounted = combat.get("_stellar") as RefCounted # 原恒星的真实扫掠目标。
	var barrage: RefCounted = combat.get("_barrage") as RefCounted # 原565发事件中的实际命中次数。
	var cell: PlantCell = gravity.get("_cell") as PlantCell # 目标可在冲击后仍有格，但其中植物已死亡。
	var front: float = float(stellar.get("_front")) # 未发射时为INF，JSON用空值明确表示尚无波前。
	return {"gravity_teleported": gravity.get("_teleported"), "gravity_returned": gravity.get("_returned"),
		"gravity_cell": [cell.row_col.x, cell.row_col.y] if is_instance_valid(cell) else [],
		"stellar_consumed": (stellar.get("_consumed") as Dictionary).size(), "stellar_pending_cells": (stellar.get("_pending") as Array).size(),
		"stellar_front": front if is_finite(front) else null, "barrage_hits": int(barrage.get("hits"))}

## 核对[param actor]当前行与出生时冻结的[param home_x]；不能用后来变动的home值证明自己正确。
func return_position(actor: ZB000Base, home_x: float) -> Dictionary:
	if actor.lane < 0 or actor.lane >= game.zombie_manager.all_zombie_rows.size(): return {"valid": false, "lane": actor.lane, "distance": 1000000.0}
	var native_end: Vector2 = game.zombie_manager.zombie_boss_root.to_global(actor.get_default_boss_spawn_position(game.zombie_manager, actor.lane)) # 当前行原生默认行末，另行保留供比对。
	var expected: Vector2 = Vector2(home_x, native_end.y) # 原出生home线加当前行真实脚点。
	return {"valid": expected.is_finite(), "lane": actor.lane, "actual": [actor.global_position.x, actor.global_position.y], "expected": [expected.x, expected.y],
		"native_default_end": [native_end.x, native_end.y], "spawn_home_x": home_x, "current_home_x": actor.boss_home_x, "distance": actor.global_position.distance_to(expected)}
