## 毁灭菇本体与爆炸的共用转职配色，按显示需要加载材质。
extends RefCounted
class_name AdventureDoomShroomPromotionArt

## 毁灭菇的物种编号。
const PLANT_TYPE: int = 16
## 图鉴和卡面只调度本体着色器。
const BODY_SHADER_PATH: String = "res://shaders/adventure/doom_promotion_body.gdshader"
## 主爆飞屑和派生爆炸的共用颜色材质，实际引爆才加载。
const BLAST_TINT_SHADER_PATH: String = "res://shaders/adventure/doom_promotion_blast_tint.gdshader"
## 一至四转的染料色相依次为深红、深蓝、深紫及无色相的黑白。
const DYES: Array[Color] = [Color(0.92, 0.07, 0.14), Color(0.10, 0.37, 0.98),
		Color(0.61, 0.14, 0.88), Color.WHITE]
## 菌盖随待机、睡眠与引信换件；所有原始分件包括柄部一起上色。
const PARTS: Array[NodePath] = [
	^"DoomShroom_body", ^"DoomShroom_head1", ^"DoomShroom_head2",
	^"DoomShroom_head3", ^"DoomShroom_sleepinghead",
]

## 四档外观共用一个精灵材质，染料由各精灵实例持有。
static var _body_material: ShaderMaterial
## 共用的普通透明混合材质，只覆盖程序绘制的飞屑和派生表现。
static var _blast_material: ShaderMaterial


## 取 [param rank] 转的染料。未转职或越界时返回透明色，程序爆炸据此沿用原色。
static func dye_for(rank: int) -> Color:
	return DYES[rank - 1] if rank >= 1 and rank <= DYES.size() else Color.TRANSPARENT


## 给 [param preview] 的毁灭菇卡面应用 [param rank] 转配色，返回是否找到原分件。
static func apply_to_preview(preview: Node2D, rank: int) -> bool:
	return preview != null and apply_to_body(preview.get_node_or_null(^"Plant016DoomShroom/Body/BodyCorrect") as Node2D, rank)


## 给 [param body] 的原动画分件应用 [param rank] 转配色。0 恢复原色，返回是否找到分件。
static func apply_to_body(body: Node2D, rank: int) -> bool:
	if body == null or rank < 0 or rank > DYES.size():
		return false
	if rank > 0 and _body_material == null:
		_body_material = ShaderMaterial.new()
		_body_material.shader = load(BODY_SHADER_PATH) as Shader
	var dye: Color = dye_for(rank) # 本体和相同转数的爆炸选取同一色相。
	var found: bool = false # 有些卡面不会实例化所有动画分件。
	for path: NodePath in PARTS: # 依照原动画轨道寻找各枚精灵。
		var sprite := body.get_node_or_null(path) as Sprite2D # 透明度和变形仍由原动画驱动。
		if sprite == null:
			continue
		found = true
		if rank > 0:
			sprite.material = _body_material
			sprite.set_instance_shader_parameter(&"promotion_dye", dye)
			sprite.set_instance_shader_parameter(&"monochrome", rank == DYES.size())
		elif _body_material != null and sprite.material == _body_material:
			sprite.material = null
			sprite.set_instance_shader_parameter(&"promotion_dye", null)
			sprite.set_instance_shader_parameter(&"monochrome", null)
	return found


## 用 [param dye] 给 [param effect] 的普通透明混合绘制着色，透明染料沿用原材质。
static func apply_blast_tint(effect: CanvasItem, dye: Color) -> void:
	if dye.a <= 0.0:
		return
	if _blast_material == null:
		_blast_material = ShaderMaterial.new()
		_blast_material.shader = load(BLAST_TINT_SHADER_PATH) as Shader
	effect.material = _blast_material
	effect.set_instance_shader_parameter(&"promotion_dye", dye)
