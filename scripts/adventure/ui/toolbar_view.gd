## Reusable right-anchored toolbar view. State and navigation live in the controller.
extends Control
class_name AdventureToolbarView

signal feature_pressed(feature_id: String)

const Features = preload("res://scripts/adventure/ui/toolbar_features.gd")
const SlotSkin = preload("res://scripts/adventure/ui/toolbar_slot_skin.gd")
const Layout = preload("res://scripts/adventure/ui/toolbar_layout.gd")
## 与角色面板共享深棕色悬停提示。
const HoverTip = preload("res://scripts/adventure/ui/hover_tip_skin.gd")
const LOCKED_SHADER := preload("res://shaders/adventure/toolbar_locked.gdshader")
## 提醒脉冲的峰值亮色，任务和图鉴沿用同一组色值。
const ATTENTION_GOLD := Color(1.4, 1.25, 0.65)
## 收起工具栏时，展开柄使用稍柔和的金色提示。
const HANDLE_GOLD := Color(1.3, 1.15, 0.65)
var expanded := false
var _panel: Control
var _handle: Button
var _tip: PanelContainer
var _tip_text: Label
var _icons: Dictionary = {}
var _buttons: Dictionary = {}
var _available: Dictionary = {}
var _anim: Tween
var _hover_id := ""
var _interactive := true
var _locked_materials: Dictionary = {}
## 各按钮当前的悬停缩放动画，状态变为不可用时立即终止。
var _hover_tweens: Dictionary = {}
## 各入口的感叹号。局部可见性保留自身状态，收起面板也能判断是否提醒。
var _attention_badges: Dictionary[String, Label] = {}
## 有提醒时共享一条呼吸补间，展开柄不会被不同入口争写。
var _attention_pulse: Tween

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_panel()
	_build_handle()
	_build_attention_badge("quests")
	_build_attention_badge("almanac")
	visibility_changed.connect(_sync_attention_pulse)
	if Global.mobile.enabled:
		Global.mobile.layout_changed.connect(_place)
	get_viewport().size_changed.connect(_place)
	_place()

func _build_panel() -> void:
	_panel = Control.new()
	_panel.name = "SlidePanel"
	_panel.size = Layout.BAR_SIZE
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.visible = expanded
	add_child(_panel)
	var backdrop := TextureRect.new()
	backdrop.size = _panel.size
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_SCALE
	backdrop.texture = SlotSkin.asset("bg/toolbar_normal.png")
	if backdrop.texture == null:
		backdrop.texture = load("res://assets/adventure/main_menu/v8/art/ui/utility_console_body.png")
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(backdrop)
	for i in Features.ENTRIES.size():
		_add_slot(Features.ENTRIES[i], i)
	_tip = HoverTip.panel()
	_tip.visible = false
	_tip.size = Vector2(170, 56)
	_panel.add_child(_tip)
	_tip_text = Label.new()
	_tip_text.custom_minimum_size = Vector2(160, 48)
	_tip_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tip_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tip_text.add_theme_font_size_override("font_size", 22)
	_tip_text.add_theme_color_override("font_color", HoverTip.TEXT_COLOR)
	_tip.add_child(_tip_text)

func _add_slot(entry: Dictionary, index: int) -> void:
	var slot: Dictionary = SlotSkin.make_slot(
		_panel, entry, index, _on_hover, _off_hover, _on_pressed)
	_icons[entry.id] = slot.icon
	_buttons[entry.id] = slot.button
	if Global.mobile.enabled:
		slot.icon.position.y = 3
		slot.button.position.y = 5
		slot.button.size.y = 164
		slot.button.accessibility_name = entry.label
		var caption := Label.new() # 手机没有悬停手势，图标和名称共用一个完整点击区域。
		caption.name = "Caption"
		caption.text = entry.label
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		caption.position = Vector2(0, 113)
		caption.size = Vector2(132, 50)
		caption.add_theme_color_override("font_color", Color("fff3c9"))
		caption.add_theme_color_override("font_outline_color", Color("25170f"))
		caption.add_theme_constant_override("outline_size", 9)
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.button.add_child(caption)

func _build_handle() -> void:
	_handle = Button.new()
	_handle.name = "ExpandHandle"
	_handle.size = Vector2(Layout.HANDLE_WIDTH, Layout.BAR_SIZE.y)
	_handle.flat = true
	_handle.expand_icon = true
	_handle.focus_mode = Control.FOCUS_NONE
	_handle.pressed.connect(_toggle)
	_handle.button_down.connect(func(): _handle.icon = SlotSkin.asset("handle/handle_pressed.png"))
	_handle.button_up.connect(_set_handle_image)
	_handle.mouse_entered.connect(_handle_hover)
	_handle.mouse_exited.connect(_set_handle_image)
	add_child(_handle)
	_set_handle_image()

func _set_handle_image() -> void:
	_handle.icon = SlotSkin.asset("handle/handle_expanded.png" if expanded else "handle/handle_collapsed.png")
	_handle.text = "" if _handle.icon != null else ("▶" if expanded else "◀")
	_handle.add_theme_font_size_override("font_size", 56)
	_handle.add_theme_color_override("font_color", Color("e8c47d"))

func _handle_hover() -> void:
	SoundManager.play_other_SFX(&"bleep")
	var hover_image := SlotSkin.asset("handle/handle_hover.png")
	if hover_image != null:
		_handle.icon = hover_image

func _toggle() -> void:
	if not _interactive:
		return
	expanded = not expanded
	_tip.hide()
	_hover_id = ""
	_set_handle_image()
	SoundManager.play_other_SFX(&"buttonclick")
	if is_instance_valid(_anim):
		_anim.kill()
	if expanded:
		_panel.position.x = float(_bounds(false).panel.x)
		_panel.show()
	_anim = create_tween()
	_anim.tween_property(_panel, "position:x", _panel_x(), 0.26).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if not expanded:
		_anim.finished.connect(func():
			if not expanded:
				_panel.hide())

func _panel_x() -> float:
	return float(_bounds(expanded).panel.x)

## [param opened] 只影响抽屉位置。面板与把手使用同一比例，收起时面板完全退到屏幕外。
func _bounds(opened: bool) -> Dictionary:
	var extent := get_viewport().get_visible_rect().size # 操作区域使用根视口，而非地图原画尺寸。
	if not Global.mobile.enabled:
		return Layout.calculate(extent, opened)
	var area: Rect2 = Global.mobile.safe_rect(9) # 让开打孔及边缘系统手势。
	var factor := minf(0.69 * Global.mobile.ui_scale, area.size.x / (Layout.BAR_SIZE.x + Layout.HANDLE_WIDTH)) # 最小屏也能完整展开。
	var grip := area.end - Vector2(Layout.HANDLE_WIDTH, Layout.BAR_SIZE.y) * factor # 把手在动画中保持原位。
	return {"scale": factor, "handle": grip, "panel": Vector2(grip.x - Layout.BAR_SIZE.x * factor if opened else extent.x, grip.y)}

func _place() -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return
	var bounds := _bounds(expanded) # 旋转和移动设置变更时同步按钮和托盘几何。
	if Global.mobile.enabled:
		for button: Button in _buttons.values(): # 各槽正文按实际文字选项调整，连同研究室三字一起居中。
			button.get_node("Caption").add_theme_font_size_override("font_size", mini(37, roundi(27 * Global.mobile.text_scale)))
		_handle.accessibility_name = Global.localization.text("mobile.tools", "工具栏")
	if is_instance_valid(_anim):
		_anim.kill()
	_panel.scale = Vector2.ONE * float(bounds.scale)
	_panel.position = bounds.panel
	_panel.visible = expanded
	_handle.scale = Vector2.ONE * float(bounds.scale)
	_handle.position = bounds.handle
## A modal can block toolbar input without hiding the persistent map HUD.
func reset_for_scene() -> void:
	if is_instance_valid(_anim):
		_anim.kill()
	expanded = false
	_panel.hide()
	_tip.hide()
	_hover_id = ""
	_set_handle_image()
	_place()

func set_interaction_enabled(enabled: bool) -> void:
	if _interactive == enabled:
		return
	_interactive = enabled
	# 功能窗关闭后工具栏可能仍在导航节点前面。禁用按钮本身依然会拦截底下的「启程」。
	mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED if enabled else Control.MOUSE_BEHAVIOR_DISABLED
	focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED if enabled else Control.FOCUS_BEHAVIOR_DISABLED
	_handle.disabled = not enabled
	for button: Button in _buttons.values():
		button.disabled = not enabled
	if not enabled:
		_tip.hide()
		_hover_id = ""

func refresh(availability: Dictionary) -> void:
	for id: String in _icons:
		var enabled: bool = availability.get(id, false) == true
		_available[id] = enabled
		var icon: TextureRect = _icons[id]
		if not enabled and not _locked_materials.has(id):
			var locked := ShaderMaterial.new()
			locked.shader = LOCKED_SHADER
			_locked_materials[id] = locked
		icon.material = null if enabled else _locked_materials[id]
		_buttons[id].mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if enabled else Control.CURSOR_ARROW
		if not enabled:
			if is_instance_valid(_hover_tweens.get(id)):
				_hover_tweens[id].kill()
			icon.scale = Vector2.ONE
			if _hover_id == id:
				_tip.hide()
				_hover_id = ""

func _on_hover(feature_id: String, index: int) -> void:
	if Global.mobile.enabled or not _interactive or not _available.get(feature_id, false):
		return
	_hover_id = feature_id
	var feature_label: String = Features.ENTRIES[index].label
	_tip_text.text = feature_label
	_tip.position = Vector2(24.0 + index * 141.0, -56.0)
	_tip.show()
	_pulse(feature_id, Vector2.ONE * 1.07)
	SoundManager.play_other_SFX(&"bleep")

func _off_hover(feature_id: String) -> void:
	if _hover_id == feature_id:
		_tip.hide()
		_hover_id = ""
	if not _interactive or not _available.get(feature_id, false):
		return
	_pulse(feature_id, Vector2.ONE)

func _pulse(feature_id: String, target: Vector2) -> void:
	var icon: TextureRect = _icons[feature_id]
	if is_instance_valid(_hover_tweens.get(feature_id)):
		_hover_tweens[feature_id].kill()
	var tween := create_tween() # 同一图标只保留最新的悬停动画，避免反复进出时叠加。
	_hover_tweens[feature_id] = tween
	tween.tween_property(icon, "scale", target, 0.12).set_trans(Tween.TRANS_QUAD)

func _on_pressed(feature_id: String) -> void:
	if not _interactive or not _available.get(feature_id, false):
		return
	var bounce := create_tween()
	bounce.tween_property(_icons[feature_id], "scale", Vector2.ONE * 0.92, 0.065)
	bounce.tween_property(_icons[feature_id], "scale", Vector2.ONE, 0.13)
	SoundManager.play_other_SFX(&"tap")
	feature_pressed.emit(feature_id)

## 给 [param feature_id] 添加原任务样式的叹号，随图标缩放并穿透点击。
func _build_attention_badge(feature_id: String) -> void:
	var badge := Label.new() # 叹号挂在真实图标上，复用滑动、缩放及裁剪。
	badge.name = "AttentionBadge"
	badge.text = "!"
	badge.position = Vector2(93, -8)
	badge.size = Vector2(36, 50)
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.add_theme_font_size_override("font_size", 44)
	badge.add_theme_color_override("font_color", Color("ffe46b"))
	badge.add_theme_color_override("font_outline_color", Color("71351c"))
	badge.add_theme_constant_override("outline_size", 9)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.hide()
	_icons[feature_id].add_child(badge)
	_attention_badges[feature_id] = badge

## 按 [param enabled] 设置 [param feature_id] 的金色提醒，收起时由展开柄继续显示。
func set_feature_attention(feature_id: String, enabled: bool) -> void:
	var badge: Label = _attention_badges.get(feature_id) # 只处理登记了提醒样式的入口。
	if badge == null or badge.visible == enabled:
		return
	badge.visible = enabled
	if not enabled:
		_icons[feature_id].self_modulate = Color.WHITE
	_sync_attention_pulse()

## 仅在工具栏可见且有提醒时运行补间。相邻入口共用相位，不重启正在播放的动效。
func _sync_attention_pulse() -> void:
	if is_visible_in_tree():
		for badge: Label in _attention_badges.values(): # 识别任意一处尚需提醒的入口。
			if badge.visible:
				if not is_instance_valid(_attention_pulse):
					_attention_pulse = create_tween().set_loops()
					_attention_pulse.tween_method(_apply_attention_glow, 0.0, 1.0, 0.65)
					_attention_pulse.tween_method(_apply_attention_glow, 1.0, 0.0, 0.65)
				return
	if is_instance_valid(_attention_pulse):
		_attention_pulse.kill()
		_attention_pulse = null
	_apply_attention_glow(0.0)

## 使用归一化 [param strength] 上色，动画只改颜色，悬停和点击缩放继续独立工作。
func _apply_attention_glow(strength: float) -> void:
	var color: Color = Color.WHITE.lerp(ATTENTION_GOLD, strength) # 同相位下任务和图鉴的亮度完全一致。
	for feature_id: String in _attention_badges: # 仅更新仍亮着叹号的入口。
		if _attention_badges[feature_id].visible:
			_icons[feature_id].self_modulate = color
	_handle.self_modulate = Color.WHITE.lerp(HANDLE_GOLD, strength)

## 展开工具栏并返回 [param feature_id] 的真实按钮，教学不模拟点击。
func guide_feature(feature_id: String) -> Control:
	if not expanded:
		_toggle()
	return _buttons.get(feature_id)
