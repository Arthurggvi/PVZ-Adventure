## 都市人生的切入角色层。只读公用切入传入的时间，不开独立时钟，角色和道具整体退场。
extends CanvasGroup

## 仅处理大幅人像的收边、摇光与分件交界。
const ACTOR := preload("res://shaders/adventure/city_life_actor.gdshader")
## 角色分件全部取同一张透明图集。
var sheet: Texture2D
## 技能原有的强调色，跟随当前所施放的主动。
var accent: Color
## 角色后方的手绘光效。
var back := Node2D.new()
## 手部光效、承重带和随行动作。
var front := Node2D.new()
## 由公共切入给出的秒数，供绘制回调使用。
var age := 0.0
## 每次演出独立更新反光进度。
var _light := ShaderMaterial.new()

## 从 [param skill] 获取本次装扮的分件和技能颜色，不改写共享资源。
func _init(skill: CharacterSkillDefinition) -> void:
	sheet = skill.cut_in_portrait
	accent = skill.cut_in_accent
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_light.shader = ACTOR
	add_child(back)
	build()
	add_child(front)

## 各岗位在背光与前景之间按遮挡顺序挂载分件。
func build() -> void:
	pass

## 公共演出每帧传入 [param elapsed] 秒和 [param area] 的原版人物区域，等比适配不同分辨率。
func render_frame(elapsed: float, area: Vector2) -> void:
	scale = Vector2.ONE * (area.y / 530.0)
	age = elapsed
	_light.set_shader_parameter(&"age", elapsed)
	pose(elapsed)
	back.queue_redraw()
	front.queue_redraw()

## 子类根据时间 [param _t] 秒还原手部、躯干和道具的姿态。
func pose(_t: float) -> void:
	pass

## 按原画像素裁出 [param region]，令 [param pivot] 落在分件原点。[param mask] 非零时按对应人像收边。
func piece(region: Rect2, pivot: Vector2, mask: int = 0) -> Sprite2D:
	var part := Sprite2D.new() # 共享图集，像素锚点在角色缩放前换算。
	part.texture = sheet
	part.centered = false
	part.region_enabled = true
	part.region_rect = region
	part.region_filter_clip_enabled = true
	part.offset = region.position - pivot
	if mask != 0:
		_light.set_shader_parameter(&"actor", mask)
		part.material = _light
	add_child(part)
	return part

## 按图集像素 [param outline] 沿空白缝分开紧靠的两件道具，返回以 [param pivot] 为转轴的透明片。
func cutout(outline: PackedVector2Array, pivot: Vector2) -> Polygon2D:
	var part := Polygon2D.new() # 非矩形裁切保留发梢和袖角，不带上相邻部件。
	part.texture = sheet
	part.uv = outline
	part.polygon = Transform2D(0.0, -pivot) * outline
	part.antialiased = true
	add_child(part)
	return part

## 构造围绕分件锚点旋转 [param radians]，统一缩放 [param factor] 并平移到 [param at] 的变换。
static func joint(at: Vector2, radians: float, factor: float) -> Transform2D:
	return Transform2D(radians, Vector2.ONE * factor, 0.0, at)

## 在 [param point] 绘制半径 [param radius] 的短促触点反光，色相取 [param tint]，强度 [param power] 为零时跳过。
func spark(point: Vector2, radius: float, tint: Color, power: float) -> void:
	if power <= 0.001:
		return
	MingLanternArt.glow(front, point, Vector2.ONE * radius * 5.0, Color(tint, power))
	var width := Vector2(radius * power, 0) # 以受光点为中心收拢。
	var height := Vector2(0, radius * 1.4 * power) # 光芒纵向略长。
	var color := Color(tint.lerp(Color.WHITE, 0.75), power) # 亮芯靠近白色。
	front.draw_line(point - width, point + width, color, 1.7, true)
	front.draw_line(point - height, point + height, color, 1.7, true)
	front.draw_circle(point, 2.6 * power, color, true, -1, true)
