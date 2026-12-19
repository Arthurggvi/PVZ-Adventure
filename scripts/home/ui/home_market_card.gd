## 家具和饰面货牌。原生按钮固定命中区域，预览、按压和成交反馈独立运动。
extends Button

## 使用冒险商店已有的无衬线字体、金币格式和圆角样式。
const Style := preload("res://scripts/adventure/shop/shop_skin.gd")
## 单张货牌在面板逻辑坐标的尺寸。
const CARD_SIZE := Vector2(194, 158)
## 两列两行横向货牌，右侧只展示名字、核心用途和价格。
const SPECIAL_CARD_SIZE := Vector2(298, 158)
## 饰面需要更大的陈列面，以看到实际笔触、木纹及瓷砖接缝。
const SAMPLE_CARD_SIZE := Vector2(298, 329)
## 模型相对货牌左上角的静止位置，单位逻辑像素。
const ART_POSITION := Vector2(38, -2)
## 样板相对货牌左上角的静止位置，单位逻辑像素。
const SAMPLE_POSITION := Vector2(18, 22)
## 左下的商品名称。
var _title: Label
## 仅特殊家具显示一行用途，避免货架内堆叠规则。
var _usage: Label
## 商品的确认金币价格。
var _price: Label
## 由正式模型或房间材质绘制的商品预览。
var _art: Control
## 预览补间的原位纵坐标，单位逻辑像素。
var _art_y := 0.0
## 当前货位的售罄或拥有标记。
var _status_panel: Panel
## 卖完或买断时显示的文字。
var _status_text := ""
## 按压、悬停和聚焦共用的抬升补间。
var _lift: Tween
## 当次交易完成的标记及模型淡出补间。
var _sale: Tween
## 售罄或已拥有的货牌仍可查看，停止悬停抬升。
var _is_claimed := false
## 原生按钮按下到释放之间产生轻微回压。
var _armed := false

## [param paper] 为展台背景，[param coin] 为金币图标，[param sample] 显示饰面，[param special] 启用横向说明。
func configure(paper: Texture2D, coin: Texture2D, sample := false, special := false) -> void:
	size = SPECIAL_CARD_SIZE if special else (SAMPLE_CARD_SIZE if sample else CARD_SIZE)
	toggle_mode = true
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	add_theme_stylebox_override("normal", _frame(Color("f2e1bd"), Color("bea47a")))
	add_theme_stylebox_override("hover", _frame(Color("fff0cf"), Color("e3ba79")))
	add_theme_stylebox_override("pressed", _frame(Color("f8e5ba"), Color("e5a657"), 2))
	add_theme_stylebox_override("hover_pressed", _frame(Color("fff0cc"), Color("e5a657"), 2))
	add_theme_stylebox_override("focus", _frame(Color.TRANSPARENT, Color("a35436"), 2))
	if sample:
		var mount := Style.panel(self, Rect2(11, 11, 276, 249), Color("3d5145"), Color("a58d67"), 8) # 样板与纸质货牌之间的木色托盘。
		var tray := mount.get_theme_stylebox("panel") as StyleBoxFlat # 压低托盘本身的投影，保留边缘层次。
		tray.shadow_size = 2
		tray.shadow_offset = Vector2(0, 1)
		_art = ColorRect.new()
		_art.position = SAMPLE_POSITION
		_art.size = Vector2(262, 228)
	else:
		var field := TextureRect.new() # 同一张小纹理在六个展台采样。
		field.mouse_filter = MOUSE_FILTER_IGNORE
		field.texture = paper
		field.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		field.position = Vector2(4, 4)
		field.size = Vector2(123, 150) if special else Vector2(186, 110)
		add_child(field)
		var model := TextureRect.new() # 模型保持图集原始宽高比。
		model.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		model.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		model.position = Vector2(0, 14) if special else ART_POSITION
		model.size = Vector2(130, 130) if special else Vector2(118, 118)
		if Global.mobile.enabled and not special:
			model.size = Vector2(105, 105)
			model.position = Vector2(45, -2)
		_art = model
	_art.mouse_filter = MOUSE_FILTER_IGNORE
	_art_y = _art.position.y
	add_child(_art)
	var info_y := 267.0 if sample else 109.0 # 名称与价格始终留在预览下方。
	_title = Style.label(self, "", Rect2(12, info_y, size.x - 24, 24), 22 if sample or special else 18, Color("35281f"))
	_title.autowrap_mode = TextServer.AUTOWRAP_OFF
	var price_y := 299.0 if sample else 132.0 # 数字与金币图标共用基线。
	_price = Style.label(self, "", Rect2(34, price_y, 140, 19), 20 if special else 18, Color("6d4627"))
	_price.add_theme_font_override("font", Style.NUMBER_FONT)
	var icon := TextureRect.new() # 与页首钱包的图形一致。
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	icon.texture = coin
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.position = Vector2(12, price_y - 2.0)
	icon.size = Vector2(19, 19)
	add_child(icon)
	if special:
		_title.position = Vector2(130, 22)
		_title.size.x = 160
		_usage = Style.label(self, "", Rect2(130, 58, 164, 32), 18, Color("655036"))
		var rule := ColorRect.new() # 一条平整的纸面分隔线，不使用浮动面板的投影。
		rule.color = Color("cbb087")
		rule.position = Vector2(130, 100)
		rule.size = Vector2(150, 1)
		rule.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(rule)
		icon.position = Vector2(130, 113)
		_price.position = Vector2(154, 112)
		_price.size.x = 128
	_status_text = Global.localization.revision_text("ui.home.home_market_card.configure", "已拥有") if sample else Global.localization.revision_text("ui.home.home_market_card.configure", "已售罄")
	_status_panel = Style.panel(self, Rect2(size.x - 83, 12, 70, 24), Color("28443e"), Color("81907a"), 7)
	if special:
		_status_panel.position.x = 10
	var status := Style.label(_status_panel, _status_text, Rect2(0, 0, 70, 24), 16, Style.CREAM) # 以文字区分两种成交状态。
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if Global.mobile.enabled:
		_title.add_theme_font_override("font", Style.FONT)
		_title.add_theme_font_size_override("font_size", Global.mobile.font_size(18, 20, 23))
		_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_price.add_theme_font_size_override("font_size", Global.mobile.font_size(18, 20, 23))
		status.add_theme_font_override("font", Style.FONT)
		status.add_theme_font_size_override("font_size", Global.mobile.font_size(16, 18, 20))
		if special:
			_usage.add_theme_font_size_override("font_size", Global.mobile.font_size(18, 18, 20))
			_usage.position = Vector2(119, 48)
			_usage.size = Vector2(174, 50)
			_usage.add_theme_constant_override("line_spacing", -3)
			_title.position = Vector2(119, 14)
			_title.size.x = 174
			_art.size = Vector2(116, 116)
			_art.position.y = 21
			_art_y = _art.position.y
		else:
			_title.position.y = 265 if sample else 101
			_price.position.y = 294 if sample else 128
			icon.position.y = _price.position.y + 3
	_status_panel.hide()
	mouse_entered.connect(_animate_art)
	mouse_exited.connect(_animate_art)
	button_down.connect(_set_armed.bind(true))
	button_up.connect(_set_armed.bind(false))
	focus_entered.connect(_animate_art)
	focus_exited.connect(_animate_art)

## [param offer] 为当前报价，[param title] 为商品名，[param preview] 为模型贴图或样板材质。
func bind_offer(offer: Dictionary, title: String, preview: Resource) -> void:
	_is_claimed = bool(offer.get("owned", offer.get("sold", false)))
	_armed = false
	if _art is TextureRect:
		(_art as TextureRect).texture = preview as Texture2D
	else:
		_art.material = preview as ShaderMaterial
	_title.text = title
	if _usage != null:
		_usage.text = _special_usage(str(offer.id))
		if Global.mobile.enabled:
			_usage.text = _usage.text.replace(" 1～3 ", "1～3")
	_price.text = Style.money(int(offer.price))
	_update_accessibility()
	set_pressed_no_signal(false)
	_reset_preview()

## 返回固定货牌 [param id] 的单行用途，花盆继续使用现有种植流程。
static func _special_usage(id: String) -> String:
	match id:
		"fertilizer_mixer":
			return HomeDisplayText.caption("workshop.fertilizer", "随机 1～3 星化肥")
		"growth_catalyst":
			return HomeDisplayText.caption("workshop.agent", "随机 1～3 星生长剂")
		"lab_bench":
			return HomeDisplayText.caption("workshop.bench", "3 合 1 · 最高 S 级")
	return HomeDisplayText.caption("workshop.pot", "收获植物或金币")

## [param selected] 为订单栏当前查看的货品。货牌与按钮命中范围保留原位。
func set_selected(selected: bool) -> void:
	if button_pressed != selected:
		set_pressed_no_signal(selected)
	_animate_art()

## 交易保存后把售罄或拥有签盖到同一货位，已购的样板继续展示原色。
func mark_claimed() -> void:
	_is_claimed = true
	if is_instance_valid(_sale):
		_sale.kill()
	_status_panel.show()
	_status_panel.modulate.a = 0.0
	_status_panel.position.y = 6.0
	_update_accessibility()
	_animate_art()
	_sale = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_sale.tween_property(_status_panel, "modulate:a", 1.0, 0.22)
	_sale.tween_property(_status_panel, "position:y", 12.0, 0.25)
	if _art is TextureRect:
		_sale.tween_property(_art, "self_modulate:a", 0.53, 0.27)

## 架位换新时直接同步购入信息，由外层负责整格淡入。
func _reset_preview() -> void:
	if is_instance_valid(_sale):
		_sale.kill()
	if is_instance_valid(_lift):
		_lift.kill()
	_status_panel.position.y = 12.0
	_status_panel.modulate.a = 1.0
	_status_panel.visible = _is_claimed
	_art.self_modulate.a = 0.53 if _is_claimed and _art is TextureRect else 1.0
	_art.position.y = _art_y

## 把名称、价格与购买状态汇入原生可访问名称。
func _update_accessibility() -> void:
	accessibility_name = Global.localization.revision_text("home.market.card.accessibility", "%s，%s 金币%s") % [_title.text, _price.text, "，" + _status_text if _is_claimed else ""]
	if _usage != null:
		accessibility_description = _usage.text

## [param active] 来自按钮的按下和释放信号，对触屏与键盘也生效。
func _set_armed(active: bool) -> void:
	_armed = active
	_animate_art()

## 悬停或键盘焦点只抬起模型，按压时轻微回落。
func _animate_art() -> void:
	if is_instance_valid(_lift):
		_lift.kill()
	var rise := 0.0 # 完成交易的商品保留原位。
	if not _is_claimed and (is_hovered() or has_focus() or button_pressed):
		rise = 1.0 if _armed else -4.0
	_lift = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_lift.tween_property(_art, "position:y", _art_y + rise, 0.14)

## 默认商店边框收去阴影，用 [param fill]、[param rim] 和 [param thickness] 划分货盘。
static func _frame(fill: Color, rim: Color, thickness: int = 1) -> StyleBoxFlat:
	var frame := Style.box(fill, rim, 13) # 弧度与订单栏一致，采用低对比亮边。
	frame.shadow_size = 0
	frame.set_border_width_all(thickness)
	return frame
