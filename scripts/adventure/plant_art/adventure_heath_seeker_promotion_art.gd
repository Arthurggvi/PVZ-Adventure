## 石楠花导弹的花瓣、发射光晕与原生命中贴图共用转职色阶。
extends RefCounted
class_name AdventureHeathSeekerPromotionArt

## 石楠花导弹的物种编号，供卡面、图鉴和依赖入口匹配。
const PLANT_TYPE: int = 53
## 只在实际出现转职配色时载入的原画重映射着色器。
const SHADER_PATH: String = "res://shaders/adventure/heath_seeker_promotion_petals.gdshader"
## 一至四转依次为琥珀橙、孔雀青、鸢尾紫和珍珠银，每档按阴面、主色、亮面排列。
const PALETTES: Array[Array] = [
	[Color("632612"), Color("e67328"), Color("ffe3af")],
	[Color("113642"), Color("269fac"), Color("c7f6ee")],
	[Color("301946"), Color("8552c8"), Color("e6d0ff")],
	[Color("2d3749"), Color("99a4b3"), Color("fff9ec")],
]

## 卡面、植株和对应齐射共享每档只读材质。
static var _materials: Dictionary[int, ShaderMaterial] = {}


## 给静态 [param preview] 的画片应用 [param rank] 转花色。缺少原生画片时返回 false。
static func apply_to_preview(preview: Node2D, rank: int) -> bool:
	if preview == null or rank < 0 or rank > PALETTES.size():
		return false
	var portrait := preview.get_node_or_null(^"Artwork") as Sprite2D # 卡面使用原生合成小像。
	if portrait == null:
		return false
	_set_surface(portrait, _material_for_rank(rank))
	return true


## 给 [param body] 的原生分层动画应用 [param rank] 转花色。缺少原生分件时返回 false。
static func apply_to_body(body: Node2D, rank: int) -> bool:
	return body != null and apply_to_visual(body.get_node_or_null(^"HeathSeekerVisual") as Node2D, rank)


## 给 [param visual] 下的原生分件统一应用 [param rank]。0 恢复原色，缺少 Rig 时返回 false。
## 动画可以切换任意贴图，颜色按原图像素选取，变换、透明度和分别绘制的反光仍随原轨道。
static func apply_to_visual(visual: Node2D, rank: int) -> bool:
	if visual == null or rank < 0 or rank > PALETTES.size():
		return false
	var rig := visual.get_node_or_null(^"Rig") as Node2D # 植株、飞镖及命中的原生动画分件。
	if rig == null:
		return false
	var paint: ShaderMaterial = _material_for_rank(rank) # 同档只持有一份色标。
	for node: Node in rig.get_children(): # 不按分件名字猜测某帧活跃的贴图。
		if node is Sprite2D:
			_set_surface(node, paint)
	return true


## 给 [param part] 设置 [param paint]。空材质只移除本花色着色器，包括相位派生的副本。
static func _set_surface(part: Sprite2D, paint: ShaderMaterial) -> void:
	if paint != null:
		part.material = paint
	elif part.material is ShaderMaterial:
		var shader: Shader = part.material.shader # 还原时保留其他系统的材质。
		if shader != null and shader.resource_path == SHADER_PATH:
			part.material = null


## 返回 [param rank] 对应的共享色阶。0 无着色器，其余转数首次需要时建立。
static func _material_for_rank(rank: int) -> ShaderMaterial:
	if rank == 0:
		return null
	if not _materials.has(rank):
		var palette: Array = PALETTES[rank - 1] # 原生粉色由暗面逐渐过渡到花瓣反光。
		var paint := ShaderMaterial.new() # 卡面和动画可复用。
		paint.shader = load(SHADER_PATH) as Shader
		paint.set_shader_parameter(&"petal_shadow", palette[0])
		paint.set_shader_parameter(&"petal_mid", palette[1])
		paint.set_shader_parameter(&"petal_light", palette[2])
		paint.set_meta(&"shared_static_surface", true) # 相位迷雾按需派生局部变体。
		_materials[rank] = paint
	return _materials[rank]
