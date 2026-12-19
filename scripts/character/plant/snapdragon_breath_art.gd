## 火龙草喷出的燃气在棋盘坐标内推进、卷起和冷却，每列沿地形绘制相同尺度的烘焙火焰。
extends Node2D

## 保存每列点火后从喷口延伸的热场几何。
const Column = preload("res://scripts/character/plant/snapdragon_breath_column.gd")
## 各帧保存火焰覆盖率、辐射热量、烟密度、散射光及局部流速。
const FIELD: Texture2D = preload("res://assets/adventure/plants/snapdragon/breath_convection.png")
## 按射程保存每帧在图集中的矩形、棋盘偏移和流速块位置。
const FRAMES: JSON = preload("res://assets/adventure/plants/snapdragon/breath_convection.json")
## 各攻击实例独立使用同一个采样与调色程序。
const WAVE_SHADER: Shader = preload("res://shaders/snapdragon_breath_heat.gdshader")
## 外焰、焰身、内焰与最高温火芯，按冻结的战斗火色索引。
const PALETTES: Array = [
	[Color("#701d0b"), Color("#ec4510"), Color("#ffad2d"), Color("#fff4cf")],
	[Color("#31153e"), Color("#822fc6"), Color("#d186ff"), Color("#fff2ff")],
	[Color("#39121c"), Color("#ad2930"), Color("#f57a46"), Color("#ffe4b6")],
	[Color("#46121a"), Color("#e02934"), Color("#ff764c"), Color("#fff2d5")],
	[Color("#110d18"), Color("#562038"), Color("#e6505d"), Color("#fff9f3")],
]
## 两列之间在原始气流模拟中的时间，单位为秒。
const BAKED_COLUMN_SECONDS: float = 0.2
## 着色器两股竖向扰动的最大振幅，单位为源格距，同时计入图案采样范围。
const VERTICAL_DRIFT := Vector2(0.045, 0.020)
## 原喷口数值场在零点后方的可见长度，单位为源格距；绘制边界与采样共用。
const NOZZLE_BACKSPAN: float = 0.025

## 以列号保留已点火的喷流片段；每段只持有绘制数据与点火时刻。
var _lit_columns: Dictionary[int, Column] = {}
## 烘焙场最大采样范围，含子帧平流和气流扰动的余量。
var _field_y: Vector2
## 喷口相对释放格中心的位置。
var _mouth: Vector2
## 喷火水平方向，左侧为负；纵向始终保持向下为正。
var _facing: float
## 本次出手使用的烘焙射程，单位为攻击列。
var _columns: int
## 从喷口到末列远边的世界距离除以源场射程，横纵轴共用，单位为世界像素/源格。
var _world_per_cell: float
## 每个模拟秒对应的战斗秒数，推进器变速时保持视觉与命中同步。
var _seconds_per_sim_second: float
## 当前战斗年龄，单位为秒，胶片与暂停期间冻结。
var _age: float = 0.0
## 最近点燃的列号，尚未开始时为负。
var _last_column: int = -1
## 最近点火的战斗时刻，用于平滑推进已开放范围内的波头。
var _last_ignition: float = 0.0
## 此次列间推进的起点，从嘴部量出，单位为源格距。
var _front_from: float = 0.0
## 最近点燃列的真实外边界，单位为源格距。
var _front_to: float = 0.0
## 对应射程的帧清单，每帧包含焰体与流速两个图集位置。
var _frames: Array
## 原模拟的帧率，与图集索引取自同一份资源。
var _fps: float
## 最近送入材质的整帧索引，子帧只更新插值权重。
var _shown_frame: int = -1
## 实例自有材质，多个火龙草可以独立喷火。
var _wave: ShaderMaterial


## [param mouth] 和 [param facing] 确定喷口与世界朝向，[param palette] 为本次火焰色板。
## [param pitch]、[param columns] 和 [param column_seconds] 分别为本次攻击的世界列距、射程和列间时钟。
func setup(mouth: Vector2, facing: float, palette: int, pitch: float, columns: int, column_seconds: float) -> void:
	_mouth = mouth
	_facing = signf(facing) if facing != 0.0 else 1.0
	_columns = columns
	_seconds_per_sim_second = column_seconds / BAKED_COLUMN_SECONDS
	_frames = FRAMES.data.profiles[str(columns)]
	_fps = float(FRAMES.data.fps)
	_world_per_cell = (columns * pitch - _facing * _mouth.x) / (columns - 0.5)
	_front_from = 0.075 * pitch / _world_per_cell if _world_per_cell > 0.0 else 0.0
	_front_to = _front_from
	var pixels: float = FRAMES.data.pixels_per_cell # 烘焙采样密度，单位为像素/源格。
	var flow_limit: float = FRAMES.data.flow_limit_px # 一个子帧最多反查的源像素数。
	var margin: float = (flow_limit + 1.0) / pixels + VERTICAL_DRIFT.x + VERTICAL_DRIFT.y # 平流、纹素边界与扰动。
	_field_y = Vector2(FRAMES.data.top - margin, FRAMES.data.bottom + margin)
	_wave = ShaderMaterial.new()
	_wave.shader = WAVE_SHADER
	var colors: Array = PALETTES[clampi(palette, 0, PALETTES.size() - 1)] # 温度曲线上的四个颜色锚点。
	_wave.set_shader_parameter(&"dark_tone", colors[0])
	_wave.set_shader_parameter(&"body_tone", colors[1])
	_wave.set_shader_parameter(&"inner_tone", colors[2])
	_wave.set_shader_parameter(&"core_tone", colors[3])
	_wave.set_shader_parameter(&"field_atlas", FIELD)
	_wave.set_shader_parameter(&"atlas_texel", Vector2.ONE / FIELD.get_size())
	_wave.set_shader_parameter(&"field_scale", Vector2(pixels, FRAMES.data.top))
	_wave.set_shader_parameter(&"field_projection", Vector2(_world_per_cell, margin))
	_wave.set_shader_parameter(&"flow_limit_px", flow_limit)
	_wave.set_shader_parameter(&"vertical_drift", VERTICAL_DRIFT)
	_wave.set_shader_parameter(&"nozzle_backspan", NOZZLE_BACKSPAN)
	_wave.set_shader_parameter(&"phase", fmod(float(get_instance_id() % 1021) * 2.39996, TAU))
	material = _wave


## [param main] 是本列主行的局部命中矩形，只用它确定前进距离和地形高度。
## [param column] 在实际攻击推进时传入，空列之间保留间隔。
func ignite(main: Rect2, column: int) -> void:
	if _lit_columns.has(column) or _world_per_cell <= 0.0:
		return
	var near_x: float = main.position.x if _facing > 0.0 else main.end.x # 本列靠喷口一侧。
	var far_x: float = main.end.x if _facing > 0.0 else main.position.x # 实际命中带最远端。
	var end := Vector2(far_x, _mouth.y + main.get_center().y) # 以释放格为基准随主行坡度移动。
	var inlet := Vector2(near_x, end.y) # 前一列缺失时，直接从本列近边起笔。
	var previous: Column = _lit_columns.get(column - 1) # 相邻列在同一地形端点共边。
	if column == 0 or (near_x - _mouth.x) * _facing <= 0.0:
		var run: float = (end.x - _mouth.x) * _facing # 喷口到本段出口的水平距离。
		if run <= 0.0:
			return
		# 沿同一地形直线反推喷口后沿，使源坐标零在坡面上也精确落回嘴部标记。
		inlet = _mouth - (end - _mouth) * (NOZZLE_BACKSPAN * _world_per_cell / run)
	elif previous != null:
		inlet = previous.outlet
	var source_x := (Vector2(inlet.x, end.x) - Vector2.ONE * _mouth.x) * (_facing / _world_per_cell) # 源格距。
	if source_x.y <= source_x.x:
		return
	_lit_columns[column] = Column.new(inlet, end, source_x, _field_y, _world_per_cell, _age)
	_front_from = _front_distance()
	_front_to = source_x.y
	_last_column = column
	_last_ignition = _age
	_sync_field()
	queue_redraw()


## [param delta] 来自推进器的有效战斗时间；气流、烟、火星共享这只时钟。
func advance(delta: float) -> void:
	_age += delta
	if _last_column >= 0:
		_sync_field()


## 最后一帧的残烟衰减完毕后，推进器即可释放整个表现节点。
func finished() -> bool:
	return _age >= float(_frames.size() - 1) / _fps * _seconds_per_sim_second


## 在实际列间隔内将可见前缘由上一列推进到本列，返回距嘴部的格数。
func _front_distance() -> float:
	var progress: float = clampf((_age - _last_ignition) / (BAKED_COLUMN_SECONDS * _seconds_per_sim_second), 0.0, 1.0) # 使用当前攻击的真实列间隔。
	return lerpf(_front_from, _front_to, progress)


## 相邻两帧各有独立的棋盘原点与流速，燃尽时余烟继续沿局部速度运动。
func _sync_field() -> void:
	var seconds: float = _age / _seconds_per_sim_second # 转为原始模拟时钟。
	var last_start: float = (_columns - 1) * BAKED_COLUMN_SECONDS # 最后一列真正开放的模拟秒数。
	var jet_delay: float = 0.106 * (1.0 - exp(-seconds / 0.060)) * (1.0 - smoothstep(last_start + 0.22, last_start + 0.90, seconds)) # 匹配嘴部到首列外沿的半格距离，收招时自然赶上烟的时钟。
	var sample: float = clampf((seconds - jet_delay) * _fps, 0.0, float(_frames.size() - 1)) # 初次采样与最后一帧都不能越界。
	var frame: int = floori(sample) # 包围本次渲染时刻的一对整帧。
	if frame != _shown_frame:
		_shown_frame = frame
		_set_sample(&"rect_a", &"offset_flow_a", _frames[frame])
		_set_sample(&"rect_b", &"offset_flow_b", _frames[mini(frame + 1, _frames.size() - 1)])
	_wave.set_shader_parameter(&"clock", Vector3(sample - frame, seconds, _front_distance()))


## [param rect_name] 指定焰体区域，[param flow_name] 指定世界偏移和速度区域；两者读取同一 [param entry]。
func _set_sample(rect_name: StringName, flow_name: StringName, entry: Array) -> void:
	_wave.set_shader_parameter(rect_name, Vector4(entry[0], entry[1], entry[2], entry[3]))
	_wave.set_shader_parameter(flow_name, Vector4(entry[4], entry[5], entry[6], entry[7]))


## 各列只在点火时重建绘制命令，帧内流动由材质时钟驱动。
func _draw() -> void:
	for column: Column in _lit_columns.values(): # 每个可见截面对应本次攻击已点燃的一列。
		column.draw_on(self)
