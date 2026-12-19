## One battle-owned matrix. Simulation and presentation have independent clocks.
extends Node2D
class_name ElectricPeaMatrix

const NODE_NAME: StringName = &"ElectricPeaMatrix"
const STEP: float = 0.1
const Candidates = preload("res://scripts/bullet/electric_pea_field_candidates.gd")
const Resolver = preload("res://scripts/bullet/electric_pea_field_resolver.gd")
const Presentation = preload("res://scripts/fx/electric_pea_matrix_presentation.gd")

var _groups: Dictionary[int, Array] = {}
var _networks: Array[Array] = []
var _elapsed: float = 0.0
var _visual_time: float = 0.0
var _redraw_pending: bool = false
var _resolver := Resolver.new()
var _presentation := Presentation.new()

func _ready() -> void:
	_resolver.configure(self)
	_presentation.configure(self)
	set_physics_process(not _groups.is_empty())
	set_process(false)

## Register by source, preserving the live array and the original physical priority.
static func register_ball(ball: ElectricPeaProjectile) -> void:
	var container: Node2D = ball.get_parent()
	var matrix: ElectricPeaMatrix = container.get_node_or_null(NodePath(NODE_NAME)) as ElectricPeaMatrix
	if matrix == null:
		matrix = ElectricPeaMatrix.new()
		matrix.name = NODE_NAME
		matrix.z_index = 349
		matrix.process_priority = -1 # 仅表现快照先于角色动画准备，物理优先级保持原值。
		matrix.process_physics_priority = 10
		matrix.process_mode = Node.PROCESS_MODE_ALWAYS
		container.add_child(matrix)
	var id: int = ball.shot.source_id
	if not matrix._groups.has(id):
		matrix._groups[id] = []
	matrix._groups[id].append(ball)
	matrix.set_physics_process(true)

## Expired balls are removed on the original physics boundary. A shot snapshot shared
## by split children is checked once per pass; there are no callbacks during pruning.
func _prune_networks() -> MainGameManager:
	_networks.clear()
	var game: MainGameManager
	var checked: Dictionary[int, bool] = {}
	for id: int in _groups.keys():
		var balls: Array = _groups[id]
		var write: int = 0
		for reference: Variant in balls:
			if not is_instance_valid(reference) or reference.is_queued_for_deletion() or reference.shot == null:
				continue
			var shot: ElectricPeaShotContext = reference.shot
			var shot_id: int = shot.get_instance_id()
			if not checked.has(shot_id):
				checked[shot_id] = shot.is_active()
			if not checked[shot_id]:
				continue
			balls[write] = reference
			write += 1
		balls.resize(write)
		if balls.is_empty():
			_groups.erase(id)
		elif balls.size() >= 2:
			_networks.append(balls)
			game = balls[0].shot.game
	return game

func _physics_process(delta: float) -> void:
	var battle: MainGameManager = Global.main_game
	# Frozen phase retains its last committed presentation and consumes no simulation time.
	if is_instance_valid(battle) and battle.is_ancestor_of(self) and not BattlePhasePolicy.execution_open(battle):
		return
	var game: MainGameManager = _prune_networks()
	if not _redraw_pending:
		_redraw_pending = true
		set_process(true)
	if _groups.is_empty():
		# Keep the single owner dormant, not queued for deletion: a later ball in
		# the same render frame must be able to register without losing its network.
		_elapsed = 0.0
		_visual_time = 0.0
		set_physics_process(false)
		return
	if _networks.is_empty():
		_elapsed = 0.0
		return
	if get_tree().paused or not BattlePhasePolicy.execution_open(game):
		return
	_visual_time += delta
	_elapsed += delta
	if _elapsed + 0.000001 < STEP:
		return
	# Every damage pulse sees the same exact ordering and current physics positions.
	for balls: Array in _networks:
		balls.sort_custom(_position_less)
	var candidates := Candidates.new(ElectricPeaFlightQuery.all_targets(game))
	while _elapsed + 0.000001 >= STEP:
		_elapsed = maxf(0.0, _elapsed - STEP)
		for balls: Array in _networks:
			_resolver.strike(balls, candidates)

## The last physical state is submitted once, without advancing the damage clock.
func _process(_delta: float) -> void:
	if _redraw_pending:
		_redraw_pending = false
		_presentation.capture(_groups, global_transform.affine_inverse(), _visual_time)
		queue_redraw()
	set_process(false)

## 未进入绘制的最后一帧同样回收任务。
func _exit_tree() -> void:
	_presentation.finish_geometry()


## 绘制本帧矩阵并同步装饰几何。
func _draw() -> void:
	_presentation.draw(self)

static func _position_less(a: ElectricPeaProjectile, b: ElectricPeaProjectile) -> bool:
	var first: Vector2 = a.global_position # 左项本次比较时的世界端点。
	var second: Vector2 = b.global_position # 右项本次比较时的世界端点。
	if first.x != second.x:
		return first.x < second.x
	if first.y == second.y:
		return a.get_instance_id() < b.get_instance_id()
	return first.y < second.y
