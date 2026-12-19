## 剧院里的小木工间。用若干条真实空间截面生成一件带有手绘色块的硬景。
## 接缝共享位置但允许换色。所有模型在装台时组好，演出中只动它们的刚体变换。
extends RefCounted

## 同一件道具共用一个三角面组。
var _tool := SurfaceTool.new()
## 当前道具已提交的平面数量。
var _count := 0

## 只处理不透明色板，透明与纹理用各自的材料。
func _init() -> void:
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)

## 将 [param a]、[param b]、[param c]、[param d] 这一个四边形装进模型。
## [param shade] 为下缘颜色，[param upper] 指定时沿竖面变色。
func face(a: Vector3, b: Vector3, c: Vector3, d: Vector3, shade: Color, upper := Color.TRANSPARENT) -> void:
	var top := shade if upper.a==0 else upper # 平涂与沿面褪色共用顶点色。
	_tool.set_color(shade)
	_tool.add_vertex(a)
	_tool.add_vertex(b)
	_tool.set_color(top)
	_tool.add_vertex(c)
	_tool.add_vertex(d)
	_tool.set_color(shade)
	_tool.add_vertex(a)
	_tool.set_color(top)
	_tool.add_vertex(c)
	_count += 1

## 连接两圈相同点数的轮廓 [param bottom]、[param top]。正面在第一条边，沿着周长循环使用 [param colors]。
func skin(bottom: PackedVector3Array, top: PackedVector3Array, colors: PackedColorArray) -> void:
	var n := bottom.size() # 尾端在本函数闭合，无需重复首点。
	for i: int in n: # 面间允许直接换色，保留版画边缘。
		var j := (i+1)%n # 闭回第一根立柱。
		face(bottom[i],bottom[j],top[j],top[i],colors[i%colors.size()])

## 以 [param ring] 对应的平面给凸多边形封口。[param col] 为盖面漆色。
func cap(ring: PackedVector3Array, col: Color) -> void:
	_tool.set_color(col)
	for j: int in range(2,ring.size()): # 围绕首点三角剖分。
		_tool.add_vertex(ring[0])
		_tool.add_vertex(ring[j-1])
		_tool.add_vertex(ring[j])
	_count += 1

## 封好模型，按颜色和几何位置合并顶点。没有面时不产生可挂载的资源。
func bake() -> ArrayMesh:
	if _count==0:
		return null
	_tool.index()
	return _tool.commit()

## 顶点颜色直接印在硬景上，双面着色允许向后翻开。可以传 [param tint] 作统一滤色。
static func paint(tint := Color.WHITE) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new() # 不加镜面高光和环境泛白。
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = tint
	return mat

## 把 [param shape] 和 [param paint_job] 配对挂在 [param mount] 上，返回之后用来表演的实体。
static func fit(mount: Node, shape: Mesh, paint_job: Material) -> MeshInstance3D:
	var model := MeshInstance3D.new() # 无阴影投射，厚度与背光按几何轮廓显现。
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.mesh = shape
	model.material_override = paint_job
	mount.add_child(model)
	return model
