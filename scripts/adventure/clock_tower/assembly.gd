## 场内的标准件装配台，共享原生网格和金属材质，不持有全局资源。
extends RefCounted

## 编译后的静态网格库，只有打开钟楼场景才构造。
const PARTS: MeshLibrary = preload("res://assets/adventure/clock_tower/mechanism.res")
## 同一场内近景和井壁共享着色器，仅光照参数独立。
const METAL := preload("res://shaders/adventure/clock_tower/workshop.gdshader")
## 正面为 +Z 的车削件平放到机器顶面。
const UP := Basis(Vector3.RIGHT, -PI / 2.)
## 按名称查询不可变网格，避免每帧搜索资源。
var meshes: Dictionary[String, Mesh] = {}
## 归属当前镜头的材质。
var surface := ShaderMaterial.new()
## 可复用的坐标原点。
var pivot: Node3D

## 绑定 [param root] 的场景生命周期，[param near] 为真时启用战台反射。
func _init(root: Node3D, near: bool = false) -> void:
	pivot = root
	for id: int in PARTS.get_item_list(): # 预生成构件唯一名称。
		meshes[PARTS.get_item_name(id)] = PARTS.get_item_mesh(id)
	surface.shader = METAL
	surface.set_shader_parameter("carriage", near)

## 在 [param host] 的 [param at] 设置运动轴，局部坐标系取 [param frame]。
func axis(host: Node3D, at: Vector3, frame: Basis = Basis.IDENTITY) -> Node3D:
	var item := Node3D.new() # 刚性变换挂点。
	item.transform = Transform3D(frame, at)
	host.add_child(item)
	return item

## 将 [param id] 安装到 [param host] 的 [param at]，用 [param frame] 定向、[param size] 等比缩放。
func put(host: Node3D, id: String, at: Vector3, size: float = 1., frame: Basis = Basis.IDENTITY) -> MeshInstance3D:
	var item := MeshInstance3D.new() # 表面网格共享，变换独立。
	item.mesh = meshes[id]
	item.material_override = surface
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	item.transform = Transform3D(frame.scaled(Vector3.ONE * size), at)
	host.add_child(item)
	return item

## [param id] 沿两点 [param a] 至 [param b] 放置到 [param host]，截面半径 [param radius]。
func link(host: Node3D, id: String, a: Vector3, b: Vector3, radius: float) -> MeshInstance3D:
	var delta := b - a # 轴线方向及实际长度。
	var item := put(host, id, (a+b)*.5, 1., Basis(Quaternion(Vector3.UP, delta.normalized()))) # 沿局部 Y 轴伸长。
	item.scale = Vector3(radius,delta.length(),radius)
	return item

## [param id] 的一批静止零件合并绘制，[param poses] 采用 [param host] 的局部坐标。
## [param encoded] 只为有独立时区、预警或釉色的托盘启用实例数据。
func batch(host: Node3D, id: String, poses: Array[Transform3D], encoded: bool = false) -> MultiMeshInstance3D:
	var pieces := MultiMesh.new() # 每组共有同一物体与一个裁剪盒。
	pieces.transform_format = MultiMesh.TRANSFORM_3D
	pieces.mesh = meshes[id]
	pieces.use_custom_data = encoded
	pieces.instance_count = poses.size()
	for i: int in range(poses.size()): # 静态实例仅在装配时提交。
		pieces.set_instance_transform(i, poses[i])
	var group := MultiMeshInstance3D.new() # 场内持有，离开时与世界一同释放。
	group.multimesh = pieces
	group.material_override = surface
	group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(group)
	return group
