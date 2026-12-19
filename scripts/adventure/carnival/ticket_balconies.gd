## 开战后在左右包厢上印两排票纸。真实卡槽仍是一个原生列表，槽位、快捷键和翻页顺序不变。
extends Node2D

## 只有左侧票架有太阳计数器，右侧在工具箱前收边。
const RIGHT := preload("res://assets/adventure/carnival/house/rack_right.svg")
## 原生面板，仍然控制导航边距和整体尺寸。
var _stock: CardSlotBattle
## 只读取当前窗口显示的实际卡槽。
var _row: HBoxContainer
## 纯留白。不是显示位，不参与逻辑卡片计数和快捷键分配。
var _gap := Control.new()
## 左侧票架沿用选角时的整片铜框。
var _left: StyleBoxTexture
## 右侧九宫格去掉阳光印。
var _right: StyleBoxTexture

## 只在 [param slots] 切入正式战斗后挂上一次。在最短的手牌下，保留原版单排。
func mount(slots: CardSlotBattle) -> void:
	_stock = slots
	_row = slots.get_node(^"CardUiList")
	var panel := slots.get_theme_stylebox(&"panel") as StyleBoxTexture # 本关换纸以后才有这份实例主题。
	_left = panel.duplicate() as StyleBoxTexture
	_right = _left.duplicate() as StyleBoxTexture
	_right.texture = RIGHT
	_right.texture_margin_left = 11
	_right.set_content_margin(SIDE_LEFT,11)
	panel.modulate_color = Color.TRANSPARENT
	slots.add_child(self)
	show_behind_parent = true
	_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.add_child(_gap)
	_row.sort_children.connect(_balance)
	_stock.resized.connect(queue_redraw)
	_gap.item_rect_changed.connect(queue_redraw)
	_balance()

## 以当前可见手牌的中央为开口。免槽卡翻页后，空档随窗口移动，不移动任何一张真实卡。
func _balance() -> void:
	var visible_slots: Array[Control] = [] # 不包括隐藏模板、翻过的卡及下页未显示的卡。
	for item: Control in _row.get_children(): # 原生位置节点都在同一个横向容器内。
		if item!=_gap and item.visible:
			visible_slots.append(item)
	var total := visible_slots.size() # 卡数奇数时，左端的阳光图案占掉半张卡宽。
	_gap.visible = total>=4
	if _gap.visible:
		var pivot := visible_slots[floori(total*0.5)].get_index() # 放在后一半的第一个槽位前。
		if _gap.get_index()<pivot:
			pivot -= 1
		if _gap.get_index()!=pivot:
			_row.move_child(_gap,pivot)
		var space := clampf(352.0+(8-total)*38.0,262,440) # 电脑端保留整个台口。
		if Global.mobile.enabled:
			# 两排始终从舞台中央让开，优先把横向余量留给两侧的卡片和铲子。
			space = clampf(174.0 + (8-total)*46.0, 92.0, 310.0)
		_gap.custom_minimum_size = Vector2(space,0)
	queue_redraw()

## 以槽位的最终尺寸分开绘制九宫格。套色板不接收操作，也不在下方竖起任何触控遮罩。
func _draw() -> void:
	if not is_instance_valid(_stock):
		return
	if not _gap.visible or _gap.size.x<=28.0:
		draw_style_box(_left,Rect2(Vector2.ZERO,_stock.size))
		return
	var p := _row.position.x+_gap.position.x # 左侧最后一张牌的右沿。
	var q := p+_gap.size.x # 右侧第一张牌的左沿。
	draw_style_box(_left,Rect2(0,0,p+12,_stock.size.y))
	draw_style_box(_right,Rect2(q-11,0,_stock.size.x-q+11,_stock.size.y))
