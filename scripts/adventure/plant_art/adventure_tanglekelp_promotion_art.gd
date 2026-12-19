## 缠绕水草各档眼色共用原生脸部和眨眼动画。
extends RefCounted
class_name AdventureTanglekelpPromotionArt

## 缠绕水草的物种编号。
const PLANT_TYPE: int = 20
## 只在显示已转职角色时加载眼部材质。
const SHADER_PATH: String = "res://shaders/adventure/tanglekelp_promotion_eyes.gdshader"
## 按转数排列的琥珀金、冰蓝、紫罗兰和珍珠白。
const EYE_TINTS: Array[Color] = [Color("ffd36b"), Color("70dcff"), Color("b68cff"), Color("f5f2e3")]

## 各档和各展示入口复用一份材质，眼色按实例传入。
static var _material: ShaderMaterial


## 为 [param preview] 中的缠绕水草应用 [param rank] 转眼色，返回是否找到原脸部。
static func apply_to_preview(preview: Node2D, rank: int) -> bool:
	return preview != null and apply_to_body(preview.get_node_or_null(^"Plant020Tanglekelp/Body/BodyCorrect") as Node2D, rank)


## 为 [param body] 的脸部和眨眼分件应用 [param rank] 转眼色，0 恢复原色。返回是否找到脸部。
static func apply_to_body(body: Node2D, rank: int) -> bool:
	if body == null or rank < 0 or rank > EYE_TINTS.size():
		return false
	var face := body.get_node_or_null(^"Anim_face") as Sprite2D # 原动画在同一分件切换水面与水族馆原图。
	if face == null:
		return false
	var blink := body.get_node_or_null(^"Anim_blink1") as Sprite2D # 原生眨眼组件在该分件上交替使用两张眼睑贴图。
	if rank > 0 and _material == null:
		_material = ShaderMaterial.new()
		_material.shader = load(SHADER_PATH) as Shader
	for sprite: Sprite2D in [face, blink]: # 允许静态展示只包含脸部。
		if sprite == null:
			continue
		if rank > 0:
			sprite.material = _material
			sprite.set_instance_shader_parameter(&"eye_tint", EYE_TINTS[rank - 1])
			sprite.set_instance_shader_parameter(&"blink_overlay", sprite == blink)
		elif _material != null and sprite.material == _material:
			sprite.material = null
			sprite.set_instance_shader_parameter(&"eye_tint", null)
			sprite.set_instance_shader_parameter(&"blink_overlay", null)
	return true
