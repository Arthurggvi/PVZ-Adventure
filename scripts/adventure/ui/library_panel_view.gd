## 图书馆纯表现层；只接收展示快照并派发意图，不保存或扣除任何资产。
extends Control

## 技能书只在展示边界解析语言，规则目录仍保持原样。
const PromotionText = preload("res://scripts/localization/promotion_text.gd")

## [param action] 是交互名称，[param data] 仅携带选择 ID、索引或货架版本。
signal action_requested(action: String, data: Variant)
## 共用木框、羊皮纸与按钮素材。
const Art = preload("res://scripts/adventure/ui/inventory_skin.gd")
## 技能书列表在鼠标与触屏上共用滚动区。
const ContentScroll = preload("res://scripts/ui/content_scroll.gd")
## 四阶书本与植物封面组合。
const BookArt = preload("res://scripts/adventure/ui/promotion_book_visual.gd")
## 书架只装配可见书本，其他页和滚动区外条目保持轻量按钮。
const VisualQueue = preload("res://scripts/adventure/ui/prepared_visual_queue.gd")
## 书本依赖由物品与卡牌权威目录解析。
const ResourcePaths = preload("res://scripts/adventure/ui/ui_resource_paths.gd")
## 图书馆内部的目标植物目录及浅色输入样式。
const PlantPicker = preload("res://scripts/adventure/ui/library_plant_picker.gd")
## 当前书架的唯一预览装配队列。
var _visual_queue: VisualQueue

## 首屏书本准备结束后通知模态宿主。
func is_content_ready() -> bool:
	return _visual_queue != null and _visual_queue.is_content_ready()

## 在 [param target] 的 [param bounds] 装配 [param id]，只准备该本书对应植物。
func _queue_book(target: Control, id: String, bounds: Rect2) -> void:
	var paths := PackedStringArray() # 书皮、底图和植物头像来自共享目录。
	ResourcePaths.inventory_rows(paths, [{"id": id, "category": "promotion_book"}])
	_visual_queue.enqueue(target, paths, BookArt.draw.bind(target, id, bounds))
## 本地化植物名投影。
const Names = preload("res://scripts/adventure/ui/inventory_data.gd")
## 技能定义与图书馆规则。
const Rules = preload("res://scripts/adventure/library/library_rules.gd")
## 等比缩放的设计画布尺寸。
const DESIGN := Vector2(1440, 820)
## 沿用任务簿与研究室的中文字体。
const FONT = preload("res://assets/fonts/方正少儿_GBK.ttf")
## 四阶书籍的辅助标记颜色。
const TIER_COLORS: Array[Color] = [Color("507b43"), Color("397b96"), Color("8457a4"), Color("af7227")]
## 顶部当前余额。
var _coins: Label
## 切页按钮，保留焦点和统一选中反馈。
var _tabs: Dictionary = {}
## 页签互斥且不可取消当前选择。
var _tab_group := ButtonGroup.new()
## 动态正文节点，重绘不触及标题与关闭按钮。
var _body: Control
## 当前材料滚动容器，刷新数量时保留滚动位置。
var _scroll: ScrollContainer
## 仅用于判断切页是否需要复位滚动。
var _last_mode := ""
## 重绘后按稳定交互身份恢复材料按钮焦点。
var _focus_targets: Dictionary = {}
## 材料满槽时供键盘焦点自然跳至确认操作。
var _submit: Button
## 仅在选择定向植物时挂载的弹层。
var _plant_picker: PlantPicker

## 构造固定外框；所有内容绘制采用设计坐标。
func _ready() -> void:
	_visual_queue = VisualQueue.new()
	add_child(_visual_queue)
	size = DESIGN
	if not Global.mobile.enabled:
		theme = Theme.new()
		theme.default_font = FONT
	Art.panel(self, "panels/wood_ninepatch.png", Vector2.ZERO, DESIGN, 35)
	Art.panel(self, "panels/outer_frame_ninepatch.png", Vector2.ZERO, DESIGN, 42)
	Art.image(self, "res://assets/adventure/ui/bottom_bar/icons/icon_deck.png", Vector2(42, 29), Vector2(60, 60))
	Art.label(self, Global.localization.revision_text("ui.adventure.ui.library_panel_view._ready", "图书馆"), Vector2(115, 27), Vector2(320, 62), 40, Color("ffe8b0"))
	_coins = Art.label(self, "", Vector2(1020, 34), Vector2(270, 48), 25, Color("ffe8b0"))
	_coins.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var close := Art.button(self, "controls/close", Vector2(1336, 27), Vector2(62, 62), _emit.bind("close", null)) # 顶栏共用关闭入口。
	if Global.mobile.enabled:
		close.position = Vector2(1330, 20)
		close.size = Vector2(76, 76)
		_coins.add_theme_font_size_override("font_size", Global.mobile.font_size(25, 26, 30))
	var modes: Array[String] = ["today", "convert", "synthesize"] # 固定分页顺序与交互 ID。
	var captions: Array[String] = ["今日书籍", "书籍转换", "书籍合成"] # 简短页签避免大段规则占位。
	for index: int in modes.size(): # 每页沿用素材按钮，当前页使用绿金色强调。
		_tabs[modes[index]] = Art.action_button(self, captions[index], "buttons/action_neutral",
			Vector2(46 + index * 236, 108), Vector2(222, 60), _emit.bind("mode", modes[index]))
		if Global.mobile.enabled:
			var tab: Button = _tabs[modes[index]] # 页签避免侵入下方书架。
			tab.position.y = 100
			tab.size.y = 74
			tab.add_theme_font_size_override("font_size", Global.mobile.font_size(25, 27, 34))
		_tabs[modes[index]].toggle_mode = true
		_tabs[modes[index]].button_group = _tab_group
	_body = Control.new()
	_body.position = Vector2(0, 184)
	_body.size = Vector2(1440, 600)
	add_child(_body)

## 返回 [param mode] 对应的固定页签，未知模式返回 null。
func tab_control(mode: String) -> Control:
	return _tabs.get(mode)

## 用 [param model] 的只读快照更新书卡、材料槽与结果；不接收可写玩家状态。
func render(model: Dictionary) -> void:
	dismiss_plant_picker()
	_coins.text = Global.localization.revision_text("ui.adventure.ui.library_panel_view.render", "金币  %s") % money(int(model.coins))
	var previous_focus: Control = get_viewport().gui_get_focus_owner() # 重绘前记录输入身份，避免连续键盘选择中断。
	var focus_key: String = str(previous_focus.get_meta("library_focus", "")) if is_instance_valid(previous_focus) else "" # 不恢复外部或页签焦点。
	_focus_targets.clear()
	_submit = null
	var scroll_position: int = _scroll.scroll_vertical if is_instance_valid(_scroll) and _last_mode == model.mode else 0 # 选择后维持背包位置。
	_scroll = null
	for child: Node in _body.get_children(): # 移出树后延迟销毁，避免同帧旧按钮继续覆盖新内容。
		_body.remove_child(child)
		child.queue_free()
	for mode: String in _tabs: # 使用按下态而非禁用态，选中页文字仍清晰可读。
		var tab: Button = _tabs[mode] # 同一页签始终复用控件。
		tab.modulate = Color("fff2c8") if mode == model.mode else Color("bba98f")
		tab.set_pressed_no_signal(mode == model.mode)
	if model.mode == "today":
		_today(model)
	else:
		_workbench(model)
		_scroll.set_deferred("scroll_vertical", scroll_position)
	_last_mode = model.mode
	if not focus_key.is_empty():
		_restore_focus.call_deferred(focus_key)

## 绘制 [param model] 中的五个独立货位，按钮携带当前货架版本。
func _today(model: Dictionary) -> void:
	Art.label(_body, Global.localization.revision_text("ui.adventure.ui.library_panel_view._today", "每日甄选"), Vector2(54, 5), Vector2(300, 42), 28, Color("ffe8b0"))
	var period: Label = Art.label(_body, Global.localization.revision_text("ui.adventure.ui.library_panel_view._today", "每日 00:00 更新 · 换一批每日限 1 次"), Vector2(54, 48), Vector2(450, 32), 20, Color("d7bc8c")) # 概率放入悬停，不占主要阅读空间。
	period.mouse_filter = Control.MOUSE_FILTER_STOP
	var percentages: Array = Rules.WEIGHTS.map(func(weight: int) -> float: return weight / 10.0) # 将抽取权重从千分位换算为百分比。
	period.tooltip_text = Global.localization.revision_text("ui.adventure.ui.library_panel_view._today", "一阶 %.1f%% · 二阶 %.1f%% · 三阶 %.1f%% · 四阶 %.1f%%") % percentages
	if Global.mobile.enabled:
		period.size.x = 775
		period.add_theme_font_size_override("font_size", Global.mobile.font_size(20, 22, 26))
		period.add_theme_color_override("font_color", Color("ffe5af"))
		var weights := period.tooltip_text # 复用当前书架规则给出的稀有度分布。
		period.tooltip_text = ""
		var odds := Art.action_button(_body, "概率", "buttons/action_neutral", Vector2(921, 6), Vector2(152, 69),
			func() -> void: Global.mobile.reading.show_text(self, "每日甄选", weights)) # 点击可查全部阶级。
		odds.add_theme_font_size_override("font_size", Global.mobile.font_size(25, 25, 31))
	var is_current_day: bool = model.shelf.day == model.today # 只有当天生成的货架可手动换书。
	var refresh_used: bool = is_current_day and model.shelf.refresh_used # 已用状态只对应本机今天。
	var refresh_caption: String = "今日已换一批" if refresh_used else "换一批 · %s" % money(Rules.REFRESH_COST) # 显示当日用量或金币费用。
	var refresh_button: Button = Art.action_button(_body, refresh_caption, "buttons/action_neutral",
		Vector2(1090, 9), Vector2(290, 62), _emit.bind("refresh", int(model.shelf.revision))) # 提交货架版本以拦截过期操作。
	if Global.mobile.enabled:
		refresh_button.position.y = 6
		refresh_button.size.y = 69
		refresh_button.add_theme_font_size_override("font_size", Global.mobile.font_size(25, 25, 27))
	refresh_button.disabled = not is_current_day or refresh_used or int(model.coins) < Rules.REFRESH_COST or model.shelf.offers.is_empty()
	if model.shelf.offers.is_empty():
		_centered(_body, "书架暂未就绪", Vector2(300, 220), Vector2(840, 80), 28)
		Art.action_button(_body, "重新加载", "buttons/action_neutral", Vector2(610, 325), Vector2(220, 60), _emit.bind("retry", null))
		return
	for index: int in model.shelf.offers.size(): # 同书重复货位仍分别呈现已售出状态。
		var offer: Dictionary = model.shelf.offers[index] # 持久化货位快照。
		var book: Dictionary = PromotionText.definition(str(offer.id)) # 技能及阶级始终读取唯一目录。
		var origin := Vector2(52 + index * 268, 100) # 五本书等间距排布。
		var card := Control.new() # 单张书卡承载美术、标题和购买按钮。
		card.position = origin
		card.size = Vector2(248, 434)
		_body.add_child(card)
		Art.panel(card, "panels/parchment_ninepatch.png", Vector2.ZERO, card.size, 24)
		_centered(card, tier_name(int(book.tier)), Vector2(20, 15), Vector2(208, 35), 22, TIER_COLORS[int(book.tier) - 1])
		_queue_book(card, str(offer.id), Rect2(29, 58, 190, 190))
		_centered(card, str(book.title), Vector2(14, 250), Vector2(220, 44), 28)
		_centered(card, Names.plant_name(int(book.plant_type)), Vector2(14, 294), Vector2(220, 34), 21, Color("806442"))
		var price: int = Rules.PRICES[int(book.tier) - 1] # 价格由等阶映射，不信任 UI 或存档中的任意数值。
		var purchase: Button = Art.action_button(card, "已售出" if offer.sold else "%s 金币" % money(price), "buttons/action_confirm",
			Vector2(20, 348), Vector2(208, 60), _emit.bind("buy", {"revision": model.shelf.revision, "slot": index})) # 点击只提交货位身份。
		purchase.disabled = bool(offer.sold) or int(model.coins) < price
		if Global.mobile.enabled:
			purchase.position.y = 342
			purchase.size.y = 71
			purchase.add_theme_font_size_override("font_size", Global.mobile.font_size(25, 25, 27))
			var read := Button.new() # 封面和书名为独立的说明入口，下方保留购买按钮。
			read.flat = true
			read.position = Vector2(15, 15)
			read.size = Vector2(218, 320)
			read.accessibility_name = str(book.title)
			read.pressed.connect(_read_book.bind(card, str(offer.id)))
			card.add_child(read)
		else:
			card.tooltip_text = tooltip(str(offer.id))
		if offer.sold:
			card.modulate = Color(0.8, 0.76, 0.68)

## 绘制 [param model] 的可选书库和材料工作台；结果区显示最近真实获得的书。
func _workbench(model: Dictionary) -> void:
	Art.panel(_body, "panels/parchment_ninepatch.png", Vector2(36, 0), Vector2(800, 590), 28)
	Art.panel(_body, "panels/parchment_ninepatch.png", Vector2(852, 0), Vector2(552, 590), 28)
	Art.label(_body, Global.localization.revision_text("ui.adventure.ui.library_panel_view._workbench", "我的技能书"), Vector2(65, 18), Vector2(250, 42), 28)
	var tiers: int = 4 if model.mode == "convert" else 3 # 合成页不提供四阶筛选。
	for tier: int in range(0, tiers + 1): # 零表示全部，其余按阶筛选库存。
		var filter_button: Button = Art.action_button(_body, "全部" if tier == 0 else "%d阶" % tier, "buttons/action_neutral",
			Vector2(320 + tier * 94, 19), Vector2(88, 43), _emit.bind("tier", tier)) # 使用紧凑短文案。
		filter_button.add_theme_font_size_override("font_size", Global.mobile.font_size(20, 21, 25))
		if Global.mobile.enabled:
			filter_button.position.y = 13
			filter_button.size.y = 60
		filter_button.modulate = Color.WHITE if int(model.tier) == tier else Color("b8a78c")
	_scroll = ContentScroll.new()
	_scroll.position = Vector2(59, 82)
	_scroll.size = Vector2(750, 481)
	_body.add_child(_scroll)
	var grid := GridContainer.new() # 目录滚动支持任意新增物种，无硬编码书目数量。
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	_scroll.add_child(grid)
	var converting: bool = model.mode == "convert" # 转换页单独提供定向选项。
	var target: int = int(model.get("target_plant", 0)) # 目标为零时沿用普通转换。
	var required: int = Rules.required_books(model.mode, target) # 与配方校验共用材料数量。
	for entry: Dictionary in model.available: # 已按实际剩余数量过滤，已选材料仍显示在右侧。
		var tile: Button = _book_tile(grid, str(entry.id), Vector2(172, 176), "select", str(entry.id)) # 只选择一本，可按库存重复选择。
		tile.mouse_filter = Control.MOUSE_FILTER_PASS # 保留点击选书，并将滑动交给书目。
		tile.disabled = model.selected.size() >= required
		Art.count_badge(tile, "×%d" % int(entry.count), Vector2(154, 118))
	if model.available.is_empty():
		_centered(_body, "暂无符合条件的技能书", Vector2(110, 245), Vector2(650, 70), 25, Color("887353"))
	Art.label(_body, Global.localization.revision_text("ui.adventure.ui.library_panel_view._workbench", "投入书籍  %d / %d") % [model.selected.size(), required], Vector2(880, 17), Vector2(330, 45), 27)
	Art.action_button(_body, "清空", "buttons/action_neutral", Vector2(1260, 10 if Global.mobile.enabled else 20), Vector2(112, 60 if Global.mobile.enabled else 44), _emit.bind("clear", null))
	if converting:
		_conversion_controls(target, model.target_plants)
	else:
		Art.label(_body, Global.localization.revision_text("ui.adventure.ui.library_panel_view._workbench", "同物种同阶三本 → 高一阶"), Vector2(882, 66), Vector2(486, 38), 22, Color("806442"))
	var slot_size := Vector2(150, 150) if converting else Vector2(152, 160) # 转换材料为上方设置行让出空间。
	var first_x: float = 1128.0 - ((required - 1) * 166 + slot_size.x) * 0.5 # 两槽和三槽共用同一中心。
	for slot: int in required: # 已选槽可点击移除，未选槽只提示可添加。
		var pos := Vector2(first_x + slot * 166, 147 if converting else 117) # 三槽按等距从左至右排列。
		if slot < model.selected.size():
			var tile: Button = _book_tile(_body, str(model.selected[slot]), slot_size, "remove", slot) # 不在选择时修改真实库存。
			tile.position = pos
		else:
			var extra: bool = target != 0 and slot == 2 # 金边标记定向额外耗材槽。
			Art.panel(_body, "slots/item_slot_selected.png" if extra else "slots/item_slot_normal.png", pos, slot_size, 16)
			_centered(_body, "+", pos + Vector2(0, 40 if extra else (slot_size.y - 65) * 0.5),
				Vector2(slot_size.x, 65), 39 if extra else 42, Color("967449") if extra else Color("a28c65"))
			if extra:
				_centered(_body, "额外耗材", pos + Vector2(0, 94), Vector2(slot_size.x, 28), 17, Color("795429"))
	if converting:
		_conversion_result(model, target)
	else:
		_synthesis_result(model)
	_submit = Art.action_button(_body, "转换书籍" if converting else "合成书籍", "buttons/action_confirm",
		Vector2(953, 482), Vector2(350, 68), _emit.bind("combine", null))
	if Global.mobile.enabled:
		_submit.add_theme_font_size_override("font_size", Global.mobile.font_size(25, 27, 34))
		_submit.size.y = 75
	_submit.disabled = not bool(model.quote.ready)
	_submit.tooltip_text = str(model.quote.get("message", ""))
	_track_focus(_submit, "combine")

## 绘制定向开关和目标入口。[param target] 为当前目标编号，[param plants] 为该阶允许选择的物种。
func _conversion_controls(target: int, plants: Array[int]) -> void:
	var directed: bool = target != 0 # 开启时使用绿纸和勾选标记。
	var toggle: Button = PlantPicker.field_button(_body, "定向转换", Rect2(882, 73, 202, 53), directed, Vector2(44, 0)) # 左侧留出方框。
	toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
	toggle.toggle_mode = true
	toggle.set_pressed_no_signal(directed)
	toggle.toggled.connect(func(enabled: bool): _emit("directed", enabled))
	toggle.tooltip_text = Global.localization.revision_text("ui.adventure.ui.library_panel_view._conversion_controls", "投入三本同阶技能书，指定产出植物")
	_track_focus(toggle, "directed")
	var checkbox := Panel.new() # 手绘纸面上的勾选框不拦截按钮输入。
	checkbox.position = Vector2(14, 15)
	checkbox.size = Vector2(23, 23)
	checkbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	checkbox.add_theme_stylebox_override("panel", PlantPicker.inset(
		Color("627438") if directed else Color("f8ebca"), Color("566336") if directed else Color("a68152"), 5))
	toggle.add_child(checkbox)
	if directed:
		var checkmark := Line2D.new() # 与框分离的浅色勾保持缩放后清晰。
		checkmark.points = PackedVector2Array([Vector2(5, 11), Vector2(10, 16), Vector2(18, 7)])
		checkmark.width = 3.0
		checkmark.default_color = Color("fff5d0")
		checkmark.antialiased = true
		checkbox.add_child(checkmark)
	Art.label(toggle, Global.localization.revision_text("ui.adventure.ui.library_panel_view._conversion_controls", "+1 本"), Vector2(145, 0), Vector2(48, 53), 17, Color("607036") if directed else Color("815a31"))
	var caption: String = "选择目标植物" if directed else "不限植物" # 关闭时显示当前产出范围。
	if target > 0:
		caption = Names.plant_name(target)
	var field: Button = PlantPicker.field_button(_body, caption, Rect2(1096, 73, 278, 53), false,
		Vector2(54 if target > 0 else 15, 0)) # 有目标时在名称前留出头像。
	field.alignment = HORIZONTAL_ALIGNMENT_LEFT
	field.disabled = not directed or plants.is_empty()
	field.accessibility_name = Global.localization.revision_text("ui.adventure.ui.library_panel_view._conversion_controls", "目标植物：%s") % caption
	field.pressed.connect(_open_plant_picker.bind(plants, target))
	_track_focus(field, "target")
	if directed:
		_centered(field, "▾", Vector2(236, 0), Vector2(36, 53), 23, Color("765536"))
	if target > 0:
		PlantPicker.queue_portrait(_visual_queue, field, target, Rect2(11, 8, 35, 37))

## 绘制 [param model] 的转换产出卡；[param target] 决定预览物种，已保存结果显示真实技能书。
func _conversion_result(model: Dictionary, target: int) -> void:
	_centered(_body, "↓", Vector2(1044, 306), Vector2(168, 35), 27, Color("967a4c"))
	var card := Panel.new() # 三种预览状态和已获结果共用稳定的纸面区域。
	card.position = Vector2(882, 346)
	card.size = Vector2(492, 114)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_theme_stylebox_override("panel", PlantPicker.inset(Color("f1e2bcaa"), Color("a7815277"), 14))
	_body.add_child(card)
	var result_id: String = str(model.result) # 只有实际入库的书才显示在结果卡上。
	if not result_id.is_empty():
		var book: Dictionary = PromotionText.definition(result_id) # 物种、书名和等阶都取自实际产出的书。
		_queue_book(card, result_id, Rect2(18, 9, 96, 96))
		Art.label(card, Global.localization.revision_text("ui.adventure.ui.library_panel_view._conversion_result", "已获得"), Vector2(132, 11), Vector2(335, 24), 18, Color("507b43"))
		Art.label(card, str(book.title), Vector2(132, 35), Vector2(335, 35), 26)
		Art.label(card, "%s · %s" % [Names.plant_name(int(book.plant_type)), tier_name(int(book.tier))],
			Vector2(132, 73), Vector2(335, 28), 20, Color("806442"))
		return
	var rank := "同阶" # 投入任意书后才显示具体等阶。
	if not model.selected.is_empty():
		rank = tier_name(int(Rules.Books.definition(str(model.selected[0])).tier))
	var title: String = "随机技能书" if model.selected.is_empty() else "%s随机技能书" % rank # 普通转换预览。
	var detail := "投入两本同阶技能书" # 帮助玩家判断所需耗材。
	if target == Rules.UNSELECTED_TARGET:
		title = "请选择目标植物"
		detail = "随机获得该植物的 1 本同阶技能书"
	elif target > 0:
		title = "%s · %s技能书" % [Names.plant_name(target), rank]
		detail = "投入三本同阶书，随机获得 1 本"
	_centered(card, title, Vector2(12, 16), Vector2(468, 44), 27)
	_centered(card, detail, Vector2(12, 62), Vector2(468, 32), 20, Color("806442"))

## 绘制 [param model] 的合成结果，保留既有的物种和升阶说明。
func _synthesis_result(model: Dictionary) -> void:
	var result_id: String = str(model.result) # 只呈现已提交并保存成功的结果。
	if result_id.is_empty():
		var result_caption := "随机技能书" # 尚未投入时不推测结果物种或等阶。
		if not model.selected.is_empty():
			var first: Dictionary = Rules.Books.definition(str(model.selected[0])) # 首槽决定预期等阶与合成物种。
			result_caption = "%s · %s" % [Names.plant_name(int(first.plant_type)), tier_name(int(first.tier) + 1)]
		_centered(_body, "↓", Vector2(1044, 294), Vector2(168, 42), 30, Color("967a4c"))
		_centered(_body, result_caption, Vector2(903, 344), Vector2(450, 60), 28)
		_centered(_body, "保留物种 · 提升一阶",
			Vector2(903, 405), Vector2(450, 34), 20, Color("806442"))
	else:
		var result_visual := Control.new() # 独立目标在下次重绘时销毁，旧加载回调不会画入新页面。
		result_visual.position = Vector2(899, 313)
		result_visual.size = Vector2(140, 140)
		_body.add_child(result_visual)
		_queue_book(result_visual, result_id, Rect2(Vector2.ZERO, result_visual.size))
		Art.label(_body, Global.localization.revision_text("ui.adventure.ui.library_panel_view._synthesis_result", "已获得"), Vector2(1056, 314), Vector2(300, 32), 20, Color("507b43"))
		Art.label(_body, str(PromotionText.definition(result_id).title), Vector2(1056, 351), Vector2(310, 44), 28)
		Art.label(_body, "%s · %s" % [Names.plant_name(int(Rules.Books.definition(result_id).plant_type)), tier_name(int(Rules.Books.definition(result_id).tier))],
			Vector2(1056, 399), Vector2(310, 32), 20, Color("806442"))

## 打开 [param plants] 的目录，并将 [param current] 标为当前目标。
func _open_plant_picker(plants: Array[int], current: int) -> void:
	if is_instance_valid(_plant_picker):
		return
	_plant_picker = PlantPicker.new()
	_plant_picker.size = DESIGN
	_plant_picker.z_index = 2 # 盖住独立绘制在上一层的库存数量角标。
	_plant_picker.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_ENABLED
	focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	add_child(_plant_picker)
	_plant_picker.finished.connect(_finish_plant_picker)
	_plant_picker.open(plants, current)

## 收起打开的植物目录，返回是否拦截了这次取消操作。
func dismiss_plant_picker() -> bool:
	if not is_instance_valid(_plant_picker):
		return false
	_plant_picker.hide()
	_plant_picker.queue_free()
	_plant_picker = null
	focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	_restore_focus("target")
	return true

## 收起目录并将 [param plant] 提交给窗口，零仅关闭目录。
func _finish_plant_picker(plant: int) -> void:
	dismiss_plant_picker()
	if plant > 0:
		_emit("target_plant", plant)

## 在 [param parent] 创建 [param id] 的书卡；[param dimensions] 为设计尺寸，[param action] 与 [param data] 为点击意图。
func _book_tile(parent: Node, id: String, dimensions: Vector2, action: String, data: Variant) -> Button:
	var tile := Button.new() # 原生按钮提供焦点、禁用与键盘操作。
	tile.custom_minimum_size = dimensions
	tile.size = dimensions
	tile.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state: String in ["normal", "hover", "pressed", "focus", "disabled"]: # 焦点与悬停共用现有高亮素材。
		var style: StyleBoxTexture = Art.texture_style("slots/item_slot_%s.png" % ("hover" if state in ["hover", "focus"] else "normal"), 15) # 保留物品格边缘。
		tile.add_theme_stylebox_override(state, style)
	parent.add_child(tile)
	var book: Dictionary = PromotionText.definition(id) # 标题与说明直接读取技能目录。
	var image_size: float = dimensions.y - (70 if Global.mobile.enabled else 57) # 为技能名、等阶预留底部空间。
	_queue_book(tile, id, Rect2((dimensions.x - image_size) * 0.5, 5, image_size, image_size))
	_centered(tile, str(book.title), Vector2(7, dimensions.y - (66 if Global.mobile.enabled else 51)), Vector2(dimensions.x - 14, 29), Global.mobile.font_size(20, 20, 23))
	_centered(tile, tier_name(int(book.tier)), Vector2(7, dimensions.y - (39 if Global.mobile.enabled else 26)), Vector2(dimensions.x - 14, 22), Global.mobile.font_size(16, 16, 18), TIER_COLORS[int(book.tier) - 1])
	if Global.mobile.enabled:
		Global.mobile.reading.watch(tile, _read_book.bind(tile, id))
	else:
		tile.tooltip_text = tooltip(id)
	tile.pressed.connect(_emit.bind(action, data))
	var focus_key: String = "%s:%s" % [action, str(data)] # 区分候选书 ID 和投入槽索引。
	_track_focus(tile, focus_key)
	return tile

## 记录 [param button] 在当前绘制中的 [param key]，便于更新后恢复键盘焦点。
func _track_focus(button: Button, key: String) -> void:
	button.set_meta("library_focus", key)
	_focus_targets[key] = button

## 用 [param key] 恢复仍存在且可操作的按钮；材料满槽时聚焦确认，其他情况选择首个候选。
func _restore_focus(key: String) -> void:
	var target: Button = _focus_targets.get(key) # 相同书仍有余量时优先连续选择。
	if is_instance_valid(target) and not target.disabled:
		target.grab_focus()
	elif is_instance_valid(_submit) and not _submit.disabled:
		_submit.grab_focus()
	else:
		for candidate: Button in _focus_targets.values(): # 材料用尽或槽位删除后回到有效候选。
			if is_instance_valid(candidate) and not candidate.disabled:
				candidate.grab_focus()
				break

## 从 [param source] 打开 [param id] 的完整说明，不占用书架上的交易按钮。
func _read_book(source: Control, id: String) -> void:
	var book: Dictionary = PromotionText.definition(id) # 标题、效果和适用物种均来自当前语言。
	var heading := "%s · %s" % [Names.plant_name(int(book.plant_type)), tier_name(int(book.tier))] # 与货架上的阶级同步。
	Global.mobile.reading.show_text(source, heading, "%s\n%s" % [book.title, book.summary])

## 绘制居中文字 [param caption] 到 [param parent]；[param pos]、[param dimensions] 为布局，[param font_size]、[param color] 控制样式。
func _centered(parent: Node, caption: String, pos: Vector2, dimensions: Vector2, font_size: int, color: Color = Color("382719")) -> Label:
	if Global.mobile.enabled and dimensions.x >= 200 and font_size <= 28:
		font_size = Global.mobile.font_size(font_size, font_size + 1, mini(font_size + 5, int(dimensions.y * 0.78)))
	var label: Label = Art.label(parent, caption, pos, dimensions, font_size, color) # 标题文字裁剪，完整书名在悬停中可读。
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if Global.mobile.enabled:
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if dimensions.x < 180 and caption.length() >= 6:
			label.position.x += 9
			dimensions.x -= 18
		label.size = dimensions # 等字体和裁剪生效后恢复预定宽度，超长书名通过点封面查看。
	return label

## 发送 [param action] 和 [param data]，所有输入由宿主重新校验。
func _emit(action: String, data: Variant) -> void:
	action_requested.emit(action, data)

## [param tier] 为一至四阶，返回短标签。
static func tier_name(tier: int) -> String:
	var index: int = clampi(tier - 1, 0, 3)
	return Global.localization.text("promotion.book_tier.%d" % (index + 1), ["一阶", "二阶", "三阶", "四阶"][index])

## 返回 [param id] 的植物、技能、等阶及简短效果，详情只在悬停展示。
static func tooltip(id: String) -> String:
	var book: Dictionary = PromotionText.definition(id) # 未知书目不生成误导提示。
	if book.is_empty():
		return ""
	return "%s · %s\n%s\n%s" % [Names.plant_name(int(book.plant_type)), tier_name(int(book.tier)), book.title, book.summary]

## 将非负金币 [param amount] 格式化为易读的千位分隔数字。
static func money(amount: int) -> String:
	var digits: String = str(amount) # 原始数字不采用浮点缩写，避免十万与一万混淆。
	var result := "" # 从右往左插入分隔符。
	for index: int in digits.length(): # 按距右边界的位数分组。
		if index > 0 and (digits.length() - index) % 3 == 0:
			result += ","
		result += digits[index]
	return result
