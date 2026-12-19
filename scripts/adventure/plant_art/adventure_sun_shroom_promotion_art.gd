## 阳光菇沿用向日葵的四档配色，菌盖的贴图和姿态仍由原动画控制。
extends RefCounted
class_name AdventureSunShroomPromotionArt

## 阳光菇的物种编号，用于卡面和图鉴分派。
const PLANT_TYPE: int = 10
## 向日葵的权威色表与自产阳光材质。
const SunflowerArt = preload("res://scripts/adventure/plant_art/adventure_sunflower_promotion_art.gd")
## 初次显示转职菌盖时加载的明暗映射。
const CAP_SHADER_PATH: String = "res://shaders/adventure/sun_shroom_cap_palette.gdshader"

## 按转职次数缓存菌盖材质，实战、卡面和图鉴只读共用。
static var _cap_materials: Dictionary[int, ShaderMaterial] = {}


## 在 [param preview] 的静态卡面应用 [param rank] 转菌盖配色，返回是否应用成功。
static func apply_to_preview(preview: Node2D, rank: int) -> bool:
	if preview == null:
		return false
	var body := preview.get_node_or_null(^"Plant010SunShroom/Body/BodyCorrect") as Node2D # 卡面沿用原分件名称。
	return apply_to_body(body, rank)


## 为 [param body] 的菌盖应用 [param rank] 转配色，0 恢复原色。
## 返回是否找到菌盖且成功配色；材质不接管动画的纹理和可见性轨道。
static func apply_to_body(body: Node2D, rank: int) -> bool:
	if body == null or rank < 0 or rank > 4:
		return false
	var cap := body.get_node_or_null(^"SunShroom_head") as Sprite2D # 幼体、成长、成年和休眠共用的菌盖。
	if cap == null:
		return false
	if rank == 0:
		if _cap_materials.values().has(cap.material):
			cap.material = null
		return true
	var material: ShaderMaterial = _cap_materials.get(rank) # 已配置的同转职实例直接共享。
	if material == null:
		var shader := load(CAP_SHADER_PATH) as Shader # 首次展示转职时才装配。
		material = SunflowerArt.create_palette_material(rank, shader)
		if material == null:
			return false
		material.set_meta(&"shared_static_surface", true)
		_cap_materials[rank] = material
	cap.material = material
	return true
