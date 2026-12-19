## 杨桃着弹、射程余光、转向和贯穿共用的网格和逐帧数据。遇到陨星、折射等其他内容时分段提交，保留原叠色顺序。
extends RefCounted

## 与动态画布共用同一套抗锯齿边缘。
const Disc := preload("res://scripts/fx/canvas_disc.gd")
## 与材质的逐弹参数表同长。叠色分段复用同一组全局编号。
const CAPACITY := 72
## 转职拖尾的最大世界像素长度，更长的自定义尾迹仍用原生画布。
const MAX_TRAIL := 52.0
## 着弹在任意方向至多伸出 52 像素并附有描边，给边界保留余量。
const EDGE_MARGIN := 70.0
## 默认画布的 UV 在 0 到 1 之间。顶点程序只展开本类标记的实例。
const IMPACT_UV := 32.0
## 着弹材质的配色表容量。超出时仍可按原画布逐层绘制。
const PAINT_COUNT := 12
## 第三个分量通常记录星身半径。用负值标记没有星身的四片贯穿闪光。
const CONTACT := -1.0
## 六段瞄准转向弧。
const TURN := -2.0
## 与原画布使用同一色调、透明度和混合顺序。
var surface := ShaderMaterial.new()
## 余辉、入射角或闪光距离、星身半径或短效标记、配色索引。射程耗尽时将配色 i 记作 -1 - i。
var poses := PackedColorArray()
## 碰撞点和星身旋转轴。转弯时后两项为出射方向。
var frames := PackedColorArray()
## 真实弹色及尾长只登记一次。
var _tones := PackedColorArray()
## 有旋转星身的两种退场共用本局的完整轮廓。
var _shape: ArrayMesh
## 贯穿闪光与转角只需要短线和一个光圈，不复制着弹碎片和外沿。
var _glow: ArrayMesh
## 各段独立保存实例和裁剪范围，同帧其他绘制命令不会改写它们。
var _runs: Array[MultiMesh] = []
## 记录已交给每个实例段的首个收据编号。
var _offsets := PackedInt32Array()


## [param star] 和 [param core] 是星身顶点与含圆盘的索引。[param rays] 和 [param rings] 是冲击圈的单位方向与索引。
func _init(star: PackedVector2Array, core: PackedInt32Array, rays: PackedVector2Array, rings: PackedInt32Array) -> void:
	poses.resize(CAPACITY)
	frames.resize(CAPACITY)
	surface.shader = load("res://shaders/adventure/starfruit_impact.gdshader") as Shader
	if surface.shader == null:
		return
	_shape = _model(false, star, core, rays, rings)
	_glow = _model(true, star, core, rays, rings)


## [param brief] 为真仅画短线与光晕。完整模型使用 [param star] 和 [param core] 的星身及圆心，
## 附加 [param rays] 和 [param rings] 所给的同心边。返回整局共享的不可变几何。
static func _model(brief: bool, star: PackedVector2Array, core: PackedInt32Array, rays: PackedVector2Array, rings: PackedInt32Array) -> ArrayMesh:
	var vertices := PackedVector2Array() # 线段网格或圆周单位向量。
	var roles := PackedVector2Array() # 第一轴为部件，第二轴区分其他画布命令。
	var indices := PackedInt32Array() # 像素叠色由索引顺序决定。
	var lines := 6 if brief else 9 # 退场是两根拖尾和七枚亮片，转角使用六条线。
	for part: int in lines: # 固定轮廓线芯的方向与长度在顶点阶段展开。
		Disc.append_strip_indices(indices, vertices.size(), 2)
		for row: int in 4: # 包括两端的抗锯齿端帽。
			for column: int in 4: # 两条实线外侧各有一条透明边。
				vertices.append(Vector2(column, row))
				roles.append(Vector2(part, IMPACT_UV))
		if part == (5 if brief else 1):
			var base := vertices.size() # 贯穿和拐点在全部短线上放光晕，撞击在尾迹之后、碎片之前。
			var disk := Disc.copy_disc_indices() if brief else core # 撞击同时提交实心星面。
			for corner: int in disk: # 与原画布同序。
				indices.append(base + corner)
			var unit := Disc.disc_vertices(Vector2.ZERO, 1.0 + Disc.DISC_FEATHER * 0.25).slice(0, Disc.DISC_SEGMENTS + 1) # 保留闭合处的最后一个采样。
			for edge: int in 2: # 共享相同的角度，宽度在顶点阶段应用。
				vertices.append_array(unit)
				for _point: int in unit.size(): # 两圈顶点按各自的角色平移。
					roles.append(Vector2(9 + edge, IMPACT_UV))
				if edge == 0:
					vertices.append(Vector2.ZERO)
					roles.append(Vector2(9, IMPACT_UV))
			if not brief:
				vertices.append_array(star)
				for _point: int in star.size(): # 星角是唯一随弹身自转的部位。
					roles.append(Vector2(11, IMPACT_UV))
	if not brief:
		var first := vertices.size() # 同心色带在所有碎光上层。
		for index: int in rings: # 沿用画布色带的图元顺序。
			indices.append(first + index)
		for edge: int in 4: # 两条不透明边，外沿和内沿。
			vertices.append_array(rays)
			for _point: int in rays.size(): # 局部方向不随入射角旋转。
				roles.append(Vector2(12 + edge, IMPACT_UV))
	var arrays := [] # 画布位置和旋转取自逐帧数据。
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = roles
	arrays[Mesh.ARRAY_INDEX] = indices
	var shape := ArrayMesh.new() # 每种轮廓仅建一次，以后由各段复用。
	shape.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return shape


## 返回 [param tint] 与 [param trail] 对应的配色编号。遇到额外配色时由原画布兜底。
func paint(tint: Color, trail: float) -> int:
	var key := Color(tint, trail) # 亮度随时间设置，第四通道只记录长度。
	var index := _tones.find(key) # 同色同尾长的收据允许跨帧复用。
	if index >= 0 or _tones.size() >= PAINT_COUNT:
		return index
	_tones.append(key)
	var palette := _tones.duplicate() # 着色器数组长度恒定。
	palette.resize(PAINT_COUNT)
	surface.set_shader_parameter("paint", palette)
	return _tones.size() - 1


## 返回本帧第 [param slot] 个连续段，起于 [param first]，共有 [param count] 颗同层星弹。
## [param brief] 在贯穿与转角使用较小的轮廓。按次序申请并在本局复用，容量上限同 [constant CAPACITY]。
func block(slot: int, count: int, first: int, brief: bool = false) -> MultiMesh:
	if slot == _runs.size():
		var stack := MultiMesh.new() # 最多随画布的效果预算增长。
		stack.transform_format = MultiMesh.TRANSFORM_2D
		stack.use_custom_data = true
		_runs.append(stack)
		_offsets.append(-1)
	var result := _runs[slot] # 同一个提交段可复用上一帧容量。
	var mesh := _glow if brief else _shape # 只有分段类型改变时才更新网格。
	if result.mesh != mesh:
		result.mesh = mesh
	if result.instance_count < count:
		result.instance_count = mini(CAPACITY, nearest_po2(count))
		_offsets[slot] = -1
		for index: int in result.instance_count: # 落点由顶点阶段在画布坐标中计算。
			result.set_instance_transform_2d(index, Transform2D.IDENTITY)
	if _offsets[slot] != first:
		_offsets[slot] = first
		for index: int in result.instance_count: # 一次填写该段所有可用的收据编号。
			result.set_instance_custom_data(index, Color(mini(first + index, poses.size() - 1), 0.0, 0.0, 0.0))
	result.visible_instance_count = count
	return result


## 在 [param canvas] 的可见中心提交完全消隐的一个实例，使用与真实命中相同的混合和提交方式。
func prime(canvas: CanvasItem) -> void:
	var view := canvas.get_global_transform_with_canvas() # 使用实际视口，在缩放为零时等真实命中再提交。
	if is_zero_approx(view.determinant()):
		return
	var at := view.affine_inverse() * canvas.get_viewport_rect().get_center() # 该画布中的视口中心。
	var first := block(0, 1, 0) # 不产生任何可见像素或碰撞。
	frames[0] = Color(at.x, at.y, 1.0, 0.0)
	poses[0] = Color(0.0, 0.0, 0.0, 0.0)
	flush()
	present(canvas, first, Rect2(at, Vector2.ZERO))


## 按整段 [param bounds] 扩出拖尾和透明边的可见范围，再将 [param hits] 交给 [param canvas]。
func present(canvas: CanvasItem, hits: MultiMesh, bounds: Rect2) -> void:
	var clip := bounds.grow(EDGE_MARGIN) # 保留最长 52 像素的尾迹。
	hits.custom_aabb = AABB(Vector3(clip.position.x, clip.position.y, -1.0), Vector3(clip.size.x, clip.size.y, 2.0))
	canvas.draw_multimesh(hits, null)


## 当帧全部实例共用两次参数更新，角度和透明度按单精度上传。
func flush() -> void:
	surface.set_shader_parameter("poses", poses)
	surface.set_shader_parameter("frames", frames)
