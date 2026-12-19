## 当前姿态的纯视觉复制。不得复制角色逻辑、动画方法轨、信号或坐标材质的原宿主。
extends RefCounted

const Pose = preload("res://scripts/adventure/plant_art/promotion_pose_binding.gd")
const Spatial = preload("res://scripts/adventure/plant_art/promotion_spatial_binding.gd")

## [param source] 为身体或卡面绘制根。返回独立的冻结画面，调用方只控制外部演出。
static func capture(source: Node2D) -> Node2D:
	assert(is_instance_valid(source))
	var copy := source.duplicate(0) as Node2D # 原生层级、局部变换、画片和绘制顺序不展平。
	var materials: Dictionary = {} # 每次快照独享可变材质，复用同一材质的普通分件只复制一次。
	_freeze(source, copy, materials, true)
	return copy

## [param item] 是否属于纯绘制树。时间、碰撞和声音由实际演出拥有。
static func _is_visual(item: Node) -> bool:
	return item is CanvasItem and not item.has_meta(Pose.DRIVER_META) \
		and not item is RemoteTransform2D and not item is CollisionObject2D and not item is CollisionShape2D and not item is CollisionPolygon2D \
		and not item is AudioStreamPlayer2D and not item is GPUParticles2D and not item is CPUParticles2D

## [param item] 的实际继承材质。复制根离开原父级时也保持这一份表面。
static func _effective_material(item: CanvasItem) -> Material:
	while item.use_parent_material and not item.top_level and item.get_parent() is CanvasItem:
		item = item.get_parent() as CanvasItem
	return item.material

## 冻结 [param source] 与 [param copy] 的当前表现；递归只执行一次。
static func _freeze(source: CanvasItem, copy: CanvasItem, materials: Dictionary, root: bool) -> void:
	if source is Node2D and copy is Node2D:
		# duplicate 的属性序列化会分解斜切矩阵；直接保留本帧原始矩阵。
		copy.transform = source.transform
	for key: StringName in copy.get_meta_list(): # 还原资料和原实例引用均不属于快照。
		copy.remove_meta(key)
	if copy is AnimatedSprite2D:
		copy.autoplay = ""
		copy.pause() # 保持当前实际帧，不重放动画。
	if root and source.use_parent_material:
		copy.use_parent_material = false
		copy.material = _effective_material(source)
	var effective: Material = _effective_material(source) # 继承与自有材质统一读取一次。
	var spatial: ShaderMaterial = Spatial.freeze_material(source, effective) if source is Sprite2D or source is AnimatedSprite2D else null
	if spatial != null:
		copy.use_parent_material = false
		copy.material = spatial
	elif copy.material != null and not copy.material.has_meta(&"shared_static_surface"):
		var original: Material = copy.material # 不把原实体运行时可改写的资源带入副本。
		if not materials.has(original):
			materials[original] = original.duplicate()
		copy.material = materials[original]
	# 节点本身的实例参数独立于共享 Material。按真实存储属性复制，不依赖 duplicate 的内部序列化。
	if effective is ShaderMaterial: # 无着色器的普通画片无需枚举动态属性。
		for info: Dictionary in source.get_property_list():
			var property: String = info.name
			if property.begins_with("instance_shader_parameters/"):
				var key: StringName = StringName(property.get_slice("/", 1))
				copy.set_instance_shader_parameter(key, source.get_instance_shader_parameter(key))
	for child: Node in source.get_children(): # 按原层级一一对应，不依赖索引变化。
		var replica: Node = copy.get_node_or_null(NodePath(child.name))
		if replica == null:
			continue # 原生内部节点不由 duplicate 复制。
		if not _is_visual(child):
			copy.remove_child(replica)
			replica.free()
		else:
			_freeze(child as CanvasItem, replica as CanvasItem, materials, false)
