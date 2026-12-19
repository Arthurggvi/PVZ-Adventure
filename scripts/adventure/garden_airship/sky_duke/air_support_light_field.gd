## 二阶段空中支援的二维光场。无 mipmap 的线性 RGBA8 存放归一化直射、散射、余辉，A 保留为零。
## 按视口坐标采样 RGB，每通道用字节值除以 255 解码。结束或清场后以禁用状态跳过采样。
extends RefCounted

## 分离低频散射和局部直射栅格，供所有空袭锚点共用。
const Raster := preload("res://scripts/adventure/garden_airship/sky_duke/air_support_light_field_raster.gd")
## 最长的单发响应，以战斗秒计。散射滤波尾部按显示秒另行归零。
const RESPONSE_SECONDS := 0.52
## 白热核心衰减至零的战斗秒数。
const DIRECT_SECONDS := 0.145
## 同一 Salvo 的二阶段支援最多同时保留的发射槽。
const CAPACITY := 48
## 两次光场重算之间最少经过的显示秒。
const UPDATE_INTERVAL := 1.0 / 30.0

## 三组云层和天空材质复用的动态数据纹理。未配置时为空。
var texture: ImageTexture
## 纹理上传、换档或从有光变为禁用时推进，供前景反射按相同频率更新。
var revision := 0
## 持续复用的暂存图像。低频场先在小网格编码，随后用原生图像缩放。
var _image: Image
## 当前档的输出像素尺寸，未配置时为零。
var _size := Vector2i.ZERO
## 光场的栅格化缓冲和可重用尺寸。
var _raster := Raster.new()
## 每个锚点的视口位置、景深和点火后战斗秒。
var _sources := PackedVector4Array()
## 直接照明使用同一发的可见云口，宽光仍来自它正下方的花田锚点。
var _direct_centers := PackedVector2Array()
## 每个锚点的归一化直射、散射和余辉响应。
var _energies := PackedVector3Array()
## 每个锚点的局部余辉平移，单位为视口比例。
var _drifts := PackedVector2Array()
## 当帧收集到的有效锚点数，起点允许在画外。
var _count := 0
## 上次提交后经过的显示秒。负值表示新一轮尚未产生采样。
var _elapsed := -1.0
## 上个已发布光场是否有非零能量。
var _active := false
## 将参考 1066×600 的横向核尺寸转成当前画幅比例。
var _width_scale := 1.0
## 每个低频像素上次发布时的散射、余辉，限速前保持浮点。
var _history := PackedVector2Array()
## 低频散射和余辉的量化暂存，R 和 A 均保持零。
var _broad_pixels := PackedByteArray()


## 计算点火后 [param age] 战斗秒的三路能量，均为 0..1。[param depth] 越大越远，
## [param major] 额外提高局部核心。[param step] 为当前帧经过的战斗秒，传零时取瞬时值。
## 局部直射最多平均最近 50ms，且超出自身寿命时立即归零。
static func response(age: float, step: float, depth: float, major: bool) -> Vector3:
	if age < 0.0 or age >= RESPONSE_SECONDS:
		return Vector3.ZERO
	var direct: float = _direct_at(age) # 共享解析响应，短核只在当前有效期内取样。
	if step > 0.0 and age < DIRECT_SECONDS:
		var start: float = maxf(0.0, age - minf(step, 0.050)) # 卡顿后不回放已经过去的峰值。
		direct = (_direct_at(start) + 4.0 * _direct_at((start + age) * 0.5) + direct) / 6.0
		direct *= 1.0 - smoothstep(0.108, DIRECT_SECONDS, age)
	var distance: float = clampf(depth, 0.0, 1.0) # 仅取有效虚拟景深。
	var scatter: float = smoothstep(0.031, 0.114, age) * (1.0 - smoothstep(0.123, 0.35, age)) # 云口首先露出热焰，宽光随后扩散。
	var glow: float = smoothstep(0.062, 0.146, age) * (1.0 - smoothstep(0.18, RESPONSE_SECONDS, age)) # 云间余辉跟着扩散，晚于发射光回落。
	return Vector3(direct * (lerpf(0.80, 0.50, distance) + (0.17 if major else 0.0)),
		scatter * lerpf(0.43, 0.31, distance), glow * lerpf(0.20, 0.14, distance))


## 返回 [param age] 时的瞬时白热核心包络，先急升再退至零。
static func _direct_at(age: float) -> float:
	return smoothstep(0.0, 0.018, age) * (1.0 - smoothstep(0.025, DIRECT_SECONDS, age))


## 按 [param reduced] 配置 64×36 或 32×18 目标。重复配置同档位不变更资源或光场。
func configure(reduced: bool) -> void:
	var target := Vector2i(32, 18) if reduced else Vector2i(64, 36) # 两档保留相同的视口坐标。
	if target == _size:
		return
	if _image == null:
		_image = Image.new()
		_sources.resize(CAPACITY)
		_direct_centers.resize(CAPACITY)
		_energies.resize(CAPACITY)
		_drifts.resize(CAPACITY)
		_history.resize(Raster.GRID.x * Raster.GRID.y)
		_broad_pixels.resize(_history.size() * 4)
	_size = target
	_raster.pixels.resize(_size.x * _size.y * 4)
	_raster.pixels.fill(0)
	_image.set_data(_size.x, _size.y, false, Image.FORMAT_RGBA8, _raster.pixels)
	if texture == null:
		texture = ImageTexture.create_from_image(_image)
	else:
		texture.set_image(_image)
	revision += 1
	_reset()


## 开始收集本帧光源。[param aspect] 为有效视口宽高比，默认沿用关卡参考尺寸。
func begin_frame(aspect: float = 1066.0 / 600.0) -> void:
	_count = 0
	_width_scale = (1066.0 / 600.0) / maxf(aspect, 0.25)


## 收集一发点火。[param origin_uv] 为花田投影，[param mouth_uv] 为弹头与直射核心共用的发射口。
## [param depth] 越大越远，[param age] 为点火后战斗秒。[param energy] 是 [method response] 的三个通道，
## [param wind_uv] 是视口风速。画外的核也可照亮与画幅相交的部分。
func add_source(origin_uv: Vector2, mouth_uv: Vector2, depth: float, energy: Vector3,
		age: float, wind_uv: Vector2) -> void:
	if texture == null or _count >= CAPACITY or age < 0.0 or age >= RESPONSE_SECONDS or energy == Vector3.ZERO:
		return
	_sources[_count] = Vector4(origin_uv.x, origin_uv.y, clampf(depth, 0.0, 1.0), age)
	_direct_centers[_count] = mouth_uv
	_energies[_count] = energy
	_drifts[_count] = wind_uv.limit_length(0.25) * (age * 0.22)
	_count += 1


## 用 [param real_delta] 个显示秒推进发布节奏和大片天光的升降限速。
## 返回着色器当前是否应采样纹理。休眠时跳过栅格和上传，零步长冻结已发布光场。
func finish_frame(real_delta: float) -> bool:
	if texture == null or real_delta <= 0.0:
		return _active
	if _count == 0 and not _active:
		_elapsed = -1.0
		return false
	var display_step: float = real_delta # 首发可在当前画面提交，之后服从 30Hz 上限。
	if _elapsed >= 0.0:
		_elapsed += real_delta
		if _elapsed < UPDATE_INTERVAL:
			return _active
		display_step = _elapsed
	_elapsed = 0.0
	_raster.broad.fill(Vector2.ZERO)
	for index: int in _count: # 同一低频网格线性汇集所有源的散射和余辉。
		_raster.add_broad(_sources[index], _energies[index], _drifts[index], _width_scale)
	var active: bool = _encode_broad(minf(display_step, 0.06)) # 限制卡顿后单次提交的大面积亮度差。
	for index: int in _count: # 窄直射留在输出分辨率，保留分离的点火位置。
		active = _raster.add_direct(_direct_centers[index], _sources[index].z,
			_energies[index].x, _size, _width_scale) or active
	if active:
		_image.set_data(_size.x, _size.y, false, Image.FORMAT_RGBA8, _raster.pixels)
		texture.update(_image)
	if active or _active:
		revision += 1
	_active = active
	if not _active:
		_history.fill(Vector2.ZERO)
	return _active


## 按已发布的量化像素返回 [param uv] 处的最近邻三通道。画外或光场禁用时返回零。
func sample(uv: Vector2) -> Vector3:
	if not _active or uv.x < 0.0 or uv.y < 0.0 or uv.x > 1.0 or uv.y > 1.0:
		return Vector3.ZERO
	var x: int = mini(floori(uv.x * _size.x), _size.x - 1) # 视口右边缘取最后一个像素。
	var y: int = mini(floori(uv.y * _size.y), _size.y - 1) # 视口下边缘取最后一个像素。
	var index: int = (y * _size.x + x) * 4 # RGB 能量的起始字节。
	return Vector3(_raster.pixels[index], _raster.pixels[index + 1], _raster.pixels[index + 2]) / 255.0


## 立即停止已发布的光场和余辉采样。缓存纹理由持有者禁用，可复用于下轮。
func clear() -> void:
	if _active:
		revision += 1
	_reset()


## 清除显示时钟和历史，保留缓冲容量。
func _reset() -> void:
	_active = false
	_count = 0
	_elapsed = -1.0
	_history.fill(Vector2.ZERO)


## 对低频累积软限幅并以 [param step] 个显示秒限速。返回是否有可见散射或余辉。
func _encode_broad(step: float) -> bool:
	var rise := Vector2(4.6, 2.1) * step # 大范围猩红与间接光的每秒最大起亮量。
	var fall := Vector2(4.1, 2.7) * step # 渐退后仍能在下一批重新读出亮度变化。
	var approach := Vector2(1.0 - exp(-step * 24.0), 1.0 - exp(-step * 14.0)) # 小能量先渐入，避免整片同时跳亮。
	var recede := Vector2(1.0 - exp(-step * 16.0), 1.0 - exp(-step * 10.0)) # 云间余光比直射晚暗，直至量化为零。
	var lit: bool = false # 至少一个低频像素量化后非零。
	for index: int in _history.size(): # 独立控制每个低频像素，保留移动梯度。
		var energy: Vector2 = _raster.broad[index] # 原始散射和余辉线性和。
		var target: Vector2 = energy / (Vector2(0.67, 0.89) + energy) * Vector2(0.91, 0.78) # 软肩保留强光差异。
		var change: Vector2 = target - _history[index] # 变化量保留每个像素自己的明暗时序。
		var eased: Vector2 = change.max(Vector2.ZERO) * approach + change.min(Vector2.ZERO) * recede # 上升与消退分别收敛。
		var shown: Vector2 = _history[index] + eased.clamp(-fall, rise) # 按显示秒合并高速齐射。
		_history[index] = shown
		var scatter: int = roundi(shown.x * 255.0) # G 的归一化线性字节。
		var glow: int = roundi(shown.y * 255.0) # B 的归一化线性字节。
		_broad_pixels[index * 4 + 1] = scatter
		_broad_pixels[index * 4 + 2] = glow
		lit = lit or (scatter + glow > 0)
	if lit:
		_image.set_data(Raster.GRID.x, Raster.GRID.y, false, Image.FORMAT_RGBA8, _broad_pixels)
		_image.resize(_size.x, _size.y, Image.INTERPOLATE_BILINEAR)
		_raster.pixels = _image.get_data()
	else:
		_raster.pixels.fill(0)
	return lit
