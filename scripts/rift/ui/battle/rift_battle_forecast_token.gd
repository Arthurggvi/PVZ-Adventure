## 一枚棋盘来敌标记。默认只画头像、群数和危险刻度；展开后才给出时间。
extends Button

## 来敌标记只引用轻量首领小图目录，不带入图鉴详情依赖。
const BossArt = preload("res://scripts/adventure/ui/boss_portrait_art.gd")
## 预测卡中的守关者沿用战斗铭牌的肖像样式。
const BossPortrait = preload("res://scripts/ui/boss_portrait.gd")
## 棋盘右缘共用的固定热区。
const PIN_SIZE := Vector2(88, 42)
## 详情托盘中的头像签。
const CARD_SIZE := Vector2(56, 60)
## 同时用不同填充数量表达危险，颜色只作第二提示。
const LEVELS: Array[Color] = [Color("c0bd9e"), Color("dbb77b"), Color("e99b7d")]

## 代表本组的实际敌人。
var _lead: Dictionary
## 本行或同组实际参战的计划单位数。
var _count: int = 0
## 当前组在冻结排程中的压力档位，范围 1–3。
var _grade: int = 1
## 详情签显示实际出场时间或现场待命状态。
var _time: String = ""
## 路线还不能确定时，使用独立的问路标记。
var _uncertain: bool = false
## 场边压紧的版面和展开后的读数版面。
var _compact: bool = true
## 被展开的行入口继续保留焦点描边。
var _selected: bool = false

## 展示 [param lead] 的实际形象，以及 [param count] 和 [param grade]。
## [param uncertain] 表示未定攻防行，[param time] 为空则保持棋盘极简，[param art] 提供已有的静态预览。
func setup(lead: Dictionary, count: int, grade: int, uncertain: bool, time: String, art: Script) -> void:
	_lead = lead
	_count = count
	_grade = grade
	_uncertain = uncertain
	_time = time
	_compact = time.is_empty()
	custom_minimum_size = PIN_SIZE if _compact else CARD_SIZE
	size = custom_minimum_size
	pivot_offset = size * 0.5
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var empty := StyleBoxEmpty.new() # 热区和外形都由同一件标记承载。
	for state: String in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]: # 禁用期间仍参与退场，不突然换皮。
		add_theme_stylebox_override(state, empty)
	for changed: Signal in [mouse_entered, mouse_exited, focus_entered, focus_exited, button_down, button_up]: # 交互中更新反光与焦点。
		changed.connect(queue_redraw)
	var art_box := Rect2(10, 1, 30, 39) if _compact else Rect2(10, 1, 36, 41) # 优先留给真正的形象。
	if not _draw_portrait(art_box, art):
		_pin_glyph("death" if _is_boss() else "damage", art_box.get_center() - Vector2(11, 11), 22)
	var roles: PackedStringArray = _lead.get("forecast_roles", PackedStringArray()) # 当前头像实际具备的主要威胁。
	if _compact and not uncertain and not roles.is_empty():
		if _count == 1:
			_pin_glyph(roles[0], Vector2(57, 8), 15)
		else:
			_pin_glyph(roles[0], Vector2(43, 24), 10)
	accessibility_name = str(lead.title) if not _compact else ("路线未定" if uncertain else "第 %d 路" % (int(lead.lane) + 1))
	accessibility_description = "%d 个参战单位，压力%s" % [count, ["低", "中", "高"][_grade - 1]]
	if not _compact:
		accessibility_description += "，已在场待命" if bool(lead.waiting) else "，开战后 %s 秒" % time
	queue_redraw()

## [param value] 本标记是否展开。点击落点和牌形保持原位。
func select(value: bool) -> void:
	_selected = value
	queue_redraw()

## [param key] 现有属性符号，[param at] 局部左上角，[param edge] 逻辑像素。
func _pin_glyph(key: String, at: Vector2, edge: int) -> void:
	var glyph := RiftAssemblyGlyph.icon(self, key, edge) # 复用战场装配的属性字面。
	glyph.tint = LEVELS[_grade - 1]
	glyph.position = at
	glyph.size = Vector2.ONE * edge

## 是否需要使用原生守关者的头像目录。
func _is_boss() -> bool:
	return int(_lead.card_type) == ResourceCardReference.CardType.ZombieBoss

## [param bounds] 头像预留位置，[param art] 图鉴预览接口。只合成实际用得到的头像。
func _draw_portrait(bounds: Rect2, art: Script) -> bool:
	var species: int = int(_lead.preview_species) # 保留冻结的物种身份。
	if not _is_boss():
		var tier: int = AdventureZombieTierCatalog.tier_ids().find(StringName(_lead.tier)) + 1 # 图鉴等阶从 1 起。
		return art.draw_thumbnail(self, "zombie", species, bounds, maxi(1, tier))
	var texture: Texture2D = BossArt.texture_for(species) # 普通遭遇不取 Boss 美术。
	if texture == null:
		return false
	var image := BossPortrait.new() # 用方形肖像适配窄图章，保持原点击区域。
	var extent := Vector2.ONE * minf(bounds.size.x, bounds.size.y) # 较短的边决定头像边长。
	image.position = bounds.get_center() - extent * 0.5
	image.size = extent
	add_child(image)
	image.present(species, texture)
	return true

## 低照度木纹配色和铜边。尖端代表进入对应攻防行。
func _draw() -> void:
	var ink: Color = LEVELS[_grade - 1] # 颜色与三颗凸铆的填充同时变化。
	var lit: bool = _selected or is_hovered() or has_focus() # 键盘与鼠标使用同样的光。
	var plate := Rect2(7 if _compact and not _uncertain else 1, 2, size.x - (8 if _compact and not _uncertain else 2), size.y - 4) # 让箭头留在实际热区内。
	var fill := Color("2b3529") if lit else Color("202b20") # 深衬压住草地和路面纹理。
	if _grade == 3:
		fill = Color("3b3025") if lit else Color("30281e")
	RiftBattleSkin.plate(self, plate, 5, fill, Color(ink, 0.91 if lit else 0.65))
	draw_line(plate.position + Vector2(7, 2), Vector2(plate.end.x - 7, plate.position.y + 2), Color(ink, 0.22), 1.0, true)
	if _compact:
		if not _uncertain:
			var apex := Vector2(1, size.y * 0.5) # 短箭尖始终朝向当前攻防行。
			draw_colored_polygon(PackedVector2Array([apex, apex + Vector2(7, -4), apex + Vector2(7, 4)]), Color(ink, 0.82))
		else:
			RiftBattleSkin.badge(self, "?", Vector2(44, 23) if _count > 1 else Vector2(58, 5), ink)
		if _count > 1:
			_crowd(Vector2(48, 17), ink)
			_number(str(_count), Vector2(56, 7), size.x - 61, 16, RiftBattleSkin.LIGHT, true)
		_marks(Vector2(63, 31), ink)
	else:
		_number(_time, Vector2(4, 43), size.x - 8, 12, ink)
		if _count > 1:
			RiftBattleSkin.badge(self, "×%d" % _count, Vector2(size.x - 4, 2), RiftBattleSkin.LIGHT, true)
		draw_line(Vector2(8, 42), Vector2(size.x - 8, 42), Color(ink, 0.34), 1.0, true)


## [param at] 群体计数的图标中心，[param ink] 当前标记颜色。原型头像代表首要威胁，数字的独立群体图案代表整路。
func _crowd(at: Vector2, ink: Color) -> void:
	draw_circle(at + Vector2(3.6, -3.0), 1.8, Color(ink, 0.56), true, -1.0, true)
	draw_arc(at + Vector2(3.6, 2.4), 2.8, -PI, 0.0, 8, Color(ink, 0.56), 1.1, true)
	draw_circle(at + Vector2(-2.4, -3.4), 2.2, ink, true, -1.0, true)
	draw_arc(at + Vector2(-2.4, 2.7), 3.5, -PI, 0.0, 8, ink, 1.3, true)
## [param at] 压力刻度中点，[param ink] 当前档位墨色。
func _marks(at: Vector2, ink: Color) -> void:
	for index: int in 3: # 压力高时最右一颗用尖形强调。
		var center: Vector2 = at + Vector2((index - 1) * 7.0, 0) # 依次点亮低、中、高。
		if index == 2 and _grade == 3:
			draw_colored_polygon(PackedVector2Array([center + Vector2(0, -3), center + Vector2(3, 2), center + Vector2(-3, 2)]), ink)
		else:
			draw_circle(center, 1.8, Color(ink, 0.92 if index < _grade else 0.26), true, -1.0, true)

## [param value] 有意义的时间或数量，[param at] 可用行起点，[param width] 行宽，[param pixels] 推荐字号。
## [param ink] 字色，[param align_right] 与图标共处时把数量收在右沿。
func _number(value: String, at: Vector2, width: float, pixels: int, ink: Color, align_right: bool = false) -> void:
	var font: Font = get_theme_default_font() # 沿用战斗 HUD 的衬线体。
	var wide: float = font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x # 长时间范围避免撑出边框。
	var px: int = maxi(9, floori(pixels * minf(1.0, width / maxf(1.0, wide)))) # 只在高楼层出现多位数时收字。
	draw_string(font, at + Vector2(0, font.get_ascent(px)), value,
		HORIZONTAL_ALIGNMENT_RIGHT if align_right else HORIZONTAL_ALIGNMENT_CENTER, width, px, ink)
