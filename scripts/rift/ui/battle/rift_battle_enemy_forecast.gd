## 正式备战的来敌情报。棋盘只露各路压力，主动展开才能查看实际批次。
extends Control

## 头像与图形的场边标记及单组读数。
const Token = preload("res://scripts/rift/ui/battle/rift_battle_forecast_token.gd")
## 未能确定攻防行的根不参与任何一行的计数。
const UNKNOWN_LANE := -1
## 未展开时没有选中的攻防行。
const CLOSED := -2
## 一次最多画四组，翻页时复用托盘与原生导航耳。
const PAGE_SIZE := 4
## 同种近邻入场才叠在一起，间隔更大的批次保持先后。
const BATCH_SPAN := 2.5
## 棋盘脚点标记的半径，单位为逻辑像素。
const LANDING_RADIUS := 13.0

## [param row] 被选中的事实，[param anchor] 当前头像签在视口中的位置。
signal inspected(row: Dictionary, anchor: Rect2)
## 本层结束逐组详查。
signal inspection_ended
## 现场只打开一处承载工具，展开情报时收好快装。
signal opened

## 当前主题的真实行位和相机。
var _game: MainGameManager
## 当前 HUD 共用的详读浮签。
var _tip: RiftBattleTooltip
## 本场需要的图鉴静态预览入口。
var _art: Script
## 每路冻结批次。根记录只在一条实际路线或场边出现一次。
var _lanes: Dictionary = {}
## 每条有后续来敌的路线至多一枚实体标记。
var _pins: Dictionary[int, Token] = {}
## 最近一次场景相机及本层变换。
var _canvas: Transform2D
## 备战退场时抵消上方工具的升起，标记仍沿真行位退开。
var _projection: Transform2D
## 唯一的详情托盘，仅为当前一页实例化静态头像。
var _tray: PanelContainer
## 固定导航之间的临时批次签。
var _cards: HBoxContainer
## 边缘导航仅在真实溢出时出现。
var _previous: Button
## 下一段来敌。
var _next: Button
## 当前打开的路线及页码。
var _open_lane: int = CLOSED
## 以零开始的页码。
var _page: int = 0
## 当前浅读签。第二次点击同一组可就地收起。
var _detail: Token
## 当前查看的实际待命脚点或已知入场落点，位置未知时为空。
var _landing: Vector2 = Vector2.INF
## 一次性的入场演出；开战时马上接手。
var _arrival: Tween
## 在对应入口平滑来去的偏移，单位为逻辑像素。
var _drift: float = 0.0
## 已移交给实战，标记不再接收输入。
var _leaving: bool = false

## [param game] 原生棋盘，[param rows] 来自固定排程和已就位本体，[param tip] 是宿主共用的详情浮签。
func setup(game: MainGameManager, rows: Array[Dictionary], tip: RiftBattleTooltip) -> void:
	_game = game
	_tip = tip
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_art = load("res://scripts/adventure/ui/character_static_preview.gd") as Script
	var entries_by_lane: Dictionary = {} # 每路在导演既定时间顺序内累积。
	for row: Dictionary in rows: # 按实际攻防行汇总固定出场和待命敌军。
		var lane: int = int(row.lane) if bool(row.lane_known) and int(row.lane) >= 0 and int(row.lane) < game.board.extent.x else UNKNOWN_LANE # 只信实际冻结路线。
		if not entries_by_lane.has(lane):
			entries_by_lane[lane] = []
		entries_by_lane[lane].append(row)
	var ordered: Array = entries_by_lane.keys() # 同步建立键盘焦点和出场顺序。
	ordered.sort()
	for lane: int in ordered: # 默认可视数量随攻防行数增长，独立于敌人总数。
		var entries: Array = entries_by_lane[lane] # 特殊守关者也要按实际时间插进队列。
		entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return float(a.time) < float(b.time) or (float(a.time) == float(b.time) and int(a.index) < int(b.index)))
		var pins: Dictionary = _summarize(entries) # 峰值代表压力，最强单体负责辨识。
		_lanes[lane] = pins.groups
		var marker: Token = Token.new() # 每条有后续来敌的路线共用一个入口。
		add_child(marker)
		marker.setup(pins.lead, entries.size(), int(pins.grade), lane == UNKNOWN_LANE, "", _art)
		if Global.mobile.enabled:
			marker.scale = Vector2.ONE * 1.16
		marker.pressed.connect(_toggle_lane.bind(lane))
		_pins[lane] = marker
	_make_tray()
	if Global.mobile.enabled:
		Global.mobile.layout_changed.connect(_layout)
		_tray.scale = Vector2.ONE * minf(1.34, 1.12 * Global.mobile.ui_scale)
	resized.connect(_layout)
	visibility_changed.connect(_on_visibility)
	set_process_input(false)
	_layout()
	_arrival = create_tween().set_parallel(true).set_ignore_time_scale(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_arrival.tween_method(_slide, 12.0, 0.0, 0.28)
	for lane: int in ordered: # 从上到下短暂错开，不让数枚牌同时跳上来。
		var marker: Token = _pins[lane] # 整枚标记和静态头像一起显影。
		marker.modulate.a = 0.0
		_arrival.tween_property(marker, "modulate:a", 1.0, 0.20).set_delay(maxi(lane, 0) * 0.022)

## [param entries] 同路根记录，已按真实时点排序。返回同批次簇、代表和可同时到达压力。
func _summarize(entries: Array) -> Dictionary:
	var groups: Array[Dictionary] = [] # 跨大间隔的同种敌人可分别看时间。
	var recent: Dictionary = {} # 同规格最近的小批次。
	var lead: Dictionary = entries[0] # 最危险的头像保持可见。
	var peak: int = 0 # 使用与遭遇预算相同的重叠窗口。
	var score: int = 0 # 滑动窗口内真实根分之和。
	var start: int = 0 # 计划窗口的左沿。
	var boss: bool = false # 守关者无条件占据最高危险显示。
	var window: float = float(lead.get("forecast_window", RiftEnemyThreatReport.DEFAULT_WINDOW)) # 与冻结结果同源。
	var reference: int = int(lead.get("forecast_reference", 10)) # 以一阶普通来敌的基准换算读数。
	for index: int in entries.size(): # 同秒保留导演顺序，小组不会跨过自己的实际开场。
		var row: Dictionary = entries[index] # 当前真实入场记录。
		var at: float = float(row.time) # 以实际开战秒作时间线。
		var value: int = int(row.get("forecast_threat", reference)) # 包含真实词条及原生预留子体的分值。
		score += value
		while at - float(entries[start].time) > window:
			score -= int(entries[start].get("forecast_threat", reference))
			start += 1
		peak = maxi(peak, score)
		var is_boss: bool = _boss(row) # 不把 Boss 和普通根合并或按小预算降级。
		if is_boss or (not boss and value > int(lead.get("forecast_threat", reference))):
			lead = row
		boss = boss or is_boss
		var identity: String = str([row.card_type, row.species, row.tier, row.armor_form, row.column, row.point, row.position_known,
			row.station, row.waiting, row.affixes, row.trial_names, row.trial_damage]) # 按实际脚点、状态和规格分开。
		var group: Dictionary = recent.get(identity, {}) # 同规格、同路且时点接近才加入这一叠。
		if group.is_empty() or at - float(group.first) > BATCH_SPAN:
			group = {"lead":row, "first":at, "last":at, "events":{}, "count":0, "weight":0}
			groups.append(group)
			recent[identity] = group
		group.last = at
		group.count += 1
		group.weight += value
		group.events[at] = int(group.events.get(at, 0)) + 1
	return {"groups":groups, "lead":lead, "grade":3 if boss else _grade(peak, reference)}

## [param weight] 冻结压力，[param reference] 一阶普通根基准。多寡和危险形状一起变化。
func _grade(weight: int, reference: int) -> int:
	if weight >= reference * 7:
		return 3
	return 2 if weight >= reference * 3 else 1

## [param row] 冻结类型。Boss 常驻警示色不依赖小怪预算。
func _boss(row: Dictionary) -> bool:
	return int(row.card_type) == ResourceCardReference.CardType.ZombieBoss

## 创建一块局部览卡托盘，先保持收起。
func _make_tray() -> void:
	_tray = PanelContainer.new()
	var frame := RiftBattleSkin.panel(Color("172119f7"), Color("a69167"), 8) # 跟快装相同的深绿底和铜压边。
	frame.set_corner_radius_all(6)
	_tray.add_theme_stylebox_override("panel", frame)
	add_child(_tray)
	var shelf := HBoxContainer.new() # 翻页仍用原生按钮。
	shelf.add_theme_constant_override("separation", 4)
	_tray.add_child(shelf)
	_previous = _pager(shelf, -1)
	_cards = HBoxContainer.new()
	_cards.add_theme_constant_override("separation", 4)
	shelf.add_child(_cards)
	_next = _pager(shelf, 1)
	_tray.resized.connect(_place_tray)
	_tray.hide()

## [param shelf] 托盘内容，[param step] 前后翻页方向。
func _pager(shelf: HBoxContainer, step: int) -> Button:
	var ear := Button.new() # 原来的短轨箭头，无多余标签。
	RiftBattleSkin.navigation_ear(ear, step)
	ear.custom_minimum_size = Vector2(42 if Global.mobile.enabled else 20, Token.CARD_SIZE.y)
	shelf.add_child(ear)
	ear.pressed.connect(_flip.bind(step))
	return ear

## [param lane] 选中的真实攻防行或未定路线；再次按同一标记收起。
func _toggle_lane(lane: int) -> void:
	if _leaving or get_viewport().gui_is_dragging():
		return
	if _open_lane == lane:
		_close()
		return
	_close()
	_open_lane = lane
	_page = 0
	_pins[lane].select(true)
	_fill_page()
	_tray.show()
	RiftUiFeedback.reveal(_tray, 0.16)
	set_process_input(true)
	opened.emit()

## [param step] 沿本行计划顺序移动一页。
func _flip(step: int) -> void:
	if _open_lane == CLOSED:
		return
	_page += step
	_clear_detail()
	_fill_page()

## 仅更新当前页可见的批次物件，单行上下可读，不拉长场边布局。
func _fill_page() -> void:
	for child: Node in _cards.get_children(): # 不保留上一页的静态精灵或焦点。
		_cards.remove_child(child)
		child.queue_free()
	var groups: Array = _lanes[_open_lane] # 真实首发顺序对应屏内从左到右。
	var first: int = _page * PAGE_SIZE # 本页起点。
	var pages: bool = groups.size() > PAGE_SIZE # 只有能翻页时才使用两侧箭头。
	_previous.visible = pages
	_next.visible = pages
	_previous.disabled = first <= 0
	_next.disabled = first + PAGE_SIZE >= groups.size()
	for index: int in range(first, mini(first + PAGE_SIZE, groups.size())): # 不展开屏外头像。
		var group: Dictionary = groups[index] # 同规格、近时间的一叠。
		var row: Dictionary = group.lead # 实际见于这一批的物种和词条。
		var at: String = "待命" if bool(row.waiting) else String.num(float(group.first), 2).trim_suffix(".0") # 已在场的本体用待命状态表示。
		if not is_equal_approx(float(group.first), float(group.last)):
			at += "–" + String.num(float(group.last), 2).trim_suffix(".0")
		var card: Token = Token.new() # 同一材质、更近的头像和起止时间。
		_cards.add_child(card)
		card.setup(row, int(group.count), 3 if _boss(row) else _grade(int(group.weight), int(row.get("forecast_reference", 10))),
			false, at, _art)
		card.pressed.connect(_inspect_group.bind(card, group))
	_tray.reset_size()
	_place_tray.call_deferred()

## [param card] 被点的实物签，[param group] 同路同规格的冻结批次。
func _inspect_group(card: Token, group: Dictionary) -> void:
	var closing: bool = _detail == card and _tip.is_visible_in_tree() # 第二次点击收好长签。
	_clear_detail()
	if closing:
		_place_tray()
		return
	_detail = card
	card.select(true)
	var row: Dictionary = group.lead # 批次只合并相同位置、待命状态和规格的单位。
	var point: Vector2 = row.point # 已在场用本体脚点，后续用冻结入场投影。
	if bool(row.position_known) and point.is_finite():
		_landing = point
		queue_redraw()
	_place_tray()
	var lines: PackedStringArray = [] # 详情对应本批次的真实状态和位置。
	if _boss(row):
		lines.append(str(row.body))
	else:
		if bool(row.waiting):
			lines.append("已在场待命 · 开战时行动")
		else:
			var times: PackedStringArray = [] # 每个实际时刻及对应数量。
			for at: float in group.events: # 延续原固定调度顺序。
				var count: int = int(group.events[at]) # 同时刻真实根数。
				times.append(String.num(at, 3).trim_suffix(".0") + " 秒" + (" ×%d" % count if count > 1 else ""))
			lines.append(" · ".join(times))
		lines.append(str(row.location))
		lines.append(AdventureZombieTierCatalog.display_name(StringName(row.tier)))
		if not str(row.armor_form).is_empty():
			lines.append(str({"bare":"裸头", "cone":"路障", "bucket":"铁桶", "ice":"冰壳"}.get(str(row.armor_form), row.armor_form)))
		for note: String in row.get("forecast_notes", PackedStringArray()): # 多行波及或原生召援不伪装成额外根。
			lines.append(note)
		for affix: Dictionary in row.affixes: # 只展开这批敌人实有的词条。
			lines.append("%s · %s" % [affix.name, affix.description])
		for trial: String in row.trial_names: # 只在玩家主动查这批时显示真实试炼。
			lines.append(trial)
		if int(row.trial_damage) > 0:
			lines.append("试炼爆破附加 %d 伤害" % int(row.trial_damage))
	inspected.emit({"title":str(row.title), "body":"\n".join(lines)}, card.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, card.size))

## 结束本层拥有的长签，使棋盘查看继续正常工作。
func _clear_detail() -> void:
	if not is_instance_valid(_detail):
		return
	_detail.select(false)
	_detail = null
	_landing = Vector2.INF
	queue_redraw()
	inspection_ended.emit()

## 关闭当前托盘和详情，维护原入口的焦点。
func _close() -> void:
	if _open_lane == CLOSED:
		return
	_clear_detail()
	_pins[_open_lane].select(false)
	_open_lane = CLOSED
	_tray.hide()
	set_process_input(false)

## [param event] 非托盘落点交还战场；只有退出键被当前情报层消费。
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or _open_lane == CLOSED:
		return
	if event.is_action_pressed("ui_cancel"):
		_close()
		get_viewport().set_input_as_handled()
		return
	if not ((event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed)
		or (event is InputEventScreenTouch and event.pressed)):
		return
	var at: Vector2 = event.get("position") # 同一实际视口中的操作位置。
	if _area(_tray).has_point(at) or (is_instance_valid(_detail) and _tip.is_visible_in_tree() and _area(_tip).has_point(at)):
		return
	for marker: Token in _pins.values(): # 切到别的路线交给其按钮处理。
		if _area(marker).has_point(at):
			return
	_close()

## [param node] 比较实际热区，包括 CanvasLayer 和开合后的真实尺寸。
func _area(node: Control) -> Rect2:
	return node.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, node.size)

## [param what] 布阵拖拽一开始就让出场沿；已收起时无需刷新。
func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_BEGIN:
		_close()

## 暂停或切换出牌界面时不遗留详读。
func _on_visibility() -> void:
	if not is_visible_in_tree():
		_close()

## 开战时沿对应入口撤走，输入立即交给棋盘，旧升栏仍可同时播放。
func depart() -> void:
	_leaving = true
	_close()
	if _arrival != null and _arrival.is_valid():
		_arrival.kill()
	_arrival = create_tween().set_ignore_time_scale(true).set_trans(Tween.TRANS_SINE)
	_arrival.tween_method(_slide, _drift, 18.0, 0.22)
	for marker: Token in _pins.values(): # 前期揭开被跳过时也不造成突然全亮。
		marker.mouse_filter = Control.MOUSE_FILTER_IGNORE

## [param value] 标记在入场侧保留的滑移量，透视变动时重用同一偏移。
func _slide(value: float) -> void:
	_drift = value
	_layout()

## 将每枚标记贴在场外入口，定位以实际种植行几何为准。
func _layout() -> void:
	if not is_instance_valid(_game):
		return
	_canvas = _game.get_canvas_transform()
	_projection = get_global_transform_with_canvas()
	var to_local: Transform2D = _projection.affine_inverse() # 保持原棋盘方向，抵消父工具栏的竖向退场。
	var visible_extent: Vector2 = Global.mobile.safe_rect().end # 只限制右侧和底部，脚点仍对应棋盘。
	var mark_size: Vector2 = (_projection * Rect2(Vector2.ZERO, Token.PIN_SIZE * (1.16 if Global.mobile.enabled else 1.0))).size # 匹配实际场边标记尺寸。
	var right: float = visible_extent.x - mark_size.x - 13 # 允许摄像机拉远或边缘变窄。
	for lane: int in _pins: # 只投影实际可见的行，用不到的数据没有节点。
		var pin: Token = _pins[lane] # 一路一枚。
		if lane == UNKNOWN_LANE:
			pin.position = to_local * Vector2(maxf(9.0, right) + _drift, 55.0)
			continue
		var cells: Array[PlantCell] = _game.board.row_cells(lane) # 适配真实行数和坡面。
		if cells.is_empty():
			pin.hide()
			continue
		var cell: PlantCell = cells.back() # 与当前行最后一格保持固定视觉关系。
		var bounds: Rect2 = (cell.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, cell.size)) # 实际视口脚点。
		var x: float = clampf(bounds.end.x + 10.0, 9.0, maxf(9.0, right)) # 优先放在草地外的路径上。
		var top: float = 55.0 + mark_size.y + 6.0 if _pins.has(UNKNOWN_LANE) else 93.0 # 无路线标记在天然留空处独立成一枚。
		var y: float = clampf(bounds.get_center().y - mark_size.y * 0.5, top, maxf(top, visible_extent.y - mark_size.y - 10.0)) # 标记中心对准对应路。
		pin.position = to_local * Vector2(x + _drift, y)
	if _landing.is_finite():
		queue_redraw()
	_place_tray()

## 使用与入口一致的安全区，展开方向指向对应攻防行。
func _place_tray() -> void:
	if _open_lane == CLOSED or not is_instance_valid(_tray):
		return
	var pin: Token = _pins[_open_lane] # 本次真实入口坐标。
	var edge: Vector2 = (_projection * Rect2(Vector2.ZERO, _tray.get_combined_minimum_size() * _tray.scale)).size # 当前可见批次的视口几何。
	var at: Rect2 = _area(pin) # 安全区和入口留在同一坐标系。
	var visible_extent: Vector2 = Global.mobile.safe_rect().end # 展开的头像签不能盖到系统导航栏。
	var right: float = maxf(9.0, visible_extent.x - edge.x - 9) # 托盘左上角的最右安全位置。
	var dock := Vector2(clampf(at.position.x - edge.x - 7, 9.0, right),
		clampf(at.get_center().y - edge.y * 0.5, 88.0, maxf(88.0, visible_extent.y - edge.y - 9))) # 托盘的左上角。
	if _landing.is_finite():
		var foot: Vector2 = _canvas * _landing # 选中的真实脚点与托盘使用同一视口坐标。
		var clearance: float = LANDING_RADIUS + 4.0 # 给棋盘标记及一点留白让出空间。
		if Rect2(dock, edge).grow(clearance).has_point(foot):
			var left: float = foot.x - edge.x - clearance # 优先让托盘留在标记左边。
			dock.x = clampf(left if left >= 9.0 else foot.x + clearance, 9.0, right)
	_tray.position = _projection.affine_inverse() * dock


## 描出可见的真实待命脚点或后续入场点，指针可以穿透到棋盘。
func _draw() -> void:
	if not _landing.is_finite() or not is_instance_valid(_game):
		return
	var screen: Vector2 = _game.get_canvas_transform() * _landing # 从实际棋盘投影到视口。
	if not get_viewport_rect().has_point(screen):
		return
	var at: Vector2 = get_global_transform_with_canvas().affine_inverse() * screen # 将同一脚点换算为本层绘制坐标。
	var ink := Color("efd199") # 落点的细铜色与所在行的压力标记对应。
	draw_circle(at, LANDING_RADIUS, Color("162016a0"), true, -1.0, true)
	for side: int in 4: # 四段断开的刻线可以看清下面的格子。
		var angle: float = side * PI * 0.5 # 四个朝向都让出十字间隙。
		draw_arc(at, 12.0, angle + 0.14, angle + 1.40, 8, ink, 1.6, true)
	draw_circle(at, 2.1, ink, true, -1.0, true)
## [param _delta] 平时只跟踪相机及画布变换，不逐帧计算敌情。
func _process(_delta: float) -> void:
	if is_instance_valid(_game) and is_visible_in_tree() and (_game.get_canvas_transform() != _canvas or get_global_transform_with_canvas() != _projection):
		_layout()
