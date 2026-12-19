## 舞台与真实命中共享一条世界坐标轨迹；移动平台/屋顶地形逐次取真实地面脚点。
extends RefCounted

const APPROACH_END: float = 0.43
const LAUNCH: float = 0.82
const SWEEP_END: float = 2.36
const EXIT_END: float = 2.88
const DURATION: float = 3.48
var lane: int = -1
var _board: BoardRuntime
var pitch: Vector2 = Vector2(80, 85)
var height: float = 190.0
var start: float
var launch_x: float
var finish: float
var exit_x: float

## 从合法实际攻击行中抽样，优先当前有敌人的行；避免在只有零散地块的关闭行上开车。
func configure(context: CharacterSkillContext, rng: RandomNumberGenerator) -> bool:
	_board = context.board
	var candidates: Array[int] = []
	var occupied: Array[int] = []
	for cell: PlantCell in _board.cells():
		if not CharacterSkillTargetQuery.is_live_grid_cell(_board, cell): continue
		var id: int = cell.combat_lane
		if not candidates.has(id) and _board.row_cells(id).size() >= 2 and context.game.zombie_manager.is_lane_open(id):
			candidates.append(id)
	for actor: Character000Base in context.hostile_targets(false):
		if actor is Zombie000Base and candidates.has(actor.lane) and not occupied.has(actor.lane):
			occupied.append(actor.lane)
	if not occupied.is_empty(): candidates = occupied
	if candidates.is_empty(): return false
	lane = candidates[rng.randi_range(0, candidates.size() - 1)]
	var row: Array[PlantCell] = _board.row_cells(lane)
	var bounds: Rect2 = BoardQueries.bounds(row)
	pitch = BoardQueries.local_pitch(_board, row[0])
	pitch.x = maxf(42.0, pitch.x)
	pitch.y = maxf(48.0, pitch.y)
	height = clampf(pitch.y * 2.17, 132.0, 205.0)
	var view: Rect2 = context.game.get_canvas_transform().affine_inverse() * context.game.get_viewport_rect()
	start = minf(bounds.position.x - pitch.x * 1.72, view.position.x - height * 0.53)
	launch_x = bounds.position.x - pitch.x * 0.29
	finish = bounds.end.x + pitch.x * 0.36
	exit_x = maxf(bounds.end.x + pitch.x * 2.30, view.end.x + height * 0.43)
	return true

## 使用解析曲线而非逐帧积分，低帧率或倍速也保持同一路径。
func x_at(t: float) -> float:
	if t <= APPROACH_END:
		var u: float = clampf(t / APPROACH_END, 0.0, 1.0)
		return lerpf(start, launch_x, 1.0-pow(1.0-u, 2.6))
	if t <= LAUNCH:
		var u: float = (t-APPROACH_END)/(LAUNCH-APPROACH_END)
		return launch_x - pitch.x*0.16*sin(PI*u)
	if t <= SWEEP_END:
		var u: float = clampf((t-LAUNCH)/(SWEEP_END-LAUNCH), 0.0, 1.0)
		return lerpf(launch_x, finish, u*u*(2.25-1.25*u))
	var u: float = clampf((t-SWEEP_END)/(EXIT_END-SWEEP_END), 0.0, 1.0)
	return lerpf(finish, exit_x, u*(1.45-0.45*u))

## [param x] 世界横坐标。最近两侧地块脚点作插值，兼容斜坡，不使用屏幕像素判断碰撞。
func ground_at(x: float) -> Vector2:
	var left: PlantCell
	var right: PlantCell
	var left_x: float = -INF
	var right_x: float = INF
	for cell: PlantCell in _board.row_cells(lane):
		if not is_instance_valid(cell) or cell.is_queued_for_deletion(): continue
		var foot: Vector2 = cell.get_spawn_global_position()
		if foot.x <= x and foot.x > left_x:
			left_x = foot.x
			left = cell
		if foot.x >= x and foot.x < right_x:
			right_x = foot.x
			right = cell
	var y: float = 0.0
	if left != null and right != null and right_x-left_x > 0.01:
		y = lerpf(left.get_spawn_global_position().y, right.get_spawn_global_position().y, (x-left_x)/(right_x-left_x))
	elif left != null: y = left.get_spawn_global_position().y
	elif right != null: y = right.get_spawn_global_position().y
	return Vector2(x, y)

func velocity(t: float) -> float:
	return (x_at(t+0.012)-x_at(maxf(0.0,t-0.012)))/0.024
