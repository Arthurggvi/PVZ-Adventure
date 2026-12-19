## 战场画布使用的抗锯齿圆盘、圆弧与线段索引。全局只保留数学模板，网格由请求它的战场持有。
extends RefCounted

## 原有实心光圈的轮廓分段数。终点也保留，保证首尾与原始角度采样一致。
const DISC_SEGMENTS: int = 64
## 对应 Godot 4.7 二维实心圆的抗锯齿边宽，单位为画布像素。
const DISC_FEATHER: float = 1.25
## 光圈共用单位方向，半径、落点和颜色仍逐次计算。
static var _disc_rays := PackedVector2Array()
## 圆心扇形及外圈的绘制顺序。两个区域共用内缘顶点。
static var _disc_indices := PackedInt32Array()


## 首次绘制时建立一次方向和三角形索引，不持有任何弹体、贴图或逐帧网格。
static func _prepare_disc() -> void:
	var step: float = Vector2(TAU / DISC_SEGMENTS, 0.0).x # 原生画布的角度步长与向量分量使用相同精度。
	var center: int = DISC_SEGMENTS + 1 # 圆心紧接全部内缘点。
	for vertex: int in center: # 首尾各保留一个顶点。
		_disc_rays.append(Vector2.from_angle(step * vertex))
	for segment: int in DISC_SEGMENTS: # 先画实心区域。
		_disc_indices.append_array(PackedInt32Array([center, segment, segment + 1]))
	for segment: int in DISC_SEGMENTS: # 再沿原顺序连接抗锯齿边缘。
		var outer: int = center + 1 + segment # 该段外缘起点。
		_disc_indices.append_array(PackedInt32Array([segment, outer, segment + 1, segment + 1, outer, outer + 1]))

## 返回扇形和渐隐边索引的独立副本，弹面追加的轮廓不能写回公共光圈。
static func copy_disc_indices() -> PackedInt32Array:
	if _disc_rays.is_empty():
		_prepare_disc()
	return _disc_indices.duplicate()

## 以 [param center] 和 [param radius] 生成原生实心圆顶点。仅用于边宽固定的常规半径。
static func disc_vertices(center: Vector2, radius: float) -> PackedVector2Array:
	if _disc_rays.is_empty():
		_prepare_disc()
	var inner: float = Vector2(radius, 0.0).x - DISC_FEATHER * 0.25 # 与画布半径相同的单精度输入。
	var outer: float = Vector2(inner, 0.0).x + DISC_FEATHER # 保留内缘的舍入顺序。
	var vertices: PackedVector2Array = Transform2D(Vector2(inner, 0), Vector2(0, inner), center) * _disc_rays # 内缘。
	vertices.append(center)
	vertices.append_array(Transform2D(Vector2(outer, 0), Vector2(0, outer), center) * _disc_rays)
	return vertices

## 返回与 [method disc_vertices] 同序的颜色，外沿仅将 [param tint] 的透明度降至零。
static func disc_colors(tint: Color) -> PackedColorArray:
	var colors := PackedColorArray() # 圆心和内缘使用同一颜色。
	colors.resize(DISC_SEGMENTS + 2)
	colors.fill(tint)
	var outer := PackedColorArray() # 透明外缘。
	outer.resize(DISC_SEGMENTS + 1)
	outer.fill(Color(tint, 0.0))
	colors.append_array(outer)
	return colors


## 取一圈单位方向供封闭色带使用，首尾不重复。返回独立切片，调用者可长期保存。
static func ring_rays() -> PackedVector2Array:
	if _disc_rays.is_empty():
		_prepare_disc()
	return _disc_rays.slice(0, DISC_SEGMENTS)


## 在 [param canvas] 上将 [param center] 处半径 [param radius]、颜色 [param tint] 的实心光圈和渐隐边合为一次提交。
## 极小光圈沿用原生的变宽边缘。保留画布局部坐标，避免独立网格的矩阵变换造成采样差异。
static func draw_disc(canvas: CanvasItem, center: Vector2, radius: float, tint: Color) -> void:
	if radius < DISC_FEATHER * 0.25 + 0.5:
		canvas.draw_circle(center, radius, tint, true, -1.0, true)
		return
	var vertices: PackedVector2Array = disc_vertices(center, radius) # 首次生成时同时准备共享索引。
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), _disc_indices, vertices, disc_colors(tint))


## 返回半径 [param radius] 像素的固定光斑网格，顶点色只存不透明白、透明白，实际色仍逐次调制。
static func light_mesh(radius: float) -> ArrayMesh:
	var vertices := disc_vertices(Vector2.ZERO, radius) # 同一套 64 段轮廓和羽化。
	var arrays := [] # 顶点、索引、顶点色一并上传。
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = _disc_indices
	arrays[Mesh.ARRAY_COLOR] = disc_colors(Color.WHITE)
	var light := ArrayMesh.new() # 由画布持有到这一局退场。
	light.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return light


## 把相对位置和颜色固定的多个圆盘合并到一张网格，按原顺序叠色。颜色使用八位通道。
## [param offsets] 是各层的局部圆心，[param radii] 是半径，[param tints] 是色表，三者一一对应。
static func stacked_mesh(offsets: PackedVector2Array, radii: PackedFloat32Array, tints: PackedColorArray) -> ArrayMesh:
	assert(not offsets.is_empty() and offsets.size() == radii.size() and radii.size() == tints.size())
	var vertices := PackedVector2Array() # 以整个零件的局部原点为准。
	var colors := PackedColorArray() # 每层保留原色的半透明边。
	var indices := PackedInt32Array() # 由下到上提交，留在同一绘制指令内。
	for layer: int in offsets.size(): # 每个样式首次使用时装配一次。
		var base := vertices.size() # 当前实心圆的第一个顶点。
		vertices.append_array(disc_vertices(offsets[layer], radii[layer]))
		colors.append_array(disc_colors(tints[layer]))
		for vertex: int in _disc_indices: # 内缘、圆心、外缘顺序与单圆面相同。
			indices.append(base + vertex)
	var arrays := [] # 不附带纹理或材质。
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	arrays[Mesh.ARRAY_COLOR] = colors
	var piece := ArrayMesh.new() # 只由使用它的战场持有。
	piece.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return piece


## 返回固定圆弧的内外缘网格，供同一战场的盾光和秒针旋转复用。[param radius] 和 [param width] 使用画布像素。
## [param sweep] 是顺时针弧度，[param count] 含两端点。仅接受小于半圆、线宽不超过 2.5 像素的细弧。
static func arc_mesh(radius: float, sweep: float, count: int, width: float) -> ArrayMesh:
	var vertices := PackedVector2Array() # 每个采样点保留线芯和内外两道透明边。
	var colors := PackedColorArray() # 白色载体，实际色和透明度由绘制者传入。
	var indices := PackedInt32Array() # 只建立一次的三角形拓扑。
	var step := sweep / (count - 1) # 端点之间的中心角。
	var inner := width * .25 # 细线补偿后的半宽。
	var outer := inner + DISC_FEATHER * minf(1., inner * 2.) # 随线芯收窄的抗锯齿边宽。
	for row: int in range(-1, count + 1): # 首末各增加一行透明端帽。
		var index := clampi(row, 0, count - 1) # 本截面实际所在的弧线节点。
		var angle := step * index # 以正横轴为零角。
		var normal := Vector2.from_angle(angle) # 圆弧上该点的外法线。
		var center := normal * radius # 圆弧的中心线。
		if index == 0 or index == count - 1:
			normal = Vector2.from_angle(angle + step * (.5 if index == 0 else -.5))
		else:
			normal /= cos(step * .5)
		var cap := index != row # 端帽法线沿首末线段的切向延伸。
		if cap:
			center += normal.orthogonal() * ((outer - inner) * (1. if row < 0 else -1.))
		vertices.append(center - normal * outer)
		vertices.append(center - normal * inner)
		vertices.append(center + normal * inner)
		vertices.append(center + normal * outer)
		for column: int in 4: # 中间两点着色，外框与端帽留透明白。
			colors.append(Color(1., 1., 1., 0. if cap or column == 0 or column == 3 else 1.))
	append_strip_indices(indices, 0, count)
	var arrays := [] # 按原始绘制顺序提交，网格不保存战场颜色。
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var sweep_mesh := ArrayMesh.new() # 生命周期跟随具体使用者。
	sweep_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return sweep_mesh


## 连接有透明端帽的四列抗锯齿色带，将三角形追加到 [param indices]。
## [param base] 是首行起点，[param count] 是不含两行端帽的截面数，至少为二。
static func append_strip_indices(indices: PackedInt32Array, base: int, count: int) -> void:
	for row: int in count + 1: # 连接前一截面，四个角用内侧实心点作为对角。
		for strip: int in 3: # 内沿、线芯和外沿。
			var first := base + row * 4 + strip # 当前四边形首点。
			if (row == 0 and strip == 2) or (row == count and strip == 0):
				indices.append_array(PackedInt32Array([first, first + 1, first + 4, first + 4, first + 1, first + 5]))
			else:
				indices.append_array(PackedInt32Array([first, first + 1, first + 5, first + 5, first + 4, first]))
