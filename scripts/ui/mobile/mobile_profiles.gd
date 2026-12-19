## 海滨的手机档案界面。使用原生 User、建档及改名面板的信号和校验，操作确认共用物品窗口的滚动弹窗。
extends Node

## 海滨已有的纸张、木框和操作按钮。
const Art := preload("res://scripts/adventure/ui/inventory_skin.gd")
## 单次提交、焦点约束和系统取消由通用弹窗统一维护。
const Notice := preload("res://scripts/adventure/ui/inventory_dialog.gd")
## 与菜单标题相同的正文字体。
const FACE := preload("res://assets/fonts/方正少儿_GBK.ttf")
## 当前唯一的档案控制器。
var _host: User
## 原建档与改名面板之下的列表。
var _list: Panel
## 确认期间保留输入框内容，界面仅显示最前面的提示。
var notice: Notice
## 登入中的档案不能删除，沿用 UserManager 的约束。
var _delete: Button
## 标题以下的操作和输入随着当前档案切换刷新。
var _actions: Array[Button] = []
## 已同步的字号与控件档位，安全区变化不必改写文字。
var _applied := Vector2i.ZERO

## [param host] 已完成本地化，在生成列表行之前接入手机样式。
func setup(host: User) -> void:
	_host = host
	_list = host.get_node("Panel")
	_frame(_list, Vector2(620, 510), Global.localization.text("mobile.profile.list", "选择档案"))
	var container := _list.get_node("PanelContainer") as PanelContainer # 保留原滚动焦点、手势和用户名按钮。
	container.set_anchors_preset(Control.PRESET_TOP_LEFT)
	container.position = Vector2(44, 94)
	container.size = Vector2(532, 278)
	container.add_theme_stylebox_override("panel", _surface(Color("ead4a8"), Color("b1905c")))
	host.v_box_container.add_theme_constant_override("separation", 4)
	host.button_create.get_node("Label").text = Global.localization.text("mobile.profile.add", "＋ 新建档案")
	row(host.button_create, host.button_create.get_node("Label"))
	_action(_list, host.texture_button_rename, "neutral", 44, 395, 128)
	_delete = _action(_list, host.texture_button_del, "danger", 180, 395, 116)
	_action(_list, host.texture_button_cancel, "neutral", 324, 395, 116)
	_action(_list, host.texture_button_ok, "confirm", 448, 395, 128)
	for form: Panel in [host.panel_create_new_user, host.panel_rename_user]: # 共用原生输入法、名称校验和按键回调。
		_form(form)
	for overlay: Dialog in [host.dialog_error, host.dialog_choose_null, host.dialog_create_user,
			host.panel_create_new_user.dialog_error, host.panel_rename_user.dialog_error]: # 原错误文本包含保存服务返回的实际原因。
		overlay.visibility_changed.connect(_show_error.bind(overlay))
	Global.mobile.layout_changed.connect(_refresh_scale)
	_refresh_scale()
	_sync()

## 用 [param title] 标明当前操作，在 [param form] 上保留原表单和信号，按 [param extent] 确定木框边界。
func _frame(form: Panel, extent: Vector2, title: String) -> void:
	form.set_anchors_preset(Control.PRESET_TOP_LEFT)
	form.custom_minimum_size = Vector2.ZERO
	form.position = -extent * .5
	form.size = extent
	form.get_node("TextureRect").hide()
	form.get_node("Label").hide()
	form.get_node("HBoxContainer").hide()
	form.add_theme_stylebox_override("panel", Art.texture_style("panels/outer_frame_ninepatch.png", 36))
	var paper: NinePatchRect = Art.panel(form, "panels/parchment_ninepatch.png", Vector2(23, 23), extent - Vector2(46, 46), 22) # 纸面在既有控件后方。
	form.move_child(paper, 0)
	var heading: Label = Art.label(form, title, Vector2(40, 36), Vector2(extent.x-80, 49), 33) # 标题不占用输入区域。
	heading.add_theme_font_override("font", FACE)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

## [param original] 仍是唯一动作入口。[param panel] 内用 [param kind]、[param x]、[param y] 和 [param width] 排布菜单同款按钮。
func _action(panel: Panel, original: BaseButton, kind: String, x: int, y: int, width: int) -> Button:
	var source := original.get_node("Label") as Label # 保留原生按钮的本地化用语。
	var button: Button = Art.action_button(panel, source.text, "buttons/action_"+kind, Vector2(x,y),
			Vector2(width,68), original.pressed.emit) # 背景、焦点和按下状态复用海滨的九宫格资源。
	button.add_theme_font_override("font", FACE)
	_actions.append(button)
	button.clip_text = true
	button.accessibility_name = source.text
	return button

## [param form] 居中显示。原生 LineEdit 只在用户触碰时开启输入法。
func _form(form: Panel) -> void:
	var title := Global.localization.text("mobile.profile.rename", "修改档名") if form == _host.panel_rename_user else Global.localization.text("mobile.profile.new", "新建档案") # 新建和修改有不同语义。
	_frame(form, Vector2(558, 320), title)
	form.get_node("Label2").hide()
	var field := form.get_node("Panel") as Panel # 将整条输入框放在键盘上方。
	field.position = Vector2(54, 102)
	field.size = Vector2(450, 68)
	field.add_theme_stylebox_override("panel", _surface(Color("ffefd0"), Color("936534")))
	var edit := field.get_node("LineEdit") as LineEdit # 手势选区、系统粘贴和输入法沿用 LineEdit。
	edit.flat = true
	# 聚焦时提亮整条输入框，避免默认白框叠在纸面内部。
	edit.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var idle := field.get_theme_stylebox("panel") # 失去焦点时恢复原来的纸色。
	var active := _surface(Color("fff4d7"), Color("426846")) # 绿色与选中档案的标记一致。
	active.set_border_width_all(3)
	edit.focus_entered.connect(field.add_theme_stylebox_override.bind("panel", active))
	edit.focus_exited.connect(field.add_theme_stylebox_override.bind("panel", idle))
	edit.offset_left = 14
	edit.offset_right = -14
	edit.placeholder_text = Global.localization.text("mobile.profile.prompt", "输入名字")
	edit.add_theme_color_override("font_color", Color("402916"))
	edit.add_theme_color_override("font_placeholder_color", Color("886c46"))
	edit.add_theme_color_override("caret_color", Color("402916"))
	edit.text_submitted.connect(func(_value: String) -> void: edit.release_focus())
	Global.mobile.watch_keyboard(edit, _host._fit_mobile)
	_action(form, form.get_node("HBoxContainer/ButtonCancel"), "neutral", 70, 200, 190)
	_action(form, form.get_node("HBoxContainer/ButtonOK"), "confirm", 298, 200, 190)
	form.visibility_changed.connect(_sync)

## [param fill] 为纸面或选中底色，[param rim] 描边保留区域分隔。
func _surface(fill: Color, rim: Color) -> StyleBoxFlat:
	var skin := StyleBoxFlat.new() # 每种状态独立调整描边。
	skin.bg_color = fill
	skin.border_color = rim
	skin.set_border_width_all(2)
	skin.set_corner_radius_all(9)
	skin.set_content_margin_all(5)
	return skin

## [param button] 使用原列表选择语义，[param caption] 省略超长档名，长按可读全名。
func row(button: Button, caption: Label) -> void:
	var create := button == _host.button_create # 新档入口与现有账号分色。
	button.accessibility_name = caption.text
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	caption.offset_left = 12
	caption.offset_right = -12
	caption.label_settings = null
	caption.add_theme_font_override("font", FACE)
	_row_size(button)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if not create:
		Global.mobile.reading.watch(button, Global.mobile.reading.show_text.bind(button, Global.localization.text("mobile.profile.name", "档案名称"), caption.text))
	_paint(button, caption, false)

## 更换档案后，面板与新建按钮仍然在场，不能沿用上一位玩家的大小。
func _refresh_scale() -> void:
	var settings := Vector2i(Global.mobile.text_percent, Global.mobile.ui_percent) # 只响应档位变化。
	if settings == _applied:
		return
	_applied = settings
	for button: Button in _actions: # 页底的固定宽度按钮。
		button.add_theme_font_size_override("font_size", Global.mobile.font_size(21, 21, 24))
	for edit: LineEdit in [_host.panel_create_new_user.line_edit, _host.panel_rename_user.line_edit]: # 两个系统输入框。
		edit.add_theme_font_size_override("font_size", Global.mobile.font_size(22, 23, 30))
	_row_size(_host.button_create)
	for entry: OneUserButton in _host.all_user_button: # 不重新连接已有行的手势。
		_row_size(entry)

## [param button] 保持足够的指腹热区；必要时列表自行滚动。
func _row_size(button: Button) -> void:
	button.custom_minimum_size.y = maxf(60, 61 * Global.mobile.ui_scale)
	button.get_node("Label").add_theme_font_size_override("font_size", Global.mobile.font_size(23, 23, 28))

## [param button] 和 [param caption] 的前景与底色一同更新，保留 [param selected] 状态的对比度。
func _paint(button: Button, caption: Label, selected: bool) -> void:
	var fill := Color("355440") if selected else Color("fae7be") # 绿色选中行和未选中的淡纸面。
	var rim := Color("203d2b") if selected else Color("c5a773") # 描边同时标记当前行。
	button.add_theme_stylebox_override("normal", _surface(fill, rim))
	button.add_theme_stylebox_override("hover", _surface(fill.lightened(.08), rim))
	button.add_theme_stylebox_override("pressed", _surface(fill.darkened(.09), rim))
	caption.add_theme_color_override("font_color", Color("fff2c9") if selected else (Color("325a38") if button == _host.button_create else Color("50351e")))

## 改名与切换后，只有已选中的非当前档案才允许发起删除。
func refresh_rows() -> void:
	var current: OneUserButton = _host.curr_user_button # 选择跟随原列表，为空时不允许删除。
	_delete.disabled = current == null or current.user_name_on_curr_button == Global.user_manager.curr_user_name
	for entry: OneUserButton in _host.all_user_button: # 同步处理原按钮的点击和外部重建。
		_paint(entry, entry.label, entry == current)

## 编辑与弹窗独占操作，底下的原窗口不再接受触摸和键盘焦点。
func _sync() -> void:
	var blocked := is_instance_valid(notice) # 弹窗在选择器外的原生模态层内。
	_list.visible = not _host.panel_create_new_user.visible and not _host.panel_rename_user.visible
	_host.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED if blocked else Control.MOUSE_BEHAVIOR_INHERITED
	_host.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED if blocked else Control.FOCUS_BEHAVIOR_INHERITED
	_host.modulate.a = 0.0 if blocked else 1.0
	_host._fit_mobile()

## 复用 [param overlay] 对应的校验结果，避免提示和编辑窗互相遮挡。
func _show_error(overlay: Dialog) -> void:
	if not overlay.is_visible_in_tree():
		return
	overlay.hide()
	if is_instance_valid(notice):
		return
	notice = Notice.new()
	var message: String = overlay.get_node("Label").text # 空名称优先给出能直接执行的说明，其他错误保留原文。
	for form: Panel in [_host.panel_create_new_user, _host.panel_rename_user]: # 仅处理该编辑面板自身的名称错误。
		if form.dialog_error == overlay and form.line_edit.text.strip_edges().is_empty():
			message = Global.localization.text("mobile.profile.empty", "请先输入名字。")
	notice.setup("", message)
	_show()

## [param target] 是本次请求的固定身份。[param message] 使用原登录服务的本地化文案。
func confirm_delete(target: String, message: String) -> void:
	if is_instance_valid(notice) or target == Global.user_manager.curr_user_name:
		return
	notice = Notice.new()
	notice.destructive = true
	notice.setup_confirmation(Global.localization.text("mobile.profile.remove", "删除档案"), message,
			_host.texture_button_del.get_node("Label").text, _host.texture_button_cancel.get_node("Label").text)
	notice.confirmed.connect(_delete_confirmed.bind(target))
	_show()

## [param _amount] 为通用弹窗的确认结果，[param target] 必须与当前行保持一致。
func _delete_confirmed(_amount: int, target: String) -> void:
	if _host.is_visible_in_tree() and is_instance_valid(_host.curr_user_button) and _host.curr_user_button.user_name_on_curr_button == target:
		_host._on_delete_confirmed()

## 让弹窗按主视口安全区域布局，提示期间输入法不遮住确认键。
func _show() -> void:
	var focus := get_viewport().gui_get_focus_owner() # 结束正在进行的用户输入。
	if focus is LineEdit:
		focus.release_focus()
	notice.scroll_message = true
	notice.draw_backdrop = false
	notice.closed.connect(_restore)
	_sync()
	_host.get_parent_control().add_child(notice)

## 提示结束时回到原窗口，不抹去尚未通过校验的档名。
func _restore() -> void:
	notice = null
	_sync()
