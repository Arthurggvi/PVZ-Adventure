## 皮包的可见内胆。原收纳、装配槽和词条控件挂在同一张材质底图上。
extends RiftInventoryView


## 牌桌复用相同的安全区、背景与说明字号规则。
const Phone := preload("res://scripts/rift/ui/production/rift_mobile_desk.gd")


## 聚光只照装配垫和托盘周围，位于立绘与装配槽背后。
const SPOTLIGHT := preload("res://shaders/rift/rift_satchel_spotlight.gdshader")
## 收纳、词条与数字共用现有卡名用字的本地衬线字库。
const TYPEFACE := "res://assets/rift/ui/fonts/RiftSatchelSerif.otf"
## 按品质顺序使用银白、冷蓝、雾紫与暖金，透明度只控制布面的入射强度。
const SPOTLIGHT_TONES: Array[Color] = [Color(0.88, 0.86, 0.77, 0.70), Color(0.31, 0.61, 1.0, 0.95), Color(0.76, 0.36, 1.0, 0.96), Color(1.0, 0.66, 0.23, 0.97)]
## 低反光的暖金匙扣色与米白文字。
const BRASS := Color("c5a57a")
## 在暗色布纹上保持字形清晰。
const LINEN := Color("f0e4c7")
## 深橄榄字缘减轻褶皱处的干扰。
const INK := Color("282718")

## 此容器承载三组原生窗格，袋体与它共用上层姿态。
var _lining: Control
## 品质切换只渐变这束光，常态稳定。
var _spot: ColorRect
## 上次点亮的品级，负一表示没有在台上的基座。
var _lit_grade := -1
## 基座与换株箭头复用同一托盘。
var _bench: VBoxContainer
## 旧有分页中唯一需要滚动的收纳内袋。
var _pocket: ScrollContainer
## 沿用原拖放节点；固定在滚动袋口下缘，满页时仍可卸下。
var _return_strip: RiftAssemblyDrag
## 词条超出布夹时使用的独立滚动区。
var _readout: ScrollContainer
## 上次完成呈现的页身份；消费同一帧的多次原生重排。
var _page_identity := ""
## 同一页的重排只重绘样式一次。
var _skin_queued := false
## 上次已展示的基座身份。
var _shown_base := ""
## 上次已展示的真实弹药身份，用于识别单槽装配。
var _shown_ammo: Array[String] = []
## 上次展示词条的物件身份。
var _shown_detail := ""

## 以袋体缝线为定位依据安放现有交互；只在首次打开时换父级。
func fit_satchel() -> void:
	var header := _capacity.get_parent().get_parent().get_parent() as HBoxContainer # 原有标题、容量和返回共用行。
	var old_split := _collection.get_parent() # 移走可复用窗格后仅剩分隔占位。
	_bench = _stage.get_parent() as VBoxContainer
	_lining = Control.new()
	_lining.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lining.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_lining.size = size
	add_child(_lining)
	_place(header, Rect2(0.050, 0.136, 0.901, 0.081))
	_place(_collection, Rect2(0.038, 0.247, 0.239, 0.652))
	_collection.add_theme_constant_override("separation", 6)
	_place(_bench, Rect2(0.303, 0.255, 0.392, 0.656))
	_readout = _scroll_port()
	_place(_readout, Rect2(0.735, 0.258, 0.220, 0.622))
	_detail.reparent(_readout, false)
	_detail.custom_minimum_size.x = 0
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	remove_child(old_split)
	old_split.queue_free()

	_skin_header(header)
	_stage._title.add_theme_font_size_override("font_size", 38)
	_stage._title.add_theme_constant_override("outline_size", 4)
	_stage._title.add_theme_color_override("font_outline_color", INK)
	_stage._portrait.resized.connect(_anchor_portrait)
	_install_spot()
	_install_pocket()
	_style_storage()
	_update_subject(false)
	_align_readout()

## [param tween] 开袋共用的时间轴；三片口袋先后安定，保持物件与命中区一起运动。
func settle_pockets(tween: Tween) -> void:
	# 左袋、装配垫和词条夹的落定依次错开。
	for pane: Control in [_collection, _bench, _readout]:
		var delay := 0.095 if pane == _collection else (0.14 if pane == _bench else 0.18) # 真实秒。
		pane.modulate.a = 0.0
		tween.tween_property(pane, "modulate:a", 1.0, 0.23).set_delay(delay).set_trans(Tween.TRANS_SINE)
		tween.tween_property(pane, "position:y", pane.position.y, 0.27).from(pane.position.y + 10.0).set_delay(delay).set_ease(Tween.EASE_OUT)

## 沿用真实构筑刷新；只给发生变化的物件补上视觉落点。
func refresh(locate: bool=false) -> void:
	super.refresh(locate)
	if is_instance_valid(_lining):
		_update_subject(true)
		_align_readout()

## 原位收合前先移除可能固定在袋体外的浮签。
func close_readout() -> void:
	_hover_service.dismiss()

## [param part] 原交互控件，[param field] 对应袋身的归一化区域。
func _place(part: Control, field: Rect2) -> void:
	if part.get_parent() == null:
		_lining.add_child(part)
	else:
		part.reparent(_lining, false)
	part.custom_minimum_size.x = 0
	part.position = field.position * size
	part.size = field.size * size

## 名称拉开一点字间距；分类、数字、排序及详情沿用同字族的紧凑字面。
func _apply_assembly_theme() -> void:
	super._apply_assembly_theme()
	var serif := load(TYPEFACE).duplicate() as FontFile # 当前背包独占回退配置，新卡名缺字时仍可读。
	serif.fallbacks = [RiftRouteConfig.font()]
	var display := FontVariation.new() # 已是实字重，只给大字轻微提重与疏排。
	display.base_font = serif
	display.variation_embolden = 0.16
	display.spacing_glyph = 1
	theme.default_font = serif
	theme.set_font("font", "AssemblyHeading", display)
	theme.set_font("font", "AssemblyNumber", serif)
	theme.set_font("font", "Button", serif)
	theme.set_font("font", "OptionButton", serif)
	theme.set_font("normal_font", "RichTextLabel", serif)
	theme.set_font("bold_font", "RichTextLabel", display)
	for kind: StringName in [&"AssemblyHeading", &"AssemblyNumber", &"Button", &"OptionButton"]: # 名称与小字使用同一暗边。
		theme.set_constant("outline_size", kind, 2)
		theme.set_color("font_outline_color", kind, INK)

## [param header] 原动作与容量行，只保留容量和返回。
func _skin_header(header: HBoxContainer) -> void:
	var title := header.get_child(0) # 移除冗余页面名称，留出完整皮面。
	header.remove_child(title)
	title.queue_free()
	var capacity := _capacity.get_parent().get_parent() as Button # 图标和数字共用同一热区。
	capacity.custom_minimum_size = Vector2(118, 60) if Global.mobile.enabled else Vector2(94, 40)
	capacity.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var counter := capacity.get_child(0) as HBoxContainer # 数量及其容量图标。
	counter.alignment = BoxContainer.ALIGNMENT_CENTER
	_button_skin(capacity, false)
	Phone.readout(counter, 28, 34)
	var back := header.get_child(header.get_child_count() - 1) as Button # 原有返回动作。
	back.text = ""
	back.icon = RiftRouteConfig.icon("back")
	back.expand_icon = true
	back.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	back.custom_minimum_size = Vector2(81, 60) if Global.mobile.enabled else Vector2(53, 45)
	back.add_theme_constant_override("icon_max_width", 44 if Global.mobile.enabled else 24)
	back.accessibility_name = Global.localization.revision_text("ui.rift.ui.production.rift_satchel_inventory._skin_header", "返回")
	RiftAssemblyHover.bind(back, {"kind": "fact", "title": "返回", "body": ""})
	_button_skin(back, false)

## 满袋可滚动，空白衬里仍接受原来的拖回卸下操作。
func _install_pocket() -> void:
	var list := _collection._list # 保留列表节点与原生拖放路径。
	var at := list.get_index() # 滚动层放回原列表所在位置。
	_pocket = _scroll_port()
	_pocket.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_collection.add_child(_pocket)
	_collection.move_child(_pocket, at)
	list.reparent(_pocket, false)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.child_order_changed.connect(_queue_storage_skin)

## 夹层只在内容超出时显示窄滚动条，聚焦时自动露出原控件。
func _scroll_port() -> ScrollContainer:
	var port := ScrollContainer.new() # 内容超出缝边时滚动，袋体尺寸保持不变。
	port.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	port.follow_focus = true
	port.scroll_deadzone = 8
	return port

## 标题贴着袋盖，数据从压缝下方开始，预估状态也共用这条视觉基线。
func _align_readout() -> void:
	for panel: Control in [_detail._body, _detail._preview]:
		if panel.get_child_count() == 0:
			continue
		var flap := panel.get_child(0) as HBoxContainer # 原名称与详情热区。
		flap.custom_minimum_size.y = 87
		Phone.readout(panel, 23, 28)
		for control: Control in flap.get_children():
			control.size_flags_vertical = Control.SIZE_SHRINK_BEGIN

## 将批量重建列表后的样式刷新合并到下一次布局。
func _queue_storage_skin() -> void:
	if _skin_queued:
		return
	_skin_queued = true
	_style_storage.call_deferred()

## 皮革牌签留在袋口；同页的选中变化由缝边响应，翻页才移动内容。
func _style_storage() -> void:
	if not is_inside_tree():
		_skin_queued = false
		return
	_skin_queued = true
	_dock_return()
	# 原生分类更新仍负责切换选中身份。
	for tab: Button in _collection._tabs.values():
		_button_skin(tab, tab.button_pressed)
		tab.custom_minimum_size.y = 61 if Global.mobile.enabled else 44
		tab.add_theme_font_size_override("font_size", Global.mobile.font_size(21, 24, 27))
	var list := _collection._list # 当前页产生的真实条目。
	var page := "%s:%d:%d" % [_collection._kind, _collection._page, _collection._sort] # 唯一可见页。
	var slide := not _page_identity.is_empty() and _page_identity != page # 切换时滑入原袋口。
	if slide:
		_pocket.set_deferred("scroll_vertical", 0)
	_page_identity = page
	# 分页和排序仅在有选择空间时上桌，保留位置以免拖动目标跳动。
	var multi_page := not (_collection._prev.disabled and _collection._next.disabled) # 是否真实存在第二页。
	_collection._pager.self_modulate.a = 1.0
	for arrow: Button in [_collection._prev, _collection._next]:
		arrow.modulate.a = 1.0 if multi_page else 0.0
		_button_skin(arrow, false)
		if Global.mobile.enabled:
			arrow.custom_minimum_size = Vector2(61, 57)
			arrow.add_theme_font_size_override("font_size", 32)
	var sort := _collection._sort_button # 复用获取顺序、稀有度和名称排序。
	sort.disabled = _collection._order.size() < 2
	sort.modulate.a = 0.0 if sort.disabled else 1.0
	_button_skin(sort, false)
	if Global.mobile.enabled:
		_collection._pager.add_theme_font_size_override("font_size", Global.mobile.font_size(15, 21, 24))
		sort.custom_minimum_size.y = 55
		sort.add_theme_font_size_override("font_size", Global.mobile.font_size(15, 21, 24))
		RiftAssemblyTheme.mobile_menu(sort.get_popup())
		sort.visible = not sort.disabled

	# 卸下目标仍由原控件出现；列表行只改变内层外观。
	for item: Control in list.get_children():
		if not item is Button or item == _collection._return_zone:
			continue
		var info: Dictionary = item.get_meta("assembly_detail", {}) # 词条系统携带的原物件数据。
		var identity: Variant = info.get("index") if _collection._kind == "book" else info.get("uid") # 排序前后均使用原库存身份。
		var held: bool = identity != null and identity == _collection._selected # 只标选中的那一件。
		_button_skin(item, held)
		if Global.mobile.enabled:
			Phone.readout(item, 23, 26)
			var content := item.get_child(0) as Control # 多词条会撑高行，保留上下皮革间隙。
			item.custom_minimum_size.y = maxf(82, content.get_combined_minimum_size().y + 12)
		if slide:
			RiftUiFeedback.reveal(item, 0.19)
			var face := item.get_child(0) as Control # 动的是内容，行的拖放热区留在袋口。
			if face != null:
				var animation := RiftUiFeedback._tween(face, "rift_satchel_row").set_parallel(true) # 短距离滑落。
				animation.tween_property(face, "offset_top", face.offset_top, 0.21).from(face.offset_top + 9.0).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
				animation.tween_property(face, "offset_bottom", face.offset_bottom, 0.21).from(face.offset_bottom + 9.0).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_skin_queued = false

## 交互仍由原收纳节点处理；每次换页只替换同一位置的落点。
func _dock_return() -> void:
	var target := _collection._return_zone # 当前页创建的合法卸下区域。
	if _return_strip == target:
		return
	if is_instance_valid(_return_strip):
		_collection.remove_child(_return_strip)
		_return_strip.queue_free()
	_return_strip = target
	target.reparent(_collection, false)
	_collection.move_child(target, _pocket.get_index() + 1)
	target.custom_minimum_size.y = 54 if Global.mobile.enabled else 40
	if Global.mobile.enabled:
		target.add_theme_font_size_override("font_size", 24)
	target.size_flags_vertical = Control.SIZE_FILL
	target.focus_mode = Control.FOCUS_NONE

## [param ammo] 原拖放身份，只有从构筑持有的弹药才显示卸下落点。
func _drag_start(ammo: String) -> void:
	super._drag_start(ammo)
	if _collection._return_active and is_instance_valid(_return_strip):
		_return_strip.add_theme_stylebox_override("normal", _leather(Color("3c402c"), Color("ac9f74"), 0.79))
		RiftUiFeedback.reveal(_return_strip, 0.12)

## 拖放结束后皮革袋口恢复安静，原拖放结果照常处理。
func _drag_end() -> void:
	super._drag_end()
	if is_instance_valid(_return_strip):
		_return_strip.add_theme_stylebox_override("normal", StyleBoxEmpty.new())

## [param control] 原生按钮，[param active] 选中物件以暖金缝边标出。
func _button_skin(control: BaseButton, active: bool) -> void:
	var rest := _leather(Color("4c422d") if active else Color("2c2b1e"), Color("ae8f5a") if active else Color("7e7550"), 0.79 if active else 0.49) # 常态皮面。
	var hover := _leather(Color("555039"), BRASS, 0.87) # 窗光掠过时显出针脚。
	var pressed := _leather(Color("292519"), Color("b0905f"), 0.92) # 压下时光线收窄。
	control.add_theme_stylebox_override("normal", rest)
	control.add_theme_stylebox_override("hover", hover)
	control.add_theme_stylebox_override("pressed", rest if active else pressed)
	control.add_theme_stylebox_override("hover_pressed", hover)
	control.add_theme_stylebox_override("disabled", _leather(Color("29291c"), Color("635d46"), 0.28))
	control.add_theme_color_override("font_color", LINEN)
	control.add_theme_color_override("font_pressed_color", LINEN)

## [param tone] 皮面颜色，[param welt] 压边色，[param opacity] 透出底图纹理的比例。
func _leather(tone: Color, welt: Color, opacity: float) -> StyleBoxFlat:
	var style := RiftAssemblyTheme.flat(Color(tone, opacity), Color(welt, opacity), 6) # 薄面层让帆布纹透出。
	style.shadow_color = Color(0.065, 0.051, 0.030, opacity * 0.52)
	style.shadow_offset = Vector2(0, 2)
	style.shadow_size = 3
	return style

## 以植物在原图里的落脚点缩放，避免切换时浮在底座之外。
func _anchor_portrait() -> void:
	var portrait := _stage._portrait # 现有植物图与可点击立绘。
	var bounds := RiftAssemblyPortraitBounds.bounds(_stage._species) # 使用透明边界的固有尺寸。
	portrait.pivot_offset = Vector2(bounds.get_center().x, bounds.end.y) * portrait.size / 320.0

## [param animate] 在辨认出基座或弹药真实变化时才进行落座。
func _update_subject(animate: bool) -> void:
	_update_spot(animate)
	_anchor_portrait()
	var portrait := _stage._portrait # 只缩放立绘，托盘和弹槽保持原位。
	var base_changed := _uid != _shown_base # 对应结构变化，不由悬停触发。
	if not animate:
		portrait.scale = Vector2.ONE * 0.80
	elif base_changed:
		var motion := RiftUiFeedback._tween(portrait, "rift_satchel_subject") # 以托盘接触点止住。
		motion.tween_property(portrait, "scale", Vector2.ONE * 0.80, 0.26).from(Vector2.ONE * 0.72).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# 仅成功装入的物件落座；拒绝仍由原弹槽反馈颜色。
	for index: int in _stage._equipped.size():
		var ammo := _stage._equipped[index] # 原构筑快照中的当前槽内容。
		if not animate or base_changed or ammo.is_empty() or index >= _shown_ammo.size() or ammo == _shown_ammo[index]:
			continue
		var icon := _stage._slots[index].get_child(0) as TextureRect # 已嵌入圆槽的原弹药图。
		if icon != null:
			_seat_icon.call_deferred(icon)
	_shown_base = _uid
	_shown_ammo = _stage._equipped.duplicate()
	var detail := str(_detail._model.get("name", "")) # 词条内容不随翻页闪烁。
	if animate and _shown_detail != detail:
		_readout.set_deferred("scroll_vertical", 0)
		RiftUiFeedback.reveal(_detail._body, 0.18)
	_shown_detail = detail
	var arrows := _bench.get_child(_bench.get_child_count() - 1) as HBoxContainer # 切换基座的双向五金按钮。
	var has_choices := _build.base_ids().size() > 1 # 单株时没有可以切换的目标。
	arrows.modulate.a = 1.0 if has_choices else 0.0
	for arrow: Button in arrows.get_children():
		arrow.disabled = not has_choices
		_button_skin(arrow, false)
		if Global.mobile.enabled:
			arrow.custom_minimum_size = Vector2(61, 57)
			arrow.add_theme_font_size_override("font_size", 32)

## 为装配垫安装一盏局部光，不接收鼠标也不覆盖托盘或物件。
func _install_spot() -> void:
	_spot = ColorRect.new()
	_spot.color = Color(1.0, 1.0, 1.0, 0.0)
	_spot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_spot.show_behind_parent = true
	var lamp := ShaderMaterial.new() # 仅本次打开持有的光向和托盘位置。
	lamp.shader = SPOTLIGHT
	_spot.material = lamp
	_stage.add_child(_spot)
	_spot.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.resized.connect(_aim_spot)
	_aim_spot()

## 让光的散射沿着原托盘宽度和高度，不受装配窗格缩放影响。
func _aim_spot() -> void:
	var lamp := _spot.material as ShaderMaterial # 材质参数只在布局改变时重算。
	var plate := _stage._platform # 既有装配台的实际托盘范围。
	lamp.set_shader_parameter(&"plinth_y", clampf((plate.position.y + plate.size.y * 0.22) / maxf(_stage.size.y, 1.0), 0.55, 0.86))
	lamp.set_shader_parameter(&"plinth_radius", clampf(plate.size.x * 0.51 / maxf(_stage.size.x, 1.0), 0.18, 0.35))

## [param animate] 换基座才过渡灯色，初次出现随装配垫入场。
func _update_spot(animate: bool) -> void:
	_aim_spot()
	var grade := -1 if _uid.is_empty() else _stage._grade # 复用真实基座分档。
	if grade == _lit_grade:
		return
	_lit_grade = grade
	var tone := SPOTLIGHT_TONES[grade] if grade >= 0 else Color(_spot.color, 0.0) # 无对象时收光。
	if not animate:
		_spot.color = tone
		return
	var motion := RiftUiFeedback._tween(_spot, "rift_satchel_light") # 快速切换时保留正显示的颜色。
	motion.tween_property(_spot, "color", tone, 0.28).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

## [param icon] 槽节点完成布局后的可见弹药图，过期则忽略。
func _seat_icon(icon: TextureRect) -> void:
	if not is_instance_valid(icon) or not icon.is_inside_tree():
		return
	icon.pivot_offset = icon.size * 0.5
	var motion := RiftUiFeedback._tween(icon, "rift_satchel_seat").set_parallel(true) # 单次机械回弹。
	motion.tween_property(icon, "scale", Vector2.ONE, 0.20).from(Vector2.ONE * 1.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	motion.tween_property(icon, "self_modulate:a", 1.0, 0.12).from(0.44)
