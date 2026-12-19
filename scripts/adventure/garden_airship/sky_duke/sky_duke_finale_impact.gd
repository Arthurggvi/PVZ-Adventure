## 只在临终波次的真实撞击上提交局部热光、全场闪光和一记镜头冲击。
extends CanvasLayer

## 原有的柔边火光，用实际爆心在闪屏之上留下暖色余光。
const LIGHT: Texture2D = preload("res://assets/adventure/zombies/cannon_turret/fx_flare.png")
## 闪屏和落点热光使用短促但分开的衰减。
const SCREEN_SECONDS := 0.092
## 局部火光稍长，保留爆心辨识度。
const LIGHT_SECONDS := 0.16

## 每次平台撞击只占用一个短效槽，近邻爆点可相加并在画面端限幅。
class Pulse:
	## 撞击发生的演出时刻，单位为战斗秒。
	var born: float
	## 甲板上的实际撞击点，使用世界坐标。
	var point: Vector2

## 独立于 HUD 和输入的世界闪光画布。
var _canvas: Node2D
## 前端条件只调整强度，撞击依然一对一触发。
var reduced := false
## 波次内的局部战斗秒，画面完全恢复后停更。
var _seconds := 0.0
## 尚在衰减的真实爆点，按发生顺序保存。
var _pulses: Array[Pulse] = []


## 放在近景浮云上方及 HUD 下方，使用默认屏幕坐标。
func _ready() -> void:
	layer = 2
	_canvas = Node2D.new()
	_canvas.name = &"ImpactExposure"
	_canvas.draw.connect(_draw_exposure)
	add_child(_canvas)
	set_process(false)


## 在 [param world_point] 所在平台触发一次闪光与一次原生镜头震动。
func strike(world_point: Vector2) -> void:
	var pulse := Pulse.new() # 每个爆点保留自己的亮度包络。
	pulse.born = _seconds
	pulse.point = world_point
	_pulses.append(pulse)
	var camera := get_viewport().get_camera_2d() as MainGameCamera # 仅当前战场镜头接收这次冲击。
	if camera != null:
		camera.shake_once(Vector2(6.0, 9.0) if reduced else Vector2(10.0, 15.0),
			0.14 if reduced else 0.18, 17.0)
	set_process(true)
	_canvas.queue_redraw()


## 用 [param delta] 推进当局亮度衰减并释放已散去的撞击光。
func _process(delta: float) -> void:
	_seconds += delta
	while not _pulses.is_empty() and _seconds - _pulses.front().born >= LIGHT_SECONDS:
		_pulses.pop_front()
	_canvas.queue_redraw()
	set_process(not _pulses.is_empty())


## 先短暂提亮整张战场，再让每个击中点保留更长一点的反光。
func _draw_exposure() -> void:
	if _pulses.is_empty():
		return
	var viewport: Viewport = get_viewport() # 屏幕提亮使用实际的有效画幅。
	var rect: Rect2 = viewport.get_visible_rect() # 游戏边框和菜单不参与叠色。
	var to_view: Transform2D = viewport.get_global_canvas_transform() * viewport.get_canvas_transform() # 包含镜头在内的世界到屏幕变换。
	var opacity := 0.0 # 同一帧多枚可叠出力度，保持画面纹理仍可辨认。
	var peak: float = 0.14 if reduced else 0.235 # 按质量档设置单次曝光的上限。
	for pulse: Pulse in _pulses: # 合成所有仍处在全局曝光阶段的撞击。
		var age: float = _seconds - pulse.born # 只采样正在扩散的撞击。
		opacity += peak * (1.0 - smoothstep(0.008, SCREEN_SECONDS, age))
	_canvas.draw_rect(rect, Color(1.0, 0.91, 0.78, minf(opacity, peak * 1.22)))
	for pulse: Pulse in _pulses: # 每个尚未熄灭的爆点各自投射一层暖光。
		var age: float = _seconds - pulse.born # 局部颜色留到整屏曝光恢复之后。
		var u: float = clampf(age / LIGHT_SECONDS, 0.0, 1.0) # 从点亮到散尽的归一化进度。
		var half: Vector2 = rect.size * Vector2(0.31, 0.35) * lerpf(0.68, 1.38, u) # 热光随余焰扩大。
		var center: Vector2 = to_view * pulse.point # 镜头在震动时光仍定位到撞击点。
		_canvas.draw_texture_rect(LIGHT, Rect2(center - half, 2.0 * half), false,
			Color(1.0, 0.72, 0.42, (1.0 - u) * (1.0 - u) * (0.18 if reduced else 0.29)))
