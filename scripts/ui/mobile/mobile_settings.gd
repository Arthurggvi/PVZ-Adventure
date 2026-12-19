## 横屏设置页。沿用现有设置窗口的写入、兑换、分享和焦点恢复，只负责分组及手机布局。
extends Panel

## 复用玩家在档案、商城中见过的木牌按钮，状态与命中交给原生控件。
const Art := preload("res://scripts/adventure/ui/inventory_skin.gd")
## 游戏已有原生触摸滚动区。
const ContentScroll = preload("res://scripts/ui/content_scroll.gd")
## 三个功能组由 Godot 负责选中、焦点和内容可见性。
var _tabs := TabContainer.new()
## 与原游戏面板一致的木纹顶边，贴图来自当前设置窗口的准备批次。
var _wood: NinePatchRect
## 顶栏有唯一完成入口，安卓返回键同样由设置窗口处理。
var _header := HBoxContainer.new()
## 当前玩家的文字选择，包含轻触区域和显示值。
var _text_buttons: Array[Button] = []
## 当前玩家的界面密度选项。
var _ui_buttons: Array[Button] = []
## 用户主动选择后才启用。
var _vibrate := CheckBox.new()
## 一般关卡可把技能移到屋前，方便左手触摸并露出右侧的新敌人。
var _skills_left := CheckBox.new()
## 同时承担大字预览和写入结果提示。
var _example := Label.new()
## 原有分享和兑换结果均允许多行展示。
var _messages: Array[Label] = []
## 用于软键盘弹出时滚动至兑换操作行。
var _account: ScrollContainer
## 软键盘挤占页面时暂时收起导出按钮和提示，避免与兑换行挤在一起。
var _sharing := VBoxContainer.new()
## 控件缩放改变后同步音量标签和百分比。
var _audio_labels: Array[Label] = []
## 避免键盘收起时的布局覆盖保存失败反馈。
var _save_failed := false

## [param host] 为真实设置窗口，动作复用窗口和现有 ConfigService，不复制业务。
func build(host: Control) -> void:
	name = "Panel"
	theme = host._make_theme()
	_install_switches()
	var frame: StyleBoxFlat = host._surface(Color("402d21"), Color("bd9354"), 16) # 柔和深木框。
	frame.set_border_width_all(3)
	frame.shadow_size = 12
	frame.shadow_color = Color(0, 0, 0, 0.42)
	add_theme_stylebox_override("panel", frame)
	_wood = host.Art.panel(self, "panels/wood_ninepatch.png", Vector2(3, 3), Vector2(840, 118), 21)
	_wood.self_modulate = Color("956f53")
	_header.add_theme_constant_override("separation", 12)
	add_child(_header)
	var emblem := TextureRect.new() # 与入口齿轮一致，页签和标题不另造一套图标。
	emblem.texture = Art.texture("res://assets/adventure/ui/bottom_bar/icons/icon_settings.png")
	emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	emblem.custom_minimum_size = Vector2(54, 54)
	emblem.mouse_filter = MOUSE_FILTER_IGNORE
	_header.add_child(emblem)
	var heading := Label.new() # 保留设置名称，适应横向空间变化。
	heading.text = Global.localization.text("mobile.settings", "游戏设置")
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_theme_color_override("font_color", host.CREAM)
	heading.add_theme_font_override("font", load("res://assets/fonts/方正少儿_GBK.ttf"))
	heading.add_theme_font_size_override("font_size", 32)
	heading.add_theme_color_override("font_outline_color", Color("301a0b"))
	heading.add_theme_constant_override("outline_size", 3)
	_header.add_child(heading)
	if host.LoadReportButton.available():
		var report: Button = host.LoadReportButton.new() # 异常启动才出现。
		report.custom_minimum_size = Vector2(230, 56)
		_header.add_child(report)
	var done := Button.new() # 足够宽的退出按钮，不要求点角落的小叉。
	done.text = Global.localization.text("mobile.done", "完成")
	Art.style_action(done, "buttons/action_confirm")
	done.custom_minimum_size = Vector2(156, 58)
	done.pressed.connect(host.request_close)
	_header.add_child(done)
	_tabs.use_hidden_tabs_for_min_size = false
	_tabs.tab_alignment = TabBar.ALIGNMENT_CENTER
	var paper := Art.texture_style("panels/parchment_ninepatch.png", 27.0) # 页签下只绘一次纸面，滚动不牵动装饰。
	paper.set_content_margin_all(16)
	_tabs.add_theme_stylebox_override("panel", paper)
	for state: String in ["tab_selected", "tab_unselected", "tab_hovered", "tab_disabled"]: # 不替换引擎的焦点处理。
		var selected := state == "tab_selected" # 浅色标签和在读页相连。
		var fill: Color = Color("f3e5c6") if selected else Color("67472f") # 标题和内容沿用木色纸面主题。
		var tab: StyleBoxFlat = host._surface(fill, Color("bd9354"), 8) # 横向留白也接受点按。
		tab.content_margin_left = 28
		tab.content_margin_right = 28
		tab.content_margin_top = 10
		tab.content_margin_bottom = 10
		tab.corner_radius_bottom_left = 0
		tab.corner_radius_bottom_right = 0
		_tabs.add_theme_stylebox_override(state, tab)
	_tabs.add_theme_color_override("font_selected_color", host.INK)
	_tabs.add_theme_color_override("font_unselected_color", host.CREAM)
	_tabs.add_theme_color_override("font_hovered_color", Color("ffda89"))
	add_child(_tabs)
	var display := _page(Global.localization.text("mobile.display", "显示与操作")) # 首屏直接调字，效果即时可见。
	_choices(display, Global.localization.text("mobile.letters", "文字大小"), Global.mobile.TEXT_STEPS, _text_buttons, true)
	_choices(display, Global.localization.text("mobile.ui", "界面大小"), Global.mobile.UI_STEPS, _ui_buttons, false)
	var switches := _row(display) # 原生开关共用一行，按档案保存振动与技能侧偏好。
	switches.custom_minimum_size.y = 54
	var full: CheckBox = host._add_fullscreen_toggle(switches) # 系统栏开关由原窗口维护。
	full.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_vibrate.text = Global.localization.text("mobile.haptics", "确认时振动")
	_vibrate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_vibrate.toggled.connect(_set_controls)
	switches.add_child(_vibrate)
	_skills_left.text = Global.localization.text("mobile.skills_left", "技能靠左")
	_skills_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_skills_left.toggled.connect(_set_controls)
	switches.add_child(_skills_left)
	_example.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_example.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_example.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_example.size_flags_vertical = Control.SIZE_EXPAND_FILL
	display.add_child(_example)
	var sound := _page(Global.localization.text("mobile.sound", "声音与演出")) # 借用真实总线滑块及显示开关。
	for bus: StringName in [&"BGM", &"SFX"]: # 保留原有实时音量和写盘行为。
		var line := _row(sound) # 滑轨在两个读数之间占满剩余宽度。
		# 显示名和总线身份分开，沿用现有本地化约定。
		var caption := Global.localization.text("mobile.bgm", "背景音乐") if bus == &"BGM" else Global.localization.text("mobile.sfx", "游戏音效")
		# 使用桌面端已绑定总线与配置的同一滑块。
		var slider: HSlider = host._add_audio_slider(line, caption, bus, 0)
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.custom_minimum_size.y = 56
		for child: Node in line.get_children(): # 标题和百分数用最小宽度避免拖动时跳动。
			if child is Label:
				child.custom_minimum_size.x = 162.0 if child.get_index() == 0 else 110.0
				_audio_labels.append(child)
	var cut_in: CheckBox = host._add_skill_cut_in_toggle(sound) # 与兼容开关保持独立。
	cut_in.custom_minimum_size.y = 58
	var reserve := Control.new() # 既有兼容设置行使用固定设计尺寸，在容器内独立等比放大。
	reserve.custom_minimum_size.y = 125
	sound.add_child(reserve)
	var compat: Control = host.RenderCompatibility.new() # 沿用同一自测与提示，不另建渲染选项。
	compat.theme = host._make_theme()
	compat.size = Vector2(409, 72)
	reserve.add_child(compat)
	reserve.resized.connect(_place_compatibility.bind(reserve, compat))
	var has_code: bool = host._is_main_menu_scene() # 只有主城允许提交兑换操作。
	var account := _page(Global.localization.text("mobile.profile", "存档与兑换") if has_code else Global.localization.text("mobile.save", "存档")) # 复用原生分享。
	_account = account.get_parent().get_parent() as ScrollContainer
	_sharing.add_theme_constant_override("separation", 9)
	account.add_child(_sharing)
	var export_button: Button = host._add_save_export(_sharing)[0] # 原逻辑持有提交锁和错误处理。
	export_button.custom_minimum_size.y = 64
	_messages.append(host._save_export_hint)
	if has_code:
		host._add_redeem_code(account)
		_messages.append(host._redeem_hint)
	for label: Label in _messages: # 同一行显示不下的结果在本页滚动阅读。
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.y = 44
	_tabs.tab_changed.connect(func(_index: int) -> void:
		if _tabs.get_current_tab_control() != _account:
			host._dismiss_redeem_keyboard())
	_sync()

## 沿用 CheckBox 的整行触控、选中和辅助功能。两态同时以滑块位置与符号区分，矢量图随屏幕缩放。
func _install_switches() -> void:
	for active: bool in [false, true]: # 同一主题内的几个开关共享一对图标。
		var track := "#34654b" if active else "#755336" # 与档位按钮保持相同的状态色。
		var glyph := "M33 16l3 3 6-7" if active else "M12 16h8" # 勾选与减号让色觉差异不影响判断。
		var icon := '<svg xmlns="http://www.w3.org/2000/svg" width="54" height="32" viewBox="0 0 54 32">' \
			+ '<rect x="1" y="1" width="52" height="30" rx="15" fill="%s" stroke="#4a321f" stroke-width="2"/>' % track \
			+ '<circle cx="%d" cy="16" r="11.5" fill="#fff0c8"/>' % (38 if active else 16) \
			+ '<path d="%s" stroke="%s" fill="none" stroke-linecap="round" stroke-linejoin="round" stroke-width="3"/></svg>' % [glyph, track] # 对齐轨道中心。
		theme.set_icon("checked" if active else "unchecked", "CheckBox", DPITexture.create_from_string(icon))
	theme.set_constant("h_separation", "CheckBox", 12)
	theme.set_color("font_hover_pressed_color", "CheckBox", Color("372718"))

## 创建 [param caption] 对应的页签。长内容交给 ContentScroll，避免换字号时缩小整个窗口。
func _page(caption: String) -> VBoxContainer:
	var scroll := ContentScroll.new() # 现有滚动区已经实现触摸、惯性和滚动条。
	scroll.follow_focus = true
	var wash := StyleBoxFlat.new() # 保留边框的原纸纹，降低正文区深色斑点的对比度。
	wash.bg_color = Color("fceecdad")
	wash.set_corner_radius_all(8)
	scroll.add_theme_stylebox_override("panel", wash)
	_tabs.add_child(scroll)
	_tabs.set_tab_title(_tabs.get_tab_count() - 1, caption)
	var margin := MarginContainer.new() # 预留左右拇指滑动的空白。
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side: String in ["left", "right", "top", "bottom"]: # 给滚动内容留纸面边距。
		margin.add_theme_constant_override("margin_" + side, 22 if side in ["left", "right"] else 9)
	scroll.add_child(margin)
	var content := VBoxContainer.new() # 实际高度由内容决定。
	content.add_theme_constant_override("separation", 9)
	margin.add_child(content)
	return content

## 给 [param parent] 增加一行可扩展的触摸控件，保留手指滑动的间隔。
func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new() # 每行高度同时作为触摸热区。
	row.custom_minimum_size.y = 64
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	return row

## [param parent] 上的 [param title] 对应 [param steps] 百分数，[param output] 保留实际按钮。
## [param for_text] 只改变文字，另一组只控制界面尺寸。
func _choices(parent: Control, title: String, steps: Array, output: Array[Button], for_text: bool) -> void:
	var row := _row(parent) # 同组单选，使用原生按钮组维持焦点和互斥。
	var label := Label.new() # 对齐相邻两行。
	label.custom_minimum_size.x = 156
	label.text = title
	label.add_theme_color_override("font_color", Color("422c1c"))
	row.add_child(label)
	var group := ButtonGroup.new() # 通过按钮持有，不跨页共享。
	for value: int in steps: # 选项个数由配置门面给出。
		var button := Button.new() # 每个选项一键生效。
		button.text = "%d%%" % value
		button.accessibility_name = title + " " + button.text
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.toggle_mode = true
		button.button_group = group
		Art.style_action(button, "buttons/action_neutral")
		button.remove_theme_font_size_override("font_size")
		# 触摸设备上悬停可能停留于最后一次点击处，不能用悬停来表示选择。
		button.remove_theme_stylebox_override("focus")
		button.add_theme_color_override("font_hover_pressed_color", Color("fff6d3"))
		for state: String in ["pressed", "hover_pressed"]: # 选中的档位始终呈绿色。
			var selected := Art.texture_style("buttons/action_confirm_normal.png", 20) # 保留木牌两端铆钉。
			selected.set_content_margin_all(8)
			button.add_theme_stylebox_override(state, selected)
		button.pressed.connect(_select.bind(value, for_text))
		row.add_child(button)
		output.append(button)

## 只调整 [param for_text] 所属的 [param value]，其余偏好取最新已提交值。
func _select(value: int, for_text: bool) -> void:
	var prefs := Global.mobile # 读取当前用户设置，不能捕获第一次构建时的旧值。
	_save_failed = prefs.apply_options(value if for_text else prefs.text_percent,
		prefs.ui_percent if for_text else value, prefs.haptics) != OK
	_sync()

## [param _active] 由对应的原生开关更新，提交本行两个开关的实际状态，写入失败恢复旧值。
func _set_controls(_active: bool) -> void:
	var prefs := Global.mobile # 保留原字号和密度。
	_save_failed = prefs.apply_options(prefs.text_percent, prefs.ui_percent,
		_vibrate.button_pressed, _skills_left.button_pressed) != OK
	_sync()

## 不触发二次提交，立即更新所有可见档位与字号，实际控件尺寸由布局管理器决定。
func _sync() -> void:
	var prefs := Global.mobile # 真实配置是唯一状态源。
	for i: int in _text_buttons.size(): # 无信号更新不触发按钮组的互斥逻辑，逐个恢复保存值。
		_text_buttons[i].set_pressed_no_signal(prefs.TEXT_STEPS[i] == prefs.text_percent)
	for i: int in _ui_buttons.size(): # 保存错误也恢复到唯一选中项。
		_ui_buttons[i].set_pressed_no_signal(prefs.UI_STEPS[i] == prefs.ui_percent)
	_vibrate.set_pressed_no_signal(prefs.haptics)
	_skills_left.set_pressed_no_signal(prefs.skills_left)
	var face := roundi(21.0 * prefs.text_scale) # 不对正文进行省略或缩字。
	theme.default_font_size = face
	theme.set_font_size("font_size", "LineEdit", face)
	_tabs.add_theme_font_size_override("font_size", face)
	for label: Label in _audio_labels: # 移除原桌面行的紧凑字号。
		label.add_theme_font_size_override("font_size", face)
	for message: Label in _messages: # 兑换结果也跟随所选字号。
		message.add_theme_font_size_override("font_size", face)
	_example.add_theme_font_size_override("font_size", face)
	_example.add_theme_color_override("font_color", Color("8a3327") if _save_failed else Color("536134"))
	_example.text = Global.localization.text("mobile.failed", "未能保存，已恢复原设置。") if _save_failed else Global.localization.text("mobile.preview", "文字预览　收集阳光，种下第一株植物。")

## 只缩放原有兼容行 [param compat]，在 [param holder] 里留出清晰的字幕和提示空间。
func _place_compatibility(holder: Control, compat: Control) -> void:
	var fit := minf(holder.size.x / 409.0, holder.size.y / 72.0) # 原控件仍在自己的设计坐标命中。
	compat.scale = Vector2.ONE * fit
	compat.position = Vector2((holder.size.x - 409.0 * fit) * 0.5, 0)

## 按安全区和 [param input] 的键盘高度限高，导航栏最小时仍能滚动到提交行。
func layout(input: LineEdit) -> void:
	var area := Global.mobile.safe_rect(12.0) # 栏外留出底部手势余量。
	# 按下兑换会先改变焦点。等键盘实际收起再展开，避免按钮在指下跳动。
	var account := is_instance_valid(input) and input.is_visible_in_tree() # 其他页面不随兑换输入框移动。
	var ceiling := Global.mobile.keyboard_top() - 6.0 # 输入法上沿另留 6 个逻辑像素。
	var typing := account and ceiling < area.end.y # 同时支持外接键盘和浮动键盘。
	if typing:
		area.end.y = maxf(area.position.y + 1.0, ceiling)
	var factor := minf(Global.mobile.ui_scale, area.size.x / 770.0) # 四档选择在窄机也占完整一行。
	factor = maxf(minf(factor, area.size.y / 140.0), 0.1)
	scale = Vector2.ONE * factor
	size = Vector2(minf(944.0, area.size.x / factor), clampf(area.size.y / factor, 140.0, 560.0))
	position = (area.get_center() - size * factor * 0.5).round()
	_header.visible = size.y >= 320.0
	_sharing.visible = not typing or _header.visible
	_tabs.tabs_visible = not typing or size.y >= 270.0
	_wood.visible = _header.visible
	_wood.size = Vector2(size.x - 6.0, 120.0)
	_header.position = Vector2(25, 9)
	_header.size = Vector2(size.x - 44.0, 58)
	_tabs.position = Vector2(12, 75 if _header.visible else 8)
	_tabs.size = size - _tabs.position - Vector2(12, 12)
	if typing:
		_account.ensure_control_visible.call_deferred(input)
