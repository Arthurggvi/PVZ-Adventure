## 批准稿的排版：标题使用原稿字形轮廓，不导入额外字体；其余为原生可访问按钮。
extends Control
class_name RiftLaunchChrome

signal primary
signal exit_requested
signal journal
## 打开独立图鉴页，图鉴不参与大厅的开局事务。
signal almanac_requested
signal guide_requested
signal last_result
signal audio_toggled
## 请求确认放弃当前旅程，由大厅接管焦点。
signal abandon_requested

## 不可用控件仍保留足够的底色对比。
const DISABLED_INK: Color=Color("9d9c8a")

var _profile: RiftLaunchConfig
var _title: Texture2D
var _main: Button
var _audio: Button
var _back: Button
var _journal: Button
## 与旅程记录同一行的图鉴入口。
var _almanac: Button
var _guide: Button
var _last: Button
## 右下角次级操作，与音效按钮共用基线。
var _abandon: Button
## 随旅程淡入淡出的左下角信息组。
var _details: VBoxContainer
var _summary: Label
var _status: Label
var _efficiency: Label
var _sound: bool=true
var _active: bool=false
var _enabled: bool=true
## 结算或弹出确认时，按钮保留原色但停止接受输入。
var _locked: bool=false
## 旅程记录入口是否有可读取的账本。
var _has_history: bool=false
## 当前检查点是否允许主动结算。
var _can_abandon: bool=false
## 仅更换旅程相关文案时使用的透明度。
var _journey_alpha: float=1.0

## [param profile] 大厅定位，[param model] 首帧快照。创建一次常驻导航与旅程信息行。
func setup(profile: RiftLaunchConfig,model: Dictionary) -> void:
	_profile=profile
	_title=RiftLaunchConfig.texture("title","svg")
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	theme=RiftAssemblyTheme.create()
	_back=_text_button("城镇",profile.back_position+Vector2(38,0),Vector2(114,58),19,Color("c9cbb6"),exit_requested.emit)
	_main=_text_button("",profile.primary_position,Vector2(254,80),29,Color("e7dec4"),primary.emit)
	_main.mouse_entered.connect(func(): _active=true; queue_redraw())
	_main.mouse_exited.connect(func(): _active=false; queue_redraw())
	_journal=_text_button("旅程记录",profile.journal_position+Vector2(50,0),Vector2(180,64),21,Color("c7ceb9"),journal.emit)
	_almanac=_text_button("图鉴",profile.journal_position+Vector2(239,0),Vector2(140,64),21,Color("c7ceb9"),almanac_requested.emit,47.0)
	_last=_text_button("上次结算",profile.journal_position+Vector2(398,0),Vector2(170,64),21,Color("c7ceb9"),last_result.emit)
	_guide=_text_button("指南",profile.journal_position+Vector2(585,0),Vector2(154,64),21,Color("c7ceb9"),guide_requested.emit)
	_audio=_text_button("",profile.audio_position,Vector2(76,64),20,Color("c3c7aa"),audio_toggled.emit)
	_audio.tooltip_text=Global.localization.revision_text("ui.rift.ui.production.rift_launch_chrome.setup", "大厅音效 · 点击切换")
	_audio.mouse_entered.connect(queue_redraw)
	_audio.mouse_exited.connect(queue_redraw)
	_create_abandon_button()
	_details=VBoxContainer.new()
	_details.position=profile.primary_position+Vector2(10,105)
	_details.size.x=540
	_details.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_details.add_theme_constant_override("separation",6)
	add_child(_details)
	_summary=RiftUiStyle.label(_details,"",23,Color("ddd8bd"))
	_summary.autowrap_mode=TextServer.AUTOWRAP_OFF
	_efficiency=RiftUiStyle.label(_details,"",22,Color("d0bb8e"))
	_efficiency.autowrap_mode=TextServer.AUTOWRAP_OFF
	_efficiency.tooltip_text=Global.localization.revision_text("ui.rift.ui.production.rift_launch_chrome.setup", "奖励随每日已结算成绩变化，不影响真实成绩。")
	_efficiency.mouse_filter=Control.MOUSE_FILTER_PASS
	_status=RiftUiStyle.label(_details,"",21,Color("e6b7a0"))
	_status.size.x=_details.size.x
	_status.max_lines_visible=3
	if Global.mobile.enabled:
		_mobile_controls()
	apply_model(model)

## 用 [param model] 替换纸张对应的旅程信息，导航与声音开关复用同一控件。
func apply_model(model: Dictionary) -> void:
	_enabled=bool(model.enabled)
	_has_history=bool(model.history)
	_can_abandon=bool(model.can_abandon)
	_main.text=str(model.action)
	_main.tooltip_text=str(model.get("detail",""))
	_last.visible=bool(model.last)
	if Global.mobile.enabled:
		_guide.position.x = 860 if _last.visible else 580
	_abandon.visible=bool(model.abandon)
	_abandon.text=str(model.abandon_action)
	_abandon.tooltip_text="" if _can_abandon else Global.localization.revision_text("ui.rift.ui.production.rift_launch_chrome.apply_model", "请先继续旅程，完成待处理的选择。")
	_summary.text=str(model.summary)
	_summary.visible=not _summary.text.is_empty()
	var rate: float=float(model.efficiency) # 负数表示无可用账本，满额时省略该行。
	_efficiency.text=Global.localization.revision_text("ui.rift.ui.production.rift_launch_chrome.apply_model", "奖励效率 %.0f%%")%(rate*100) if rate>=0 and rate<.999 else ""
	if int(model.get("daily_coins",-1))>=0:
		var coin_text: String=Global.localization.revision_text("ui.rift.daily_coin_cap","今日金币 %d/%d")%[int(model.daily_coins),int(model.daily_coin_cap)]
		_efficiency.text=coin_text+(" · "+_efficiency.text if not _efficiency.text.is_empty() else "")
	_efficiency.visible=not _efficiency.text.is_empty()
	_status.text=str(model.message)
	_status.visible=not _status.text.is_empty()
	_update_input()
	queue_redraw()

## 暗木底与铜色细边压低次级操作的视觉重量；图标置于按钮前景。
func _create_abandon_button() -> void:
	_abandon=_text_button("放弃旅程",_profile.audio_position+Vector2(-194,2),Vector2(164,60),22,Color("e4bda5"),abandon_requested.emit)
	for state: String in ["normal","hover","pressed","disabled","focus"]: # 各状态保留相同字距与点击范围。
		var fill: Color=Color("#211a14d9") # 深木色半透明底。
		var edge: Color=Color("#c5957860") # 默认铜色边框。
		match state:
			"hover":
				fill=Color("#3f2b1eee")
				edge=Color("#ddab8db8")
			"pressed":
				fill=Color("#21150fed")
				edge=Color("#ddab8dce")
			"disabled":
				edge=Color("#c595783b")
			"focus":
				fill=Color.TRANSPARENT
				edge=Color("#e9c19ae0")
		var style:=RiftAssemblyTheme.flat(fill,edge,5) # 呼应纸边的小圆角和细线。
		style.content_margin_left=44
		_abandon.add_theme_stylebox_override(state,style)
	var glyph:=Control.new() # 纸页折角随按钮淡入淡出，热区仍由原生按钮管理。
	glyph.position=Vector2(23,30)
	if Global.mobile.enabled:
		glyph.position=Vector2(28,48)
		glyph.scale=Vector2.ONE*1.42
	glyph.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_abandon.add_child(glyph)
	glyph.draw.connect(_draw_abandon_glyph.bind(glyph))
	_abandon.mouse_entered.connect(glyph.queue_redraw)
	_abandon.mouse_exited.connect(glyph.queue_redraw)

## [param glyph] 图标绘制层。用折角和短斜线表示移走照片。
func _draw_abandon_glyph(glyph: Control) -> void:
	var ink: Color=Color("f1d2b8") if _abandon.is_hovered() else Color("d5a88c") # 悬停时提高线条亮度。
	glyph.draw_polyline(PackedVector2Array([Vector2(5,8),Vector2(-8,8),Vector2(-8,-9),Vector2(2,-9),Vector2(8,-3),Vector2(8,1)]),ink,1.35,true)
	glyph.draw_polyline(PackedVector2Array([Vector2(2,-9),Vector2(2,-3),Vector2(8,-3)]),ink,1.35,true)
	glyph.draw_polyline(PackedVector2Array([Vector2(1,2),Vector2(7,8),Vector2(12,3)]),ink,1.35,true)

## [param value] 标题、[param at] 坐标、[param extent] 热区、[param px] 字号、[param ink] 墨色。
## [param callback] 单击动作，[param inset] 左侧图标预留宽度，单位为设计像素。
func _text_button(value: String,at: Vector2,extent: Vector2,px: int,ink: Color,callback: Callable,inset: float=10.0) -> Button:
	var button:=Button.new()
	button.text=value
	button.alignment=HORIZONTAL_ALIGNMENT_LEFT
	button.position=at
	button.size=extent
	button.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size",px)
	button.add_theme_font_override("font",theme.default_font)
	for key: String in ["font_color","font_focus_color","font_hover_color","font_pressed_color","font_disabled_color"]:
		button.add_theme_color_override(key,ink if key=="font_color" or key=="font_focus_color" else (Color("fff1d2") if key!="font_disabled_color" else Color("9d9c8a")))
	# Transparent input surface; focus still has a restrained visible outline.
	for key: String in ["normal","hover","pressed","disabled"]:
		var empty:=StyleBoxEmpty.new()
		empty.content_margin_left=inset
		button.add_theme_stylebox_override(key,empty)
	var focus:=StyleBoxFlat.new()
	focus.draw_center=false
	focus.border_color=Color(.82,.78,.64,.65)
	focus.set_border_width_all(1)
	focus.set_corner_radius_all(4)
	focus.content_margin_left=inset
	button.add_theme_stylebox_override("focus",focus)
	add_child(button)
	button.pressed.connect(callback)
	return button

## 确认或封套动画期间阻止大厅其他操作和键盘焦点。
func lock() -> void:
	_locked=true
	_active=false
	_update_input()
	queue_redraw()

## 取消确认或新封套落桌后，按当前快照恢复各按钮的可用性。
func unlock() -> void:
	_locked=false
	_update_input()

## 恢复取消确认前的操作焦点。
func focus_abandon() -> void:
	if _abandon.visible and not _abandon.disabled:
		_abandon.grab_focus()

## 纸签对齐次级操作的右上角，返回大厅设计坐标。
func abandon_anchor() -> Vector2:
	return _abandon.position+Vector2(_abandon.size.x,0)

## [param opacity] 旅程信息与次级放弃操作的目标透明度，取值 0 至 1。
func fade_journey(opacity: float) -> void:
	var fade:=create_tween().set_ignore_time_scale(true) # 只在更换封套时运行。
	fade.tween_method(_set_journey_alpha,_journey_alpha,opacity,.20).set_trans(Tween.TRANS_SINE)

## [param opacity] 同步原生文字与手绘箭头的透明度。
func _set_journey_alpha(opacity: float) -> void:
	_journey_alpha=opacity
	_main.modulate.a=opacity
	_details.modulate.a=opacity
	_abandon.modulate.a=opacity
	queue_redraw()

## 锁定时保留正常排版，解锁时按可用性恢复鼠标与键盘输入。
func _update_input() -> void:
	for button: Button in [_main,_back,_journal,_almanac,_last,_audio,_abandon,_guide]: # 无单独数据门槛的按钮随全局锁。
		button.disabled=_locked or (button==_main and not _enabled) or (button==_journal and not _has_history) or (button==_abandon and not _can_abandon)
		button.focus_mode=Control.FOCUS_NONE if button.disabled else Control.FOCUS_ALL
		button.mouse_filter=Control.MOUSE_FILTER_IGNORE if _locked else Control.MOUSE_FILTER_STOP
		button.mouse_default_cursor_shape=Control.CURSOR_ARROW if button.disabled else Control.CURSOR_POINTING_HAND
		button.add_theme_color_override("font_disabled_color",button.get_theme_color("font_color") if _locked else DISABLED_INK)

func set_sound(value: bool) -> void:
	_sound=value
	queue_redraw()

func _arrow(at: Vector2,ink: Color,direction: float=1.0,scale_factor: float=1.0) -> void:
	var a: Vector2=at+Vector2(-11*direction*scale_factor,0)
	var b: Vector2=at+Vector2(12*direction*scale_factor,0)
	draw_line(a,b,ink,1.8,true)
	draw_polyline(PackedVector2Array([at+Vector2(5*direction,-7)*scale_factor,b,at+Vector2(5*direction,7)*scale_factor]),ink,1.8,true)

func _draw() -> void:
	if _profile==null: return
	var phone := Global.mobile.enabled # 印刷图标与真实按钮各自的文字边距共用一个开关。
	if _title!=null: draw_texture_rect(_title,Rect2(Vector2(143,213) if phone else _profile.title_position,Vector2(240,270)),false)
	_arrow(_back.position+Vector2(30,48) if phone else _profile.back_position+Vector2(17,29),Color("c1c2a9"),-1,1.5 if phone else .75)
	var primary: Vector2=_main.position # 主按钮动画与装饰线使用同一组坐标。
	if _enabled:
		var arrow: Color=Color("fff1d2") if _active else Color("d5c9a9") # 主操作暖金色前景。
		arrow.a=_journey_alpha
		_arrow(primary+(Vector2(289+8*float(_active),56) if phone else Vector2(183+6*float(_active),44)),arrow,1,1.8 if phone else 1.1)
		draw_line(primary+Vector2(10,98 if phone else 73),primary+(Vector2(324,98) if phone else Vector2(214,73)),Color(.83,.78,.64,(.82 if _active else .45 if phone else .32)*_journey_alpha),2 if phone else 1,true)
	var book: Vector2=_journal.position+Vector2(14,36) if phone else _profile.journal_position+Vector2(8,18) # 书页图标跟随移动端重排后的记录按钮。
	var points:=PackedVector2Array([book+Vector2(0,3),book+Vector2(9,1),book+Vector2(18,4),book+Vector2(27,1),book+Vector2(36,3),book+Vector2(36,23),book+Vector2(27,20),book+Vector2(18,24),book+Vector2(9,20),book+Vector2(0,23),book+Vector2(0,3)])
	draw_polyline(points,Color("adbba7"),1.4,true)
	draw_line(book+Vector2(18,4),book+Vector2(18,24),Color("adbba7"),1.4,true)
	var index_icon: Vector2=_almanac.position+Vector2(12,37 if phone else 20) # 四格索引图标与图鉴网格呼应。
	for offset: Vector2 in [Vector2.ZERO,Vector2(13,0),Vector2(0,13),Vector2(13,13)]: # 四个相等的格子。
		draw_rect(Rect2(index_icon+offset,Vector2(9,9)),Color("adbba7"),false,1.4)
	var audio: Vector2=_audio.position+Vector2(56,48) if phone else _profile.audio_position+Vector2(34,29) # 音量图标锚在实际触控区域内。
	if phone:
		draw_set_transform(audio,0.0,Vector2.ONE*1.45)
		audio=Vector2.ZERO
	var ink:=Color("c3c7aa")
	var speaker:=PackedVector2Array()
	for p: Vector2 in [Vector2(-12,-6),Vector2(-6,-6),Vector2(3,-14),Vector2(3,14),Vector2(-6,6),Vector2(-12,6),Vector2(-12,-6)]: speaker.append(audio+p)
	draw_polyline(speaker,ink,1.6,true)
	if _sound:
		draw_arc(audio+Vector2(4,0),11,-.82,.82,24,ink,1.5,true)
		draw_arc(audio+Vector2(4,0),19,-.83,.83,24,ink,1.5,true)
	else:
		draw_line(audio+Vector2(11,-7),audio+Vector2(24,7),ink,1.6,true)
		draw_line(audio+Vector2(24,-7),audio+Vector2(11,7),ink,1.6,true)
	if phone:
		draw_set_transform_matrix(Transform2D.IDENTITY)

## 手机大厅仍用 1920×1080 构图。图标也纳入触区，详情与下方入口之间预留报错行。
func _mobile_controls() -> void:
	_mobile_button(_back, Rect2(82, 36, 215, 96), 34, 40, 67)
	_mobile_button(_main, Rect2(140, 514, 438, 112), 48, 60, 10)
	_mobile_button(_journal, Rect2(82, 932, 270, 96), 34, 41, 68)
	_mobile_button(_almanac, Rect2(369, 932, 180, 96), 34, 41, 56)
	_mobile_button(_last, Rect2(580, 932, 256, 96), 34, 41, 12)
	_mobile_button(_guide, Rect2(860, 932, 162, 96), 34, 41, 15)
	_mobile_button(_audio, Rect2(1714, 932, 120, 96), 32, 40, 0)
	_mobile_button(_abandon, Rect2(1376, 932, 292, 96), 34, 40, 62)
	_details.position = Vector2(150, 647)
	_details.size.x = 736
	for label: Label in [_summary, _efficiency, _status]: # 剩余金币与继续进度均保持独立行。
		label.add_theme_font_size_override("font_size", Global.mobile.font_size(22, 30, 36))
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.max_lines_visible = 2
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.mouse_filter = Control.MOUSE_FILTER_STOP
		Global.mobile.reading.watch(label, _read_details)

## 为 [param button] 套用 [param rect] 触区与 [param inset] 左侧图标留白。文字从 [param points] 放大至 [param limit]。
func _mobile_button(button: Button, rect: Rect2, points: int, limit: int, inset: float) -> void:
	button.position = rect.position
	button.size = rect.size
	button.add_theme_font_size_override("font_size", Global.mobile.font_size(points, points, limit))
	for state: StringName in [&"normal", &"hover", &"pressed", &"disabled", &"focus"]: # 每一态均有本按钮独立的 StyleBox。
		button.get_theme_stylebox(state).content_margin_left = inset

## 手机在同一张阅览纸上查看完整存档摘要、奖励说明和异常提示。
func _read_details() -> void:
	var lines := PackedStringArray() # 忽略当前版本未显示的账本条目。
	for label: Label in [_summary, _efficiency, _status]: # 保持面板顺序。
		if label.visible:
			lines.append(label.text)
			if not label.tooltip_text.is_empty():
				lines.append(label.tooltip_text)
	Global.mobile.reading.show_text(self, _main.text, "\n\n".join(lines))
