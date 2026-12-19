## 只有实际收到过火收益的弹体绑定高温表面；零独立绘制节点、逐帧回调和邻域纹理采样。
extends RefCounted

const HEAT_SHADER: Shader = preload("res://shaders/adventure/torchwood_heat_surface.gdshader")
## 所有原生无自定义材质的受热画片共用唯一静态材质。
static var _ink: ShaderMaterial
## 已合成受热函数的 Shader 使用静态共享变体或原生动态材质所有权，不占用 GLES 实例参数。
const CAPABILITY_KEY: StringName = &"_torchwood_surface_capability"
## 静态材质自己持有热态变体，随原资源生命周期释放；不建立全局强引用表。
const VARIANT_KEY: StringName = &"_torchwood_surface_variant"
## 原有每弹私有动态材质由其原生时钟继续更新，只增加一个冻结热态参数。
const OWNED_KEY: StringName = &"_torchwood_heat_owned"

## [param root] 为实际弹身或原生程序画布；一次性遍历当前已装配好的子树。
static func apply_tree(root: Node) -> void:
	if not is_instance_valid(root):
		return
	if root is CanvasItem:
		var item: CanvasItem = root
		if item.has_method("set_torchwood_surface_heat") and bool(item.call("set_torchwood_surface_heat")):
			return # 原生网格已经绘制全部实际分件，不再遍历隐藏占位精灵。
		if item is Sprite2D or item is AnimatedSprite2D or item is MeshInstance2D or item is Polygon2D \
				or item.material is ShaderMaterial or item.draw.has_connections() \
				or (item.get_script() != null and item.has_method("_draw")):
			apply_item(item)
	for child: Node in root.get_children(): # 只在一次实际收益提交时执行，不进入渲染循环。
		apply_tree(child)

## [param item] 保留原自定义材质与继承关系；支持的着色器使用同一合成函数。
static func apply_item(item: CanvasItem) -> void:
	if not is_instance_valid(item):
		return
	if item.has_method("set_torchwood_surface_heat") and bool(item.call("set_torchwood_surface_heat")):
		return # 动态时钟负责它自己的共享组，不允许从外部复制或串写。
	var owner_item: CanvasItem = item # 原生继承材质从真实 CanvasItem 祖先解析。
	while owner_item.use_parent_material:
		var parent_item: CanvasItem = owner_item.get_parent() as CanvasItem
		if parent_item == null:
			break
		owner_item = parent_item
	var source: Material = owner_item.material
	if source == null:
		if _ink == null:
			_ink = ShaderMaterial.new()
			_ink.shader = HEAT_SHADER
		item.use_parent_material = false
		item.material = _ink
	elif source is ShaderMaterial:
		var shader: Shader = source.shader
		if shader == HEAT_SHADER:
			return
		if shader != null:
			if not shader.has_meta(CAPABILITY_KEY):
				shader.set_meta(CAPABILITY_KEY, shader.code.contains("torchwood_heat.gdshaderinc"))
			if bool(shader.get_meta(CAPABILITY_KEY)):
				if source.get_shader_parameter(&"torchwood_heat") == true:
					return
				if source.has_meta(OWNED_KEY):
					source.set_shader_parameter(&"torchwood_heat", true)
					return
				var heated: ShaderMaterial = source.get_meta(VARIANT_KEY) as ShaderMaterial if source.has_meta(VARIANT_KEY) else null
				if heated == null:
					heated = source.duplicate() as ShaderMaterial
					heated.set_shader_parameter(&"torchwood_heat", true)
					source.set_meta(VARIANT_KEY, heated)
				item.use_parent_material = false
				item.material = heated
				return
		# 未声明可合成的第三方表面只调整原生乘色，绝不覆盖已有着色器。
		item.self_modulate *= Color(1.12, 0.84, 0.62)
	elif source is CanvasItemMaterial:
		# 特殊混合或光照材质仍保留其原生语义，不强行替换。
		if source.blend_mode == CanvasItemMaterial.BLEND_MODE_MIX and source.light_mode == CanvasItemMaterial.LIGHT_MODE_NORMAL:
			if _ink == null:
				_ink = ShaderMaterial.new()
				_ink.shader = HEAT_SHADER
			item.use_parent_material = false
			item.material = _ink
		else:
			item.self_modulate *= Color(1.12, 0.84, 0.62)
