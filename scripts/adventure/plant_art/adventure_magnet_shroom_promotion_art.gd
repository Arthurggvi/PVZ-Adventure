## 磁力菇的磁铁按转数更换漆面色阶，沿用原生磁极、明暗和吸取时的换帧。
extends RefCounted
class_name AdventureMagnetShroomPromotionArt

## 磁力菇的物种编号。
const PLANT_TYPE: int = 32
## 已转职的磁力菇首次显示时才加载的漆面着色器。
const SHADER_PATH: String = "res://shaders/adventure/magnet_shroom_promotion_enamel.gdshader"
## 一至四转依次使用钴蓝、琥珀金、紫晶和石墨黑。各档依次为暗部、主色、反光。
const PALETTES: Array[Array] = [
	[Color("152950"), Color("2968bd"), Color("9ccaf7")],
	[Color("57351b"), Color("bf802d"), Color("ffe0a0")],
	[Color("341d50"), Color("854eb5"), Color("d8b7f6")],
	[Color("202531"), Color("414a58"), Color("8799b1")],
]

## 同转数的实战磁铁、卡面及图鉴共享材质。
static var _materials: Dictionary[int, ShaderMaterial] = {}


## 给 [param preview] 中的磁铁应用 [param rank] 转颜色，返回是否找到磁铁分件。
static func apply_to_preview(preview: Node2D, rank: int) -> bool:
	return preview != null and apply_to_body(preview.get_node_or_null(^"Plant032MagnetShroom/Body/BodyCorrect") as Node2D, rank)


## 给 [param body] 上的磁铁应用 [param rank] 转颜色。零转恢复原生材质。
## 返回是否找到磁铁分件，原生动画仍负责各个状态的贴图切换。
static func apply_to_body(body: Node2D, rank: int) -> bool:
	if body == null or rank < 0 or rank > PALETTES.size():
		return false
	var magnet := body.get_node_or_null(^"Anim_face") as Sprite2D # 待机、休眠、吸取和消化共用这个分件。
	if magnet == null:
		return false
	if rank > 0:
		magnet.material = _material_for_rank(rank)
	elif magnet.material is ShaderMaterial:
		var shader: Shader = magnet.material.shader # 只清除本外观的着色器及其场景变体。
		if shader != null and shader.resource_path == SHADER_PATH:
			magnet.material = null
	return true


## 返回 [param rank]（1～4）的共享漆面材质，首次使用时建立。
static func _material_for_rank(rank: int) -> ShaderMaterial:
	if not _materials.has(rank):
		var palette: Array = PALETTES[rank - 1] # 磁铁和附着基座沿用同一色阶。
		var material := ShaderMaterial.new() # 贴图变化不会重新分配材质。
		material.shader = load(SHADER_PATH) as Shader
		material.set_shader_parameter(&"enamel_shadow", palette[0])
		material.set_shader_parameter(&"enamel_mid", palette[1])
		material.set_shader_parameter(&"enamel_light", palette[2])
		material.set_meta(&"shared_static_surface", true) # 相位迷雾派生局部变体以免影响共享状态。
		_materials[rank] = material
	return _materials[rank]
