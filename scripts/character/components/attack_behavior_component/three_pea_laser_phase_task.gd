## 高能三线冻结的单次脉冲；胶片打开后沿原生光束碰撞执行。
extends PhaseCombatTask

var _shot: RepeaterShotContext
var _scene: PackedScene
var _params: Dictionary
var _end: Vector2
var _source_lane: int
var _shift: float
var _tint: Color
var _interval: float
var _front: bool
var _entry: bool

## [param params] 为原生离手参数；保留真实路径及命中回调，不持有动画炮口。
static func capture(shot: RepeaterShotContext,scene: PackedScene,params: Dictionary,rail_end: Vector2,
		source_lane: int,lane_shift: float,tint: Color,interval: float,front: bool,entry: bool) -> PhaseCombatTask:
	var task=new()
	task._shot=shot
	task._scene=scene
	task._params=params
	task._end=rail_end
	task._source_lane=source_lane
	task._shift=lane_shift
	task._tint=tint
	task._interval=interval
	task._front=front
	task._entry=entry
	return task

## 实际原生激光只在执行窗创建，保留真实障碍、贯穿与控制效果。
func execute() -> void:
	if _shot==null or not _shot.is_active() or not BattlePhasePolicy.execution_open(_shot.game):
		return
	var laser: Bullet000NormBase=_scene.instantiate()
	laser.init_bullet(_params)
	ProjectileRuntime.attach(_shot.game.bullets, laser)
	laser.call("fire",null,_end,_shot.game.main_game_slope,_source_lane,_shift,_tint,_interval,_front,_entry)
	SoundManager.play_threepeater_laser_SFX(_shot.game,laser.global_position)
