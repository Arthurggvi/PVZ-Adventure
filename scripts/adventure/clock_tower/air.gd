## 时尘与火星。只创建两套材质，每个喷口由一组实例产生，不使用场景级粒子物理。
extends RefCounted

## 立体微粒的形状和轨迹。
const MOTES := preload("res://shaders/adventure/clock_tower/motes.gdshader")
## 共享的发光薄片。
var quad := QuadMesh.new()
## 随升降台更新的空气微粒。
var powder := ShaderMaterial.new()
## 熔炼层的烟火。
var sparks := ShaderMaterial.new()
## 空气微粒的显示开关，随可选特效启停。
var fields: Array[MultiMeshInstance3D] = []

## 将 [param hall] 的微粒附着到井筒和六个炉口。
func _init(hall: Node3D) -> void:
	quad.size = Vector2.ONE*2.
	powder.shader = MOTES
	sparks.shader = MOTES
	sparks.set_shader_parameter("furnace",true)
	_field(hall,powder,1360)

## 在 [param bank] 的 [param at] 炉壁上安装火星喷口。
func furnace(bank: Node3D, at: Vector3) -> void:
	var vent := _field(bank,sparks,196) # 与上方的原晶、炉口同一坐标系。
	vent.position = at

## [param parent] 上的一批四边形。[param surface] 控制运动方式，[param count] 为总量。
func _field(parent: Node3D, surface: ShaderMaterial, count: int) -> MultiMeshInstance3D:
	var batch := MultiMesh.new() # 位置直接由实例号、节拍和标高解算。
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = quad
	batch.instance_count = count
	for i: int in range(count): # 初始化单位坐标。
		batch.set_instance_transform(i,Transform3D.IDENTITY)
	var node := MultiMeshInstance3D.new() # 特效不用阴影，也不写深度。
	node.multimesh = batch
	node.material_override = surface
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3(-68.,-57.,-65.),Vector3(136.,104.,79.))
	fields.append(node)
	parent.add_child(node)
	return node

## [param reduced] 选择精简时连同实例提交通路一并关闭。
func set_reduced(reduced: bool) -> void:
	for field: MultiMeshInstance3D in fields: # 按节点停绘，不能隐藏实际炉体。
		field.visible = not reduced

## [param seconds] 为音乐节拍，[param height] 是井内高度，均以场景局部坐标为准。
func advance(seconds: float, height: float) -> void:
	fields[0].position.y = height
	sparks.set_shader_parameter("beat",seconds)
	powder.set_shader_parameter("beat",seconds)
	powder.set_shader_parameter("altitude",height)
