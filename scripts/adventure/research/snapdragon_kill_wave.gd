## 战场局部火浪调度器；每帧限量结算，独立死亡仍完整产生自己的伤害和表现。
extends Node

## 每个物理帧最多兑现八个已排队的独立火浪，避免密集死亡同步递归。
const WAVES_PER_FRAME: int = 8
## 同一战场只创建一个惰性调度器。
const NODE_NAME: StringName = &"SnapdragonWaveQueue"
## 轻量化火浪表现直接复用火龙草图集。
const WaveArt = preload("res://scripts/character/plant/snapdragon_wave_art.gd")
## 待处理的冻结来源、爆心及回调，先入先出。
var _jobs: Array[Dictionary] = []

## [param shot]、[param point]、[param lane] 冻结战局与死亡位置；[param palette] 为火焰色板。
## [param resolve] 接收实际伤害矩形和行号。后续派生的波不能在当前批次内同步结算。
static func spawn(shot: RepeaterShotContext, point: Vector2, lane: int, palette: int, resolve: Callable) -> void:
	if not shot.is_active() or not shot.game.zombie_manager.is_lane_open(lane):
		return
	var parent: Node = shot.game.bullets # 同一战场所有火龙草共享分帧预算。
	var queue: Node = parent.get_node_or_null(NodePath(NODE_NAME))
	if queue == null:
		queue = new()
		queue.name = NODE_NAME
		parent.add_child(queue)
	queue._jobs.append({"shot":shot,"point":point,"lane":lane,"palette":palette,"resolve":resolve})
	queue.set_physics_process(true)

## 只消费本帧进入前的有限批次；新增击杀安排到后续物理帧。
func _physics_process(_delta: float) -> void:
	if not BattlePhasePolicy.execution_open(Global.main_game):
		return
	var count: int = mini(_jobs.size(), WAVES_PER_FRAME) # 原批次上限，避免同帧级联。
	for _index: int in range(count):
		var job: Dictionary = _jobs.pop_front() # 独立死亡来源及范围。
		var shot: RepeaterShotContext = job.shot # 保留离手后原战局资格。
		var lane: int = job.lane
		if not shot.is_active() or not shot.game.zombie_manager.is_lane_open(lane):
			continue
		var point: Vector2 = job.point # 冻结爆心；伤害与绘制消费同一矩形。
		var size: Vector2 = shot.pitch_at(point,lane)*3.0
		var footprint := Rect2(point-size/2.0,size)
		WaveArt.spawn(shot,footprint,lane,job.palette)
		var resolve: Callable = job.resolve # 结算可能产生下一批独立火浪。
		if resolve.is_valid():
			resolve.call(footprint,lane)
	if _jobs.is_empty():
		set_physics_process(false) # 保留空壳到战场退出，不保留来源或素材实例。
