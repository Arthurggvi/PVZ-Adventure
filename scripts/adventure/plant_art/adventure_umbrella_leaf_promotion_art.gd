## 叶子保护伞的七片原生叶在待机及张伞时共用对应的转职色阶。
extends RefCounted
class_name AdventureUmbrellaLeafPromotionArt

## 叶子保护伞的物种编号。
const PLANT_TYPE: int = 38
## 与三叶草共用叶面明暗映射；保护伞使用自己的色标。
const SHADER_PATH: String = "res://shaders/adventure/blover_promotion_leaves.gdshader"
## 一至四转依次为琥珀黄、枫红、湖蓝和鸢尾紫。每档按暗部、主色和反光排列。
const PALETTES: Array[Array] = [
	[Color("4c2811"), Color("b16d18"), Color("ffd66a")],
	[Color("481618"), Color("b23431"), Color("ff9a68")],
	[Color("153345"), Color("236c9c"), Color("8cddfb")],
	[Color("2c1840"), Color("663b9d"), Color("dfb4ff")],
]
## 原生实战和静态卡面上的全部伞叶分件。
const LEAVES: Array[NodePath] = [
	^"Umbrellaleaf_leaf1", ^"Umbrellaleaf_leaf2", ^"Umbrellaleaf_leaf3",
	^"Umbrellaleaf_leaf4", ^"Umbrellaleaf_leaf5", ^"Umbrellaleaf_leaf6",
	^"Umbrellaleaf_leaf7",
]

## 卡面、实战及图鉴共用同转数的叶面材质。
static var _materials: Dictionary[int, ShaderMaterial] = {}


## 为 [param preview] 显示 [param rank] 转叶色。缺少原生分件时返回 false。
static func apply_to_preview(preview: Node2D, rank: int) -> bool:
	return preview != null and apply_to_body(preview.get_node_or_null(^"Plant038UmbrellaLeaf/Body/BodyCorrect") as Node2D, rank)


## 为 [param body] 的伞叶应用 [param rank] 转材质，0 恢复原色。
## 返回是否找到原生伞叶。原画与动画继续控制轮廓、叶片层级和张合。
static func apply_to_body(body: Node2D, rank: int) -> bool:
	if body == null or rank < 0 or rank > PALETTES.size() or not body.has_node(LEAVES[0]):
		return false
	var material: ShaderMaterial = _material_for_rank(rank) if rank > 0 else null # 七片叶使用同一档色标。
	for path: NodePath in LEAVES: # 待机和遮挡来袭物体共用原生挂点。
		var leaf := body.get_node_or_null(path) as Sprite2D
		if leaf == null:
			continue
		if material != null:
			leaf.material = material
		elif leaf.material is ShaderMaterial:
			var shader: Shader = leaf.material.shader # 同时还原相位派生的本外观材质。
			if shader != null and shader.resource_path == SHADER_PATH:
				leaf.material = null
	return true


## 返回 [param rank]（1～4）对应的共享材质，第一次显示该转数时建立。
static func _material_for_rank(rank: int) -> ShaderMaterial:
	if not _materials.has(rank):
		var palette: Array = PALETTES[rank - 1] # 叶肉阴面、主色和叶脉亮面。
		var material := ShaderMaterial.new() # 着色器从当前精灵贴图采集明暗。
		material.shader = load(SHADER_PATH) as Shader
		material.set_shader_parameter(&"leaf_shadow", palette[0])
		material.set_shader_parameter(&"leaf_mid", palette[1])
		material.set_shader_parameter(&"leaf_light", palette[2])
		material.set_meta(&"shared_static_surface", true) # 相位迷雾按场景派生独立变体。
		_materials[rank] = material
	return _materials[rank]
