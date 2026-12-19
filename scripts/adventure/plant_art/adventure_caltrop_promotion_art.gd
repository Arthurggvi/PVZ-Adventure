## 地刺各档尖刺沿用原生贴图和动画，只在绘制时改变颜色。
extends RefCounted
class_name AdventureCaltropPromotionArt

## 地刺的物种编号。
const PLANT_TYPE: int = 22
## 在实际显示转职外观时加载的尖刺着色器。
const SHADER_PATH: String = "res://shaders/adventure/caltrop_promotion_spikes.gdshader"
## 一至四转分别为赤铜红、钢蓝、紫晶和亮银。
const SPIKE_TINTS: Array[Color] = [Color("e45e44"), Color("57aff8"), Color("b66ef2"), Color("e8edf5")]
## 身体分件含固定刺，四枚独立分件用于待机和扎刺动画。
const SPIKE_PARTS: Array[NodePath] = [
	^"Anim_face", ^"Caltrop_horn1", ^"Caltrop_horn2", ^"Caltrop_horn3", ^"Caltrop_horn4",
]

## 各展示入口共用材质，转数和刺的类型由实例参数区分。
static var _material: ShaderMaterial


## 为 [param preview] 内的地刺应用 [param rank] 转尖刺配色，返回是否找到原图部件。
static func apply_to_preview(preview: Node2D, rank: int) -> bool:
	return preview != null and apply_to_body(preview.get_node_or_null(^"Plant022Caltrop/Body/BodyCorrect") as Node2D, rank)


## 给 [param body] 的所有尖刺应用 [param rank] 转配色，0 恢复原色。返回是否找到参与绘制的部件。
static func apply_to_body(body: Node2D, rank: int) -> bool:
	if body == null or rank < 0 or rank > SPIKE_TINTS.size():
		return false
	if rank > 0 and _material == null:
		_material = ShaderMaterial.new()
		_material.shader = load(SHADER_PATH) as Shader
		_material.set_meta(&"shared_static_surface", true)
	var found: bool = false # 各展示入口可使用原生分件的子集。
	for path: NodePath in SPIKE_PARTS: # 眨眼和阴影分件不进入尖刺材质。
		var sprite := body.get_node_or_null(path) as Sprite2D # 原轨道仍驱动位移、缩放和可见性。
		if sprite == null:
			continue
		found = true
		if rank > 0:
			sprite.material = _material
			sprite.set_instance_shader_parameter(&"spike_tint", SPIKE_TINTS[rank - 1])
			sprite.set_instance_shader_parameter(&"embedded_spikes", path == ^"Anim_face")
		elif _material != null and sprite.material == _material:
			sprite.material = null
			sprite.set_instance_shader_parameter(&"spike_tint", null)
			sprite.set_instance_shader_parameter(&"embedded_spikes", null)
	return found
