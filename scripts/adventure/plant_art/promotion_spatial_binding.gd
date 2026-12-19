## 空间配色所有权：动态实例共享一份坐标材质；静态图按局部坐标着色，无回调。
extends RefCounted

const Layers = preload("res://scripts/adventure/plant_art/promotion_sprite_binding.gd")
const Pose = preload("res://scripts/adventure/plant_art/promotion_pose_binding.gd")
## 只保存每个原生精灵本次装配前的材质及实际安装的材质。
const MATERIAL_OWNER: StringName = &"promotion_spatial_material"
## 空间着色器共同支持局部基底。固定快照不再读取世界锚点。
const SHADERS: Array[String] = ["res://shaders/lightning_reed_palette.gdshader",
	"res://shaders/electric_peashooter_palette.gdshader"]
## 动态坐标驱动不绘制，独立于根光与原生精灵。
class CoordinateDriver:
	extends Node2D

	## 本动态实例独占的材质。仅变换通知时更新坐标，不每帧扫描。
	var _material: ShaderMaterial

	## 入树或祖先变换时同步动态世界坐标。
	func _ready() -> void:
		set_notify_transform(true)
		_update_basis()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_TRANSFORM_CHANGED:
			_update_basis()

	## 不可逆的暂时收缩保留上一份有效坐标，下一次原生变换自动恢复。
	func _update_basis() -> void:
		if _material == null:
			return
		var world: Transform2D = global_transform
		if is_zero_approx(world.determinant()):
			return # 保持装配时的明确初始基底或上一次可逆基底。
		var inverse: Transform2D = world.affine_inverse()
		_material.set_shader_parameter(&"root_origin", world.origin)
		_material.set_shader_parameter(&"height_axis", -Vector2(inverse.x.y, inverse.y.y))
		if _material.shader.resource_path == SHADERS[1]:
			_material.set_shader_parameter(&"width_axis", Vector2(inverse.x.x, inverse.y.x))

## [param anchor] 为原生外观根，[param key] 为配色身份；[param material] 为空时撤销。
## [param glow] 与 [param offset] 是原始根光资源及局部位置；静态外观不创建驱动。
static func apply(anchor: Node2D, sprites: Array[Sprite2D], key: StringName,
		material: ShaderMaterial, glow: Texture2D, offset: Vector2, dynamic: bool) -> void:
	var glow_key := StringName(str(key) + "Glow") # 根光为纯绘制层，与坐标驱动独立。
	if material == null:
		Pose.remove(anchor, key)
		Layers.remove_layer(anchor, glow_key)
		for sprite: Sprite2D in sprites:
			if sprite.has_meta(MATERIAL_OWNER):
				var state: Dictionary = sprite.get_meta(MATERIAL_OWNER) # 仅撤销实际属于本绑定的材质。
				if sprite.material == state.installed:
					sprite.material = state.original
				sprite.remove_meta(MATERIAL_OWNER)
		return
	if glow != null:
		var layer: Sprite2D = Layers.ensure_layer(anchor, glow_key) # 根光仍处于原有的背景绘制顺序。
		layer.texture = glow
		layer.position = offset
		anchor.move_child(layer, 0)
	if dynamic:
		bind_coordinates(anchor, key, material)
	else:
		Pose.remove(anchor, key)
	for sprite: Sprite2D in sprites:
		var state: Dictionary = sprite.get_meta(MATERIAL_OWNER, {"original": sprite.material, "installed": sprite.material})
		# 独立状态系统接管后，下一次显式换阶以新表面为还原基准，不恢复过期所有者。
		if sprite.material != state.installed:
			state.original = sprite.material
		var installed: ShaderMaterial = material if dynamic else _local_material(material, _relative_pose(sprite, anchor))
		state.installed = installed
		sprite.set_meta(MATERIAL_OWNER, state)
		sprite.material = installed

## [param anchor] 的变换驱动 [param material]；同一配色身份只拥有一个监听者。
static func bind_coordinates(anchor: Node2D, key: StringName, material: ShaderMaterial) -> void:
	# ShaderMaterial 未设置的 uniform 在 GDScript 中可能为 null，而非着色器声明的默认值。
	# 每个坐标材质在发布给精灵前具有完整的明确基底；零缩放时也保持合法状态。
	material.set_shader_parameter(&"root_origin", anchor.global_position)
	material.set_shader_parameter(&"height_axis", Vector2.UP)
	if material.shader.resource_path == SHADERS[1]:
		material.set_shader_parameter(&"width_axis", Vector2.RIGHT)
	var driver := Pose.find(anchor, key) as CoordinateDriver # 仅由本模块创建。
	if driver == null:
		driver = CoordinateDriver.new()
		driver._material = material
		Pose.attach(anchor, key, driver)
	else:
		driver._material = material
	driver._update_basis()

## 获取 [param sprite] 到 [param anchor] 的相对坐标；兼容尚未入树的卡面。
static func _relative_pose(sprite: Node2D, anchor: Node2D) -> Transform2D:
	var pose: Transform2D = Transform2D.IDENTITY # 各层的变换按原树顺序累积。
	var item: Node2D = sprite
	while item != anchor:
		pose = item.transform * pose
		item = item.get_parent() as Node2D
		assert(item != null, "palette sprite must belong to its anchor")
	return pose

## 把 [param pose] 转换为精灵局部顶点到原配色根的映射；只用于静态、不可变的材质。
static func _local_material(material: ShaderMaterial, pose: Transform2D) -> ShaderMaterial:
	var result := material.duplicate() as ShaderMaterial # 不修改正在播放的原材质。
	result.set_shader_parameter(&"local_basis", true)
	result.set_shader_parameter(&"local_height_axis", -Vector3(pose.x.y, pose.y.y, pose.origin.y))
	if material.shader.resource_path == SHADERS[1]:
		result.set_shader_parameter(&"local_width_axis", Vector3(pose.x.x, pose.y.x, pose.origin.x))
	result.set_meta(&"shared_static_surface", true)
	return result

## [param source] 是正在显示的精灵；返回冻结本帧坐标且不依赖原节点的空间材质。
## 非空间材质返回 null，由视觉快照的普通所有权策略处理。
static func freeze_material(source: CanvasItem, material: Material) -> ShaderMaterial:
	var shader_material := material as ShaderMaterial # 不改变其他材质类型的语义。
	if shader_material == null or shader_material.shader == null or shader_material.shader.resource_path not in SHADERS:
		return null
	if shader_material.get_shader_parameter(&"local_basis") == true:
		return null # 已经使用局部坐标，普通快照材质所有权策略负责复制或共享。
	if shader_material.get_shader_parameter(&"projectile") == true and (shader_material.shader.resource_path == SHADERS[0] \
			or shader_material.get_shader_parameter(&"trim_projectile_tail") != true):
		return null # 不消费空间坐标的电光沿用普通材质所有权策略。
	var origin: Vector2 = _coordinate(shader_material, &"root_origin", Vector2.ZERO)
	var height: Vector2 = _coordinate(shader_material, &"height_axis", Vector2.UP)
	var width: Vector2 = Vector2.RIGHT
	if shader_material.shader.resource_path == SHADERS[1]:
		width = _coordinate(shader_material, &"width_axis", Vector2.RIGHT)
	var world: Transform2D = source.get_global_transform()
	var relative: Vector2 = world.origin - origin
	# 直接组合实际原生材质基底和原精灵顶点，不要求原宿主继续存在。
	var pose := Transform2D(Vector2(width.dot(world.x), -height.dot(world.x)),
		Vector2(width.dot(world.y), -height.dot(world.y)), Vector2(width.dot(relative), -height.dot(relative)))
	return _local_material(shader_material, pose)


## 未显式设置的 uniform 采用着色器声明的原始默认值，不把 null 当作有效坐标。
static func _coordinate(material: ShaderMaterial, key: StringName, shader_default: Vector2) -> Vector2:
	var value: Variant = material.get_shader_parameter(key)
	return shader_default if value == null else value
