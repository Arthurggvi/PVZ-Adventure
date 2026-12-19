## 预览状态租约：保存原值，暂停本场角色，退出时逐项归还。
extends RefCounted

var game: MainGameManager # 仅当前隔离战斗。
var furnace: Node # 本场炉膛连续渲染器。
var _paused: Array[Dictionary] = [] # 节点原处理模式。
var _runtimes: Array[Dictionary] = [] # Boss调度器原暂停状态。
var _hidden: Array[Dictionary] = [] # 表现层与HUD原可见性。
var _saved: Dictionary = {} # 原炉膛脉冲剩余时间及击发标志。
var _positions: Array[Dictionary] = [] # 审片普通演员的原世界脚点。

func bind(battle: MainGameManager) -> void:
	game = battle
	furnace = game.get_node("FurnaceDirector")
	_saved = {"elapsed": furnace.get("_elapsed"), "event_at": furnace.get("_event_at"),
		"hit": furnace.get("_hit")}
	# 保留炉盘与演员的连续受光，只让原定周期爆闪让出预览时段。
	furnace.set("_event_at", float(_saved.elapsed) + 120.0)
	furnace.set("_hit", true)

## 普通演员移到中后场，保留真实受光，同时让乔的胸腰与落地动作完整可见。
func arrange_review_actors() -> void:
	var index: int = 0 # 本隔离舞台固定有普通与铁桶各一名。
	for zombie: Zombie000Base in game.zombie_manager.all_zombies_1d:
		if not is_instance_valid(zombie): continue
		if index >= 2: break
		_positions.append({"node": zombie, "position": zombie.global_position})
		var foot: Vector2 = game.board.cell_at(Vector2i(index * 2, 7 - index)).get_spawn_global_position() # 同一路向左让出动作窗口。
		zombie.global_position.x = foot.x
		index += 1

func pause(node: Node) -> void:
	if not is_instance_valid(node): return
	for record: Dictionary in _paused:
		if record.node == node: return
	_paused.append({"node": node, "mode": node.process_mode})
	node.process_mode = Node.PROCESS_MODE_DISABLED

func suspend_boss(boss: ZB000Base) -> void:
	var runtime: Node = boss.get_node_or_null("FurnaceBossRuntime") # 原生唯一调度器。
	assert(runtime != null and runtime.has_method("suspend_for_phase"))
	_runtimes.append({"node": runtime, "suspended": runtime.get("_phase_suspended"),
		"processing": runtime.is_processing(), "busy": runtime.get("busy"),
		"cooldown": runtime.get("cooldown_remaining")})
	runtime.call("suspend_for_phase")
	var presentation: Node = boss.get("presentation") # 刚出生的正式idle表现。
	assert(presentation != null and presentation.has_method("stop"))
	presentation.call("stop")

func hide(node: Node) -> void:
	if not is_instance_valid(node): return
	for record: Dictionary in _hidden:
		if record.node == node: return
	_hidden.append({"node": node, "visible": node.get("visible")})
	node.call("hide")

func freeze_actors() -> void:
	# Stage.open已停植物攻击；这里冻结角色本身，保留外部炉膛受光更新。
	for cell: PlantCell in game.board.cells():
		for plant: Plant000Base in cell.living_plants(): pause(plant)
	for zombie: Zombie000Base in game.zombie_manager.all_zombies_1d:
		if is_instance_valid(zombie) and not zombie.is_death: pause(zombie)
	# Timer继承DISABLED，避免只停_process而继续触发援军出生。
	pause(game.zombie_manager.get_node_or_null("FurnaceBossReinforcements"))

func hide_final_hud() -> void:
	for path: String in ["CanvasLayerCardSlot", "CanvasLayerCardSlotFront", "CanvasLayerUI"]:
		hide(game.get_node_or_null(path))

func restore() -> void:
	for record: Dictionary in _positions:
		if is_instance_valid(record.node): record.node.global_position = record.position
	for record: Dictionary in _hidden:
		if is_instance_valid(record.node): record.node.set("visible", record.visible)
	for record: Dictionary in _paused:
		if is_instance_valid(record.node): record.node.process_mode = int(record.mode)
	for record: Dictionary in _runtimes:
		var runtime: Node = record.node # 可能随场景先被释放。
		if not is_instance_valid(runtime): continue
		if not bool(record.suspended): runtime.call("resume_after_phase")
		runtime.set("busy", record.busy)
		runtime.set("cooldown_remaining", record.cooldown)
		runtime.set_process(bool(record.processing))
	if is_instance_valid(furnace) and not _saved.is_empty():
		var elapsed: float = float(furnace.get("_elapsed")) # 保持进入前的事件剩余时间。
		furnace.set("_event_at", elapsed + float(_saved.event_at) - float(_saved.elapsed))
		furnace.set("_hit", _saved.hit)
	_hidden.clear(); _paused.clear(); _runtimes.clear(); _saved.clear(); _positions.clear()
	game = null; furnace = null

