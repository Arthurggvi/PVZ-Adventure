## 乔的天空裂口、多束体积柱和真实桥面接触；四路原演出逐项保留，额外道路沿同型扩展。
extends Node2D
## 既有无纹理三角形批，不增离屏目标。
const Geometry = preload("res://scripts/character/zombie_boss/john/barrage_geometry.gd")
## 本招固定几何的接触缓存与冲击绘制。
const Impact = preload("res://scripts/character/zombie_boss/joe/summon_impact.gd")
## 原生落地时钟，与真实巨人及cue共用。
const Timing = preload("res://scripts/character/zombie_boss/joe/joe_action_timing.gd")
## 各柱共用程序，尺寸和时钟由真实脚点给出。
const COLUMN_SHADER: Shader = preload("res://shaders/character/joe/summon_column.gdshader")
## 局部翻卷云层，不采屏幕或贴图。
const CANOPY_SHADER: Shader = preload("res://shaders/character/joe/summon_canopy.gdshader")
## 单块云层的有界裂口槽；超出时另开同型局部云块，不截断合法道路。
const CLOUD_SLOTS: int = 8
## 总控每帧更新的真实锚点，只读同一个字典。
var _context: Dictionary = {}
## 全部接触几何在一个批次内提交。
var _geometry: Geometry = Geometry.new()
## 确定性环段与碎屑先准备，持续帧不重复计算随机发射参数。
var _impact: Impact = Impact.new()
## 每条合法道路对应一根原生绘制柱。
var _columns: Array[Polygon2D] = []
## 柱体材质与尺寸缓存，不逐帧重建固定四边形。
var _materials: Array[ShaderMaterial] = []
## 最近一次提交的柱宽高，实际脚点改变才更新拓扑。
var _sizes: PackedVector2Array = PackedVector2Array()
## 每八路共用一块有限云层，原四路仍只有一块。
var _clouds: Array[ColorRect] = []
## 各块独立的八槽参数，互不复用可变数组。
var _cloud_slots: Array[Array] = []
## 当前各路裂口的世界位置、开合和相位。
var _rifts: Array[Vector4] = []
## 最多四个当前最强的真实接触光源。
var _sources: Array[Vector4] = []
## 停止后不再读取当招上下文。
var _active: bool = false

## [param ctx] 为原生共享锚点；所有节点和缓存只归本次动作所有。
func configure(ctx: Dictionary) -> void:
	stop(); _context = ctx; _active = true; visible = true
	var points: PackedVector2Array = ctx.get("summon_points", PackedVector2Array()) # 原四路及额外合法道路。
	var blend: CanvasItemMaterial = CanvasItemMaterial.new() # 接触光加法混合，柱和云使用自身体积材质。
	blend.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD; material = blend
	_sizes.resize(points.size()); _rifts.resize(points.size()); _impact.prepare(points.size())
	for index: int in points.size(): # 每条道路保留完整柱体，没有降密度替身。
		var column: Polygon2D = Polygon2D.new() # 固定绘制节点，不是视口。
		var shader: ShaderMaterial = ShaderMaterial.new() # 本路独立包络。
		shader.shader = COLUMN_SHADER; shader.set_shader_parameter("seed", float(index) * 2.71)
		column.material = shader; column.z_index = -9; add_child(column)
		_columns.append(column); _materials.append(shader)
		if index % CLOUD_SLOTS == 0:
			var cloud: ColorRect = ColorRect.new() # 只覆盖本组裂口附近。
			var cloud_material: ShaderMaterial = ShaderMaterial.new() # 同一云层程序的独立参数。
			var slots: Array[Vector4] = [] # 当前块自己的固定槽，避免相互覆盖。
			slots.resize(CLOUD_SLOTS); slots.fill(Vector4.ZERO)
			cloud_material.shader = CANOPY_SHADER; cloud.material = cloud_material
			cloud.mouse_filter = Control.MOUSE_FILTER_IGNORE; cloud.z_index = -10
			add_child(cloud); _clouds.append(cloud); _cloud_slots.append(slots)
	sample(0.0)

## [param t] 为原完整动作秒数；前四路2.02/2.18/2.36/2.54秒完全不变。
func sample(t: float) -> void:
	if not _active: return
	_geometry.clear(); _sources.clear(); _rifts.fill(Vector4.ZERO)
	var points: PackedVector2Array = _context.get("summon_points", PackedVector2Array()) # 与真实巨人共用脚点。
	var bounds: Rect2 = _context.get("bounds", Rect2()) # 可见世界范围。
	var unit: float = float(_context.get("fx_height", 290.0)) / 290.0 # 本体270不缩小原290特效。
	for index: int in mini(points.size(), _columns.size()): # 不新增落点或事件。
		var point: Vector2 = points[index] # 真实桥面接触点。
		var age: float = t - Timing.summon_land_time(index) # 原生落地局部秒数。
		var top: float = minf(bounds.position.y + (30.0 + 13.0 * index) * unit, point.y - 90.0 * unit) # 保留原裂口高度。
		var opening: float = smoothstep(0.86 + index * 0.065, 1.35 + index * 0.065, t) * (1.0 - smoothstep(0.22, 0.76, age)) # 原开合窗口。
		_column(index, point, top, t, age, opening, unit)
		_rifts[index] = Vector4(point.x, top, opening, float(index) * 2.71)
		if opening > 0.004:
			var pool: float = opening * smoothstep(0.93 + index * 0.06, 1.58 + index * 0.06, t) # 光先落到桥面，真实演员随后落地。
			_geometry.glow(point, Vector2(142.0, 23.0) * unit, Color(0.48, 0.74, 1.0), pool * 0.42)
			_geometry.glow(point, Vector2(74.0, 9.0) * unit, Color(0.90, 0.97, 1.0), pool * 0.58)
		if age >= 0.0 and age < 1.15: _impact.draw(_geometry, point, age, index, unit)
		var gain: float = opening * 0.42 + (exp(-age * 7.5) * 1.75 if age >= 0.0 else 0.0) # 宽柱持续散射照到真实演员，落地主峰和衰减不变。
		if gain > 0.004: _offer_light(Vector4(point.x, point.y, 300.0 * unit, gain))
	_sample_clouds(t, bounds, unit); queue_redraw()

## [param index]定位固定柱；[param point]/[param top]为真实脚点与裂口。
## [param t]/[param age]为动作及落地秒数，[param opening]为原包络，[param unit]为世界倍率。
func _column(index: int, point: Vector2, top: float, t: float, age: float, opening: float, unit: float) -> void:
	var size: Vector2 = Vector2(320.0 * unit, maxf(80.0, point.y - top)) # 保留五束内部光，宽软雾鞘不再挤成灰白平行长条。
	var column: Polygon2D = _columns[index] # 复用节点和参数，巨人位于柱前。
	column.position = Vector2(point.x, top); column.visible = opening > 0.004
	if _sizes[index] != size:
		_sizes[index] = size
		column.polygon = PackedVector2Array([Vector2(-size.x * 0.5, 0.0), Vector2(size.x * 0.5, 0.0), Vector2(size.x * 0.5, size.y), Vector2(-size.x * 0.5, size.y)])
		_materials[index].set_shader_parameter("dimensions", size)
	if not column.visible: return
	_materials[index].set_shader_parameter("clock", t)
	_materials[index].set_shader_parameter("intensity", opening)
	_materials[index].set_shader_parameter("reach", smoothstep(0.93 + index * 0.06, 1.58 + index * 0.06, t))
	_materials[index].set_shader_parameter("impact", exp(-age * 9.0) if age >= 0.0 else 0.0)

## [param t]使用原时钟；[param bounds]只剔除视野外片元，[param unit]维持原世界尺度。
func _sample_clouds(t: float, bounds: Rect2, unit: float) -> void:
	for group: int in _clouds.size(): # 原四路只执行一次，不新增离屏合成。
		var area: Rect2 = Rect2() # 当前仍打开裂口的真实联合范围。
		var slots: Array = _cloud_slots[group] # 每块自己的八槽数组。
		slots.fill(Vector4.ZERO)
		for slot: int in CLOUD_SLOTS: # 额外道路按相同组扩展，首四路时刻不变。
			var index: int = group * CLOUD_SLOTS + slot # 本组对应的真实道路。
			if index >= _rifts.size(): break
			var rift: Vector4 = _rifts[index] # 真实裂口与当前开合。
			slots[slot] = rift
			if rift.z <= 0.003: continue
			var patch: Rect2 = Rect2(Vector2(rift.x, rift.y) - Vector2(290.0, 132.0) * unit, Vector2(580.0, 334.0) * unit) # 大云团与下垂散射拥有完整柔边，仍按世界范围局部绘制。
			area = area.merge(patch) if area.has_area() else patch
		area = area.intersection(bounds.grow(24.0 * unit))
		var cloud: ColorRect = _clouds[group] # 固定局部矩形，HUD仍由原画布层遮挡。
		cloud.visible = area.has_area()
		if not cloud.visible: continue
		cloud.position = area.position; cloud.size = area.size
		var shader: ShaderMaterial = cloud.material as ShaderMaterial # 只更新有界云层参数。
		shader.set_shader_parameter("rect_origin", area.position); shader.set_shader_parameter("rect_size", area.size)
		shader.set_shader_parameter("world_unit", unit); shader.set_shader_parameter("clock", t)
		shader.set_shader_parameter("rifts", slots)

## [param source]为真实世界源；超过四路时保留当前最强接触，不挤掉落地主峰。
func _offer_light(source: Vector4) -> void:
	if _sources.size() < 4: _sources.append(source); return
	var weakest: int = 0 # 有界四槽中贡献最弱的来源。
	for index: int in range(1, 4):
		if _sources[index].w < _sources[weakest].w: weakest = index
	if source.w > _sources[weakest].w: _sources[weakest] = source

## 返回原共享光场契约的最多四个银蓝源。
func lights() -> Array[Vector4]:
	return _sources

## 完成、打断或离场时清空本次固定节点和缓存，不改共享锚点。
func stop() -> void:
	_active = false; visible = false; _geometry.clear(); _sources.clear(); _impact.clear()
	for column: Polygon2D in _columns: # 只释放本招各路柱体。
		if is_instance_valid(column): column.hide(); column.material = null; column.queue_free()
	for cloud: ColorRect in _clouds: # 原四路一块，额外道路块同样随动作释放。
		if is_instance_valid(cloud): cloud.hide(); cloud.material = null; cloud.queue_free()
	_columns.clear(); _materials.clear(); _clouds.clear(); _cloud_slots.clear(); _rifts.clear()
	_sizes = PackedVector2Array(); _context = {}; material = null; queue_redraw()

## 前景一次提交实际脚点的闪光、气浪和碎屑。
func _draw() -> void:
	_geometry.flush(self)

## 直接删除表现根也归还所有局部资源。
func _exit_tree() -> void:
	stop()
