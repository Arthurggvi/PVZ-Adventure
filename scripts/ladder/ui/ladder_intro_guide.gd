## 天梯首次三步教学。只引用实际控件，不修改挑战、积分或商店状态。
extends Control
signal closed(saved: bool)
const Chrome = preload("res://scripts/ladder/ui/ladder_panel_skin.gd")
const Atlas = preload("res://scripts/adventure/ui/adventure_atlas_style.gd")
const Progress = preload("res://scripts/adventure/tutorial/tutorial_progress.gd")
const Tip = preload("res://scripts/adventure/tutorial/journey_tip.gd")
const MotionArt = preload("res://scripts/ladder/ui/ladder_intro_art.gd")
const TEXTS: Array[String] = ["每日挑战 %d 次", "通关获得积分", "积分兑换物品"]

## 首次挑战步骤只翻译模板，次数仍来自正式规则。
static func step_caption(index: int) -> String:
	var template := LadderDisplayText.caption("intro.%d" % index, TEXTS[index])
	return template % LadderCheckpoint.DAILY_LIMIT if index == 0 else template
const CARD := Vector2(370, 208)
var _step: int = 0
var _state: AdventureState
var _wallet: GlobalGameState
var _persist: Callable
var _target_for: Callable
var _quote: Callable
var _motion: Tween
var _panel: Panel
var _title: Label
var _next: Button
var _skip: Button
var _art: Control
var _dots: Control
var _reduced: bool = false
var _closing: bool = false
var _focus: Rect2
var _opacity: float = 0.0

## 独立于航海图邀请函提示：看过邀请函不等于看过页面教学。
static func pending(state: AdventureState, data: Dictionary) -> bool:
	return not data.is_empty() and Tip.pending(state, Progress.LADDER_PAGE_GUIDE) \
		and int(data.get("highest",0)) == 0 and data.get("history",[]).is_empty() and int(data.get("used",0)) == 0

## [param target_for] 取得当前真实控件；[param quote] 仅展示已有报价。
func open(state: AdventureState, wallet: GlobalGameState, persist: Callable, target_for: Callable, quote: Callable, reduced: bool) -> void:
	_state = state
	_wallet = wallet
	_persist = persist
	_target_for = target_for
	_quote = quote
	_reduced = reduced
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 90
	theme = Atlas.make_theme()
	_panel = Panel.new()
	var shell := Chrome.flat(Color("142a2c"),Color("a6956c"),10)
	shell.shadow_color = Color(0.0,0.02,0.03,0.72)
	shell.shadow_size = 14
	shell.shadow_offset = Vector2(0,6)
	_panel.add_theme_stylebox_override(&"panel",shell)
	Chrome.place(self,_panel,Rect2(Vector2.ZERO,CARD))
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_title = Chrome.label(_panel,Rect2(14,10,CARD.x-28,40),"",27,Chrome.CREAM,Atlas.title_font(theme.default_font))
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_art = MotionArt.new()
	Chrome.place(_panel,_art,Rect2(5,56,360,90))
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dots = Control.new()
	_dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Chrome.place(_panel,_dots,Rect2(142,157,86,44))
	_dots.draw.connect(_draw_dots)
	_skip = Atlas.button(_panel,Rect2(15,156,91,40),Global.localization.revision_text("ui.ladder.ladder_intro_guide.open", "跳过"))
	_skip.add_theme_font_size_override(&"font_size", Global.mobile.font_size(18, 20, 23))
	_skip.pressed.connect(finish)
	_next = Atlas.button(_panel,Rect2(264,156,91,40),Global.localization.revision_text("ui.ladder.ladder_intro_guide.open", "下一步"),true)
	_next.add_theme_font_size_override(&"font_size", Global.mobile.font_size(18, 20, 23))
	_next.add_theme_color_override(&"font_focus_color",Color("211b11"))
	_next.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_next.pressed.connect(advance)
	for a: Button in [_skip,_next]:
		var other: Button = _next if a==_skip else _skip
		var path: NodePath = a.get_path_to(other)
		a.focus_neighbor_left=path
		a.focus_neighbor_right=path
		a.focus_neighbor_top=path
		a.focus_neighbor_bottom=path
		a.focus_next=path
		a.focus_previous=path
	get_viewport().size_changed.connect(queue_redraw)
	_show_step(true)
	_next.grab_focus()

## 实际控件的设计坐标，支持窗口缩放和详情页替换。
func _bounds(index: int) -> Rect2:
	var target: Control = _target_for.call(index)
	if not is_instance_valid(target):
		return Rect2()
	var transform: Transform2D = get_global_transform_with_canvas().affine_inverse() * target.get_global_transform_with_canvas()
	var extent: Vector2 = Vector2(target.size.x, minf(target.size.y,40.0)) if index==1 else target.size
	return Rect2(transform.origin, transform.basis_xform(extent)).grow(7.0)

func _card_position(rect: Rect2) -> Vector2:
	var x: float = rect.get_center().x - CARD.x * 0.5
	var y: float = rect.end.y + 24.0
	if _step == 1:
		x = rect.position.x - CARD.x - 24.0
		y = rect.get_center().y - CARD.y * 0.5
	return Vector2(clampf(x,22.0,size.x-CARD.x-22.0),clampf(y,22.0,size.y-CARD.y-22.0))

func _show_step(first: bool = false) -> void:
	if _motion!=null and _motion.is_valid():
		_motion.kill()
	var goal: Rect2 = _bounds(_step)
	var pos: Vector2 = _card_position(goal)
	if first:
		_focus=goal
		_panel.position=pos+Vector2(0,8)
	_title.text=step_caption(_step)
	_title.accessibility_name=_title.text
	_next.text=Global.localization.revision_text("ui.ladder.ladder_intro_guide._show_step", "完成") if _step==TEXTS.size()-1 else Global.localization.revision_text("ui.ladder.ladder_intro_guide._show_step", "下一步")
	_next.accessibility_name=_next.text
	_art.present(_step,int(_quote.call()),Chrome.display_font(ThemeDB.fallback_font,0.6))
	_dots.queue_redraw()
	if _reduced:
		_focus=goal
		_panel.position=pos
		_opacity=1.0
		_art.progress=1.0
		queue_redraw()
		return
	_art.progress=0.0
	_panel.modulate.a=0.72
	_motion=create_tween().set_parallel().set_ignore_time_scale(true)
	_motion.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_motion.tween_method(_set_focus,_focus,goal,0.32)
	_motion.tween_method(_set_opacity,_opacity,1.0,0.26)
	_motion.tween_property(_panel,"position",pos,0.32)
	_motion.tween_property(_panel,"modulate:a",1.0,0.25)
	_motion.tween_property(_art,"progress",1.0,0.95).set_trans(Tween.TRANS_LINEAR)

func _set_focus(rect: Rect2) -> void:
	_focus=rect
	queue_redraw()

func _set_opacity(value: float) -> void:
	_opacity=value
	queue_redraw()

## 显式导航可能重新构建目标详情；重新取得真实控件，不沿用旧坐标。
func retarget() -> void:
	if not _closing:
		_show_step()

func advance() -> void:
	if _closing:
		return
	if _step >= TEXTS.size()-1:
		finish()
	else:
		_step+=1
		_show_step()

## 完成或主动跳过只写本条阅读记录；写盘失败同样释放输入，之后允许重试。
func finish() -> void:
	if _closing:
		return
	_closing=true
	var saved: bool = Progress.mark_step(_state,_wallet,_persist,Progress.LADDER_PAGE_GUIDE)
	if _motion!=null and _motion.is_valid():
		_motion.kill()
	if not _reduced:
		_motion=create_tween().set_parallel().set_ignore_time_scale(true)
		_motion.tween_method(_set_opacity,_opacity,0.0,0.16)
		_motion.tween_property(_panel,"modulate:a",0.0,0.16)
		await _motion.finished
	closed.emit(saved)
	queue_free()

func _draw_dots() -> void:
	for i: int in range(TEXTS.size()):
		var c := Vector2(25+i*18,20)
		_dots.draw_circle(c,4.0 if i==_step else 2.8,Chrome.GOLD if i<=_step else Chrome.STEEL,true,-1,true)
## 单次低成本遮罩绘制；薄羽化边带避开真实高亮区，无屏幕抓取或额外视口。
func _draw() -> void:
	if _opacity<=0.0 or _focus.size.x<=0:
		return
	var inv: Transform2D = get_global_transform_with_canvas().affine_inverse()
	var whole := Rect2(inv*Vector2.ZERO,inv.basis_xform(get_viewport_rect().size))
	_band(whole,_focus.grow(10),Color(0.025,0.062,0.065,0.78*_opacity))
	for i: int in range(5):
		_band(_focus.grow(10-i*2),_focus.grow(8-i*2),Color(0.025,0.062,0.065,(0.70-i*0.14)*_opacity))
	var ink := Color(Chrome.GOLD,0.95*_opacity)
	draw_rect(_focus,ink,false,1.6,true)
	for v: Vector2 in [Vector2(1,1),Vector2(-1,1),Vector2(1,-1),Vector2(-1,-1)]:
		var c: Vector2 = _focus.get_center()-_focus.size*0.5*v
		draw_line(c,c+Vector2(12*v.x,0),ink,2.8,true)
		draw_line(c,c+Vector2(0,12*v.y),ink,2.8,true)

func _band(outer: Rect2,inner: Rect2,ink: Color) -> void:
	var r: Rect2 = outer.intersection(inner)
	if not r.has_area():
		draw_rect(outer,ink)
		return
	for rect: Rect2 in [Rect2(outer.position,Vector2(outer.size.x,r.position.y-outer.position.y)),Rect2(Vector2(outer.position.x,r.end.y),Vector2(outer.size.x,outer.end.y-r.end.y)),Rect2(Vector2(outer.position.x,r.position.y),Vector2(r.position.x-outer.position.x,r.size.y)),Rect2(Vector2(r.end.x,r.position.y),Vector2(outer.end.x-r.end.x,r.size.y))]:
		if rect.has_area():
			draw_rect(rect,ink)
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		finish()
