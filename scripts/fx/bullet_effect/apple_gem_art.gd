## 宝石苹果的共享刻面网格、材质和飞行绘制。高光由实际翻滚姿态和周围的战场点光决定。
extends MeshInstance2D

## 同一着色器按矿物选择不同光学特征。
const CUT_SHADER := preload("res://shaders/adventure/apple_gem.gdshader")
## 材质索引、暗面、主色、火彩与环境投光色。命中碎晶和飞行果体共用一套矿物。
const STONES := {
	&"gold": [0, Color("9a3604"), Color("ffb508"), Color("fff999"), Color("ff9c16")],
	&"jade": [1, Color("003d34"), Color("00c968"), Color("a9ff9c"), Color("1bff8a")],
	&"agate": [2, Color("590521"), Color("ed1235"), Color("ff9e68"), Color("ff3217")],
	&"obsidian": [3, Color("06071a"), Color("31264d"), Color("739edb"), Color("7671ff")],
	&"aquamarine": [4, Color("043aa3"), Color("04c1ed"), Color("a2fffb"), Color("23ceff")],
	&"violet": [5, Color("310278"), Color("9541fa"), Color("f7a8ff"), Color("c04cff")],
	&"diamond": [6, Color("305587"), Color("bbebff"), Color("faffff"), Color("bbdeff")],
	&"opal": [7, Color("805eaf"), Color("ffc5da"), Color("fff6d9"), Color("ff74bc")],
}
## 一圈腰棱，保留果肩凹口、两侧弧度和底部的双瓣。
const GIRDLE := [Vector2(0,-10.8), Vector2(6,-14.2), Vector2(11.7,-13), Vector2(15.8,-8.2),
	Vector2(17.4,-1.5), Vector2(15.7,5.8), Vector2(11.2,12.8), Vector2(5.5,16.2),
	Vector2(-0.2,14.9), Vector2(-5.7,16.3), Vector2(-11.6,12.7), Vector2(-15.7,6.1),
	Vector2(-17.3,-0.8), Vector2(-15.5,-7.9), Vector2(-11.3,-12.8), Vector2(-6,-14.3)]
## 上腰面与台面错落排列，避免中心形成均匀的放射扇。
const CROWN := [Vector2(0,-8), Vector2(8.3,-8.7), Vector2(12.8,-1.6), Vector2(8.7,8.2),
	Vector2(0,11.7), Vector2(-9.8,8.2), Vector2(-12.9,-1.4), Vector2(-8.7,-8.7)]
## 朝向视点的台面。
const TABLE := [Vector2(-1.5,-5.8), Vector2(4.1,-5.2), Vector2(7.2,-0.6), Vector2(4.2,5.2),
	Vector2(-1.2,6.8), Vector2(-6.2,4.4), Vector2(-8.2,-0.6), Vector2(-5.5,-4.8)]
## 晶体共用只读几何与八份不可变材质。
static var _mesh: ArrayMesh
## 按实际发射的宝石惰性创建。
static var _materials: Dictionary[StringName, ShaderMaterial] = {}
## 每种矿物的梗叶和外沿各存一份不可变网格，整个飞行期间不重绘路径。
static var _trim: Dictionary[StringName, ArrayMesh] = {}

## 用 [param stone] 的切面色板创建 [param shader] 的材质，保证果体、尾迹和断面使用相同的矿物参数。
static func mineral_material(shader: Shader, stone: Array) -> ShaderMaterial:
	var finish := ShaderMaterial.new() # 各阶段仅在本材质上补充运动参数。
	finish.shader = shader
	finish.set_shader_parameter(&"mineral", stone[0])
	finish.set_shader_parameter(&"shadow_tint", stone[1])
	finish.set_shader_parameter(&"body_tint", stone[2])
	finish.set_shader_parameter(&"fire_tint", stone[3])
	return finish

## 为 [param kind] 装配共享果体网格与矿物材质。
func _init(kind: StringName) -> void:
	if _mesh == null:
		_mesh = _cut()
	if not _materials.has(kind):
		_materials[kind] = mineral_material(CUT_SHADER, STONES[kind])
		_trim[kind] = _build_trim(STONES[kind][1])
	mesh = _trim[kind]
	var fruit := MeshInstance2D.new() # 网格是视觉子节点，碰撞仍由原弹体持有。
	fruit.mesh = _mesh
	fruit.material = _materials[kind]
	fruit.show_behind_parent = true
	add_child(fruit)

## 将 [param a]、[param b]、[param c] 组成的面写入 [param data]。三顶点共享倾角，独立棱线坐标用于抗锯齿。
static func _facet(data: Array, a: Vector2, b: Vector2, c: Vector2) -> void:
	var index := floori(data[0].size() / 3.0) # 固定序号生成火彩，绝不消耗战斗随机数。
	var phase := fposmod(float(index) * 0.618034 + 0.27, 1.0) # 内部反光角。
	var normal := ((a + b + c) / 50.0).rotated(0.44 * (phase - 0.5)) # 侧面切角更陡。
	var packed := Color(normal.x * 0.5 + 0.5, normal.y * 0.5 + 0.5, phase) # 将切角打包进顶点色。
	data[0].append_array([a, b, c])
	data[1].append_array([packed, packed, packed])
	data[2].append_array([Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN])

## 静态构建腰棱、冠部和台面，一次绘制完整果实。
static func _cut() -> ArrayMesh:
	var data := [[], [], []] # 三角顶点、打包法线、重心坐标。
	for i: int in 8: # 相邻切边交替向内接合。
		var j := (i + 1) % 8 # 下一对冠部与台面顶点。
		var ridge: Vector2 = GIRDLE[2 * i + 1] # 腰棱尖顶。
		_facet(data, GIRDLE[2 * i], ridge, CROWN[i])
		_facet(data, CROWN[i], ridge, CROWN[j])
		_facet(data, ridge, GIRDLE[2 * j], CROWN[j])
		_facet(data, CROWN[i], CROWN[j], TABLE[i])
		_facet(data, TABLE[i], CROWN[j], TABLE[j])
		_facet(data, TABLE[i], TABLE[j], Vector2(-1.2, 0.6))
	var arrays := [] # 跨平台二维网格格式。
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector2Array(data[0])
	arrays[Mesh.ARRAY_COLOR] = PackedColorArray(data[1])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array(data[2])
	var body := ArrayMesh.new() # 仅在首次发射时分配。
	body.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return body

## [param line] 是轮廓折点，[param width] 是笔划宽度，[param ink] 是笔色。
## 将连续折线及两侧一个像素的抗锯齿边带写入 [param data]，闭合曲线共用首末接头。
static func _stroke(data: Array, line: PackedVector2Array, width: float, ink: Color) -> void:
	var closed := line[0] == line[-1] # 封闭的果体和叶片需要首末同向。
	var transparent := Color(ink, 0.0) # 最外缘线性降到全透明。
	var pen := width * 0.5 # 以路径为中心向两侧展开。
	for i: int in line.size(): # 每个接头只有一组顶点，转角不会叠色。
		var p := line[i] # 当前笔划中心。
		var prev := line[-2] if closed and i == 0 else line[maxi(i - 1, 0)] # 前一段端点。
		var next := line[1] if closed and i == line.size() - 1 else line[mini(i + 1, line.size() - 1)] # 后一段端点。
		var axis := p.direction_to(next) + prev.direction_to(p) # 相邻线段的角平分方向。
		var normal := axis.orthogonal().normalized() # 折点向外的法线。
		var index: int = data[0].size() # 每截外缘、实色和内缘顶点的起始下标。
		data[0].append_array([p - normal * (pen + 0.5), p - normal * (pen - 0.5), p + normal * (pen - 0.5), p + normal * (pen + 0.5)])
		data[1].append_array([transparent, ink, ink, transparent])
		if i > 0:
			for j: int in 3: # 依次连接外缘、实线、内缘。
				var k := index + j # 当前窄条的起点。
				data[2].append_array([k - 4, k, k + 1, k - 4, k + 1, k - 3])

## 让金色梗、双面叶片和 [param shade] 着色的果体轮廓只提交一份几何，保留原先的前后遮挡。
static func _build_trim(shade: Color) -> ArrayMesh:
	var data := [[], [], []] # 顶点、颜色和三角形索引。
	_stroke(data, PackedVector2Array(GIRDLE + [GIRDLE[0]]), 1.8, shade.darkened(0.45))
	var stem := PackedVector2Array([Vector2(0,-10), Vector2(1,-14.6), Vector2(4.8,-18.7)]) # 茎从肩部凹口伸出。
	_stroke(data, stem, 4.0, Color("352131"))
	_stroke(data, stem, 1.9, Color("edb14b"))
	var leaf := PackedVector2Array([Vector2(0,-13), Vector2(-4,-13.8), Vector2(-10.8,-20.9), Vector2(-4,-20), Vector2(-0.8,-17)]) # 保留叶片原来的折角。
	for side: int in 2: # 叶片上表面遮住底色的右半部。
		var face := leaf if side == 0 else PackedVector2Array([leaf[0], leaf[2], leaf[3], leaf[4]]) # 分别铺设底色和亮面。
		var base: int = data[0].size() # 局部索引转到同一张网格。
		for point: Vector2 in face: # 两面共享叶片角点，保留各自色调。
			data[0].append(point)
			data[1].append(Color("148e64") if side == 0 else Color("90f67b"))
		for j: int in Geometry2D.triangulate_polygon(face): # 沿多边形内侧剖分。
			data[2].append(base + j)
	leaf.append(leaf[0])
	_stroke(data, leaf, 1.3, Color("10373a"))
	var arrays := [] # 二维索引网格。
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector2Array(data[0])
	arrays[Mesh.ARRAY_COLOR] = PackedColorArray(data[1])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array(data[2])
	var trim := ArrayMesh.new() # 与切面分开，梗叶沿用普通精灵光照。
	trim.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return trim
