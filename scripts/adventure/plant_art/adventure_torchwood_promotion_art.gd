## 火炬树桩各转的头顶火焰共用原始贴图、位置与动画。
extends RefCounted
class_name AdventureTorchwoodPromotionArt

## 火炬树桩的物种编号。
const PLANT_TYPE: int = 23
## 只有显示转职外观时才加载的火焰着色器。
const SHADER_PATH: String = "res://shaders/adventure/torchwood_promotion_flame.gdshader"
## 一至四转为绯红、冰蓝、紫罗兰和白金，各档按暗焰、外焰、内焰、亮芯排列。
const PALETTES: Array[Array] = [
	[Color("6b1624"), Color("d9272b"), Color("ff754e"), Color("fff5de")],
	[Color("102d55"), Color("1766c9"), Color("27bdf5"), Color("e3fcff")],
	[Color("321941"), Color("7928bd"), Color("c263f4"), Color("fae4ff")],
	[Color("5e4635"), Color("b08340"), Color("f2d487"), Color("fffcef")],
]
## 原生火舌及随火舌升起的三枚火星，树皮和五官使用其他精灵。
const FLAME_PARTS: Array[NodePath] = [^"Torchwood_fire1", ^"Layer 33", ^"Layer 34", ^"Layer 35"]

## 按转数缓存不可变材质，卡面、图鉴及战场实例共用四份色阶。
static var _materials: Dictionary[int, ShaderMaterial] = {}


## 给 [param preview] 内的卡面火焰应用 [param rank] 转配色，返回是否找到原始火舌。
static func apply_to_preview(preview: Node2D, rank: int) -> bool:
	return preview != null and apply_to_body(preview.get_node_or_null(^"Plant023TorchWood/Body/BodyCorrect") as Node2D, rank)


## 给 [param body] 的头顶火焰应用 [param rank] 转配色，0 恢复原色。没有火舌时不修改其他部件。
static func apply_to_body(body: Node2D, rank: int) -> bool:
	if body == null or rank < 0 or rank > PALETTES.size() or not body.has_node(FLAME_PARTS[0]):
		return false
	var material: ShaderMaterial = _material_for_rank(rank) if rank > 0 else null # 0 转复用原生绘制。
	for path: NodePath in FLAME_PARTS: # 卡面允许个别火星分件没有贴图。
		var part := body.get_node_or_null(path) as Sprite2D # 轨道继续驱动贴图、位置与透明度。
		if part == null:
			continue
		if material != null:
			part.material = material
		elif part.material is ShaderMaterial:
			var active_shader: Shader = part.material.shader # 仅清除转职配色材质及其场景变体。
			if active_shader != null and active_shader.resource_path == SHADER_PATH:
				part.material = null
	return true


## 返回 [param rank]（1～4）对应的共享色阶，第一次使用该转时创建。
static func _material_for_rank(rank: int) -> ShaderMaterial:
	if not _materials.has(rank):
		var colors: Array = PALETTES[rank - 1] # 原图热度递增时依次取四个色标。
		var material := ShaderMaterial.new() # 所有原图帧沿用同一色阶，切帧时不需要换材质。
		material.shader = load(SHADER_PATH) as Shader
		material.set_shader_parameter(&"flame_shadow", colors[0])
		material.set_shader_parameter(&"flame_outer", colors[1])
		material.set_shader_parameter(&"flame_inner", colors[2])
		material.set_shader_parameter(&"flame_core", colors[3])
		material.set_meta(&"shared_static_surface", true) # 相位迷雾从此材质派生场景内变体。
		_materials[rank] = material
	return _materials[rank]
