## P1 箱庭的空间与交互验证；纯几何占位资产不属于正式美术。
extends Node3D

## 花盆的可替换模型装配定义。
@export var pot_definition: HomeAssetDefinition
## 临时骨骼角色的可替换模型装配定义。
@export var resident_definition: HomeAssetDefinition
## 家具的可替换模型装配定义。
@export var seat_definition: HomeAssetDefinition
## 场景内一次性共享材质，不创建全局缓存。
var _materials: Dictionary[Color, StandardMaterial3D] = {}

## 建立有限体积的箱庭和固定位置；原型不登记任何玩家资产。
func _ready() -> void:
	_box(Vector3(0, -0.38, 0), Vector3(10, 0.7, 7), Color("#a99576"))
	_box(Vector3(0, 0, 0), Vector3(10, 0.1, 7), Color("#92ad80"))
	_box(Vector3(-2.3, 0.13, -0.55), Vector3(5.0, 0.22, 5.4), Color("#ddc6a0"))
	_box(Vector3(-2.3, 1.15, -3.14), Vector3(5.0, 2.0, 0.18), Color("#f2dfc3"), true)
	_box(Vector3(-4.72, 0.69, -0.55), Vector3(0.18, 1.1, 5.4), Color("#d3b895"), true)
	_box(Vector3(2.72, 0.07, 0.4), Vector3(3.8, 0.18, 4.7), Color("#bdc895"))
	for row: int in range(2): # 四个稳定种植锚点；后续由快照映射。
		for column: int in range(2): # 每行两盆，保留近景操作间距。
			var index: int = row * 2 + column # 仅空间锚点编号。
			_spawn($Garden, pot_definition, StringName("plot_%d" % index), "花盆 %d" % (index + 1), Vector3(1.85 + column * 1.65, 0.17, -0.85 + row * 1.75))
	_spawn($Furniture, seat_definition, &"seat_demo", "家具锚点", Vector3(-3.3, 0.25, -1.9))
	_spawn($Companions, resident_definition, &"rig_demo", "骨骼模型样本", Vector3(-1.35, 0.25, 0.25))

## [param position]、[param size] 为世界米；[param blocks_pick] 控制遮挡选取射线。
func _box(position: Vector3, size: Vector3, color: Color, blocks_pick: bool = false) -> void:
	var geometry := MeshInstance3D.new() # 场景内静态网格。
	var mesh := BoxMesh.new() # 仅原型采用基础几何。
	mesh.size = size
	geometry.mesh = mesh
	geometry.material_override = _material(color)
	geometry.position = position
	add_child(geometry)
	if blocks_pick:
		var body := StaticBody3D.new() # 遮挡相机射线的简化代理。
		body.collision_layer = 1
		body.collision_mask = 0
		geometry.add_child(body)
		var collider := CollisionShape3D.new() # 同尺寸选取遮挡。
		var shape := BoxShape3D.new() # 不做刚体或复杂网格碰撞。
		shape.size = size
		collider.shape = shape
		body.add_child(collider)

## [param color] 相同颜色共享同一份简单材质。
func _material(color: Color) -> StandardMaterial3D:
	if not _materials.has(color):
		var material := StandardMaterial3D.new() # 场景私有材质。
		material.albedo_color = color
		material.roughness = 0.9
		_materials[color] = material
	return _materials[color]

## [param parent] 为场景分区；[param definition] 为装配配置；[param id] 为稳定锚点。
func _spawn(parent: Node3D, definition: HomeAssetDefinition, id: StringName, label: String, position: Vector3) -> void:
	var object := HomeInteractable.new() # 唯一视觉与选取代理。
	object.name = id
	object.object_id = id
	object.display_name = label
	object.definition = definition
	object.position = position
	parent.add_child(object)
