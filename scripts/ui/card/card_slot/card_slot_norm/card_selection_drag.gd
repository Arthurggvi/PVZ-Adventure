## 选卡阶段的拖放层。只有原生按钮开始拖动时才覆盖出战栏，普通点击仍由按钮处理。
extends Control

## 负责选卡规则、出战顺序与移动动画的当前选卡板。
var _chooser: CardSlotNorm
## 本次拖动的真实卡牌，松手前始终留在原容器。
var _source: Card
## 按下时相对卡面左上角的偏移，单位为选卡画布像素。
var _grab: Vector2
## 拖动结束后恢复原卡片的透明度。
var _original_alpha: float
## 最终落位的真实下标，离开卡栏或目标无效时为 -1。
var _target: int = -1

## [param chooser] 与本层共用同一坐标系，卡片随选卡板一起释放。
func _init(chooser: CardSlotNorm) -> void:
	_chooser = chooser
	z_index = 51 # 位于临时移动层之上，避免快速连续操作时丢失落点提示。
	hide()

## 仅为 [param card] 的按钮提供拖动来源，系统预选卡没有候选按钮绑定。
func bind_card(card: Card) -> void:
	card.button.set_drag_forwarding(_begin.bind(card), Callable(), Callable())

## [param at] 为按下点，[param card] 为按钮所属卡片。非选卡阶段不接管拖动。
## 返回本层作为本次拖放凭据，避免其他界面的拖放数据被误用。
func _begin(at: Vector2, card: Card) -> Variant:
	if card.card_context != Card.CardContext.Selection or not _chooser._is_choosing() \
			or not is_instance_valid(card.card_candidate_container) or not card.is_visible_in_tree():
		return null
	_source = card
	_grab = at
	_original_alpha = card.modulate.a
	# 只复制绘制节点，不复制业务脚本、信号和卡片身份。
	var preview := Control.new() # 原生拖放结束时由视口释放。
	var face := card.duplicate(0) as Control # 保留当前卡面、费用和星章。
	preview.add_child(face)
	face.position = -at
	preview.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	preview.modulate.a = 0.8
	preview.z_index = z_index + 1
	if card.promotion_tier() > 0:
		var tab := Card.SelectionPromotion.new() # 手绘转职标记需要单独还原。
		face.add_child(tab)
		tab.configure(card.promotion_tier())
	card.button.set_drag_preview(preview)
	card.modulate.a = _original_alpha * 0.35
	_chooser.card_slot_battle.item_rect_changed.connect(_follow_bar)
	_follow_bar()
	show()
	return self

## 卡栏入场动画尚未结束时，落点区域跟随实际卡栏移动。
func _follow_bar() -> void:
	position = _chooser.card_slot_battle.position
	size = _chooser.card_slot_battle.size

## 选卡板收起或应用失焦时仅撤销本层发起的拖动，由原生结束通知恢复卡面。
func cancel_drag() -> void:
	if _source != null and is_inside_tree() and is_same(get_viewport().gui_get_drag_data(), self):
		get_viewport().gui_cancel_drag()

## [param at] 为拖放层内的指针位置。只接受本层的 [param data]，每次按当前阵容重算落点。
func _can_drop_data(at: Vector2, data: Variant) -> bool:
	if not is_same(data, self) or not is_instance_valid(_source) or not _chooser._is_choosing():
		return false
	_set_target(_chooser.card_slot_battle.drop_index(_source, global_position + at))
	return _target >= 0

## [param at] 为释放位置，[param data] 必须仍属于本次拖动。动画从预览所在位置接续。
func _drop_data(at: Vector2, data: Variant) -> void:
	if not _can_drop_data(at, data):
		return
	_chooser.place_card(_source, _target, global_position + at - _grab)

## 仅在下标 [param index] 改变时重绘，-1 清除落位提示。
func _set_target(index: int) -> void:
	if _target != index:
		_target = index
		queue_redraw()

## 金色边框指示卡片松手后实际占据的位置，空位会自动向前靠拢。
func _draw() -> void:
	if _target >= 0:
		var slot: Control = _chooser.card_slot_battle.slot_at(_target) # 真正落位的卡槽。
		var rect := Rect2(slot.global_position - global_position, slot.size) # 转为本层局部像素。
		draw_rect(rect, Color("ffdd6238"))
		draw_rect(rect.grow(-1.0), Color("ffdc50"), false, 2.0)

## [param what] 来自原生拖放。取消、无效释放和成功放置共用清理逻辑。
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		cancel_drag()
	elif what == NOTIFICATION_MOUSE_EXIT:
		_set_target(-1)
	elif what == NOTIFICATION_DRAG_END and _source != null:
		_chooser.card_slot_battle.item_rect_changed.disconnect(_follow_bar)
		if is_instance_valid(_source):
			_source.modulate.a = _original_alpha
		_source = null
		_set_target(-1)
		hide()
