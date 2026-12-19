## 荷叶实战、图鉴与卡面共用虹膜配色，原有漂浮和眨眼轨道继续控制精灵。
extends RefCounted
class_name AdventureLilyPadPromotionArt

## 荷叶的物种编号。
const PLANT_TYPE: int = 17
## 首次显示有转职的外观时加载眼睛着色器。
const SHADER_PATH: String = "res://shaders/adventure/lily_pad_promotion_eyes.gdshader"
## 从一转到四转依次为珊瑚红、湖蓝、兰紫和银白。
const IRIS_TINTS: Array[Color] = [Color("f96858"), Color("49b1fd"), Color("b875fa"), Color("e6effe")]

## 全部转职共用一份材质，眼色和眨眼标记通过精灵实例设置。
static var _material: ShaderMaterial


## 将 [param preview] 内的荷叶改成 [param rank] 转眼色，返回是否找到原图分件。
static func apply_to_preview(preview: Node2D, rank: int) -> bool:
	return preview != null and apply_to_body(preview.get_node_or_null(^"Plant017LilyPad/Body/BodyCorrect") as Node2D, rank)


## 将 [param body] 的待机及眨眼分件改为 [param rank] 转眼色。0 恢复原色，返回是否找到分件。
static func apply_to_body(body: Node2D, rank: int) -> bool:
	if body == null or rank < 0 or rank > IRIS_TINTS.size():
		return false
	var idle := body.get_node_or_null(^"Anim_idle") as Sprite2D # 待机贴图包含叶片与完整虹膜。
	if idle == null:
		return false
	var blink := body.get_node_or_null(^"Anim_blink") as Sprite2D # 眨眼组件在同一精灵上切换贴图。
	if rank > 0 and _material == null:
		_material = ShaderMaterial.new()
		_material.shader = load(SHADER_PATH) as Shader
	for sprite: Sprite2D in [idle, blink]: # 卡面可以只提供待机分件。
		if sprite == null:
			continue
		if rank > 0:
			sprite.material = _material
			sprite.set_instance_shader_parameter(&"iris_tint", IRIS_TINTS[rank - 1])
			sprite.set_instance_shader_parameter(&"blink_overlay", sprite == blink)
		elif _material != null and sprite.material == _material:
			sprite.material = null
			sprite.set_instance_shader_parameter(&"iris_tint", null)
			sprite.set_instance_shader_parameter(&"blink_overlay", null)
	return true
