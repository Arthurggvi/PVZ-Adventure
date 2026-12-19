## 冻土车站的稀疏金属共鸣，位置固定于远处站台；仅在共享风场吹过时播放。
extends AudioStreamPlayer2D

## 场景中已有的雪环境控制器，不另建风场。
@export var snow: SnowEnvironmentController
## 与视觉风无关的本场随机源，仅决定稀疏声响间隔。
var _rng := RandomNumberGenerator.new()
## 距离下一次风激励的游戏秒数。
var _remaining := 6.5

## 只在本关播放一次短共鸣，不循环。
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_rng.randomize()

## [param delta] 为可暂停的游戏秒；安静时推迟共鸣，避免固定周期的钟声。
func _process(delta: float) -> void:
	if not is_instance_valid(snow):
		return
	_remaining -= minf(delta,0.15)
	if _remaining > 0.0:
		return
	var wind: float = absf(snow.get_visual_wind().x) # 同一阵风的实际速度。
	if wind < 24.0:
		_remaining = 2.5
		return
	volume_db = lerpf(-25.0,-18.0,smoothstep(30.0,115.0,wind))
	pitch_scale = _rng.randf_range(0.91,1.08)
	play()
	_remaining = _rng.randf_range(17.0,35.0)
