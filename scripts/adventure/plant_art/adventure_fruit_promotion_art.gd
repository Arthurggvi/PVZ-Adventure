## 樱桃炸弹与火爆辣椒共用一至四转的果实配色，战场、图鉴和卡面走同一入口。
extends RefCounted
class_name AdventureFruitPromotionArt

## 樱桃炸弹的物种编号。
const CHERRY_TYPE: int = 3
## 火爆辣椒的物种编号。
const JALAPENO_TYPE: int = 21
## 仅在首次实际显示转职果实时加载着色器。
const SHADER_PATH: String = "res://shaders/promotion_fruit_palette.gdshader"
## 果皮和其他转职部件共用的金、蓝、紫、黑色表。
const RankColors = preload("res://scripts/adventure/plant_art/adventure_promotion_colors.gd")
## 果皮沿用共用的主体色和明暗层次，原图亮度范围由各物种提供。
const PALETTES: Array[Dictionary] = RankColors.PALETTES
## 樱桃两颗果皮及覆在其上的表情分件。明暗和描边来自原图，果柄与叶片独立绘制。
const CHERRY_PARTS: Array[NodePath] = [
	^"CherryBomb_left1", ^"CherryBomb_left3", ^"CherryBomb_right1", ^"CherryBomb_right3",
	^"CherryBomb_lefteye11", ^"CherryBomb_lefteye21", ^"CherryBomb_leftmouth1",
	^"CherryBomb_righteye11", ^"CherryBomb_righteye21", ^"CherryBomb_rightmouth1",
]
## 辣椒的身体与含红色皮肤的脸部覆盖层。
const JALAPENO_PARTS: Array[NodePath] = [
	^"Jalapeno_body", ^"Jalapeno_cheek", ^"Jalapeno_eye1", ^"Jalapeno_eye2",
	^"Jalapeno_mouth", ^"Jalapeno_eyebrow1", ^"Jalapeno_eyebrow2",
]
## 两张原画的红色明暗区间不同，以暗部和高光的原始亮度对齐同一套色表。
const CHERRY_TONE_RANGE: Vector2 = Vector2(45.0, 147.0) / 255.0
const JALAPENO_TONE_RANGE: Vector2 = Vector2(76.0, 207.0) / 255.0

## 键为物种编号和转职次数。同一组合在所有显示入口只读复用同一材质。
static var _materials: Dictionary[Vector2i, ShaderMaterial] = {}


## 为 [param preview] 中的 [param species] 应用 [param rank] 转果实色，返回是否找到分件。
static func apply_to_preview(preview: Node2D, species: int, rank: int) -> bool:
	if preview == null:
		return false
	# 卡面以物种根节点命名，内部使用与出战相同的果实分件名称。
	var body_path: NodePath = ^"Plant003CherryBomb/Body/BodyCorrect" if species == CHERRY_TYPE \
		else ^"Plant021Jalapeno/Body/BodyCorrect"
	return apply_to_body(preview.get_node_or_null(body_path) as Node2D, species, rank)


## 给 [param body] 的 [param species] 果皮应用 [param rank] 转配色，0 恢复原图。
## 重用原精灵动画和可见性，返回是否成功处理果实分件。
static func apply_to_body(body: Node2D, species: int, rank: int) -> bool:
	if body == null or species not in [CHERRY_TYPE, JALAPENO_TYPE] or rank < 0 or rank > PALETTES.size():
		return false
	# 只访问含果皮颜色的分件，叶片和果柄保留原材质。
	var parts: Array[NodePath] = CHERRY_PARTS if species == CHERRY_TYPE else JALAPENO_PARTS
	var material: ShaderMaterial = _material_for(species, rank) if rank > 0 else null # 原色不加载着色器。
	if rank > 0 and material == null:
		return false
	var found: bool = false # 卡面可省略原动画不显示的个别表情分件。
	for path: NodePath in parts: # 逐一绑定原动画负责的精灵，而非替换贴图。
		var sprite := body.get_node_or_null(path) as Sprite2D # 贴图切换、缩放和眨眼仍由原轨道控制。
		if sprite == null:
			continue
		found = true
		if material != null:
			sprite.material = material
		elif sprite.material is ShaderMaterial and _materials.values().has(sprite.material):
			sprite.material = null
	return found


## 返回 [param species] 和 [param rank] 对应的共享材质，资源缺失时返回 null。
static func _material_for(species: int, rank: int) -> ShaderMaterial:
	var key := Vector2i(species, rank) # 同一色表用不同原画的明暗范围，保持主体颜色一致。
	var material: ShaderMaterial = _materials.get(key) # 已创建的材质可直接读用。
	if material != null:
		return material
	var shader := load(SHADER_PATH) as Shader # 仅发生于该物种第一次显示该转职配色。
	if shader == null:
		return null
	var palette: Dictionary = PALETTES[rank - 1] # 金、蓝、紫、黑依转职顺序取用。
	var tone_range: Vector2 = CHERRY_TONE_RANGE if species == CHERRY_TYPE else JALAPENO_TONE_RANGE # 原图亮度区间。
	material = ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter(&"shade_tone", palette["shade"])
	material.set_shader_parameter(&"body_tone", palette["body"])
	material.set_shader_parameter(&"light_tone", palette["light"])
	material.set_shader_parameter(&"tone_range", tone_range)
	_materials[key] = material
	return material
