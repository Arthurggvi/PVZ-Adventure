## 咖啡豆从待机到碎裂共用转职色阶，豆壳明暗仍取原生动画贴图。
extends RefCounted
class_name AdventureCoffeeBeanPromotionArt

## 咖啡豆的物种编号，供卡面、图鉴及资源入口匹配。
const PLANT_TYPE: int = 36
## 转职豆壳首次绘制时才加载的着色器。
const SHADER_PATH: String = "res://shaders/adventure/coffee_bean_promotion_shell.gdshader"
## 依次为蜜糖金、蔓越莓红、孔雀青、黑莓紫。每档按阴面、主色、反光排列。
const PALETTES: Array[Array] = [
	[Color("75440e"), Color("d2942e"), Color("fbe09a")],
	[Color("641c2f"), Color("b3495c"), Color("f3b097")],
	[Color("124b45"), Color("389f93"), Color("b8e7c1")],
	[Color("301b40"), Color("6b518d"), Color("cfadd6")],
]

## 同转数的静态小像、图鉴和实战豆壳共享材质。
static var _materials: Dictionary[int, ShaderMaterial] = {}


## 在静态 [param preview] 上显示 [param rank] 转的豆壳色。缺少原生角色时返回 false。
static func apply_to_preview(preview: Node2D, rank: int) -> bool:
	return preview != null and apply_to_body(preview.get_node_or_null(^"Plant036CoffeeBean/Body/BodyCorrect") as Node2D, rank)


## 给 [param body] 的豆壳应用 [param rank] 转配色。0 恢复原生材质。
## 待机与碎裂共用同一分件，缺少原生豆壳时返回 false。
static func apply_to_body(body: Node2D, rank: int) -> bool:
	if body == null or rank < 0 or rank > PALETTES.size():
		return false
	var head := body.get_node_or_null(^"Coffeebean_head") as Sprite2D # 原生动画在此切换完整豆壳与碎屑贴图。
	if head == null:
		return false
	if rank > 0:
		head.material = _material_for_rank(rank)
	elif head.material is ShaderMaterial:
		var shader: Shader = head.material.shader # 卡面换阶只还原本重映射材质。
		if shader != null and shader.resource_path == SHADER_PATH:
			head.material = null
	return true


## 返回 [param rank] 从 1 到 4 对应的豆壳材质，首次需要时建立。
static func _material_for_rank(rank: int) -> ShaderMaterial:
	if not _materials.has(rank):
		var palette: Array = PALETTES[rank - 1] # 当前豆壳的阴面、主色及亮边。
		var material := ShaderMaterial.new() # 实战和缩略图可复用此材质。
		material.shader = load(SHADER_PATH) as Shader
		material.set_shader_parameter(&"bean_shadow", palette[0])
		material.set_shader_parameter(&"bean_mid", palette[1])
		material.set_shader_parameter(&"bean_light", palette[2])
		material.set_meta(&"shared_static_surface", true) # 相位迷雾在需要时派生局部变体。
		_materials[rank] = material
	return _materials[rank]
