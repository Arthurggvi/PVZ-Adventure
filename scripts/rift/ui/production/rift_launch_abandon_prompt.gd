## 乱流大厅的纸签确认层。只返回玩家选择，结算由正式仓库执行。
extends Control

## [param abandon] 确认是否放弃旅程，纸签收起后发出一次。
signal answered(abandon: bool)

## 纸签在 1920×1080 大厅设计坐标内的尺寸。
const PAPER_SIZE: Vector2=Vector2(450,164)

## 遮挡桌面输入的半透明背景。
var _shade: ColorRect
## 从次级按钮上方滑出的纸签。
var _paper: Panel
## 取消操作是默认焦点。
var _keep: Button
## 有意选择后才发出结算意图。
var _discard: Button
## 记录入口动效，开始收起时从实际位置继续。
var _motion: Tween
## 防止连按、触屏手势和键盘重复确认。
var _closing: bool=false

## 采用 [param typography] 的字体，让纸签对齐 [param anchor] 所指的次级操作。
func present(anchor: Vector2,typography: Theme,discard_unreadable: bool=false) -> void:
	theme=typography
	mouse_filter=Control.MOUSE_FILTER_STOP
	_shade=ColorRect.new()
	_shade.color=Color(.07,.06,.04,.52)
	_shade.mouse_filter=Control.MOUSE_FILTER_STOP
	add_child(_shade)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.gui_input.connect(_backdrop_input)
	_paper=Panel.new()
	_paper.size=PAPER_SIZE
	_paper.pivot_offset=PAPER_SIZE-Vector2(50,0)
	_paper.position=anchor+Vector2(-PAPER_SIZE.x,-PAPER_SIZE.y-20)
	if Global.mobile.enabled:
		_paper.pivot_offset=PAPER_SIZE*.5
		_paper.position=(RiftLaunchConfig.DESIGN-PAPER_SIZE)*.5
		_paper.scale=Vector2.ONE*clampf(1.72*Global.mobile.ui_scale,1.65,2.04)
	_paper.mouse_filter=Control.MOUSE_FILTER_STOP
	add_child(_paper)
	var stock:=RiftAssemblyTheme.flat(Color("e9dec6"),Color("cbb491"),5) # 暖纸的边缘与落桌阴影。
	stock.shadow_color=Color(.07,.05,.026,.48)
	stock.shadow_size=21
	stock.shadow_offset=Vector2(1,11)
	_paper.add_theme_stylebox_override("panel",stock)

	var grain_atlas:=AtlasTexture.new() # 从现有封套顶边取纸纹，与桌上的信封同材质。
	grain_atlas.atlas=RiftLaunchConfig.texture("front")
	grain_atlas.region=Rect2(34,13,524,78)
	var grain:=TextureRect.new() # 纸纹透出底色，四周留出压印纸边。
	grain.texture=grain_atlas
	grain.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	grain.position=Vector2(4,4)
	grain.size=PAPER_SIZE-Vector2(8,8)
	grain.modulate=Color(1.07,1.036,1.0,.58)
	grain.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_paper.add_child(grain)
	var question:=RiftUiStyle.label(_paper,"",32,Color("3f3226")) # 按指定文案，只保留一个确认问题。
	question.autowrap_mode=TextServer.AUTOWRAP_OFF
	question.position=Vector2(32,23)
	question.text=Global.localization.revision_text("ui.rift.recovery.discard_confirm", "放弃本局（不结算）？") if discard_unreadable else Global.localization.revision_text("ui.rift.ui.production.rift_launch_abandon_prompt.present", "确认放弃这段旅程？")
	var rule:=Line2D.new() # 抗锯齿细线在小窗口和纸签倾斜时仍连续。
	rule.default_color=Color("#8b725846")
	rule.position=Vector2(32,79)
	rule.points=PackedVector2Array([Vector2.ZERO,Vector2(PAPER_SIZE.x-64,0)])
	rule.width=2.0
	rule.antialiased=true
	_paper.add_child(rule)
	_keep=_choice("再想想",Vector2(128,94),true)
	_discard=_choice("放弃",Vector2(278,94),false)
	_keep.grab_focus()
	_shade.modulate.a=0.0
	_paper.modulate.a=0.0
	_paper.rotation=-.045
	_paper.position.y+=14
	_motion=create_tween().set_ignore_time_scale(true).set_parallel()
	_motion.tween_property(_shade,"modulate:a",1.0,.18)
	_motion.tween_property(_paper,"modulate:a",1.0,.18)
	_motion.tween_property(_paper,"rotation",0.0,.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_motion.tween_property(_paper,"position:y",_paper.position.y-14,.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

## [param caption] 操作文字，[param at] 纸面坐标，[param keep] 是否为默认保留操作。
func _choice(caption: String,at: Vector2,keep: bool) -> Button:
	var button:=Button.new() # 继续使用原生按钮支持鼠标、键盘和触屏。
	button.text=caption
	button.position=at
	button.size=Vector2(140,50)
	button.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size",21)
	var ink: Color=Color("f3e7ce") if keep else Color("8c4c3b") # 正常状态的文字。
	var fill: Color=Color("434b35") if keep else Color.TRANSPARENT # 保留操作使用深绿纸签印刷色。
	var line: Color=Color("62694c") if keep else Color("b78065") # 放弃操作使用暖棕描边。
	button.add_theme_color_override("font_color",ink)
	button.add_theme_color_override("font_focus_color",ink)
	button.add_theme_color_override("font_hover_color",Color("fff1d6") if keep else Color("673628"))
	button.add_theme_color_override("font_pressed_color",ink)
	button.add_theme_color_override("font_disabled_color",ink)
	var normal:=RiftAssemblyTheme.flat(fill,line,5) # 收起期间沿用纸面按钮颜色。
	button.add_theme_stylebox_override("normal",normal)
	button.add_theme_stylebox_override("disabled",normal)
	button.add_theme_stylebox_override("hover",RiftAssemblyTheme.flat(Color("525c40") if keep else Color("#b27c6330"),line,5))
	button.add_theme_stylebox_override("pressed",RiftAssemblyTheme.flat(Color("363e2d") if keep else Color("#ae765144"),line,5))
	var focus:=RiftAssemblyTheme.flat(Color.TRANSPARENT,Color("92794d"),6) # 焦点细线与按钮边缘留出间距。
	focus.set_expand_margin_all(3)
	button.add_theme_stylebox_override("focus",focus)
	_paper.add_child(button)
	button.pressed.connect(_dismiss.bind(not keep))
	return button

## [param event] 桌面空白区上的点击只取消当前确认。
func _backdrop_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed:
		_dismiss(false)

## [param event] Escape 或手柄返回键取消确认，避免触发桌面导航。
func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_dismiss(false)

## 用 [param abandon] 表示玩家选择；收起期间维持遮罩，阻止同时点击背后的照片。
func _dismiss(abandon: bool) -> void:
	if _closing: return
	_closing=true
	_keep.disabled=true
	_discard.disabled=true
	_motion.kill()
	_motion=create_tween().set_ignore_time_scale(true).set_parallel()
	_motion.tween_property(_shade,"modulate:a",0.0,.16)
	_motion.tween_property(_paper,"modulate:a",0.0,.14)
	_motion.tween_property(_paper,"position:y",_paper.position.y+10,.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_motion.chain().tween_callback(_respond.bind(abandon))

## [param abandon] 唯一确认结果；通知大厅后释放本次纸签。
func _respond(abandon: bool) -> void:
	hide()
	answered.emit(abandon)
	queue_free()
