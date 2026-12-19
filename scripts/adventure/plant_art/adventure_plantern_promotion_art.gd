## 路灯花各转的发光色表。原生灯罩、眨眼与常驻光效使用同一档颜色。
extends RefCounted
class_name AdventurePlanternPromotionArt

## 路灯花的物种编号。
const PLANT_TYPE: int = 26
## 仅在显示转职灯色时加载的玻璃着色器。
const SHADER_PATH: String = "res://shaders/adventure/plantern_promotion_glass.gdshader"
## 一到四转为珊瑚红、翡翠青、鸢尾紫和冰蓝。每档为外光与近白亮芯。
const PALETTES: Array[Array] = [
	[Color("ff6d65"), Color("fff2e8")],
	[Color("38d6a2"), Color("e0fff2")],
	[Color("a579ff"), Color("f6ebff")],
	[Color("65b7ff"), Color("eaf7ff")],
]
## 眨眼会换上原生玻璃片，因此与灯罩的可发光部位共用色阶。
const GLASS_PARTS: Array[NodePath] = [^"Anim_face", ^"Plantern_blink"]

## 按转数共享材质，保持原贴图和动画轨道的所有权。
static var _materials: Dictionary[int, ShaderMaterial] = {}


## 在 [param preview] 的卡面小像上应用 [param rank] 转灯色并返回是否找到灯罩。
static func apply_to_preview(preview: Node2D, rank: int) -> bool:
	return preview != null and apply_to_body(preview.get_node_or_null(^"Plant026Plantern/Body/BodyCorrect") as Node2D, rank)


## 给 [param body] 的原生发光玻璃及眨眼片应用 [param rank] 转灯色。零转清除调色。
static func apply_to_body(body: Node2D, rank: int) -> bool:
	if body == null or rank < 0 or rank > PALETTES.size() or not body.has_node(GLASS_PARTS[0]):
		return false
	var material: ShaderMaterial = _material_for_rank(rank) if rank > 0 else null # 零转沿用原生贴图。
	for path: NodePath in GLASS_PARTS: # 卡面与待机允许只有灯罩在绘制。
		var part := body.get_node_or_null(path) as Sprite2D # 原动画仍驱动这个分件。
		if part == null:
			continue
		if material != null:
			part.material = material
			part.set_instance_shader_parameter(&"blink_panel", path == ^"Plantern_blink")
		elif part.material is ShaderMaterial:
			var shader: Shader = part.material.shader # 识别玻璃材质及场景内派生变体。
			if shader != null and shader.resource_path == SHADER_PATH:
				part.material = null
				part.set_instance_shader_parameter(&"blink_panel", null)
	return true


## 返回 [param rank]（1～4）转的共享调色材质。
static func _material_for_rank(rank: int) -> ShaderMaterial:
	if not _materials.has(rank):
		var colors: Array = PALETTES[rank - 1] # 与战场光晕共用的外光和亮芯。
		var material := ShaderMaterial.new() # 每档只构建一份基础材质。
		material.shader = load(SHADER_PATH) as Shader
		material.set_shader_parameter(&"glass_tint", colors[0])
		material.set_shader_parameter(&"glass_core", colors[1])
		material.set_meta(&"shared_static_surface", true) # 相位迷雾使用各战场自己的材质变体。
		_materials[rank] = material
	return _materials[rank]
