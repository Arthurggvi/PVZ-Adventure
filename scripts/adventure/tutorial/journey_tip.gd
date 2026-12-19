## 只占局部区域的短提示；关闭只保存阅读状态，永不提交玩法操作。
extends PanelContainer
class_name AdventureJourneyTip

## 教学存储沿用档案事务；保存失败仍保留可关闭的提示。
const Progress = preload("res://scripts/adventure/tutorial/tutorial_progress.gd")
## 与现有任务窗一致的字体，不引入新素材。
const FONT = preload("res://assets/fonts/方正少儿_GBK.ttf")
## 创建时绑定的真实档案，切档后不能修改旧进度。
var _state: AdventureState
## 本条提示的稳定登记身份。
var _step: String = ""
## 可选实际控件，跟随其几何位置，不扫描业务状态。
var _target: Control
## 手机选卡时整块托盘都可点，短提示使用右侧的预览空位。
var _tray: Control
## 实战时只跟踪当前的卡栏与菜单，优先使用框外空位。
var _cards: Control
## 菜单左边界兼顾倍速键和安全区。
var _menu: Control
## 窄栏时将关闭按钮移到正文下方，保留实际触摸热区。
var _strip := BoxContainer.new()
## 保存失败时复用正文显示简短原因。
var _label: Label
## 当前提示内容，用来在窗口重绘时原地更新。
var _message: String = ""
## 非空时使用航海图和告示板的解锁样式，原有短提示保持原样。
var _heading: String = ""
## 建筑引导的箭头随真实目标重新定位。
var _pointer: Vector2
## 没有指向目标的提示可指定底边中点（逻辑屏幕像素），负坐标保留默认工具栏避让。
var bottom_anchor := Vector2(-1, -1)

## [param state] 与 [param step] 决定自动提示是否仍有必要；空步骤用于必要的当前操作后果。
static func pending(state: AdventureState, step: String) -> bool:
	return state != null and not state.tutorial_steps.get("adventure_guides_disabled", false) \
		and not state.facilities_unlocked_by_cheat and not state.tutorial_steps.get(step, false)

## 在 [param host] 上创建 [param step] 短提示；[param target] 仅定位，[param action] 必须由用户点击。
static func show_once(host: Node, state: AdventureState, step: String, message: String,
		target: Control = null, action: Callable = Callable(), caption: String = "", heading: String = "") -> Control:
	if not is_instance_valid(host) or not pending(state, step) or message.is_empty():
		return null
	var tip := AdventureJourneyTip.new() # 每个宿主只保留自己的节点，不设全局提示缓存。
	tip._state = state
	tip._step = step
	tip._target = target
	tip._message = message
	tip._heading = heading
	host.add_child(tip)
	tip._build(action, caption)
	return tip

## [param action] 与 [param caption] 是可选导航按钮，解锁提示沿用同一关闭与存档逻辑。
func _build(action: Callable, caption: String) -> void:
	z_index = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = Theme.new()
	if not Global.mobile.enabled:
		theme.default_font = FONT
	theme.default_font_size = Global.mobile.font_size(21, 20, 24)
	var unlock: bool = not _heading.is_empty() # 只为有实际标题的解锁提示切换配色。
	var paper := StyleBoxFlat.new() # 沿用任务纸色，边界清楚但不遮暗整个画面。
	paper.bg_color = Color("193034") if unlock else Color("f3e5bd")
	paper.border_color = Color("bc9d62") if unlock else Color("78603c")
	if unlock:
		paper.shadow_color = Color(0.03, 0.07, 0.10, 0.55)
		paper.shadow_size = 9
		paper.shadow_offset = Vector2(0, 4)
	paper.set_border_width_all(2)
	paper.set_corner_radius_all(10)
	paper.content_margin_left = 14
	paper.content_margin_right = 10
	paper.content_margin_top = 10
	paper.content_margin_bottom = 10
	add_theme_stylebox_override("panel", paper)
	if Global.mobile.enabled and not unlock:
		paper.bg_color = Color("fff0cc")
		paper.border_color = Color("946333")
		paper.shadow_color = Color("25160a66")
		paper.shadow_size = 5
		paper.shadow_offset = Vector2(0, 3)
		paper.set_border_width_all(3)
		paper.set_corner_radius_all(13)
	add_child(_strip)
	var column := VBoxContainer.new() # 动作只占一行，无逐页确认流程。
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_strip.add_child(column)
	if unlock:
		var heading := Label.new() # 完整标题只在新解锁和剧情目标时显示。
		heading.text = _heading
		heading.add_theme_font_size_override("font_size", 26)
		heading.add_theme_color_override("font_color", Color("f6d795"))
		column.add_child(heading)
	_label = Label.new()
	_label.text = _message
	_label.custom_minimum_size.x = 294 if Global.mobile.enabled else 310
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.add_theme_color_override("font_color", Color("efe6cb") if unlock else Color("43331e"))
	if unlock:
		_label.add_theme_font_size_override("font_size", 19)
	column.add_child(_label)
	if action.is_valid() and not caption.is_empty():
		var go := Button.new() # 明确的可选操作，关闭不触发它。
		go.text = caption
		go.custom_minimum_size.y = 53 if Global.mobile.enabled else 40
		if unlock:
			var route := StyleBoxFlat.new() # 与航线与奖单的黄铜边呼应。
			route.bg_color = Color("dfbd79")
			route.set_corner_radius_all(5)
			var hover := route.duplicate() as StyleBoxFlat # 焦点和悬停使用亮纸色。
			hover.bg_color = Color("ffe0a0")
			go.add_theme_stylebox_override("normal", route)
			go.add_theme_stylebox_override("hover", hover)
			go.add_theme_stylebox_override("pressed", route)
			for color_name: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
				go.add_theme_color_override(color_name, Color("263437"))
		go.pressed.connect(action)
		column.add_child(go)
	var close := Button.new() # 移动端保留足够的局部关闭热区。
	close.text = "×"
	close.custom_minimum_size = Vector2(44, 44)
	if Global.mobile.enabled:
		const Art := preload("res://scripts/adventure/ui/inventory_skin.gd") # 图鉴与背包共用的关闭图标。
		close.custom_minimum_size = Vector2(53, 53)
		close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		close.accessibility_name = Global.localization.text("almanac.close", "关闭")
		close.text = ""
		for state: String in ["normal", "hover", "pressed", "focus"]: # 贴图覆盖按钮本体，点击行为沿用 Button。
			var file := state if state != "focus" else "hover" # 键盘聚焦也有可见提示。
			close.add_theme_stylebox_override(state, Art.texture_style("controls/close_" + file + ".png", 0.0))
	close.pressed.connect(_dismiss)
	_strip.add_child(close)
	_fit()
	if unlock:
		scale = Vector2(0.96, 0.89)
		create_tween().tween_property(self, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		modulate.a = 0.0
		create_tween().tween_property(self, "modulate:a", 1.0, 0.16)

## [param message] 只更新当前事实说明；[param target] 可以是重绘后的新控件。
func revise(message: String, target: Control = null) -> void:
	_message = message
	_target = target
	if is_instance_valid(_label):
		_label.text = message

## 只检查身份、开关与几何位置；不逐帧扫描任务、卡牌或关卡。
func _process(_delta: float) -> void:
	if Global.global_game_state.adventure_state != _state or _state.tutorial_steps.get("adventure_guides_disabled", false):
		queue_free()
		return
	_fit()

## [param cards] 是当前实战卡栏，[param menu] 是右端暂停键；原有阅读进度及按钮响应保持不变。
func follow_bar(cards: Control, menu: Control) -> void:
	_cards = cards
	_menu = menu
	_label.custom_minimum_size.x = 0 # 实战窄栏根据布局换行，不保留选卡提示的设计宽度。
	_label.text = _message.replace("\n", "  ")
	_label.add_theme_font_size_override("font_size", Global.mobile.font_size(21, 18, 21))
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_fit()

## 卡栏留白足够时让提示夹在工具与菜单之间。满卡栏时改用头像下方的屋前空间。
func _fit_battle() -> void:
	var safe: Rect2 = Global.mobile.safe_rect(6) # 和暂停键共享同一上沿。
	var begin := _cards.get_global_rect().end.x + 7 # 预留工具按钮边缘。
	var end := _menu.get_global_rect().position.x - 7 # 提示不参与倍速按钮的热区。
	var gap := end - begin # 卡栏随着卡数、票夹和手套状态改变宽度。
	var narrow := gap < 350.0 # 正文在关闭按钮左侧至少能放十二个汉字。
	if _strip.vertical != narrow:
		_strip.vertical = narrow
	if narrow:
		var width := maxf(136.0, 183.0 - safe.position.x) # 保留第一列种植区，窄设备仅缩小屋前的留白。
		size = Vector2(width, 0)
		global_position = Vector2(safe.position.x, minf(safe.end.y - size.y, safe.position.y + 120))
	else:
		size = Vector2(minf(500, gap), 0)
		global_position = Vector2(end - size.x, safe.position.y)

## 将屏幕位置转到当前宿主坐标，兼容已有窗口的等比缩放。
func _fit() -> void:
	if is_instance_valid(_cards) and is_instance_valid(_menu):
		_fit_battle()
		return
	if is_instance_valid(_tray):
		var side: Rect2 = Global.mobile.safe_rect(12) # 给原生窗口和屏幕边缘预留间距。
		# 仅保留换行所需高度，初次装配时的窄列不能撑大整张纸签。
		size = Vector2(clampf(side.end.x - _tray.get_global_rect().end.x - 12, 346, 424), 0)
		global_position = Vector2(side.end.x - size.x, side.end.y - size.y)
		return
	if Global.mobile.enabled:
		size = Vector2(452, 0)
	else:
		size.x = 398
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size # 统一使用逻辑屏幕尺寸。
	var extent: Vector2 = Vector2(size.x, maxf(size.y, get_combined_minimum_size().y)) # 等待容器排版时也给足正文高度。
	var safe := Rect2(Vector2(12, 12), Vector2(maxf(398, viewport_size.x - 24), maxf(extent.y, viewport_size.y - 94))) # 底部为工具栏留白。
	var wanted: Vector2 = Vector2(viewport_size.x - 410, 108) # 默认让开左侧档案与任务目标。
	if Global.mobile.enabled:
		safe = Global.mobile.safe_rect(12)
		wanted = Vector2(safe.end.x - extent.x, safe.position.y + 124)
	var pointer := Vector2.ZERO # 局部坐标中仅给真实且未被遮挡的建筑绘制箭头。
	if is_instance_valid(_target) and _target.is_visible_in_tree():
		var bounds: Rect2 = _target.get_global_rect() # 按真实按钮选择不相交的一侧，顶部控件优先改放下方。
		var left: float = clampf(bounds.position.x, safe.position.x, safe.end.x - extent.x) # 横向只校正提示本身，不移动目标。
		var candidates: Array[Vector2] = [Vector2(left, bounds.position.y - extent.y - 12),
			Vector2(left, bounds.end.y + 12), Vector2(bounds.position.x - extent.x - 12, bounds.position.y),
			Vector2(bounds.end.x + 12, bounds.position.y)] # 上、下、左、右依次取可放置位置。
		if not _heading.is_empty():
			var flank := Vector2(bounds.position.x - extent.x - 25, bounds.position.y - extent.y * 0.86) # 并排放置时保留告示板整块可点击。
			var opposite := Vector2(bounds.end.x + 25, flank.y) # 适配建筑位于窄窗另一侧。
			candidates.push_front(opposite)
			candidates.push_front(flank)
		for point: Vector2 in candidates: # 只接受完全在安全区且不遮住目标的位置。
			var rect := Rect2(point, extent) # 留出至少12像素点击间隙。
			if safe.encloses(rect) and not rect.intersects(bounds):
				wanted = point
				if not _heading.is_empty() and not Rect2(point, extent).has_point(bounds.get_center()):
					pointer = bounds.get_center() - point
				break
	elif bottom_anchor.x >= 0.0 and bottom_anchor.y >= 0.0:
		# 宿主已留出独立提示区，按实际换行高度向上生长，同时保留屏幕边距。
		if not Global.mobile.enabled:
			safe.size.y = maxf(extent.y, viewport_size.y - 24.0)
		wanted = bottom_anchor - Vector2(extent.x * 0.5, extent.y)
	wanted.x = clampf(wanted.x, safe.position.x, safe.end.x - extent.x)
	wanted.y = clampf(wanted.y, safe.position.y, safe.end.y - extent.y)
	global_position = wanted
	if _pointer != pointer:
		_pointer = pointer
		queue_redraw()

## 箭尖从离目标最近的卡边伸出，指向真实命中位置。
func _draw() -> void:
	if _pointer == Vector2.ZERO:
		return
	var margin := 18.0 # 避开圆角。
	var center: Vector2 = size * 0.5 # 判断目标在横边还是竖边。
	var side: Vector2 = _pointer - center # 提示卡中心指向目标建筑。
	var direction: Vector2 # 卡边外法线。
	var start: Vector2 # 箭尾与卡边连接的局部位置。
	if absf(side.x) / maxf(size.x, 1.0) > absf(side.y) / maxf(size.y, 1.0):
		direction = Vector2(signf(side.x), 0)
		start = Vector2(size.x if side.x > 0 else 0.0, clampf(_pointer.y, margin, size.y - margin))
	else:
		direction = Vector2(0, signf(side.y))
		start = Vector2(clampf(_pointer.x, margin, size.x - margin), size.y if side.y > 0 else 0.0)
	var tangent: Vector2 = direction.orthogonal() * 9.0 # 对称箭尾宽度。
	var tip: Vector2 = start + direction * 18.0 # 箭头不伸进原建筑命中区。
	draw_colored_polygon(PackedVector2Array([start - tangent, tip, start + tangent]), Color("bc9d62"))
	draw_colored_polygon(PackedVector2Array([start - tangent * 0.7 - direction, tip - direction * 4, start + tangent * 0.7 - direction]), Color("193034"))

## 点击关闭只记录本条说明已收起；失效档案直接释放表现。
func _dismiss() -> void:
	if Global.global_game_state.adventure_state != _state:
		queue_free()
		return
	if Progress.mark_step(_state, Global.global_game_state, Global.save_service.save_now, _step):
		queue_free()
	else:
		_label.text = Global.localization.revision_text("ui.guide.journey_tip._dismiss", "暂时未能保存，点×重试。")

## [param tray] 右侧是敌人预览区，收窄文字允许两侧都留出呼吸空间。
func beside_tray(tray: Control) -> void:
	_tray = tray
	_label.custom_minimum_size.x = 248
	_fit()
