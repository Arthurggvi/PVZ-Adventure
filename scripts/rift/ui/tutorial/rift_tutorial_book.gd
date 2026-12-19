## 乱流旅行指南。桌面、封皮、卷页、章节书签和示意动作拥有各自生命周期。
extends Control
class_name RiftTutorialBook

const KEY := "RiftTutorialBook"
const DESIGN := Vector2(1440,810)
## 目录统一使用正式纸印图标。
const Art := preload("res://scripts/rift/ui/tutorial/rift_tutorial_art.gd")
const Ink := preload("res://scripts/rift/ui/tutorial/rift_tutorial_book_ink.gd")
const Foley := preload("res://scripts/rift/ui/production/rift_commerce_sound.gd")
## 输入的原归属及阅读状态。
var _covered: Array[Dictionary]=[]
var _previous_focus: Control
var _closed: Callable
var _rules: RiftRunRules
var _profile: AdventureState
var _chapter: int=0
var _page: int=0
## 桌面压光、书册本体与独立装订动画。
var _shade: ColorRect
var _canvas: Control
var _book: Control
var _folio: RiftTutorialFolio
var _ink: Control
var _ribbon: Panel
var _counter: Label
var _previous: Button
var _next: Button
var _toggle: Button
var _tabs: Array[Button]=[]
var _motion: Tween
var _mark_motion: Tween
var _busy: bool=true
var _closing: bool=false
var _close_after_open: bool=false

## [param host] 原桌，[param rules] 权威规则，[param closed] 还原原入口的回调。
## [param lesson_id] 指向当前情境的已有一页；空值保持原来的第一页。
static func open(host: Control,rules: RiftRunRules,closed: Callable,lesson_id: String="") -> bool:
	if not is_instance_valid(host) or host.has_node(KEY): return false
	var profile: AdventureState=RiftTutorialProgress.profile()
	if profile==null or rules==null: return false
	var book:=RiftTutorialBook.new()
	book.name=KEY
	book._profile=profile
	book._rules=rules
	book._closed=closed
	var place: Vector2i=location_for(lesson_id) # 只在打开时查找有限目录，不修改手册内容。
	book._chapter=place.x
	book._page=place.y
	book._previous_focus=host.get_viewport().gui_get_focus_owner()
	for node: Node in host.get_children(): # 仅借用输入，原实物和旅程不销毁。
		if node is Control:
			book._covered.append({"control":node,"mouse":node.mouse_behavior_recursive,"focus":node.focus_behavior_recursive})
			node.mouse_behavior_recursive=Control.MOUSE_BEHAVIOR_DISABLED
			node.focus_behavior_recursive=Control.FOCUS_BEHAVIOR_DISABLED
	host.add_child(book)
	book.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return true

## [param lesson_id] 为现有页身份；未知页回到开头，不生成新的教学进度。
static func location_for(lesson_id: String) -> Vector2i:
	for chapter: int in RiftTutorialLessons.CHAPTERS.size():
		var pages: Array=RiftTutorialLessons.CHAPTERS[chapter][2] # 同一份八章目录。
		for page: int in pages.size():
			if str(pages[page][1])==lesson_id:
				return Vector2i(chapter,page)
	return Vector2i.ZERO

## 布置真实书册；不再载入一张额外全屏桌面。
func _ready() -> void:
	z_index=120
	mouse_filter=Control.MOUSE_FILTER_STOP
	theme=RiftAssemblyTheme.create()
	_shade=ColorRect.new()
	_shade.color=Color(.035,.027,.018,0)
	_shade.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(_shade)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas=Control.new()
	_canvas.size=DESIGN
	add_child(_canvas)
	_book=Control.new()
	_book.size=DESIGN
	_book.pivot_offset=Vector2(425,405)
	_canvas.add_child(_book)
	_folio=RiftTutorialFolio.new()
	_folio.size=DESIGN
	_book.add_child(_folio)
	_ink=Control.new()
	_ink.size=DESIGN
	_ink.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_book.add_child(_ink)
	_folio.setup(_rules,RiftTutorialLessons.CHAPTERS[_chapter][2][_page],_book)
	Ink.build(self)
	Art.style_index(_tabs, _ribbon)
	Global.mobile.bind_modal(self, _fit)
	resized.connect(_fit)
	_fit()
	_update_toggle()
	_refresh_tabs()
	_open.call_deferred()

## 实物滑入、压桌、封皮绕脊打开，目录墨迹在露纸后才出现。
func _open() -> void:
	_lock(true)
	_ink.modulate.a=0
	_book.position=Vector2(1150,52)
	_book.rotation=.065
	_book.scale=Vector2.ONE*.92
	_motion=create_tween().set_parallel(true).set_ignore_time_scale(true).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	_motion.tween_property(_book,"position",Vector2.ZERO,.56)
	_motion.tween_property(_book,"rotation",0.0,.54)
	_motion.tween_property(_book,"scale",Vector2.ONE,.58)
	_motion.tween_property(_shade,"color:a",.58,.44)
	_folio.cover(0,1,.63,_opened)
	_motion.tween_property(_ink,"modulate:a",1.0,.22).set_delay(.43)
	Foley.contact(self,"transfer_rub",.28)

func _opened() -> void:
	if _closing: return
	_lock(false)
	_tabs[_chapter].grab_focus()
	if _close_after_open: _close()

## [param chapter] 目录下标；重复点击同页不重新翻。
func _choose(chapter: int) -> void:
	if _busy or chapter==_chapter: return
	_change(chapter,0,1 if chapter>_chapter else -1)

## [param step] 上一/下一页，跨章沿同方向翻。
func _turn(step: int) -> void:
	if _busy: return
	var chapter: int=_chapter
	var page: int=_page+step
	if page<0:
		if chapter==0: return
		chapter-=1
		page=RiftTutorialLessons.CHAPTERS[chapter][2].size()-1
	elif page>=RiftTutorialLessons.CHAPTERS[chapter][2].size():
		if chapter==_tabs.size()-1: return
		chapter+=1
		page=0
	_change(chapter,page,step)

func _change(chapter: int,page: int,direction: int) -> void:
	_lock(true)
	_chapter=chapter
	_page=page
	_refresh_tabs()
	_folio.turn_page(_rules,RiftTutorialLessons.CHAPTERS[_chapter][2][_page],direction,_page_landed)

func _page_landed() -> void:
	_lock(false)
	if _close_after_open: _close()

## 活动书签滑到真实章节，按钮字色保持墨色而非白色反光。
func _refresh_tabs() -> void:
	var pages: Array=RiftTutorialLessons.CHAPTERS[_chapter][2]
	_counter.text="%d / %d"%[_page+1,pages.size()]
	Art.select_chapter(_tabs, _chapter, true)
	_previous.disabled=_chapter==0 and _page==0
	_next.disabled=_chapter==_tabs.size()-1 and _page==pages.size()-1
	if _mark_motion!=null and _mark_motion.is_valid(): _mark_motion.kill()
	_mark_motion=create_tween().set_ignore_time_scale(true)
	_mark_motion.tween_property(_ribbon,"position:y",_tabs[_chapter].position.y,.30).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _lock(value: bool) -> void:
	_busy=value
	_ink.mouse_behavior_recursive=Control.MOUSE_BEHAVIOR_DISABLED if value else Control.MOUSE_BEHAVIOR_INHERITED
	_ink.focus_behavior_recursive=Control.FOCUS_BEHAVIOR_DISABLED if value else Control.FOCUS_BEHAVIOR_INHERITED

func _toggle_guide() -> void:
	RiftTutorialProgress.toggle(_profile)
	_update_toggle()

func _reset() -> void:
	RiftTutorialProgress.reset(_profile)
	_update_toggle()

func _update_toggle() -> void:
	_toggle.text="引导：关" if _profile.tutorial_steps.get("rift_skip",false) else "引导：开"

func _fit() -> void:
	if Global.mobile.enabled:
		Global.mobile.fit(_canvas, DESIGN, 0)
		return
	var factor: float=minf(size.x/DESIGN.x,size.y/DESIGN.y)
	_canvas.scale=Vector2.ONE*factor
	_canvas.position=(size-DESIGN*factor)*.5

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"): _close()
	get_viewport().set_input_as_handled()

## 合书后才恢复原桌操作；翻页中返回会在落页时接续合书。
func _close() -> void:
	if _closing: return
	if _busy:
		_close_after_open=true
		return
	_closing=true
	_lock(true)
	_folio.cover(1,0,.42,_finish_close)
	_motion=create_tween().set_parallel(true).set_ignore_time_scale(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_motion.tween_property(_ink,"modulate:a",0.0,.18)
	_motion.tween_property(_book,"position",Vector2(1300,50),.42)
	_motion.tween_property(_book,"rotation",.08,.42)
	_motion.tween_property(_book,"scale",Vector2.ONE*.92,.42)
	_motion.tween_property(_shade,"color:a",0.0,.38)

func _finish_close() -> void:
	for record: Dictionary in _covered:
		var control: Control=record.control
		if is_instance_valid(control):
			control.mouse_behavior_recursive=record.mouse
			control.focus_behavior_recursive=record.focus
	hide()
	if is_instance_valid(_previous_focus) and _previous_focus.is_visible_in_tree(): _previous_focus.grab_focus()
	if get_parent()!=null: get_parent().remove_child(self)
	if _closed.is_valid(): _closed.call()
	queue_free()
