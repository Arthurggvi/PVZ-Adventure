## 指南装订舞台：复用真实册皮、短拟音和一张当前印面，换页时至多两张。
extends Control
class_name RiftTutorialFolio

const LEFT := Rect2(44,47,381,712)
const RIGHT := Rect2(425,47,970,712)
const LEAF := Rect2(445,71,920,664)
const PAPER := "res://assets/rift/ui/trial_ledger.webp"
const Foley := preload("res://scripts/rift/ui/production/rift_commerce_sound.gd")
## 纸面资源与唯一活动印刷页。
var _paper: Texture2D
var _sheet: RiftTutorialSheet
var _next: RiftTutorialSheet
## 在内容上方运行的纸叶，与真实书脊同坐标。
var _curl: RiftTutorialCurl
var _motion: Tween
var _busy: bool=false

## [param rules] 正式规则，[param lesson] 首张纸页，[param overlay] 书面前景。
func setup(rules: RiftRunRules,lesson: Array,overlay: Control) -> void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	_paper=load(PAPER) as Texture2D
	_sheet=_make(rules,lesson)
	_curl=RiftTutorialCurl.new()
	overlay.add_child(_curl)
	_curl.size=size
	_curl.hide()

## [param rules] 正式内容，[param lesson] 单一教学页，不创建真实道具。
func _make(rules: RiftRunRules,lesson: Array) -> RiftTutorialSheet:
	var page:=RiftTutorialSheet.new()
	add_child(page)
	page.setup(rules,lesson)
	return page

## 真实书册底图与右页纸印；页动时背景仍是一件固定实物。
func _draw() -> void:
	if _paper==null: return
	var extent: Vector2=_paper.get_size()
	for i: int in 5:
		draw_rect(Rect2(LEFT.position+Vector2(-4-i,6+i),Vector2(LEFT.size.x+RIGHT.size.x+8+i*2,LEFT.size.y+3)),Color(.12,.09,.04,.075))
	draw_texture_rect_region(_paper,LEFT,Rect2(0,0,extent.x*.5,extent.y))
	draw_texture_rect_region(_paper,RIGHT,Rect2(extent.x*.5,0,extent.x*.5,extent.y))
	if is_instance_valid(_sheet):
		draw_texture_rect(_sheet.get_texture(),LEAF,false)

## 开书和合书采用同一个连续角度；目录墨迹由宿主同步安排。
func cover(from: float,to: float,seconds: float,done: Callable) -> void:
	_busy=true
	if _motion!=null and _motion.is_valid(): _motion.kill()
	_sheet.freeze()
	_curl.begin(RIGHT,_sheet.get_texture(),true)
	_curl.turn(from)
	_motion=create_tween().set_ignore_time_scale(true)
	_motion.tween_method(_curl.turn,from,to,seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_motion.tween_callback(_cover_done.bind(to,done))
	Foley.contact(self,"paper_peel" if to>from else "clasp_close",.33)

## 落页后才开始阅读或释放宿主。
func _cover_done(to: float,done: Callable) -> void:
	_busy=false
	if to>=.99:
		_curl.finish()
		Foley.contact(self,"page_settle",.38)
		_sheet.play()
	if done.is_valid(): done.call()

## [param rules] 权威规则，[param lesson] 目标页，[param direction] 前翻为正，[param done] 完成回调。
func turn_page(rules: RiftRunRules,lesson: Array,direction: int,done: Callable) -> void:
	if _busy: return
	_busy=true
	_sheet.freeze()
	_next=_make(rules,lesson)
	if DisplayServer.get_name()!="headless": await RenderingServer.frame_post_draw
	else: await get_tree().process_frame
	if not is_inside_tree(): return
	var previous: RiftTutorialSheet=_sheet
	if direction>=0:
		_sheet=_next
		_curl.begin(LEAF,previous.get_texture())
		_curl.turn(0.0)
	else:
		_curl.begin(LEAF,_next.get_texture())
		_curl.turn(1.0)
	queue_redraw()
	_motion=create_tween().set_ignore_time_scale(true)
	_motion.tween_method(_curl.turn,0.0 if direction>=0 else 1.0,1.0 if direction>=0 else 0.0,.51).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_motion.tween_callback(_land.bind(previous,done))
	Foley.contact(self,"transfer_rub",.28)

## 后页接住原纸边时播放一次纸响并释放旧印面。
func _land(previous: RiftTutorialSheet,done: Callable) -> void:
	_sheet=_next
	_next=null
	_curl.finish()
	queue_redraw()
	if is_instance_valid(previous): previous.queue_free()
	_busy=false
	Foley.contact(self,"page_settle",.37)
	_sheet.play()
	if done.is_valid(): done.call()

## 重播当前机制，不再翻一张纸或重建印面。
func replay() -> void:
	if not _busy and is_instance_valid(_sheet): _sheet.play()
