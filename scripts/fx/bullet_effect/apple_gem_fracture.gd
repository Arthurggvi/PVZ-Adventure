## 将飞行中的苹果沿腰棱切成封闭双锥，大断块与溅射晶体都有自己的实体断面。
extends RefCounted

## 沿用果体的外轮廓，让相邻断面在碰撞瞬间仍能拼回原形。
const Art = preload("res://scripts/fx/bullet_effect/apple_gem_art.gd")
## 顶点 UV 按 64 像素分区。区号分别记录图元类型和三角形顶点序号，区内坐标是碎片质心。
const STRIDE := 64.0
## 在共享网格里标记外壳、果心和溅射断面，无需每个受击点分配实例参数。
enum Cut { BLOCK, CORE, SPLASH }
## 直击和溅射各保留一张只读网格。
static var _meshes: Dictionary[bool, ArrayMesh] = {}

## 将 [param points] 中的三角形写到 [param data]，以 [param pivot] 为翻滚中心。
## [param kind] 指定着色方式。顶点色存物空间法线和切面高度，保留正反面各自的高光。
static func _triangle(data: Array, points: Array[Vector3], pivot: Vector2, kind: Cut) -> void:
	var normal := (points[1] - points[0]).cross(points[2] - points[0]).normalized() # 由绕序确定外法线。
	var center := pivot.snappedf(1.0 / 64.0) # 消除 UV 分区平移产生的浮点尾差，避免同一颗碎片的顶点抽到不同轨迹。
	for i: int in 3: # 分离相邻面的顶点，避免棱角处插值磨平。
		var p := points[i] # 以像素计的局部坐标。
		data[0].append(Vector2(p.x, p.y))
		data[1].append(Color(normal.x * 0.5 + 0.5, normal.y * 0.5 + 0.5, normal.z * 0.5 + 0.5, 0.5 + p.z / 16.0))
		data[2].append(center + Vector2(kind, i) * STRIDE)

## 以 [param boundary] 围出的断口为腰棱，[param depth] 控制前后锥尖的厚度。将 [param kind]
## 类型的闭合碎片写入 [param data]，供光照使用每个断面的实际法线。
static func _crystal(data: Array, boundary: Array, depth: float, kind: Cut) -> void:
	var pivot := Vector2.ZERO # 同一颗碎片的所有面共用这条自旋轴。
	for point: Vector2 in boundary: # 从断口求取内部支点。
		pivot += point
	pivot /= boundary.size()
	var top := Vector3(0, 0, depth) # 前冠更陡。
	var base := Vector3(0, 0, -depth * 0.77) # 背面的切角较平。
	for i: int in boundary.size(): # 每条腰棱都由冠部和底部各使用一次。
		var a: Vector2 = boundary[i] - pivot # 断口边的首端。
		var b: Vector2 = boundary[(i + 1) % boundary.size()] - pivot # 断口边的末端。
		var start := Vector3(a.x, a.y, 0.0) # 腰棱位于局部零高面。
		var end := Vector3(b.x, b.y, 0.0) # 下一个顶点在最后一段回到起点。
		_triangle(data, [start, end, top], pivot, kind)
		_triangle(data, [end, start, base], pivot, kind)

## [param splash] 为真时沿同一条斜断口分成两块，直击则保留五块外壳和一块果心。各规格仅首次建网格。
static func mesh(splash: bool) -> ArrayMesh:
	if _meshes.has(splash):
		return _meshes[splash]
	var data := [[], [], []] # 平面顶点、法线及深度、图元及质心。
	if splash:
		var left := Vector2(-3.2, -8.5) # 溅射的小晶体沿斜面分开，两个断面共边。
		var right := Vector2(2.8, 7.3) # 另一端留出较宽的底面。
		_crystal(data, [left, Vector2(8.6, -5.4), Vector2(10, 2), right], 5.1, Cut.SPLASH)
		_crystal(data, [left, right, Vector2(-8.5, 5.4), Vector2(-10.4, -1.6)], 4.7, Cut.SPLASH)
	else:
		var edge := Art.GIRDLE # 直接从飞行果体取外沿，保留两肩和底部的双瓣。
		var a := Vector2(-1.3, -6.8) # 两瓣果肩之间的内裂点。
		var b := Vector2(7.4, -2.7) # 右肩下沿。
		var c := Vector2(4.3, 6.7) # 右下内裂点。
		var d := Vector2(-4.3, 7.1) # 左下内裂点。
		var e := Vector2(-7.8, -1.9) # 左肩下沿。
		_crystal(data, [edge[0], edge[1], edge[2], edge[3], b, a], 5.9, Cut.BLOCK)
		_crystal(data, [edge[3], edge[4], edge[5], edge[6], c, b], 6.6, Cut.BLOCK)
		_crystal(data, [edge[6], edge[7], edge[8], edge[9], edge[10], d, c], 5.4, Cut.BLOCK)
		_crystal(data, [edge[10], edge[11], edge[12], edge[13], e, d], 6.2, Cut.BLOCK)
		_crystal(data, [edge[13], edge[14], edge[15], edge[0], a, e], 5.6, Cut.BLOCK)
		_crystal(data, [a, b, c, d, e], 7.3, Cut.CORE)
	var arrays := [] # 所有三角形一次上传。
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector2Array(data[0])
	arrays[Mesh.ARRAY_COLOR] = PackedColorArray(data[1])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array(data[2])
	var result := ArrayMesh.new() # 包围盒覆盖着色器抛出和落回的完整位移。
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	result.custom_aabb = AABB(Vector3(-136, -148, -1), Vector3(272, 320, 2))
	_meshes[splash] = result
	return result
