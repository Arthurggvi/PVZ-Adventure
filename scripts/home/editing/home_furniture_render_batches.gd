## 同房间的同材质静态家具使用 GPU 实例化；交互、存档和真实模型仍独立。
extends RefCounted

## 小于三件不改变原模型的渲染路径，避免额外实例缓冲。
const MIN_INSTANCES := 3

## 一个批次对应同房间、同网格资源和同投影配置。
var _groups: Dictionary = {}
var _suspended := false

## 房间淡化依赖真实 MeshInstance3D。切场期间回归原渲染路径。
func suspend(value: bool, placed: Dictionary, holders: Dictionary) -> void:
	if _suspended == value:
		return
	_suspended = value
	if value:
		# 暂停绘制而非销毁 GPU 实例缓冲，切换完成后复用现有批次。
		for entry: Dictionary in _groups.values():
			entry.node.hide()
			for mesh in entry.meshes:
				if is_instance_valid(mesh):
					mesh.show()
	else:
		sync(placed, holders)

## 只在已确认的摆放、搬动状态或房间交接改变时更新批次。
func sync(placed: Dictionary, holders: Dictionary) -> void:
	if _suspended:
		return
	var desired: Dictionary = {}
	for object: HomeInteractable in placed.values():
		var mesh := object.static_render_mesh()
		if mesh == null or not object.visible:
			continue
		var holder: Node3D = holders.get(object.room_id)
		if holder == null:
			continue
		var key := "%s/%s/%s/%s" % [object.room_id, mesh.mesh.get_instance_id(), mesh.cast_shadow, mesh.layers]
		if not desired.has(key):
			desired[key] = {"holder": holder, "meshes": []}
		desired[key].meshes.append(mesh)
	# 先释放全部旧成员，再建立新成员；跨房间移动不受字典遍历顺序影响。
	for key: String in _groups.keys():
		if not desired.has(key) or desired[key].meshes.size() < MIN_INSTANCES:
			_remove(key)
		else:
			for old in _groups[key].meshes:
				if is_instance_valid(old) and not desired[key].meshes.has(old):
					old.show()
	for key: String in desired:
		var entry: Dictionary = desired[key]
		if entry.meshes.size() >= MIN_INSTANCES:
			_update(key, entry.holder, entry.meshes)

## 保留原网格、材质、阴影和位置，仅替换提交到渲染器的方式。
func _update(key: String, holder: Node3D, meshes: Array) -> void:
	var transforms: Array[Transform3D] = []
	var inverse := holder.global_transform.affine_inverse()
	for mesh: MeshInstance3D in meshes:
		transforms.append(inverse * mesh.global_transform)
	var previous: Dictionary = _groups.get(key, {})
	if not previous.is_empty() and previous.meshes == meshes and previous.transforms == transforms:
		if not previous.node.visible:
			for mesh: MeshInstance3D in meshes:
				mesh.hide()
			previous.node.show()
		return
	var first: MeshInstance3D = meshes[0]
	var batch: MultiMeshInstance3D
	if previous.is_empty():
		batch = MultiMeshInstance3D.new()
		batch.name = &"StaticFurnitureBatch"
		batch.cast_shadow = first.cast_shadow
		batch.layers = first.layers
		batch.multimesh = MultiMesh.new()
		batch.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		batch.multimesh.mesh = first.mesh
		holder.add_child(batch, true)
	else:
		batch = previous.node
	var instances := batch.multimesh
	if instances.instance_count != meshes.size():
		instances.instance_count = meshes.size()
	var bounds := AABB()
	for index: int in meshes.size():
		var transform := transforms[index]
		instances.set_instance_transform(index, transform)
		var local_bounds: AABB = transform * first.mesh.get_aabb()
		bounds = local_bounds if index == 0 else bounds.merge(local_bounds)
	instances.custom_aabb = bounds
	for mesh: MeshInstance3D in meshes:
		mesh.hide()
	batch.show()
	_groups[key] = {"node": batch, "meshes": meshes, "transforms": transforms}

## 搬走、收纳、跨房移动或切场时立即恢复真实模型，不留重影。
func _remove(key: String) -> void:
	var entry: Dictionary = _groups[key]
	for mesh in entry.meshes:
		if is_instance_valid(mesh):
			mesh.show()
	var batch: MultiMeshInstance3D = entry.node
	if is_instance_valid(batch):
		batch.free()
	_groups.erase(key)