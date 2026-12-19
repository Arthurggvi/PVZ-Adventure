## 工具栏的设置弹窗，提供音量、显示、桌面快捷键及安卓主界面兑换码入口。
extends Control
class_name GameSettingsWindow

## 关闭动画完成后通知宿主释放窗口引用。
signal closed

## 复用冒险界面的木纹贴图。
const Art = preload("res://scripts/adventure/ui/inventory_skin.gd")
## 设置首屏只动态读取标题木纹，其他样式由脚本创建。
const ResourcePaths = preload("res://scripts/adventure/ui/ui_resource_paths.gd")

## 返回设置窗口的动态美术依赖。
static func get_initial_resource_paths() -> PackedStringArray:
	return ResourcePaths.skin(PackedStringArray(["panels/wood_ninepatch.png"]))
## 与战斗暂停菜单共用的音量滑块。
const VolumeSlider = preload("res://scripts/ui/audio_volume_slider.gd")
## 独立的小行组件，仅扩展现有设置页的「显示」区域。
const RenderCompatibility = preload("res://scripts/ui/render_compat_settings_row.gd")
## 安卓游戏内直接导出当前玩家的原始存档，不强制依赖任何外部助手。
const SaveExport = preload("res://scripts/adventure/player/adventure_save_export.gd")
## 桌面版同样提供原始存档导出，用本机文件保存窗口选择位置。
const DesktopExportButton = preload("res://scripts/ui/desktop_save_export_button.gd")
## 仅有异常加载记录时显示的底栏复制按钮，正常设置界面完全不变。
const LoadReportButton = preload("res://scripts/ui/settings_loading_report_button.gd")
## 桌面设置首页的基准视口尺寸，小窗口下额外缩放。
const DESIGN := Vector2(468, 456)
## 手机使用自适应标签页，复用本窗口的设置动作与存档入口。
const MobileSettings = preload("res://scripts/ui/mobile/mobile_settings.gd")
## 正式海滨主界面场景路径，仅在该场景的安卓设置页开放兑换码入口。
const MAIN_MENU_SCENE := "res://scenes/main/01StartMenuCoastal.tscn"
## 兑换码单行输入框允许的最大字符数，防止异常粘贴超长文本。
const REDEEM_MAX_LENGTH := PlayerEquipmentService.REDEEM_MAX_LENGTH
## 快捷键绑定子页的基准视口尺寸。
const SHORTCUT_DESIGN := Vector2(468, 330)
## 进入绑定页或返回首页时使用的初始改键说明。
const SHORTCUT_HINT := "点击键帽修改 · 字母、F1–F12 或鼠标侧键"
## 纸面控件的正文色。
const INK := Color("382719")
## 标题和深色按钮的文字色。
const CREAM := Color("fff0ce")
## 纸面分组标题与操作反馈的配色。
const MUTED_INK := Color("77532e")
## 绿色提示表示等待按键或设置已应用。
const GREEN_INK := Color("48602f")
## 红棕提示表示按键冲突或保存失败。
const ERROR_INK := Color("88402d")

## 居中的设置首页，打开绑定页时隐藏。
var _panel: Panel
## 桌面首页的子页入口，返回时恢复焦点。
var _shortcut_entry: Button
## 首次进入时构建的快捷键绑定页。
var _shortcut_panel: Panel
## 打开前的控件焦点，关闭时归还给仍有效的入口。
var _previous_focus: Control
## 当前淡入或淡出动画，关闭时覆盖尚未结束的淡入。
var _fade: Tween
## 避免在关闭动画期间重复处理关闭请求。
var _closing := false
## 正在等待绑定的动作，空名称表示正常浏览设置。
var _capture_action: StringName = &""
## 各战斗动作对应的键帽按钮。
var _shortcut_buttons: Dictionary[StringName, Button] = {}
## 键帽下方的操作提示与反馈。
var _shortcut_hint: Label
## 安卓导出后的状态文字，不保存额外玩家状态。
var _save_export_hint: Label
## 安卓主界面的兑换码输入框，非安卓或非主界面场景下为 [code]null[/code]。
var _redeem_input: LineEdit
## 安卓主界面兑换码区域下方的操作提示与结果反馈。
var _redeem_hint: Label
## 上一次记录的系统软键盘物理像素高度，-1 表示下一帧重新核对收起结果。
var _last_virtual_keyboard_height: int = 0

## 在全屏输入遮罩内构建设置窗，并按平台添加可用选项。
func _ready() -> void:
	var opener: WeakRef = get_meta("modal_opener_focus") as WeakRef if has_meta("modal_opener_focus") else null # 异步入口保存真正的打开按钮，不返回已释放的加载反馈。
	if opener != null:
		_previous_focus = opener.get_ref() as Control
	elif not has_meta("preparing_modal"):
		_previous_focus = get_viewport().gui_get_focus_owner()
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new() # 保留背景辨识度，由根节点拦截鼠标。
	shade.color = Color(0.035, 0.045, 0.025, 0.46)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	set_process(false)
	if Global.mobile.enabled:
		set_meta("covers_toolbar", true)
		var mobile_panel := MobileSettings.new() # 保留弹窗生命周期，只替换内容排版。
		_panel = mobile_panel
		add_child(mobile_panel)
		mobile_panel.build(self)
		Global.mobile.layout_changed.connect(_fit)
	else:
		_build_desktop()
	resized.connect(_fit)
	_fit()
	modulate.a = 0.0
	_fade = create_tween()
	_fade.tween_property(self, "modulate:a", 1.0, 0.12)

## 桌面继续使用原紧凑布局、快捷键与文件保存窗口。
func _build_desktop() -> void:
	_panel = _create_panel("设置", DESIGN, _make_theme())
	_panel.name = "Panel"
	var close := _add_button(_panel, "×", Rect2(420, 11, 29, 29), request_close) # 标题栏关闭按钮。
	close.tooltip_text = Global.localization.revision_text("ui.ui.game_settings_window._ready", "关闭（Esc）")
	close.accessibility_name = Global.localization.revision_text("ui.ui.game_settings_window._ready", "关闭设置")
	var desktop_export := DesktopExportButton.new() # 由系统文件窗口选择存档导出位置。
	desktop_export.position = Vector2(275, 11)
	desktop_export.size = Vector2(134, 29)
	_panel.add_child(desktop_export)

	var general := Panel.new() # 音频和窗口模式使用同一纸色内页。
	general.name = "General"
	general.position = Vector2(16, 54)
	var general_height: float = DESIGN.y - 152.0 # 扣除标题栏与底部操作区，内页高度随面板同步伸缩。
	general.size = Vector2(436, general_height)
	general.add_theme_stylebox_override("panel", _surface(Color("eddbb4"), Color("bda176"), 4))
	_panel.add_child(general)
	_label(general, Global.localization.revision_text("ui.ui.game_settings_window._ready", "音频"), Rect2(14, 9, 90, 23), 14, Color("77532e"))
	var music := _add_audio_slider(general, "背景音乐", &"BGM", 35) # 默认键盘焦点。
	var effects := _add_audio_slider(general, "游戏音效", &"SFX", 70) # 与音乐控件共用列宽。
	var divider := ColorRect.new() # 分隔音频与显示设置。
	divider.color = Color("c9ae81")
	divider.position = Vector2(14, 110)
	divider.size = Vector2(408, 1)
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	general.add_child(divider)
	_label(general, Global.localization.revision_text("ui.ui.game_settings_window._ready", "显示"), Rect2(14, 119, 90, 23), 14, Color("77532e"))
	_label(general, Global.localization.revision_text("ui.ui.game_settings_window._ready", "窗口模式"), Rect2(14, 145, 114, 28), 17)
	var fullscreen := _add_fullscreen_toggle(general) # 使用平台当前的全屏状态初始化。
	var cut_in_toggle := _add_skill_cut_in_toggle(general) # 独立选项，不与兼容渲染绑定。
	var compat_divider := ColorRect.new() # 在原显示区域下方留一条轻巧分界，不新建设置页。
	compat_divider.color = Color("c9ae81")
	compat_divider.position = Vector2(14, 224)
	compat_divider.size = Vector2(408, 1)
	compat_divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	general.add_child(compat_divider)
	var compatibility := RenderCompatibility.new() # ? 说明与 8 秒自测由独立组件管理。
	compatibility.position = Vector2(14, 233)
	compatibility.size = Vector2(409, 72)
	general.add_child(compatibility)
	var focus_order: Array[Control] = [music, effects, fullscreen, cut_in_toggle] # 首页的键盘阅读顺序。
	focus_order.push_front(desktop_export)
	_shortcut_entry = _add_button(_panel, "快捷键绑定", Rect2(16, 368, 436, 36), _open_shortcuts)
	_shortcut_entry.name = "ShortcutEntry"
	focus_order.append(_shortcut_entry)
	if LoadReportButton.available(): # 只复用底栏空位，不增加测试页或弹窗。
		var report_button: Button = LoadReportButton.new()
		_panel.add_child(report_button)
		report_button.position = Vector2(18, _panel.size.y - 44)
		focus_order.append(report_button)
	var done := _add_button(_panel, "完成", Rect2(354, _panel.size.y - 44, 98, 32), request_close) # 设置即时应用，按钮只负责关闭。
	focus_order.append(done)
	focus_order.append(close)
	_set_focus_order(focus_order)
	if is_visible_in_tree():
		music.grab_focus()
	else:
		visibility_changed.connect(music.grab_focus, CONNECT_ONE_SHOT) # 隐藏构造完成后，真实显示时再接管键盘焦点。

## 独立的角色技能 Cut-in 开关；保存失败则恢复真实状态。
func _add_skill_cut_in_toggle(page: Control) -> CheckBox:
	var toggle := CheckBox.new()
	toggle.name = "DisableSkillCutIn"
	toggle.text = Global.localization.revision_text("ui.ui.game_settings_window._add_skill_cut_in_toggle", "关闭技能演出")
	toggle.position = Vector2(14, 184)
	toggle.size = Vector2(408, 36)
	toggle.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	toggle.button_pressed = Global.config_service.skill_cut_in_disabled
	page.add_child(toggle)
	toggle.toggled.connect(func(disabled: bool) -> void:
		if Global.config_service.set_skill_cut_in_disabled(disabled) != OK:
			toggle.set_pressed_no_signal(Global.config_service.skill_cut_in_disabled))
	return toggle

## 安卓导出：先提交当前存档，再保存公共下载副本并打开系统分享面板。
func _add_save_export(general: Control) -> Array[Control]:
	var send := Button.new() # 游戏设置只保留一个导出入口，不增加技术配置控件。
	send.text = Global.localization.revision_text("ui.ui.game_settings_window._add_save_export", "导出当前存档")
	send.theme_type_variation = &"Keycap"
	send.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	send.accessibility_name = Global.localization.revision_text("ui.ui.game_settings_window._add_save_export", "导出当前玩家存档文件")
	send.disabled = Global.save_service == null or not Global.save_service.is_current_profile_loaded()
	general.add_child(send)
	_save_export_hint = _label(general, Global.localization.revision_text("ui.ui.game_settings_window._add_save_export", "导出后可直接发给作者"), Rect2(), 12, MUTED_INK)
	send.pressed.connect(func() -> void:
		send.disabled = true # 防止连续点击产生重叠的分享流程。
		var outcome: Dictionary = SaveExport.export_current() # 单独完成平台操作，不修改存档协议。
		_save_export_hint.text = str(outcome.get("message", "无法导出存档，请重试。"))
		_save_export_hint.add_theme_color_override("font_color", GREEN_INK if outcome.get("ok", false) else ERROR_INK)
		send.disabled = false)
	return [send]

## 判断当前活动场景是否为正式海滨主界面，返回是否在主界面中打开设置。
func _is_main_menu_scene() -> bool:
	var current: Node = get_tree().current_scene # 当前场景树上唯一正式活动场景。
	return current != null and current.scene_file_path == MAIN_MENU_SCENE

## 安卓主界面在 [param general] 的原生容器中加入兑换操作。返回输入框和提交按钮供导航与键盘定位。
func _add_redeem_code(general: VBoxContainer) -> Array[Control]:
	var row := HBoxContainer.new() # 输入框用剩余宽度，按钮始终可点。
	row.add_theme_constant_override("separation", 12)
	general.add_child(row)
	_redeem_input = LineEdit.new()
	_redeem_input.name = "RedeemCodeInput"
	_redeem_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_redeem_input.custom_minimum_size = Vector2(0, 64)
	_redeem_input.max_length = REDEEM_MAX_LENGTH
	_redeem_input.clear_button_enabled = true
	_redeem_input.context_menu_enabled = true
	_redeem_input.virtual_keyboard_enabled = true
	_redeem_input.virtual_keyboard_show_on_focus = true
	_redeem_input.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_DEFAULT
	_redeem_input.placeholder_text = Global.localization.revision_text("ui.ui.game_settings_window._add_redeem_code", "输入兑换码")
	_redeem_input.accessibility_name = Global.localization.revision_text("ui.ui.game_settings_window._add_redeem_code", "输入兑换码")
	_redeem_input.focus_entered.connect(_on_redeem_focus_entered)
	_redeem_input.focus_exited.connect(_on_redeem_focus_exited)
	_redeem_input.gui_input.connect(_on_redeem_gui_input)
	_redeem_input.text_submitted.connect(_on_redeem_text_submitted)
	row.add_child(_redeem_input)
	var submit := _add_button(row, Global.localization.revision_text("ui.ui.game_settings_window._add_redeem_code", "兑换"), Rect2(), _submit_redeem_code) # 提交当前填写的兑换码。
	submit.custom_minimum_size = Vector2(150, 64)
	submit.name = "RedeemCodeSubmit"
	submit.accessibility_name = Global.localization.revision_text("ui.ui.game_settings_window._add_redeem_code", "提交兑换码")
	_redeem_hint = _label(general, Global.localization.revision_text("ui.ui.game_settings_window._add_redeem_code", "点击输入框可呼出键盘"), Rect2(), 12, MUTED_INK)
	return [_redeem_input, submit]

## 输入框取得焦点时启动软键盘高度监听，避免底部软键盘遮挡输入区域。
func _on_redeem_focus_entered() -> void:
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		set_process(true)
		_fit()

## 输入框失去焦点时重算面板位置，待软键盘收起后由逐帧监听自动停用。
func _on_redeem_focus_exited() -> void:
	_fit()

## 响应输入框上的触摸或点击事件 [param event]，保证软键盘被系统单独收起后再次点击仍能呼出。
func _on_redeem_gui_input(event: InputEvent) -> void:
	var is_touch_press: bool = event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed # 触屏直接按下事件。
	var is_mouse_press: bool = event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
		and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT # 触屏模拟或鼠标左键按下事件。
	if not is_touch_press and not is_mouse_press:
		return
	var was_editing: bool = _redeem_input.is_editing() # 记录内置输入处理前的编辑态，避免首次进入编辑时重复请求键盘。
	_ensure_redeem_keyboard.call_deferred(was_editing)

## 确保兑换输入框进入编辑态并呼出系统软键盘；[param was_editing] 表示点击前是否已处于编辑态。
func _ensure_redeem_keyboard(was_editing: bool) -> void:
	if _closing or not is_instance_valid(_redeem_input) or not _redeem_input.is_visible_in_tree():
		return
	if not _redeem_input.has_focus():
		_redeem_input.grab_focus()
	if not _redeem_input.is_editing():
		_redeem_input.edit() # 进入编辑态时由引擎请求显示系统软键盘。
	elif was_editing and DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD) \
			and DisplayServer.virtual_keyboard_get_height() <= 0:
		# 用户通过系统导航收起软键盘但仍保留编辑态时，再次点击显式重开软键盘。
		DisplayServer.virtual_keyboard_show(
			_redeem_input.text,
			_redeem_input.get_global_rect(),
			_redeem_input.virtual_keyboard_type as DisplayServer.VirtualKeyboardType,
			_redeem_input.max_length,
			_redeem_input.caret_column
		)
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		set_process(true)
		_fit()

## 退出兑换输入框编辑态并隐藏系统软键盘，随后恢复设置面板居中位置。
func _dismiss_redeem_keyboard() -> void:
	if not is_instance_valid(_redeem_input):
		return
	if _redeem_input.is_editing():
		_redeem_input.unedit()
	if _redeem_input.has_focus():
		_redeem_input.release_focus()
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		DisplayServer.virtual_keyboard_hide()
		# Android 隐藏键盘可能晚一帧。避免上一次布局仍缩在键盘上方，高度已回零却不触发更新。
		_last_virtual_keyboard_height = -1
		set_process(true)
	_fit()

## 软键盘回车或完成提交 [param _submitted_text] 时直接执行兑换校验。
func _on_redeem_text_submitted(_submitted_text: String) -> void:
	_submit_redeem_code()

## 校验当前加载的玩家档案并提交时装兑换码；未填写时主动呼出软键盘。
func _submit_redeem_code() -> void:
	if _closing or not is_instance_valid(_redeem_input):
		return
	var code: String = _redeem_input.text.strip_edges() # 去除移动端输入法可能附带的首尾空白。
	if code.is_empty():
		_set_redeem_hint(Global.localization.revision_text("ui.ui.game_settings_window._submit_redeem_code", "请输入兑换码。"), ERROR_INK)
		_ensure_redeem_keyboard(false)
		return
	if Global.save_service == null or not Global.save_service.is_current_profile_loaded() \
			or Global.global_game_state == null or Global.global_game_state.adventure_state == null:
		_set_redeem_hint(Global.localization.revision_text("ui.ui.game_settings_window._submit_redeem_code", "未选择存档，请先选择存档后再兑换。"), ERROR_INK)
		return
	var state: AdventureState = Global.global_game_state.adventure_state # 当前已加载的玩家权威档案状态。
	var result := PlayerEquipmentService.redeem_code(code, state, Global.save_service.save_now) # 与主菜单共用奖励和防重标记。
	if result in ["granted", "owned", "cafe_granted", "cafe_supplemented", "cafe_claimed"]:
		_redeem_input.clear()
		_dismiss_redeem_keyboard()
	match result:
		"cafe_granted":
			_set_redeem_hint(Global.localization.revision_text("ui.ui.game_settings_window._submit_redeem_code", "已集齐「都市人生」时装，%d种角色晶石各%d个。") % [
				EquipmentCatalog.CITY_LIFE.size(), PlayerEquipmentService.CITY_LIFE_CRYSTALS], GREEN_INK)
		"cafe_supplemented":
			_set_redeem_hint(Global.localization.revision_text("ui.ui.game_settings_window._submit_redeem_code", "已补齐「都市人生」时装，另%d种晶石各%d个。") % [
				EquipmentCatalog.CITY_LIFE.size() - 1, PlayerEquipmentService.CITY_LIFE_CRYSTALS], GREEN_INK)
		"cafe_claimed":
			_set_redeem_hint(Global.localization.revision_text("ui.ui.game_settings_window._submit_redeem_code", "本存档已领取这份奖励。"), GREEN_INK)
		"granted":
			_set_redeem_hint(Global.localization.revision_text("ui.ui.game_settings_window._submit_redeem_code", "获得隐藏角色：狸狸子已进入时装背包。"), GREEN_INK)
		"owned":
			_set_redeem_hint(Global.localization.revision_text("ui.ui.game_settings_window._submit_redeem_code", "狸狸子已在你的背包中。"), GREEN_INK)
		"failed":
			_set_redeem_hint(Global.localization.revision_text("ui.ui.game_settings_window._submit_redeem_code", "领取失败：保存失败或资源不可用，请重试。"), ERROR_INK)
		_:
			_set_redeem_hint(Global.localization.revision_text("ui.ui.game_settings_window._submit_redeem_code", "兑换码无效，请核对后重试。"), ERROR_INK)

## 在兑换码区域下方以 [param color] 更新反馈文字 [param message]。
func _set_redeem_hint(message: String, color: Color) -> void:
	if is_instance_valid(_redeem_hint):
		_redeem_hint.text = message
		_redeem_hint.add_theme_color_override("font_color", color)

## 首次点击才构建绑定页，焦点落在第一个技能键帽。
func _open_shortcuts() -> void:
	if _closing:
		return
	if _shortcut_panel == null:
		_shortcut_panel = _create_shortcut_panel()
	_panel.hide()
	_shortcut_panel.show()
	_fit()
	_shortcut_buttons[ConfigService.SKILL_ACTIONS[0]].grab_focus()

## 退出改键并返回设置首页，焦点归还给快捷键入口。
func _leave_shortcuts() -> void:
	_finish_shortcut_capture(SHORTCUT_HINT, MUTED_INK)
	_shortcut_panel.hide()
	_panel.show()
	_fit()
	_shortcut_entry.grab_focus()

## 创建可独立浏览的绑定页，复用设置主题和键帽交互。
func _create_shortcut_panel() -> Panel:
	var window := _create_panel("快捷键绑定", SHORTCUT_DESIGN, _panel.theme) # 与首页共用窗口外观。
	window.name = "ShortcutBindings"
	var page := Panel.new() # 所有可编辑键位放在同一纸色内页。
	page.position = Vector2(16, 54)
	page.size = Vector2(436, 218)
	page.add_theme_stylebox_override("panel", _surface(Color("eddbb4"), Color("bda176"), 4))
	window.add_child(page)
	var focus_order: Array[Control] = [ # 左列是主动技能，右列是战斗操作。
		_add_keycap(page, "技能 1", ConfigService.SKILL_ACTIONS[0], 14, 12),
		_add_keycap(page, "暂停", ConfigService.PAUSE_ACTION, 224, 12),
		_add_keycap(page, "技能 2", ConfigService.SKILL_ACTIONS[1], 14, 58),
		_add_keycap(page, "双倍速", ConfigService.BATTLE_SPEED_ACTION, 224, 58),
		_add_keycap(page, "技能 3", ConfigService.SKILL_ACTIONS[2], 14, 104),
		_add_keycap(page, "铲子", ConfigService.SHOVEL_ACTION, 224, 104),
		_add_keycap(page, "手套", ConfigService.GLOVE_ACTION, 224, 150),
	]
	_shortcut_hint = _label(page, SHORTCUT_HINT, Rect2(14, 193, 408, 22), 13, MUTED_INK)
	var reset := _add_button(window, "恢复默认", Rect2(16, 286, 98, 32), _reset_shortcuts) # 重置所有战斗键位。
	reset.theme_type_variation = &"Keycap"
	var back := _add_button(window, "返回", Rect2(354, 286, 98, 32), _leave_shortcuts) # 回到设置首页。
	back.tooltip_text = Global.localization.revision_text("ui.ui.game_settings_window._create_shortcut_panel", "返回设置（Esc）")
	var close := _add_button(window, "×", Rect2(420, 11, 29, 29), request_close) # 直接关闭整个设置窗。
	close.accessibility_name = Global.localization.revision_text("ui.ui.game_settings_window._create_shortcut_panel", "关闭设置")
	close.tooltip_text = Global.localization.revision_text("ui.ui.game_settings_window._create_shortcut_panel", "关闭设置")
	focus_order.append_array([reset, back, close])
	_set_focus_order(focus_order)
	Global.config_service.tool_shortcuts_changed.connect(_refresh_shortcuts)
	_refresh_shortcuts()
	return window

## 在 [param page] 的 [param x]、[param y] 坐标处添加 [param caption] 和 [param action] 键帽。
func _add_keycap(page: Control, caption: String, action: StringName, x: float, y: float) -> Button:
	var tile := Panel.new() # 将工具名称与键帽放在同一张浅色卡片上。
	tile.position = Vector2(x, y)
	tile.size = Vector2(198, 40)
	tile.add_theme_stylebox_override("panel", _surface(Color("f7e9ca"), Color("d0b78b"), 4))
	page.add_child(tile)
	_label(tile, caption, Rect2(12, 0, 82, 40), 17)
	var button := Button.new() # 按下样式只在等待按键时保留。
	button.position = Vector2(99, 5)
	button.size = Vector2(92, 30)
	button.theme_type_variation = &"Keycap"
	button.toggle_mode = true
	button.accessibility_name = Global.localization.revision_text("ui.ui.game_settings_window._add_keycap", "绑定%s快捷键") % caption
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(_begin_shortcut_capture.bind(action))
	tile.add_child(button)
	_shortcut_buttons[action] = button
	return button

## 监听 [param action] 的新键位，再次点击同一键帽则取消。
func _begin_shortcut_capture(action: StringName) -> void:
	if _capture_action == action:
		_finish_shortcut_capture("已取消修改", MUTED_INK)
		return
	_capture_action = action
	_show_shortcut_hint("按下新键或鼠标侧键，Esc 取消", GREEN_INK)
	_refresh_shortcuts()

## 用键盘或鼠标侧键事件 [param event] 绑定当前动作，遇到非法键或冲突时继续等待。
func _capture_shortcut(event: InputEventWithModifiers) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		_finish_shortcut_capture("已取消修改", MUTED_INK)
		return
	# 键盘取物理键码，鼠标取侧键编号。
	var code: int = event.physical_keycode if event is InputEventKey else (event as InputEventMouseButton).button_index
	var invalid_key_hint := "请按单个字母、F1–F12 或鼠标侧键" # 提示当前动作可用的键。
	if _capture_action == ConfigService.PAUSE_ACTION:
		invalid_key_hint += "，也可以按空格"
	elif _capture_action == ConfigService.BATTLE_SPEED_ACTION:
		invalid_key_hint += "，也可以按 Shift"
	if event.alt_pressed or event.ctrl_pressed or event.meta_pressed or (event.shift_pressed and code != KEY_SHIFT):
		_show_shortcut_hint(invalid_key_hint, ERROR_INK)
		return
	var result := Global.config_service.set_tool_shortcut(_capture_action, code) # 统一校验并保存当前绑定。
	match result:
		OK:
			_finish_shortcut_capture("快捷键已更新", GREEN_INK)
		ERR_ALREADY_IN_USE:
			_show_shortcut_hint("该按键已绑定另一项操作，请换一个键", ERROR_INK)
		ERR_INVALID_PARAMETER:
			_show_shortcut_hint(invalid_key_hint, ERROR_INK)
		_:
			_finish_shortcut_capture("保存失败，请重试", ERROR_INK)

## 恢复所有战斗快捷键的默认值并退出按键监听。
func _reset_shortcuts() -> void:
	if Global.config_service.reset_tool_shortcuts() == OK:
		_finish_shortcut_capture("已恢复默认快捷键", GREEN_INK)
	else:
		_finish_shortcut_capture("保存失败，请重试", ERROR_INK)

## 结束监听，并以 [param color] 显示操作结果 [param message]。
func _finish_shortcut_capture(message: String, color: Color) -> void:
	_capture_action = &""
	_show_shortcut_hint(message, color)
	_refresh_shortcuts()

## 在快捷键卡片下方用 [param color] 显示 [param message]，保持布局稳定。
func _show_shortcut_hint(message: String, color: Color) -> void:
	_shortcut_hint.text = message
	_shortcut_hint.add_theme_color_override("font_color", color)

## 刷新键帽文字与监听状态。
func _refresh_shortcuts() -> void:
	for action: StringName in _shortcut_buttons: # 每个按钮始终读取实际生效的键位。
		var button := _shortcut_buttons[action] # 当前动作的键帽。
		var listening := action == _capture_action # 只突出正在改键的动作。
		button.set_pressed_no_signal(listening)
		button.text = Global.localization.revision_text("ui.ui.game_settings_window._refresh_shortcuts", "按键…") if listening else Global.config_service.get_tool_shortcut_label(action)

## 在 [param page] 的 [param y] 处添加 [param caption] 和对应 [param bus_name] 的滑块，并返回焦点控件。
func _add_audio_slider(page: Control, caption: String, bus_name: StringName, y: float) -> HSlider:
	_label(page, caption, Rect2(14, y, 114, 30), 17)
	var slider := VolumeSlider.new() # 调节指定总线的线性音量。
	slider.name = bus_name
	slider.bus_name = bus_name
	slider.accessibility_name = caption
	slider.position = Vector2(138, y)
	slider.size = Vector2(222, 30)
	slider.focus_mode = Control.FOCUS_ALL
	slider.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	page.add_child(slider)
	var percent := _label(page, "%d%%" % roundi(slider.value * 100.0), Rect2(366, y, 54, 30), 16) # 显示总线当前百分比。
	percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	# 手机隐藏页签在第一次显示时才会读到总线状态，原滑块使用无信号赋值。
	slider.visibility_changed.connect(func() -> void:
		if slider.is_visible_in_tree():
			percent.text = "%d%%" % roundi(slider.value * 100.0))
	slider.value_changed.connect(func(value: float) -> void:
		percent.text = "%d%%" % roundi(value * 100.0)
	)
	return slider

## 在 [param page] 的显示区添加全屏复选框并返回控件，初始值取实际窗口模式。
func _add_fullscreen_toggle(page: Control) -> CheckBox:
	var toggle := CheckBox.new() # 在同一个控件上绘制勾选状态和全屏标签。
	toggle.text = Global.localization.revision_text("ui.ui.game_settings_window._add_fullscreen_toggle", "全屏")
	toggle.position = Vector2(134, 145)
	toggle.size = Vector2(88, 28)
	toggle.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var mode := DisplayServer.window_get_mode() # 同时识别系统当前使用的两种全屏方式。
	toggle.button_pressed = mode in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
	toggle.toggled.connect(_set_fullscreen)
	page.add_child(toggle)
	return toggle

## 根据 [param enabled] 切换本次运行的全屏状态；安卓由显示服务器显示或隐藏系统栏。
func _set_fullscreen(enabled: bool) -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if enabled else DisplayServer.WINDOW_MODE_WINDOWED)
	Global.mobile.refresh_window_mode()

## 在 [param parent] 的 [param rect] 绘制 [param caption]，字号为 [param font_size]，颜色为 [param color]。
func _label(parent: Control, caption: String, rect: Rect2, font_size: int, color: Color = INK) -> Label:
	var label := Label.new() # 静态标签不参与鼠标命中。
	label.text = caption
	label.position = rect.position
	label.size = rect.size
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label

## 构建带 [param caption]、基准 [param dimensions] 和 [param page_theme] 的设置面板。
func _create_panel(caption: String, dimensions: Vector2, page_theme: Theme) -> Panel:
	var panel := Panel.new() # 首页和绑定页各自保留导航和焦点顺序。
	panel.size = dimensions
	panel.theme = page_theme
	var frame := _surface(Color("34231a"), Color("a17b4e"), 7) # 木色边框和投影。
	frame.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	frame.shadow_size = 12
	frame.shadow_offset = Vector2(0, 5)
	panel.add_theme_stylebox_override("panel", frame)
	add_child(panel)
	Art.panel(panel, "panels/wood_ninepatch.png", Vector2(1, 1), Vector2(dimensions.x - 2, 54), 21).self_modulate = Color("a17d60")
	_label(panel, caption, Rect2(20, 10, 240, 34), 23, CREAM)
	return panel

## 在 [param parent] 的 [param rect] 放置 [param caption] 按钮，按下时调用 [param action]。
func _add_button(parent: Control, caption: String, rect: Rect2, action: Callable) -> Button:
	var button := Button.new() # 页面入口和导航按钮共用悬停与键盘反馈。
	button.text = caption
	button.position = rect.position
	button.size = rect.size
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(action)
	parent.add_child(button)
	return button

## 让 [param controls] 按视觉阅读顺序循环导航，保持焦点留在弹窗中。
func _set_focus_order(controls: Array[Control]) -> void:
	for index: int in controls.size(): # 首尾相连，支持 Tab 和 Shift+Tab。
		var control := controls[index] # 当前要连线的交互控件。
		control.focus_previous = control.get_path_to(controls[posmod(index - 1, controls.size())])
		control.focus_next = control.get_path_to(controls[(index + 1) % controls.size()])
		control.focus_neighbor_top = control.focus_previous
		control.focus_neighbor_bottom = control.focus_next
		control.focus_neighbor_left = NodePath(".")
		control.focus_neighbor_right = NodePath(".")

## 返回弹窗自己的紧凑主题，保留场景中其他控件的样式。
func _make_theme() -> Theme:
	var style := Theme.new() # 供标题栏、页脚与设置内页继承。
	var font := SystemFont.new() # 优先使用适合较小字号的桌面中文字体。
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC", "sans-serif"])
	style.default_font = font
	style.default_font_size = 16
	style.set_stylebox("normal", "Button", _surface(Color("60412a"), Color("a17b4e"), 4))
	style.set_stylebox("hover", "Button", _surface(Color("785336"), Color("d1a469"), 4))
	style.set_stylebox("pressed", "Button", _surface(Color("48301f"), Color("a17b4e"), 4))
	var focus := _surface(Color.TRANSPARENT, Color("ba7f31"), 4) # 只画轮廓，保留控件自身内容。
	focus.draw_center = false
	focus.set_border_width_all(2)
	style.set_stylebox("focus", "Button", focus)
	style.set_stylebox("focus", "CheckBox", focus)
	style.set_stylebox("focus", "LineEdit", focus)
	var input_normal := _surface(Color("fbf2dc"), Color("b99561"), 4) # 浅暖纸底突显可点击的单行输入框。
	input_normal.content_margin_left = 10
	input_normal.content_margin_right = 10
	input_normal.content_margin_top = 4
	input_normal.content_margin_bottom = 4
	style.set_stylebox("normal", "LineEdit", input_normal)
	style.set_stylebox("read_only", "LineEdit", input_normal)
	style.set_color("font_color", "LineEdit", INK)
	style.set_color("font_uneditable_color", "LineEdit", MUTED_INK)
	style.set_color("font_placeholder_color", "LineEdit", Color("8e6d49"))
	style.set_color("font_selected_color", "LineEdit", INK)
	style.set_color("selection_color", "LineEdit", Color(0.82, 0.64, 0.41, 0.45))
	style.set_color("caret_color", "LineEdit", INK)
	style.set_color("clear_button_color", "LineEdit", MUTED_INK)
	style.set_color("clear_button_color_pressed", "LineEdit", INK)
	style.set_font_size("font_size", "LineEdit", 15)
	style.set_type_variation(&"Keycap", &"Button")
	var keycap := _surface(Color("ebd5a8"), Color("b99561"), 4) # 加厚下沿来表现实体键帽。
	keycap.border_width_bottom = 2
	style.set_stylebox("normal", "Keycap", keycap)
	style.set_stylebox("hover", "Keycap", _surface(Color("fff0ce"), Color("b99561"), 4))
	var listening := _surface(Color("d9e5b7"), Color("82975b"), 4) # 绿色表示正在等待快捷键输入。
	style.set_stylebox("pressed", "Keycap", listening)
	style.set_stylebox("hover_pressed", "Keycap", listening)
	var checkbox_background := StyleBoxEmpty.new() # 复选框置于纸面上，去掉继承的深色按钮底板。
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]: # 勾选标记由原生 CheckBox 绘制。
		style.set_stylebox(state, "CheckBox", checkbox_background)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]: # 保持不同交互状态下的对比度。
		style.set_color(state, "Button", CREAM)
		style.set_color(state, "CheckBox", INK)
		style.set_color(state, "Keycap", INK)
	style.set_color("font_hover_pressed_color", "Keycap", INK)
	style.set_stylebox("slider", "HSlider", _slider_track(Color("ae9370"), Color("876b4e")))
	style.set_stylebox("grabber_area", "HSlider", _slider_track(Color("886037"), Color("74502d")))
	style.set_stylebox("grabber_area_highlight", "HSlider", _slider_track(Color("9a6b37"), Color("74502d")))
	style.set_icon("grabber", "HSlider", _slider_thumb(Color("74502d"), Color("ae8255")))
	style.set_icon("grabber_highlight", "HSlider", _slider_thumb(Color("74502d"), Color("e1b46e")))
	return style

## 返回由 [param fill]、[param edge] 和 [param radius] 定义的低圆角样式。
func _surface(fill: Color, edge: Color, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new() # 每一处保留独立的边框配置。
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	return style

## 以 [param fill] 和 [param edge] 生成可伸缩的六像素滑轨。
func _slider_track(fill: Color, edge: Color) -> StyleBoxFlat:
	var track := _surface(fill, edge, 2) # 保持细轨道与横向桌面滑块的比例。
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	return track

## 以 [param edge] 描边、[param fill] 填色，返回桌面滑块的矩形滑片贴图。
func _slider_thumb(edge: Color, fill: Color) -> ImageTexture:
	var unit := 2 if Global.mobile.enabled else 1 # 触摸端加大滑片，与既有轨道共用配色。
	var thumb := Image.create(12 * unit, 18 * unit, false, Image.FORMAT_RGBA8) # 小滑片独立于滑块命中区。
	thumb.fill(edge)
	thumb.fill_rect(Rect2i(unit, unit, 10 * unit, 16 * unit), fill)
	thumb.fill_rect(Rect2i(2 * unit, 2 * unit, 8 * unit, unit), fill.lightened(0.33))
	return ImageTexture.create_from_image(thumb)

## 仅在安卓兑换码输入期间逐帧（帧间隔 [param _delta]）轮询软键盘高度变化，软键盘收起且失焦后停用逐帧回调。
func _process(_delta: float) -> void:
	if not is_instance_valid(_redeem_input) or not DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		set_process(false)
		return
	var kb_height: int = DisplayServer.virtual_keyboard_get_height() # 当前帧系统软键盘占用的物理屏幕像素高度。
	if kb_height != _last_virtual_keyboard_height:
		_last_virtual_keyboard_height = kb_height
		_fit()
	if kb_height <= 0 and not _redeem_input.has_focus() and not _redeem_input.is_editing():
		set_process(false)

## 视口变化和软键盘升降时移动端使用安全区，桌面页沿用原有居中缩放。
func _fit() -> void:
	if _panel is MobileSettings:
		_panel.layout(_redeem_input)
		return
	var panel: Panel = _shortcut_panel if _shortcut_panel != null and _shortcut_panel.visible else _panel # 桌面活动页。
	var available := size - Vector2(32, 32) # 基准视口像素留边。
	var factor := clampf(minf(available.x / panel.size.x, available.y / panel.size.y), 0.1, 1.0) # 大窗口不额外放大弹窗。
	panel.scale = Vector2.ONE * factor
	panel.position = ((size - panel.size * factor) * 0.5).round()

## 优先捕获用于改键的 [param event]；取消动作优先收起兑换码软键盘，在绑定页返回首页，在首页关闭设置。
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or _closing:
		return
	if _capture_action != &"" and (event is InputEventKey \
			or (event is InputEventMouseButton and ConfigService.is_tool_shortcut_mouse_button(event.button_index))):
		get_viewport().set_input_as_handled()
		if event.is_pressed() and not event.is_echo():
			_capture_shortcut(event as InputEventWithModifiers)
		return
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		if is_instance_valid(_redeem_input) and _redeem_input.is_editing():
			_dismiss_redeem_keyboard()
		elif _shortcut_panel != null and _shortcut_panel.visible:
			_leave_shortcuts()
		else:
			request_close()

## 关闭窗口，归还键盘焦点，并在淡出结束后释放实例。
func request_close() -> void:
	if _closing:
		return
	_closing = true
	_dismiss_redeem_keyboard()
	set_process(false)
	_fade.kill()
	_fade = create_tween()
	_fade.tween_property(self, "modulate:a", 0.0, 0.10)
	_fade.tween_callback(func() -> void:
		closed.emit()
		var focus: Control = get_viewport().gui_get_focus_owner() # 更上层对话框可能已接管焦点。
		if (focus == null or is_ancestor_of(focus)) \
				and is_instance_valid(_previous_focus) and _previous_focus.is_visible_in_tree():
			_previous_focus.grab_focus()
		queue_free()
	)
