## 低频积雪厚度和受热潮湿状态。以浮点推进，仅在提交给地板着色器时量化。
extends RefCounted
class_name SnowSurfaceState

## 本关的同一物理雪面算法，独立文件通过静态依赖保证冷启动可识别。
const StepJob = preload("res://scripts/weather/snow/snow_surface_step_job.gd")
const StepExecution = preload("res://scripts/weather/snow/snow_surface_step_execution.gd")

## 高档状态以及 CPU 静态遮罩尺寸，低档每轴减半。
const MASK_SIZE := Vector2i(256, 128)

## 当前状态采样网格尺寸。
var size := Vector2i.ZERO
## 对应当前档位的积雪和潮湿贴图，游戏帧间持续复用。
var texture: ImageTexture
## 静态容量与背风倾向，均为 0..1，只在本关卡配置时生成。
var _mask := PackedVector2Array()
## 抽样至当前精度的容量与背风倾向。
var _terrain := PackedVector2Array()
## 地形不变的单位降雪系数；换画质时重建，不在每次天气步内计算。
var _snow_rate := PackedFloat32Array()
## 地形不变的单位风蚀系数；仅天气风强和当前雪深需要逐步计算。
var _scour_rate := PackedFloat32Array()
## 当前精度下按行登记的可积雪格，换档时重建，固定步进可略过裸岩和透明区。
var _eligible := PackedInt32Array()
## X 为松雪厚度、Y 为暂时潮湿，均为 0..1。
var _values := PackedVector2Array()
## 限频更新贴图使用的固定图像和量化缓冲。
var _image := Image.new()
## 量化的 RG8 数据，更新时不重建其尺寸。
var _pixels := PackedByteArray()
## 当前跨帧运行的独占雪面积雪计算；空值表示全部状态均已提交。
var _step_job: StepJob
## 一次固定步的执行方式和发布边界由独占任务处理，场景错过期限后停用后台投机。
var _step_execution := StepExecution.new()
## 计算期间收到的热源，按到达顺序在状态提交后重放。
var _pending_heat: Array[Dictionary] = []

## [param frame] 是当前地板可见区域，已按 [constant MASK_SIZE] 缩放并应用翻转。
func read_ground(frame: Image) -> void:
	_mask.resize(MASK_SIZE.x * MASK_SIZE.y)
	for y: int in range(MASK_SIZE.y): # 地板绘制区内自上往下的像素行。
		for x: int in range(MASK_SIZE.x): # 地板绘制区内自左往右的列。
			var color: Color = frame.get_pixel(x, y) # 原图地板不透明度与可见岩雪明度。
			var brightness: float = maxf(color.r, maxf(color.g, color.b)) # 与场景抠像共用的明度定义。
			var coverage: float = color.a * smoothstep(0.06, 0.42, brightness) # 保留真实边缘和透明区域。
			var capacity: float = coverage * smoothstep(0.25, 0.68, brightness) # 暗岩和裸冰的松雪量受限。
			var drift: float = sin(float(x) * 0.083 + float(y) * 0.054) * 0.18 # 大尺度、缓变的横向风积倾向。
			var leeward: float = clampf(0.35 + capacity * 0.35 + drift, 0.0, 1.0) # 较粗糙的浅色雪地可留更多粉雪。
			_mask[y * MASK_SIZE.x + x] = Vector2(capacity, leeward)

## 从 [param mask] 的 RG 数据通道读取明确标定的材质；不从天空、铁轨亮度猜测雪容量。
func read_material_mask(mask: Image) -> void:
	_mask.resize(MASK_SIZE.x * MASK_SIZE.y)
	for y: int in range(MASK_SIZE.y): # 数据纹理与现有固定网格同尺寸。
		for x: int in range(MASK_SIZE.x): # 保留精确的地表与钢轨边界。
			var pixel: Color = mask.get_pixel(x,y) # R 为雪容量，G 为背风沉积倾向。
			_mask[y * MASK_SIZE.x + x] = Vector2(pixel.r,pixel.g)

## 用 [param high_quality] 选择分辨率，在换档时从原 CPU 浮点状态重采样，不清除积雪。
func set_quality(high_quality: bool) -> void:
	var target: Vector2i = MASK_SIZE if high_quality else Vector2i(128, 64) # 实际档位网格尺寸。
	if target == size:
		return
	var prior: PackedVector2Array = _values # 独立快照，供重采样使用。
	var prior_size: Vector2i = size # 旧状态步幅。
	size = target
	var count: int = size.x * size.y # 当前档位总像素数量。
	_values = PackedVector2Array()
	_values.resize(count)
	_terrain.resize(count)
	_snow_rate.resize(count)
	_scour_rate.resize(count)
	_eligible.clear()
	_pixels.resize(count * StepJob.PIXEL_STRIDE)
	for y: int in range(size.y): # 新网格中当前行。
		for x: int in range(size.x): # 新网格中当前列。
			var index: int = y * size.x + x # 新网格的连续索引。
			var uv: Vector2 = (Vector2(x, y) + Vector2(0.5, 0.5)) / Vector2(size) # 精确取像素中心。
			var land: Vector2 = _mask[_index_at(uv, MASK_SIZE)] # 统一静态遮罩在本档位的样本。
			_terrain[index] = land
			_snow_rate[index] = (0.013 + 0.032 * land.y) * land.x
			_scour_rate[index] = (1.0 - land.y) * 0.035
			if land.x > 0.001:
				_eligible.append(index)
			_values[index] = prior[_index_at(uv, prior_size)] if not prior.is_empty() else Vector2(land.x * 0.34, 0.0)
			_encode(index)
	_image.set_data(size.x, size.y, false, Image.FORMAT_RG8, _pixels)
	texture = ImageTexture.create_from_image(_image)

## 推进完整固定步长；直接调用的旧入口仍同步结束，避免其它场景意外延迟。
func advance(delta: float, snow: float, wind: float) -> void:
	if has_pending_step():
		complete_pending_step()
	if begin_step(delta, snow, wind):
		finish_step(_eligible.size())

## [param delta] 等于当前固定天气步长，只捕获静态输入并启动新的分块计算。
## 返回 false 表示还在运行另一任务或雪地没有有效像素，不修改已发布的状态。
## [param prepare_in_background] 仅有足够跨帧窗口的调用者才允许后台投机计算。
func begin_step(delta: float, snow: float, wind: float, prepare_in_background: bool = false) -> bool:
	if has_pending_step() or _eligible.is_empty():
		return false
	_step_job = StepJob.new()
	_step_job.begin(self, delta, snow, wind)
	_step_execution.begin(_step_job, prepare_in_background)
	return true

## [param max_cells] 为本帧允许消费的有效雪地像素个数；完成时才更新纹理并重放热源。
## 返回 true 表示原子提交已经完成。
func finish_step(max_cells: int) -> bool:
	return _finish_step(max_cells, false)

## 换档或显式同步调用提前完成当前步；不把主动边界误认为正常后台截止失约。
func complete_pending_step() -> bool:
	return _finish_step(_eligible.size(), true)

## 原子发布仍只有这一处；后台仅提供已计算完的数值结果。
func _finish_step(max_cells: int, forced: bool) -> bool:
	if not has_pending_step():
		return false
	var completed: StepJob = _step_execution.consume(_step_job, max_cells, forced)
	if completed == null:
		return false
	_step_job = completed
	_values = _step_job.values
	_pixels = _step_job.pixels
	_step_job = null
	_image.set_data(size.x, size.y, false, Image.FORMAT_RG8, _pixels)
	texture.update(_image)
	for heat: Dictionary in _pending_heat: # 热源也要作用于刚发布的新状态。
		_apply_heat_now(heat.uv, heat.radius, heat.strength)
	_pending_heat.clear()
	return true

## 对外显式报告是否仍在进行计算，不依赖渲染帧或线程状态。
func has_pending_step() -> bool:
	return _step_job != null

## 计算并行推进所需的有效像素数；无雪地时为零。
func eligible_count() -> int:
	return _eligible.size()

## 当前待处理像素数；没有在途步骤时为零。
func remaining_step_cells() -> int:
	return _step_execution.remaining(_step_job) if has_pending_step() else 0

## 场景退出撤销任务发布资格；后台只持有自身数值快照。
func dispose() -> void:
	_step_execution.cancel()
	_step_job = null
	_pending_heat.clear()

## 返回 [param uv] 处的静态容量和松雪厚度，均为 0..1。
func sample(uv: Vector2) -> Vector2:
	var index: int = _index_at(uv, size) # 局部纹理中的中心采样。
	return Vector2(_mask[_index_at(uv, MASK_SIZE)].x, _values[index].x)

## 以 [param uv] 为中心，[param radius_uv] 为分轴半径，[param strength] 为 0..1 的热量。
## 本轮分帧推进尚未提交时，稍后按到达顺序重放到新状态。
func apply_heat(uv: Vector2, radius_uv: Vector2, strength: float) -> void:
	if has_pending_step():
		_pending_heat.append({"uv": uv, "radius": radius_uv, "strength": strength})
	_apply_heat_now(uv, radius_uv, strength)

## 将以 [param uv] 为中心、归一化半径为 [param radius_uv] 的热源按 [param strength] 写入当前状态。
func _apply_heat_now(uv: Vector2, radius_uv: Vector2, strength: float) -> void:
	var center: Vector2 = uv * Vector2(size) # 低分辨率 texel 坐标。
	var radius: Vector2 = (radius_uv * Vector2(size)).max(Vector2(0.85, 0.85)) # 小范围热源仍可作用到一个网格。
	var clip := Rect2i(Vector2i((center - radius).floor()), Vector2i((radius * 2.0).ceil()) + Vector2i.ONE) # 局部更新范围。
	clip = clip.intersection(Rect2i(Vector2i.ZERO, size))
	for y: int in range(clip.position.y, clip.end.y): # 形状覆盖的纵向 texel。
		for x: int in range(clip.position.x, clip.end.x): # 形状覆盖的横向 texel。
			var index: int = y * size.x + x # 运行状态索引。
			var distance: float = ((Vector2(x, y) + Vector2(0.5, 0.5) - center) / radius).length_squared() # 相对局部范围的归一化距离。
			var heat: float = maxf(0.0, 1.0 - distance) * strength * _terrain[index].x # 裸岩和无覆盖区域不受影响。
			if heat <= 0.0:
				continue
			var value: Vector2 = _values[index] # 当前低频积雪与潮湿状态。
			value.x = maxf(0.0, value.x - heat * 0.28)
			value.y = maxf(value.y, heat)
			_values[index] = value

## 将 [param uv] 裁至 [param grid] 网格范围并返回行优先索引。
static func _index_at(uv: Vector2, grid: Vector2i) -> int:
	var xy: Vector2i = Vector2i(uv * Vector2(grid)).clamp(Vector2i.ZERO, grid - Vector2i.ONE) # UV=1 时取内侧边界。
	return xy.y * grid.x + xy.x

## 在分配或换档时，将 [param index] 的积雪厚度和潮湿量化为两个字节。
func _encode(index: int) -> void:
	var offset: int = index * StepJob.PIXEL_STRIDE # RG8 交错字节位置。
	var value: Vector2 = _values[index] # 两个通道均已裁至合法范围。
	_pixels[offset] = roundi(value.x * 255.0)
	_pixels[offset + 1] = roundi(value.y * 255.0)
