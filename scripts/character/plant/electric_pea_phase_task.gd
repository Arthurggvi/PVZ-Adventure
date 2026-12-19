## 电豌豆真实离手的电球快照；黑白只保存数据，胶片恢复原生电球。
extends PhaseCombatTask

var _shot: ElectricPeaShotContext
var _mouth: Vector2
var _height_offset: float

static func capture(shot: ElectricPeaShotContext, origin: PlantCell, mouth: Vector2) -> PhaseCombatTask:
	if shot == null or not is_instance_valid(origin):
		return null
	var task = new()
	task._shot = shot
	task._mouth = mouth
	var ground: Vector2 = origin.get_global_rect().get_center()
	if shot.board.uses_projected_combat_lanes():
		ground = origin.get_spawn_global_position()
	var slope: MainGameSlope = shot.game.main_game_slope
	task._height_offset = ground.y - ElectricPeaFlightQuery.height_at(slope, ground.x) - mouth.y + ElectricPeaFlightQuery.height_at(slope, mouth.x)
	return task

func execute() -> void:
	if _shot != null and _shot.is_active() and BattlePhasePolicy.execution_open(_shot.game):
		ElectricPeaVolley.emit(_shot, null, _mouth, _height_offset)
