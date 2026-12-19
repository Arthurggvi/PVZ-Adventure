## 角色详情和研究所按需加载的大幅立绘与时装材质。
extends RefCounted

## 未装配时装时，角色面板使用默认角色的完整立绘。
const DEFAULT_PORTRAIT = preload("res://assets/adventure/ui/player/portraits/default_farmer.png")
## 同一插画在角色卡、研究所铜框和全屏图册中使用不同取景。
enum View { CARD, RESEARCH, ALBUM }
## 选中该系列才加载待机材质。整幅图只读一次，不创建裁剪贴图副本。
const CITY_SHADER := "res://shaders/adventure/city_life.gdshader"
## 咖啡厅与开发室各有一张独立横幅，避免竖卡裁掉泡泡的鞋、游戏画面和猫爪。
const WIDE := {
	EquipmentCatalog.BUBBLE_CAFE: "res://assets/adventure/ui/player/city_life/bubble.webp",
	EquipmentCatalog.KORO_PROGRAMMER: "res://assets/adventure/ui/player/city_life/koro.webp",
}
## 三列分别表示待机动作编号、背包竖卡与研究所横框中心所在的原画像素列。
const FRAMING := {
	EquipmentCatalog.BUBBLE_CAFE: Vector3i(0, 595, 810),
	EquipmentCatalog.KORO_PROGRAMMER: Vector3i(1, 595, 823),
	EquipmentCatalog.MOI_COURIER: Vector3i(2, 722, 722),
	EquipmentCatalog.EVE_TRAFFIC: Vector3i(3, 874, 962),
	EquipmentCatalog.MIRO_ARTIST: Vector3i(4, 723, 817),
}

## 为 [param view] 显示 [param item] 的都市人生插画。按 [param frame] 保持等比取景，
## 竖卡让出姓名和经验条；全屏直接交给引擎按视口缩放，屏幕变宽时不会切掉上下沿。
static func show_city(view: TextureRect, item: EquipmentDefinition, frame: View) -> void:
	var shot: Vector3i = FRAMING[item.id] # 卡片保留动作主体，全屏使用整幅构图。
	var wide := frame != View.CARD and WIDE.has(item.id) # 研究所和图册用横幅，背包用独立近景。
	view.texture = load(WIDE[item.id]) if wide else item.portrait
	view.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED if frame == View.ALBUM else TextureRect.STRETCH_SCALE
	var paint := view.material as ShaderMaterial # 原地切换时装只更新取景和动作，不重建材质。
	if paint == null or paint.shader == null or paint.shader.resource_path != CITY_SHADER:
		paint = ShaderMaterial.new()
		paint.shader = load(CITY_SHADER)
		view.material = paint
	var window := Rect2(0, 0, 1, 1) # 原画 UV 空间；超出上下沿的部分用于卡面读数。
	if frame != View.ALBUM:
		var top := 0.0 # 研究所只在下方有名牌。
		var height := view.size.y # 画面的实际高度决定其横向视野。
		if frame == View.CARD:
			top = 69.0 if Global.mobile.enabled else 80.0
			height -= top + (157.0 if Global.mobile.enabled else 130.0)
		else:
			# 铜框从第 5 像素起，名字牌在第 293 像素。留一像素过渡，不盖住下方的动作。
			height -= 57.0
		var width := view.size.x / height / view.texture.get_size().aspect() # 横向看到的原画比例。
		var center := float(shot.y if frame == View.CARD else shot.z) / view.texture.get_width() # 围绕动作主体裁切。
		if frame == View.CARD and item.id == EquipmentCatalog.EVE_TRAFFIC:
			# 右边界固定在领队小鸭和第二只之间，触屏框也不留下半个鸭头。
			center = 1274.0 / view.texture.get_width() - width * 0.5
		var left := clampf(center - width * 0.5, 0.0, 1.0 - width) if width <= 1.0 else (1.0 - width) * 0.5 # 窄幅原画居中。
		window = Rect2(left, -top / height, width, view.size.y / height)
	paint.set_shader_parameter(&"moment", shot.x)
	paint.set_shader_parameter(&"wide", wide)
	paint.set_shader_parameter(&"window_uv", Vector4(window.position.x, window.position.y, window.size.x, window.size.y))
	paint.set_shader_parameter(&"frame_size", view.size if frame != View.ALBUM else Vector2.ZERO)

## [param view] 离开特写时还原标准立绘 [param texture]，不影响其他装扮的材质。
static func show_standard(view: TextureRect, texture: Texture2D) -> void:
	var paint := view.material as ShaderMaterial # 仅撤销本系列的特写参数。
	if paint != null and paint.shader != null and paint.shader.resource_path == CITY_SHADER:
		view.material = null
		view.texture_filter = CanvasItem.TEXTURE_FILTER_PARENT_NODE
		view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	view.texture = texture
