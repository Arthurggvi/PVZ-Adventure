## 南瓜按转数替换果皮色阶，前后壳和原生受损贴图使用同一材质。
extends RefCounted
class_name AdventurePumpkinPromotionArt

## 南瓜的物种编号。
const PLANT_TYPE: int = 31
## 已转职的南瓜首次显示时才加载的果皮着色器。
const SHADER_PATH: String = "res://shaders/adventure/pumpkin_promotion_shell.gdshader"
## 一至四转依次为石榴红、翡翠青、暮紫和霜白。每组依次取壳内暗部、果皮中间色和亮边。
const PALETTES: Array[Array] = [
	[Color("401722"), Color("b33e50"), Color("ffb2a1")],
	[Color("133943"), Color("247e7a"), Color("a2eccf")],
	[Color("301d48"), Color("8153af"), Color("e6bdf4")],
	[Color("414756"), Color("bac3cb"), Color("fff9ef")],
]

## 按转数缓存材质，避免为前后壳及各个战斗实例重复分配。
static var _materials: Dictionary[int, ShaderMaterial] = {}


## 给 [param preview] 中的静态南瓜应用 [param rank] 转色阶，返回是否找到完整的壳。
static func apply_to_preview(preview: Node2D, rank: int) -> bool:
	return preview != null and apply_to_body(preview.get_node_or_null(^"Plant031Pumpkin/Body/BodyCorrect") as Node2D, rank)


## 给 [param body] 上的前后壳应用 [param rank] 转颜色。零转恢复原色。
## 原生耐久组件继续换贴图，返回值表示是否找到完整的壳。
static func apply_to_body(body: Node2D, rank: int) -> bool:
	if body == null or rank < 0 or rank > PALETTES.size():
		return false
	var front := body.get_node_or_null(^"Pumpkin_front") as Sprite2D # 南瓜嘴脸和两档裂纹由此分件绘制。
	var back := body.get_node_or_null(^"Pumpkin_back") as Sprite2D # 后壳沿用位于被保护植物后方的原生层。
	if front == null or back == null:
		return false
	var material: ShaderMaterial = _material_for_rank(rank) if rank > 0 else null # 零转使用原始材质。
	for shell: Sprite2D in [front, back]: # 换色跟随壳的原生绘制，避免影响内侧植物。
		if material != null:
			shell.material = material
		elif shell.material is ShaderMaterial:
			var shader: Shader = shell.material.shader # 同时识别相位迷雾派生的场景变体。
			if shader != null and shader.resource_path == SHADER_PATH:
				shell.material = null
	return true


## 返回 [param rank]（1～4）的共享壳面材质，首次使用时建立。
static func _material_for_rank(rank: int) -> ShaderMaterial:
	if not _materials.has(rank):
		var palette: Array = PALETTES[rank - 1] # 同档原画暗部、中间色和亮边对应的颜料。
		var material := ShaderMaterial.new() # 健康和受损帧共享同一份色阶。
		material.shader = load(SHADER_PATH) as Shader
		material.set_shader_parameter(&"shell_shadow", palette[0])
		material.set_shader_parameter(&"shell_mid", palette[1])
		material.set_shader_parameter(&"shell_light", palette[2])
		material.set_meta(&"shared_static_surface", true) # 相位迷雾从此共享材质派生场景内变体。
		_materials[rank] = material
	return _materials[rank]
