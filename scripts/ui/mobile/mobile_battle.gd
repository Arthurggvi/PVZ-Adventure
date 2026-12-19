## 沿用原版战斗菜单的材质和接线，只调整移动端触点、牌面文字与安全区。
extends RefCounted

## [param menu] 和 [param speed] 在牌槽外侧上下排列，右侧不得占用首行种植格。
static func fit_tools(menu: PVZButtonBase, speed: Button) -> void:
	var safe: Rect2 = Global.mobile.safe_rect(6) # 选卡时也应允许暂停。
	var width: float = clampf(100.0 * Global.mobile.ui_scale, 96.0, 110.0) # 给最右一列和卡槽留空间。
	var button_size := Vector2(width, 49) # 倍速和菜单保持相同触宽。
	if menu.current_tween != null:
		menu.current_tween.kill()
	menu.position = Vector2(safe.end.x - width, safe.position.y)
	menu.original_pos = menu.position
	menu.size = button_size
	_caption(menu.get_node("Label"), Global.mobile.font_size(18, 21, 25))
	speed.position = menu.position + Vector2(0, 52)
	speed.size = button_size
	speed.add_theme_font_override("font", ThemeDB.fallback_font)
	speed.add_theme_font_size_override("font_size", Global.mobile.font_size(20, 22, 26))

## 沿用原有图注 [param source] 的挂点，返回清晰的动态波次标记。特殊关卡仍可隐藏原图注。
static func wave_caption(source: TextureRect) -> Label:
	source.texture = null
	var label := Label.new() # 在原生旗帜下方居中，给两端旗杆和头像留空间。
	source.add_child(label)
	label.position = Vector2(-15, -3)
	label.size = Vector2(114, 22)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption(label, Global.mobile.font_size(11, 15, 18))
	var plaque := StyleBoxFlat.new() # 与进度槽同色，夜景、雪地和沙地上也能辨认数字。
	plaque.bg_color = Color("242339f0")
	plaque.border_color = Color("716c88")
	plaque.set_border_width_all(1)
	plaque.set_corner_radius_all(5)
	label.add_theme_stylebox_override("normal", plaque)
	label.add_theme_constant_override("outline_size", 1)
	return label

## [param panel] 的内框上窄下宽。保留石碑、浮雕标题与底部复原按钮的纹理比例。
static func fit_pause(panel: TextureRect) -> void:
	Global.mobile.fit(panel, Vector2(412, 483), 14, 1.16 * Global.mobile.ui_scale)
	var shade: ColorRect = panel.get_node("PauseShade") # 菜单与场景使用同一个画布变换，暗色只覆盖棋盘。
	shade.position = -panel.position / panel.scale
	shade.size = panel.get_viewport_rect().size / panel.scale
	var audio: GridContainer = panel.get_node("Audio") # 两根滑杆增加纵向命中范围。
	audio.position = Vector2(74, 139)
	audio.size = Vector2(264, 107)
	audio.add_theme_constant_override("v_separation", 5)
	for entry: Control in audio.get_children(): # 两行同一规则，沿用音量配置与总线。
		if entry is Label:
			_caption(entry, Global.mobile.font_size(18, 19, 23))
			entry.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		else:
			entry.custom_minimum_size = Vector2(138, 51)
	var actions: Control = panel.get_node("Actions") # 退出与重开交给原有战斗策略。
	actions.position = Vector2(91, 255)
	actions.size = Vector2(230, 110)
	var restart: PVZButtonBase = actions.get_node("RestartButton") # 有些玩法仅允许结算退出。
	var leave: PVZButtonBase = actions.get_node("ExitButton") # 单按钮时居中。
	restart.position = Vector2.ZERO
	leave.position = Vector2(0, 57 if restart.visible else 29)
	for action: PVZButtonBase in [restart, leave]: # 统一可见面板和触摸区域。
		action.size = Vector2(230, 52)
		action.original_pos = action.position
		_caption(action.get_node("Label"), Global.mobile.font_size(18, 20, 24))
	var resume: Label = panel.get_node("Return/Label") # 主操作比辅助操作更醒目。
	resume.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resume.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	resume.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption(resume, Global.mobile.font_size(50, 31, 38))

## 让 [param label] 使用高对比浅金标题和 [param pixels] 逻辑字号，不受场景内绿色提示文字影响。
static func _caption(label: Label, pixels: int) -> void:
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", ThemeDB.fallback_font)
	label.add_theme_color_override("font_color", Color("fff1c7"))
	label.add_theme_color_override("font_outline_color", Color("221d2b"))
	label.add_theme_constant_override("outline_size", 4)
	label.add_theme_font_size_override("font_size", pixels)

## 在 [param panel] 后铺一层半透明暗色，暂停时收弱草坪和提示的亮度，关闭时一起隐藏。
static func add_shade(panel: TextureRect) -> void:
	var shade := ColorRect.new() # 继承暂停菜单的可见性和生命周期，避免切场残留。
	shade.name = "PauseShade"
	shade.color = Color("0f191c82")
	shade.show_behind_parent = true
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_child(shade)
	panel.move_child(shade, 0)
	panel.z_index = 120
