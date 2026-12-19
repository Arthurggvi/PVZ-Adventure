## 战场快装的织纹托盘。只画植株、弹槽轨迹及局部读数，装配事务归宿主。
extends Control

## 固定画布尺寸，由战斗 HUD 适配不同窗口。
const EXTENT := Vector2(446, 250)
## 从背包延续至战场的旧铜色。
const BRASS := Color("cdb68b")
## 植株后方的弧线中心和两个轴的实际长度。
const ARC_CENTER := Vector2(223, 135)
## 椭圆弧的横、纵半径。
const ARC_RADII := Vector2(164, 70)
## 下方弹药护边的纵坐标。
const TRAY_TOP := 185.0

## 沿用蕨纹和窄皮边，阴影随托盘一起展开。
var _field: StyleBoxFlat
## 从战场样本牌上沿用的蕨纹。
var _weave: StyleBox
## 弹药带的浅凹槽。
var _rail: StyleBoxFlat
## 投射到植物和托座上的低照度稀有度光。
var _light: GradientTexture2D
## 背包的木质展示底座。
var _pedestal: Texture2D
## 压在弧线前景的植物立绘。
var _portrait: TextureRect
## 展开的真实弹槽数量。
var _slot_count: int = 0
## 弹药带与卸弹扣合在一起的下沿。
var _tray: Rect2
## 弧线从左到右的预计算点列。
var _track: PackedVector2Array = PackedVector2Array()
## 快读行。可在鼠标离开时淡收，且完全穿透点击。
var _caption: HBoxContainer
## 真实品种名称。稀有度用字色和灯光承载。
var _name: Label
## 分开隐藏无意义的数值组。
var _cost_group: HBoxContainer
## 当前目标的容量。
var _cost: Label
## 只有弹药显示伤害一组。
var _damage_group: HBoxContainer
## 当前弹药的基础伤害。
var _damage: Label
## 短签转场与槽位手势相互独立。
var _caption_motion: Tween

## 初始化托盘一次，读数和切换都复用同一组节点。
func setup() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = EXTENT
	_field = RiftBattleSkin.panel(Color("16221a"), Color("9e8c69"), 0)
	_field.set_corner_radius_all(9)
	_field.shadow_color = Color(0.025, 0.033, 0.020, 0.72)
	_field.shadow_size = 12
	_field.shadow_offset = Vector2(0, 6)
	_weave = RiftBattleSkin.surface("paper", 0)
	if _weave is StyleBoxTexture:
		_weave.modulate_color = Color(0.64, 0.68, 0.55, 0.58)
		for side: int in [SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM, SIDE_LEFT]: # 保留原画的蕨叶角。
			_weave.set_texture_margin(side, 25)
	_rail = RiftBattleSkin.panel(Color("141d17df"), Color(BRASS, 0.29), 0)
	_rail.set_corner_radius_all(6)
	_rail.shadow_size = 0
	_light = GradientTexture2D.new()
	_light.width = 128
	_light.height = 128
	_light.fill = GradientTexture2D.FILL_RADIAL
	_light.fill_from = Vector2(0.5, 0.5)
	_light.fill_to = Vector2(1.0, 0.5)
	_light.gradient = Gradient.new()
	_light.gradient.offsets = PackedFloat32Array([0.0, 0.40, 0.72, 1.0])
	const PEDESTAL := "res://assets/rift/ui/assembly_pedestal.webp" # 进入正式战场后才使用。
	if ResourceLoader.exists(PEDESTAL, "Texture2D"):
		_pedestal = load(PEDESTAL) as Texture2D
	_portrait = TextureRect.new()
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.position = Vector2(171, 73)
	_portrait.size = Vector2(104, 104)
	add_child(_portrait)
	for point: int in 37: # 铜轨不随指针重算。
		var angle: float = lerpf(deg_to_rad(-168), deg_to_rad(-12), float(point) / 36.0) # 沿植株上半轮廓取样。
		_track.append(ARC_CENTER + Vector2.from_angle(angle) * ARC_RADII)
	_make_caption()

## 读数嵌在托盘下缘，与鼠标下的按钮保持距离。
func _make_caption() -> void:
	_caption = HBoxContainer.new()
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption.alignment = BoxContainer.ALIGNMENT_CENTER
	_caption.add_theme_constant_override("separation", 16)
	_caption.position = Vector2(18, 226)
	_caption.size = Vector2(EXTENT.x - 36, 22)
	_caption.modulate.a = 0.0
	add_child(_caption)
	_name = RiftUiStyle.label(_caption, "", 16, RiftBattleSkin.TEXT)
	_name.autowrap_mode = TextServer.AUTOWRAP_OFF
	_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_name.custom_minimum_size.x = 126
	_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_cost_group = _metric("capacity", BRASS)
	_cost = RiftUiStyle.label(_cost_group, "", 17, BRASS)
	_damage_group = _metric("damage", Color("e5a185"))
	_damage = RiftUiStyle.label(_damage_group, "", 17, Color("e5a185"))

## [param key] 共享属性图标，[param tint] 在深绿底上的实际墨色。
func _metric(key: String, tint: Color) -> HBoxContainer:
	var pair: HBoxContainer = HBoxContainer.new() # 每个数字和图案共用基线。
	pair.add_theme_constant_override("separation", 5)
	pair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption.add_child(pair)
	RiftAssemblyGlyph.icon(pair, key, 16).tint = tint
	return pair

## [param index] 从左至右的真实槽序，[param count] 实际弹槽数；单槽对准植株中轴。
func slot_center(index: int, count: int) -> Vector2:
	var half_span: float = minf(72.0, 19.0 * (count - 1)) # 少量弹槽仍聚在植株周围。
	var angle: float = -90.0 if count < 2 else -90.0 + lerpf(-half_span, half_span, float(index) / float(count - 1)) # 实际取弹顺序从左至右。
	return ARC_CENTER + Vector2.from_angle(deg_to_rad(angle)) * ARC_RADII

## [param count] 弧线上可用的真实弹槽数，[param tray] 弹药带边界。
func fit(count: int, tray: Rect2) -> void:
	if _slot_count == count and _tray == tray:
		return
	_slot_count = count
	_tray = tray
	queue_redraw()

## [param texture] 实际植物立绘，[param tier] 稀有度墨色，[param grade] 由现有稀有度规则换算的档位。
func feature(texture: Texture2D, tier: Color, grade: int) -> void:
	if _portrait.texture != texture:
		_portrait.texture = texture
		RiftUiFeedback.reveal(_portrait, 0.16)
	var strength: float = [0.13, 0.22, 0.30, 0.38][clampi(grade, 0, 3)] # 普通底光更弱，稀有色不盖住原画。
	var tones := PackedColorArray([Color(tier, strength), Color(tier, strength * 0.48), Color(tier, strength * 0.12), Color(tier, 0)]) # 同一稀有度避免重复生成光纹理。
	if _light.gradient.colors != tones:
		_light.gradient.colors = tones

## [param title] 当前物件或简短操作提示，[param tint] 名称墨色，[param capacity] 容量，[param damage] 伤害。负值省略对应属性。
func caption(title: String, tint: Color = RiftBattleSkin.TEXT, capacity: int = -1, damage: int = -1) -> void:
	if _caption_motion != null and _caption_motion.is_valid():
		_caption_motion.kill()
	if not title.is_empty():
		_name.text = title
		_name.add_theme_color_override("font_color", tint)
		_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if capacity >= 0 else HORIZONTAL_ALIGNMENT_CENTER
		_cost_group.visible = capacity >= 0
		_damage_group.visible = damage >= 0
		_cost.text = str(capacity)
		_damage.text = str(damage)
	_caption_motion = create_tween().set_ignore_time_scale(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_caption_motion.tween_property(_caption, "modulate:a", 0.0 if title.is_empty() else 1.0, 0.12)

## 永久退场后释放独占贴图、材质和托盘底图；剩余布局节点不再绘制。
func release_art() -> void:
	_portrait.texture = null
	_pedestal = null
	_weave = null
	_light = null
	_field = null
	queue_redraw()

## 轻阴影压住实物边缘，让弧线与武装槽先被读到。
func _draw() -> void:
	if _field == null:
		return
	var frame := Rect2(Vector2.ZERO, size) # 托盘随宿主一起展开。
	draw_style_box(_field, frame)
	draw_style_box(_weave, frame.grow(-3))
	draw_line(Vector2(20, 43), Vector2(size.x - 20, 43), Color(BRASS, 0.21), 1.0, true)
	draw_texture_rect(_light, Rect2(92, 38, 262, 169), false)
	if _slot_count > 0:
		draw_polyline(_track, Color("0b130fe0"), 3.4, true)
		draw_polyline(_track, Color(BRASS, 0.44), 1.2, true)
		draw_circle(_track[0], 2.0, Color(BRASS, 0.62), true, -1.0, true)
		draw_circle(_track[-1], 2.0, Color(BRASS, 0.62), true, -1.0, true)
	if _pedestal != null:
		draw_texture_rect(_pedestal, Rect2(157, 133, 132, 56), false, Color("cdc2a2"))
	else:
		draw_set_transform(Vector2(223, 169), 0.0, Vector2(1.0, 0.22))
		draw_circle(Vector2.ZERO, 55, Color("0f170f"), true, -1.0, true)
		draw_circle(Vector2.ZERO, 51, Color(BRASS, 0.42), false, 1.5, true)
		draw_set_transform(Vector2.ZERO)
	if _tray.has_area():
		draw_style_box(_rail, _tray)
		draw_line(_tray.position + Vector2(7, 2), Vector2(_tray.end.x - 7, _tray.position.y + 2), Color(BRASS, 0.19), 1.0, true)
