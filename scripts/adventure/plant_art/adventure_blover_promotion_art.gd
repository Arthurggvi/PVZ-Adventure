## 三叶草转职只替换头顶三片叶子的色阶，由原动画驱动位置和透明度。
extends RefCounted
class_name AdventureBloverPromotionArt

## 三叶草的物种编号。
const PLANT_TYPE: int = 28
## 已转职的三叶草首次显示时才加载的叶片着色器。
const SHADER_PATH: String = "res://shaders/adventure/blover_promotion_leaves.gdshader"
## 一至四转依次为枫红、琥珀金、孔雀蓝和紫罗兰，每组按阴影、中间色和亮面排列。
const PALETTES: Array[Array] = [
	[Color("411914"), Color("b74631"), Color("ffa773")],
	[Color("4f2e13"), Color("ca902b"), Color("ffe8a3")],
	[Color("142e48"), Color("2c86af"), Color("9cdef6")],
	[Color("311e49"), Color("8955b8"), Color("e3b1f4")],
]
## 原生角色和静态卡面上共用的三片风车叶。
const LEAF_PARTS: Array[NodePath] = [^"Blover_petals", ^"Blover_petals2", ^"Blover_petals3"]

## 卡面、图鉴和战斗实例共用按转数缓存的材质。
static var _materials: Dictionary[int, ShaderMaterial] = {}


## 为 [param preview] 内的卡面应用 [param rank] 转叶色，返回是否找到叶片。
static func apply_to_preview(preview: Node2D, rank: int) -> bool:
	return preview != null and apply_to_body(preview.get_node_or_null(^"Plant028Blover/Body/BodyCorrect") as Node2D, rank)


## 为 [param body] 上的三片叶子应用 [param rank] 转色阶，0 转恢复原色。
## 返回是否找到对应分件；着色材质沿用原生动画的贴图和状态色。
static func apply_to_body(body: Node2D, rank: int) -> bool:
	if body == null or rank < 0 or rank > PALETTES.size() or not body.has_node(LEAF_PARTS[0]):
		return false
	var material: ShaderMaterial = _material_for_rank(rank) if rank > 0 else null # 原色直接使用原生材质。
	for path: NodePath in LEAF_PARTS: # 只有头顶叶片参与换色。
		var leaf := body.get_node_or_null(path) as Sprite2D # 动画仍可切换叶片贴图。
		if leaf == null:
			continue
		if material != null:
			leaf.material = material
		elif leaf.material is ShaderMaterial:
			var shader: Shader = leaf.material.shader # 同时识别由相位迷雾派生的材质。
			if shader != null and shader.resource_path == SHADER_PATH:
				leaf.material = null
	return true


## 惰性建立 [param rank]（1～4）对应的共享材质，由原图深浅采样这三档颜料。
static func _material_for_rank(rank: int) -> ShaderMaterial:
	if not _materials.has(rank):
		var colors: Array = PALETTES[rank - 1] # 同档的阴影、中间色和亮面。
		var material := ShaderMaterial.new() # 仅在第一次显示该转数时加载。
		material.shader = load(SHADER_PATH) as Shader
		material.set_shader_parameter(&"leaf_shadow", colors[0])
		material.set_shader_parameter(&"leaf_mid", colors[1])
		material.set_shader_parameter(&"leaf_light", colors[2])
		material.set_meta(&"shared_static_surface", true) # 相位迷雾从共享材质派生场景内变体。
		_materials[rank] = material
	return _materials[rank]
