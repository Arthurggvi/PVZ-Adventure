## 全屏每日试炼。左侧为当日首领海报，右侧保留风险、奖励、打法和原生入场。
extends Control

## 请求挑战当前冻结的首领。
signal challenge_requested
## 请求返回海滨主城。
signal return_requested

## 背包的资源路径、按钮和转职书画法。
const Art = preload("res://scripts/adventure/ui/inventory_skin.gd")
## 与航海界面共用清晰的中文正文字体。
const AtlasStyle = preload("res://scripts/adventure/ui/adventure_atlas_style.gd")
## 权威道具图标。
const ItemArt = preload("res://scripts/adventure/ui/inventory_item_art.gd")
## 构造与背包一致的转职书贴图。
const PromotionVisual = preload("res://scripts/adventure/ui/promotion_book_visual.gd")
## 日常窗口共用的可见格资源清单。
const ResourcePaths = preload("res://scripts/adventure/ui/ui_resource_paths.gd")
## 权威植物短名。
const InventoryData = preload("res://scripts/adventure/ui/inventory_data.gd")
## 新 Boss 尚无专属海报时的图鉴回退。
const BossArt = preload("res://scripts/adventure/ui/boss_portrait_art.gd")
## 满幅海报和每张图的活字及色彩。
const Poster = preload("res://scripts/daily_trial/ui/daily_trial_poster.gd")
## 复用有限并发资源准备，每帧最多完成一个可见格。
const VisualQueue = preload("res://scripts/adventure/ui/prepared_visual_queue.gd")
## 首领机制的动作短句和棋盘。
const Tactics = preload("res://scripts/daily_trial/ui/daily_trial_tactics.gd")
## 复用有触摸和键盘语义的悬停按钮。
const TipButton = preload("res://scripts/daily_trial/ui/daily_trial_tip_button.gd")
## 纸角真实压点与城镇共用一份图形和坐标。
const NoticePin = preload("res://scripts/daily_trial/ui/daily_trial_notice_pin.gd")

## 逻辑排版尺寸，海报独立覆盖整个视口。
const DESIGN := Vector2(1280, 720)
## 右侧的对齐线和宽度，单位为逻辑像素。
const COLUMN := 746.0
## 奖励和打法共用的排版范围。
const SHEET_SIZE := Vector2(484, 295)
## 奖励和战术从这条基线进入，不叠加第二层标题。
const SHEET_TOP := 286.0
## 海滨主城的手写字体，只用于海报题签、首领名与难度大字。
const FONT := "res://assets/fonts/方正少儿_GBK.ttf"
## 钱包的原生金币标记。
const COIN := "res://assets/adventure/ui/player/icons/coin_badge.png"
## 共用的朱砂挑战按钮。
const DANGER := "buttons/action_danger"
## 深景上的主文字色。
const GOLD := Color("fff0d1")
## 次要信息的暖铜色。
const MUTED := Color("d2bc9d")
## 高难主标记和危险图记使用的浅朱砂。
const RED := Color("ff957f")

## 等比缩放的前景排版。
var _page: Control
## 覆盖视口的日常主视觉。
var _poster: Control
## 奖单下方的铜钉，换景时与主城纸角在同一位置。
var _notice_pin: Node2D
## 浅色的阿拉伯数字，中文沿用项目字体。
var _numbers: SystemFont
## 独立的距离场字形，手写大字随窗口缩放时保持轮廓连续。
var _display: FontFile
## 活字海报标题。
var _poster_title: Label
## 今日首领名。
var _boss_name: Label
## 噩梦或将来的正式难度。
var _difficulty: Label
## 大字旁的危险印记。
var _seal: Control
## 展开详细机制的招牌威胁入口。
var _threat: Button
## 图记身份由当前主题指定。
var _threat_symbol: StringName = &"warning"
## 海报专属活字颜色。
var _accent := GOLD
## 背景和可见书皮的有限装配队列。
var _visual_queue: Node
## 这一期四本书共享的普通卡面，只在奖单装配期间保留。
var _book_template: PackedScene
## 当前预备的主视觉 URI，拒绝迟到的旧请求。
var _art_path := ""
## 当日的最大生命值。
var _health_value: Button
## 开战及再次挑战。
var _start: Button
## 顶部的主城导航。
var _back: Button
## 奖励、打法两份相邻的固定入口。
var _reward_tab: Button
## 今日已领奖时使用图记，详细状态按需显示。
var _claimed: Button
## 切换到首领打法的固定入口。
var _guide_tab: Button
## 奖励层。
var _rewards: Control
## 与奖励等尺寸的战术层。
var _guide: Control
## 点击或键盘确认时临时展示的共用提示。
var _detail: Control
## 当前提示对应的实际奖励或情报按钮。
var _detail_owner: Button
## 来自大厅的短状态或错误。
var _notice: Label
## 当前战术示意。
var _diagram: Control
## 点按后展开的正式情报与战术。
var _guide_text: Label
## 长情报沿用原生触摸滚动。
var _guide_scroll: ScrollContainer
## 当前可选战术按钮。
var _cards: Array[Button] = []
## 今日打法表。
var _tips: Array = []
## 选中的战术，-1 意味着尚未选图。
var _selected := -1
## 右侧目标状态。
var _show_guide := false
## 由大厅校验的挑战资格。
var _startable := false
## 正式切场已接管输入。
var _routing := false

## 固定 UI 由切场器预备。大幅海报必须等档案确定今日首领后才请求。
static func initial_resource_paths() -> PackedStringArray:
	var paths := PackedStringArray([FONT, COIN]) # 共用且立即可见的静态资源。
	for state: String in ["normal", "hover", "pressed", "disabled"]: # 只有挑战主按钮使用原生木钮组。
		paths.append(Art.ROOT + DANGER + "_" + state + ".png")
	for tier: int in range(1, 5): # 四档书的共用画面，具体植物圆章按需准备。
		var path := ItemArt.promotion_tier_uri(tier) # 原生书封路径。
		if not path.is_empty():
			paths.append(path)
	for id: String in [DailyTrialRewards.POT_ID, DailyTrialRewards.GROWTH_ID, DailyTrialRewards.FERTILIZER_ID]: # 固定奖励素材。
		var path := ItemArt.icon_uri(id) # 原生背包道具图标。
		if not path.is_empty():
			paths.append(path)
	return paths

## [param staggered] 有来源帧时分帧装配景深与可见排版，最后等待大厅交付快照。
func build(staggered: bool) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = Theme.new()
	theme.default_font = AtlasStyle.body_font()
	_display = (load(FONT) as FontFile).duplicate() as FontFile
	_display.msdf_pixel_range = 16 # 最粗的轮廓为 8 像素，预留足够的距离场边距。
	_display.multichannel_signed_distance_field = true
	_numbers = SystemFont.new()
	_numbers.font_names = PackedStringArray(["Arial", "Roboto", "Noto Sans"])
	_numbers.font_weight = 700
	_numbers.fallbacks = [theme.default_font]
	_poster = Poster.new()
	add_child(_poster)
	_page = Control.new()
	_page.size = DESIGN
	_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_page)
	_build_titles()
	if staggered:
		await get_tree().process_frame
	_build_risk()
	_build_sheet()
	if staggered:
		await get_tree().process_frame
	_build_footer()
	_notice_pin = NoticePin.new()
	_notice_pin.rule_span = (COLUMN + SHEET_SIZE.x) / DESIGN.x * NoticePin.CANVAS.x - NoticePin.ANCHOR.x
	add_child(_notice_pin)
	_visual_queue = VisualQueue.new()
	add_child(_visual_queue)
	if Global.mobile.enabled:
		_prepare_mobile()
		Global.mobile.layout_changed.connect(_fit)
	resized.connect(_fit)
	Global.config_service.optional_rendering_changed.connect(_on_rendering_changed)
	_fit()
	present(null, {}, false, false)

## 共享队列备齐可见海报及正式书面后，统一切场器才揭幕。
func is_content_ready() -> bool:
	var content_ready: bool = is_instance_valid(_visual_queue) and _visual_queue.is_content_ready() # 可见书面已经逐格装完。
	if content_ready:
		_book_template = null
	return content_ready

## [param pressure] 是纸角相对于其支承面的行程。
func set_notice_pressure(pressure: float) -> void:
	if Global.mobile.enabled:
		_notice_pin.visible = pressure > 0.0 or not _show_guide
	_notice_pin.set_pressure(pressure)

## [param distance] 以视口宽度为单位，只推进海报取景。
func set_poster_preview(distance: float) -> void:
	_poster.set_entry_look(distance)

## 告示栏近景使用今日真实海报，不额外准备候选素材。
func notice_picture() -> Dictionary:
	return _poster.notice_picture()

## [param presence] 只调节排版上的文字、线条和操作，底下的首领画面始终保持原样。
func set_notice_foreground(presence: float) -> void:
	_page.modulate.a = presence
	_notice_pin.modulate.a = presence

## 兼容设置变化后按当前页签同步战术示意图。
func _on_rendering_changed(_disabled: bool) -> void:
	_apply_sheet()

## [param spec] 是实际首领。[param offer]、[param claimed]、[param startable] 来自今日冻结事务。
func present(spec: DailyTrialBossDefinition, offer: Dictionary, claimed: bool, startable: bool) -> void:
	_startable = startable
	_dismiss_detail()
	_present_poster(spec)
	_present_risk(spec)
	_start.text = Global.localization.revision_text("ui.daily_trial.daily_trial_board.present", "再次挑战") if claimed else Global.localization.revision_text("ui.daily_trial.daily_trial_board.present", "开始挑战")
	_show_guide = false
	_claimed.visible = claimed
	_draw_rewards(offer)
	_prepare_tactics(spec)
	set_routing(_routing)

## [param message] 为空时隐藏功能状态；道具和战术详情使用各自的说明区。
func show_status(message: String) -> void:
	_notice.text = message
	_notice.visible = not message.is_empty()

## [param locked] 由正式切场接管或恢复，成功时不会额外开窗。
func set_routing(locked: bool) -> void:
	_routing = locked
	_start.disabled = locked or not _startable
	_back.disabled = locked
	_reward_tab.disabled = locked
	_claimed.disabled = locked
	_guide_tab.disabled = locked or _tips.is_empty()
	_threat.disabled = locked
	_health_value.disabled = locked
	if locked:
		_dismiss_detail()
	_update_tabs()
	_apply_sheet()

## 构造贴在画面上的导航、剧目标题和首领名。
func _build_titles() -> void:
	_back = _button(_page, Rect2(49, 26, 135, 43), Global.localization.revision_text("ui.daily_trial.daily_trial_board._build_titles", "‹ 主城"), Global.localization.revision_text("ui.daily_trial.daily_trial_board._build_titles", "返回海滨主城"), Global.mobile.font_size(21, 26, 30))
	_back.pressed.connect(return_requested.emit)
	_rule(_page, Vector2(188, 38), Vector2(1, 20))
	_text(_page, Global.localization.revision_text("ui.daily_trial.daily_trial_board._build_titles", "每日试炼"), Rect2(210, 27, 198, 41), Global.mobile.font_size(21, 25, 29), MUTED)
	_rule(_page, Vector2(59, 107), Vector2(48, 3), RED)
	_poster_title = _text(_page, "", Rect2(57, 112, 500, 52), 37, GOLD)
	_poster_title.add_theme_font_override("font", _display)
	_poster_title.add_theme_color_override("font_outline_color", Color("100c0caa"))
	_poster_title.add_theme_constant_override("outline_size", 3)
	_boss_name = _text(_page, "", Rect2(51, 541, 690, 114), 93, GOLD)
	_boss_name.add_theme_font_override("font", _display)
	_boss_name.add_theme_color_override("font_outline_color", Color("171210bb"))
	_boss_name.add_theme_constant_override("outline_size", 6)

## 将 [param spec] 的标题投在图像前，优先加载整页海报，按需回退到图鉴。
func _present_poster(spec: DailyTrialBossDefinition) -> void:
	var id := spec.trial_id if spec != null else "" # 与独立试炼快照共用的稳定身份。
	var style: Dictionary = Poster.profile_for(id) # 只读排版数据。
	_accent = style.accent
	_poster.reset(style.shadow, style.motion)
	_boss_name.text = DailyTrialDisplayText.field(spec.trial_id, "title", spec.title) if spec != null else ""
	_poster_title.text = style.title
	_poster_title.visible = not _poster_title.text.is_empty()
	_poster_title.add_theme_color_override("font_color", _accent)
	var uri := Poster.path_for(id) # 仅今日首领的壁纸会进入加载队列。
	var portrait := BossArt.path_for(spec.encounter.boss_type) if spec != null and spec.encounter != null else "" # 回退也只取当日。
	if not uri.is_empty() and ResourceLoader.exists(uri, "Texture2D"):
		_art_path = uri
		_visual_queue.enqueue(_poster, PackedStringArray([uri]), _show_picture.bind(uri, true),
			_fallback_picture.bind(uri, portrait))
	else:
		_queue_portrait(portrait)

## 异步海报 [param uri] 失败后，继续准备同一首领的 [param portrait]。
func _fallback_picture(uri: String, portrait: String) -> void:
	if uri == _art_path:
		_queue_portrait(portrait)

## [param uri] 是图鉴静态头像。未登记头像时保留首领名与情报。
func _queue_portrait(uri: String) -> void:
	_art_path = uri
	if not uri.is_empty():
		_visual_queue.enqueue(_poster, PackedStringArray([uri]), _show_picture.bind(uri, false))

## [param uri] 由队列保持到装配完成，[param full_scene] 区分海报与肖像。
func _show_picture(uri: String, full_scene: bool) -> void:
	if uri == _art_path:
		_poster.show_picture(load(uri) as Texture2D, full_scene)

## 难度大字、生命和可展开的危险印记组成首屏风险行。
func _build_risk() -> void:
	_seal = Control.new()
	_seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place_child(_page, _seal, Rect2(COLUMN + 1, 89, 83, 83))
	_seal.draw.connect(func():
		var border := PackedVector2Array([Vector2(41, 1), Vector2(81, 41), Vector2(41, 81), Vector2(1, 41)]) # 压印边框的四顶点。
		_seal.draw_colored_polygon(border, Color("7f332b81"))
		border.append(border[0])
		_seal.draw_polyline(border, RED, 2.2, true)
		Tactics.draw_symbol(_seal, _threat_symbol, Vector2(41, 42), 38, _accent))
	_difficulty = _text(_page, "", Rect2(COLUMN + 102, 77, 205, 106), 83, RED)
	_difficulty.add_theme_font_override("font", _display)
	_health_value = _button(_page, Rect2(COLUMN + 341, 113, 143, 47), "", "", 27)
	_health_value.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_health_value.add_theme_font_override("font", _numbers)
	_indent(_health_value, 35)
	_mark(_health_value, &"heart", Vector2(15, 31 if Global.mobile.enabled else 23), 22, RED)
	_bind_detail(_health_value)
	_threat = _button(_page, Rect2(COLUMN + 1, 89, 83, 83), "", "", 21)
	_threat.pressed.connect(_open_boss_info)
	_rule(_page, Vector2(COLUMN, 216), Vector2(SHEET_SIZE.x, 1))

## 使用 [param spec] 的真实难度、生命与对应的已核对机制。
func _present_risk(spec: DailyTrialBossDefinition) -> void:
	var hp: int = spec.encounter.max_health_override if spec != null and spec.encounter != null else 0 # 当前遭遇的明确血量。
	var style: Dictionary = Poster.profile_for(spec.trial_id if spec != null else "") # 海报的主题威胁说明。
	var label := "" # 无登记首领时由状态提示说明，风险行留空。
	if spec != null:
		match spec.phase_kind:
			StagePhaseDefinition.Kind.NIGHTMARE: label = Global.localization.revision_text("ui.daily_trial.daily_trial_board._present_risk", "噩梦")
			StagePhaseDefinition.Kind.TERMINAL: label = Global.localization.revision_text("ui.daily_trial.daily_trial_board._present_risk", "终末")
			_: label = Global.localization.revision_text("ui.daily_trial.daily_trial_board._present_risk", "高难")
	_difficulty.text = label
	_seal.visible = spec != null
	_health_value.visible = hp > 0
	_health_value.tooltip_text = Global.localization.revision_text("ui.daily_trial.daily_trial_board._present_risk", "首领生命 ") + _number(hp)
	_health_value.accessibility_description = Global.localization.revision_text("ui.daily_trial.daily_trial_board._present_risk", "首领生命")
	_health_value.text = Global.localization.revision_text("ui.daily_trial.daily_trial_board._present_risk", "%s万") % String.num(float(hp) / 10000.0, 1).trim_suffix(".0") if hp >= 10000 else str(hp)
	_threat_symbol = style.get("symbol", &"warning")
	_seal.queue_redraw()
	_threat.tooltip_text = style.get("threat", "") if spec != null else ""
	if _threat.tooltip_text.is_empty() and spec != null:
		_threat.tooltip_text = Global.localization.revision_text("ui.daily_trial.daily_trial_board._present_risk", "查看首领情报")
	_threat.accessibility_name = _threat.tooltip_text
	_threat.accessibility_description = DailyTrialDisplayText.field(spec.trial_id, "description", spec.description) if spec != null else ""
	_threat.visible = spec != null

## 大标题同时是奖单入口。打法在同一轴上，保持可发现但降低视觉权重。
func _build_sheet() -> void:
	_reward_tab = _tab(Global.localization.revision_text("ui.daily_trial.daily_trial_board._build_sheet", "每日首胜奖励"), Rect2(COLUMN, 230, 220, 47), false)
	_guide_tab = _tab(Global.localization.revision_text("ui.daily_trial.daily_trial_board._build_sheet", "查看打法"), Rect2(COLUMN + 343, 232, 141, 45), true)
	_claimed = _button(_page, Rect2(COLUMN + 224, 231, 39, 45), "✓", Global.localization.revision_text("ui.daily_trial.daily_trial_board._build_sheet", "今日首胜奖励已领取"), 22)
	_claimed.add_theme_color_override("font_color", Color("bce7b0"))
	_claimed.accessibility_description = Global.localization.revision_text("ui.daily_trial.daily_trial_board._build_sheet", "今日首胜奖励已领取")
	_bind_detail(_claimed)
	var bounds := Rect2(Vector2(COLUMN, SHEET_TOP), SHEET_SIZE) # 两份内容共用清楚的对齐线。
	_rewards = Control.new()
	_rewards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place_child(_page, _rewards, bounds)
	_guide = Control.new()
	_guide.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place_child(_page, _guide, bounds)

## 创建 [param text] 在 [param bounds] 的页签，[param guide] 代表战术页。
func _tab(text: String, bounds: Rect2, guide: bool) -> Button:
	var tab := _button(_page, bounds, text, "", Global.mobile.font_size(21, 25, 29) if guide else Global.mobile.font_size(28, 28, 32)) # 页标题比入口强调一档。
	tab.alignment = HORIZONTAL_ALIGNMENT_RIGHT if guide else HORIZONTAL_ALIGNMENT_LEFT
	tab.add_theme_color_override("font_color", MUTED)
	tab.toggle_mode = true
	tab.add_theme_stylebox_override("pressed", _underline(Color("e6b17c"), 2))
	tab.add_theme_stylebox_override("hover_pressed", _underline(GOLD, 2))
	tab.pressed.connect(_select_sheet.bind(guide))
	return tab

## 一条独立的挑战主行动，错误提示仅在需要时显示。
func _build_footer() -> void:
	_start = Art.action_button(_page, "开始挑战", DANGER, Vector2(COLUMN, 601), Vector2(SHEET_SIZE.x, 66), challenge_requested.emit)
	_start.add_theme_font_size_override("font_size", Global.mobile.font_size(28, 30, 33))
	_start.add_theme_constant_override("outline_size", 0)
	_start.add_theme_stylebox_override("focus", _focus_style())
	_notice = _text(_page, "", Rect2(COLUMN, 670, SHEET_SIZE.x, 29), Global.mobile.font_size(18, 21, 23), RED)
	_notice.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_notice.hide()

## [param offer] 决定首胜实物。数量按档案精确展示，书名与阶位放入提示。
func _draw_rewards(offer: Dictionary) -> void:
	_clear(_rewards)
	_book_template = null
	if offer.is_empty():
		return
	var coins := _number(int(offer.coins)) # 今日首胜金额。
	_reward(Rect2(0, 4, 239, 58), COIN, coins, Global.localization.revision_text("ui.daily_trial.daily_trial_board._draw_rewards", "金币"))
	var materials := DailyTrialRewards.material_rewards(offer) # 同一冻结清单用于发放和展示。
	for index: int in materials.size(): # 金币之后依序放置花盆、生长剂与肥料。
		var row: Dictionary = materials[index] # 实际奖励道具。
		var slot: int = index + 1 # 金币占第一格。
		var id: String = str(row.id) # 原生库存身份。
		var caption: String = DailyTrialDisplayText.item_name(id, str(ItemRegistry.get_item_definition(id).get("name", id))) # 原生道具名称。
		_reward(Rect2(252 * (slot % 2), 4 + 62 * floori(slot / 2.0), 232, 58), ItemArt.icon_uri(id), "×" + _number(int(row.count)), caption)
	_rule(_rewards, Vector2(239, 10), Vector2(1, 108))
	_rule(_rewards, Vector2(0, 132), Vector2(SHEET_SIZE.x, 1), Color("d5b79139"))
	var plant := InventoryData.plant_name(int(offer.plant)) # 冻结书目都属于同一植物。
	var plant_ref := ResourceCardReference.create(ResourceCardReference.CardType.Plant, int(offer.plant)) # 同一物种的四阶复用普通卡面路径。
	var template: String = AllCards.get_template_path(plant_ref) # 由可见任务按原规则装载。
	var count := mini(4, offer.books.size()) # 冻结书单的实际格数。
	for index: int in count: # 同一条奖册陈列四幅原生书封。
		var id: String = offer.books[index] # 正式背包物品身份。
		var item := ItemRegistry.get_item_definition(id) # 完整品名包含转职阶位。
		var item_name := DailyTrialDisplayText.item_name(id, str(item.get("name", Global.localization.revision_text("ui.daily_trial.daily_trial_board.reward_book", "%d 阶转职书") % (index + 1)))) # 向后兼容少量旧书目。
		_book(Rect2(123 * index, 154, 115, 107), id, "%s · %s ×1" % [plant, item_name], template)

## [param spec] 决定可调阅的战术。奖单首帧只更新入口状态。
func _prepare_tactics(spec: DailyTrialBossDefinition) -> void:
	_clear(_guide)
	_cards.clear()
	_diagram = null
	_tips = Tactics.for_trial(spec.trial_id, spec.description) if spec != null else []
	_selected = -1

## 首次打开打法才创建卡片和棋盘，切回奖励后继续复用。
func _build_tactics() -> void:
	var width := (SHEET_SIZE.x - 8.0 * (_tips.size() - 1)) / _tips.size() # 同一行均分，未知首领同样可用。
	for index: int in _tips.size(): # 鼠标、键控和触屏使用同一条目。
		var row: Array = _tips[index] # 动作、说明、图记、示意棋盘。
		var card := _button(_guide, Rect2((width + 8) * index, 5, width, 56), "", row[1], 17) # 保证点击和图记一致。
		card.accessibility_name = row[0]
		card.toggle_mode = true
		_mark(card, row[2], Vector2(20, 28), 22, RED)
		var heading := _text(card, row[0], Rect2(35, 2, width - 37, 52), Global.mobile.font_size(17, 19, 21), GOLD) # 短标题保留图标空间，长标题允许换行。
		if Global.mobile.enabled:
			var available: float = width - 37 # 预留左侧战术记号。
			var face := heading.get_theme_font("font") # 以标签实际使用的字体估算单行宽度。
			var pixels := heading.get_theme_font_size("font_size") # 长标题优先在 18 至 21 之间收紧。
			var required := face.get_string_size(heading.text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x # 避免只有一个汉字落到第二行。
			if required > available:
				heading.add_theme_font_size_override("font_size", maxi(18, floori(pixels * available / required)))
			heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			heading.max_lines_visible = 2
		card.mouse_entered.connect(_pick_tactic.bind(index, false))
		card.focus_entered.connect(_pick_tactic.bind(index, false))
		card.pressed.connect(_pick_tactic.bind(index, true))
		_cards.append(card)
	var frame := Panel.new() # 实战示意沿用暖纸，不给整页附加弹窗轮廓。
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_theme_stylebox_override("panel", _plate(Color("d5ba8b"), Color("a98259"), 4))
	_place_child(_guide, frame, Rect2(0, 67, SHEET_SIZE.x, 145))
	_diagram = Tactics.new()
	_place_child(frame, _diagram, Rect2(1, 1, SHEET_SIZE.x - 2.0, 143))
	_guide_scroll = preload("res://scripts/ui/content_scroll.gd").new()
	_guide_scroll.style_vertical_bar(Color("9a74594d"), Color("b68963"), Color("edc6a2"), 7)
	_place_child(_guide, _guide_scroll, Rect2(0, 221, SHEET_SIZE.x, 72))
	_guide_text = Label.new()
	_guide_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_guide_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_guide_text.add_theme_font_size_override("font_size", Global.mobile.font_size(19, 22, 24))
	_guide_text.add_theme_color_override("font_color", GOLD)
	_guide_scroll.add_child(_guide_text)
	_guide_scroll.hide()
	if Global.mobile.enabled:
		_guide_scroll.size.x -= 90
		var read := _button(_guide, Rect2(SHEET_SIZE.x - 80, 220, 80, 68), Global.localization.text("mobile.read_all", "全文"), "", 25) # 与示意图分开，永远不会误发开战命令。
		read.add_theme_stylebox_override("normal", _plate(Color("513f38"), Color("ba9968"), 8))
		read.pressed.connect(_read_tactic)
	_pick_tactic(0, Global.mobile.enabled)

## [param index] 选择图示，[param disclose] 为真时在纸边展开说明。
func _pick_tactic(index: int, disclose: bool) -> void:
	var tip: Array = _tips[index] # 必须与按钮绑定的当前打法表一致。
	for card_index: int in _cards.size(): # 示意仅选中一条。
		_cards[card_index].set_pressed_no_signal(card_index == index)
	if _selected != index:
		_diagram.present(tip[3], tip[2])
		_guide_scroll.hide()
		_selected = index
	if disclose or Global.mobile.enabled:
		_show_guide_text(tip[1])

## 点击招牌威胁时展开登记说明，鼠标可直接悬停读取。
func _open_boss_info() -> void:
	if _routing or _tips.is_empty():
		return
	_select_sheet(true)
	_guide_tab.grab_focus()
	_show_guide_text(_threat.accessibility_description)

## 展开 [param value]，并从首行开始阅读。
func _show_guide_text(value: String) -> void:
	_guide_text.text = value
	_guide_scroll.scroll_vertical = 0
	_guide_scroll.show()

## 显示 [param show_guide] 指定的内容，原地更新完整奖单或打法及其输入。
func _select_sheet(show_guide: bool) -> void:
	if _routing or (show_guide and _tips.is_empty()):
		return
	if show_guide and _cards.is_empty():
		_build_tactics()
	_dismiss_detail()
	_show_guide = show_guide
	_update_tabs()
	_apply_sheet()

## 两个常驻页签使用同一选择状态。
func _update_tabs() -> void:
	_reward_tab.set_pressed_no_signal(not _show_guide)
	_guide_tab.set_pressed_no_signal(_show_guide)

## 可见页签独占内容区及其输入。只有可操作的打法播放示意。
func _apply_sheet() -> void:
	_rewards.visible = not _show_guide
	_guide.visible = _show_guide
	if Global.mobile.enabled:
		_notice_pin.visible = not _show_guide
	_set_input(_rewards, not _routing and not _show_guide)
	var guide_ready := not _routing and _show_guide # 切场锁定后暂停战术示意。
	_set_input(_guide, guide_ready)
	if is_instance_valid(_diagram):
		_diagram.set_motion(guide_ready and not Global.config_service.optional_rendering_disabled)

## [param event] 在打法中返回奖励，奖励页则走统一回城导航。
func _unhandled_key_input(event: InputEvent) -> void:
	if _routing or not event.is_action_pressed(&"ui_cancel") or event.is_echo():
		return
	get_viewport().set_input_as_handled()
	if is_instance_valid(_detail):
		_dismiss_detail()
	elif _show_guide:
		_select_sheet(false)
		_reward_tab.grab_focus()
	else:
		return_requested.emit()

## 在 [param bounds] 上放置真实 [param icon]、[param value] 与道具名 [param caption]。
func _reward(bounds: Rect2, icon: String, value: String, caption: String) -> void:
	var tile := _button(_rewards, bounds, "", caption + " " + value, 21) # 实物和数字共用无遮罩的命中范围。
	var icon_bounds := Rect2(8, 5, 48, 48) # 四类资源在两行中保持一致尺寸。
	Art.image(tile, icon, icon_bounds.position, icon_bounds.size)
	_text(tile, caption, Rect2(64, 0, bounds.size.x - 64, 22), Global.mobile.font_size(17, 20, 22), GOLD)
	var number := _text(tile, value, Rect2(64, 22, bounds.size.x - 64, 33), 29, GOLD) # 完整账面数字。
	number.add_theme_font_override("font", _numbers)
	_bind_detail(tile)

## 在 [param bounds] 陈列物品 [param id]，[param hint] 收纳书名和数量。
## [param template] 是同一套书的普通卡面，队列完成时释放。
func _book(bounds: Rect2, id: String, hint: String, template: String) -> void:
	var tile := _button(_rewards, bounds, "", hint, 19) # 不在每本书上重复画说明和角标。
	var art := Control.new() # 书皮在需要时由共享队列装配。
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place_child(tile, art, Rect2(10, 5, 95, 94))
	var cover := Art.image(art, ItemArt.icon_uri(id), Vector2.ZERO, art.size) # 基础封面兜底。
	_bind_detail(tile)
	var paths := PackedStringArray() # 只读取此书的封面和对应植物圆章。
	ResourcePaths.inventory_rows(paths, [{"id": id, "category": "promotion_book"}])
	_visual_queue.enqueue(art, paths, func():
		if _book_template == null and not template.is_empty():
			_book_template = ResourceLoader.get_cached_ref(template) as PackedScene
		if PromotionVisual.draw(art, id, Rect2(Vector2.ZERO, art.size)):
			cover.hide())

## [param button] 的原生悬停继续可用；点按或确认键临时展开同一说明。
func _bind_detail(button: Button) -> void:
	button.pressed.connect(_toggle_detail.bind(button))
	button.focus_exited.connect(func():
		if _detail_owner == button:
			_dismiss_detail())

## 使用 [param button] 的当前提示，在命中区域上方就地展开。
func _toggle_detail(button: Button) -> void:
	var already_open := _detail_owner == button # 同一按钮再按一次可收起。
	_dismiss_detail()
	if already_open or button.tooltip_text.is_empty() or _routing:
		return
	_detail_owner = button
	_detail = TipButton.make_tip(button.tooltip_text, theme.default_font)
	_detail.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	_detail.z_index = 3
	_page.add_child(_detail)
	_detail.reset_size()
	var local: Vector2 = _page.get_global_transform().affine_inverse() * button.get_global_position() # 统一转为设计坐标。
	var center := local.x + button.size.x * 0.5 # 提示和图标中心对齐，靠边时才移动。
	var above := local.y - _detail.size.y - 9.0 # 留出提示与按钮之间的缝。
	_detail.position = Vector2(clampf(center - _detail.size.x * 0.5, 32.0, _page.size.x - _detail.size.x - 32.0), above)

## 清除临时提示；无提示时不产生任何布局节点。
func _dismiss_detail() -> void:
	if is_instance_valid(_detail):
		_detail.hide()
		_detail.queue_free()
	_detail = null
	_detail_owner = null

## [param event] 按到提示所属控件之外时收起，原来的点击仍交给目标按钮。
func _input(event: InputEvent) -> void:
	if not is_instance_valid(_detail_owner) or not event.is_pressed():
		return
	if event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		var local: Vector2 = _detail_owner.get_global_transform_with_canvas().affine_inverse() * event.position # 转为按钮本地命中坐标。
		if not Rect2(Vector2.ZERO, _detail_owner.size).has_point(local):
			_dismiss_detail()

## 构造 [param title] 文本和 [param hint] 提示的按钮，放到 [param parent] 的 [param bounds]。
func _button(parent: Control, bounds: Rect2, title: String, hint: String, pixels: int) -> Button:
	var button: Button = TipButton.new() # 悬停、触摸及键盘都用 Godot 原生事件。
	button.text = title
	button.tooltip_text = hint
	if title.is_empty():
		button.accessibility_name = hint
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", pixels)
	button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("hover", _underline(Color("eaba8288"), 1))
	button.add_theme_stylebox_override("pressed", _underline(GOLD, 2))
	button.add_theme_stylebox_override("focus", _focus_style())
	button.add_theme_stylebox_override("disabled", StyleBoxEmpty.new())
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]: # 可操作状态保持可读。
		button.add_theme_color_override(state, GOLD)
	button.add_theme_color_override("font_disabled_color", Color("aa9782"))
	_place_child(parent, button, bounds)
	return button

## 在 [param button] 的所有状态中给左侧图记预留 [param inset] 像素。
func _indent(button: Button, inset: float) -> void:
	for state: String in ["normal", "hover", "pressed", "disabled"]: # 和左侧图形一起提供稳定对齐。
		button.get_theme_stylebox(state).content_margin_left = inset

## 用 [param ink]、[param width] 绘制文字或实物下的细选中线，底色保持透明。
static func _underline(ink: Color, width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new() # 仅底边着色，打开页面时不会叠成一组胶囊。
	style.draw_center = false
	style.border_color = ink
	style.border_width_bottom = width
	style.content_margin_bottom = 0.0
	return style

## 用 [param fill]、[param border] 和 [param radius] 构成局部墨印。
static func _plate(fill: Color, border: Color, radius: int) -> StyleBoxFlat:
	var plate := StyleBoxFlat.new() # 每个按钮拥有自己的可变样式。
	plate.bg_color = fill
	plate.border_color = border
	plate.set_border_width_all(1)
	plate.set_corner_radius_all(radius)
	plate.content_margin_right = 11
	return plate

## 键盘焦点描线保留按钮自己的按压态。
static func _focus_style() -> StyleBoxFlat:
	var style := _plate(Color.TRANSPARENT, GOLD, 5) # 焦点线在深景和亮木之间可辨。
	style.draw_center = false
	style.set_border_width_all(2)
	style.set_expand_margin_all(2)
	return style

## 在 [param parent] 的 [param at] 印出 [param bounds] 尺寸和 [param color] 颜色的分隔线。
func _rule(parent: Control, at: Vector2, bounds: Vector2, color: Color = Color("d5b79159")) -> void:
	var rule := ColorRect.new() # 纯装饰，允许向下透传输入。
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rule.color = color
	_place_child(parent, rule, Rect2(at, bounds))

## 在 [param parent] 的 [param bounds] 压印 [param value]，使用 [param pixels] 字号和 [param color]。
## [param centered] 为真则在文字盒内居中。
func _text(parent: Control, value: String, bounds: Rect2, pixels: int, color: Color, centered: bool = false) -> Label:
	var label := Art.label(parent, value, bounds.position, bounds.size, pixels, color) # 项目原生中文字体与文字盒。
	label.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	label.clip_text = false # 正文不沿用背包紧凑格的硬裁字形。
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if centered else HORIZONTAL_ALIGNMENT_LEFT
	return label

## 在 [param parent] 的 [param at] 放置 [param symbol]，以 [param span] 像素和 [param color] 表现。
func _mark(parent: Control, symbol: StringName, at: Vector2, span: float, color: Color) -> void:
	var mark := Control.new() # 纯表现，不改变原生命中。
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(mark)
	mark.draw.connect(func(): Tactics.draw_symbol(mark, symbol, at, span, color))

## 将 [param child] 放到 [param parent] 的 [param bounds]。
func _place_child(parent: Control, child: Control, bounds: Rect2) -> void:
	parent.add_child(child)
	child.position = bounds.position
	child.size = bounds.size

## 清理 [param pane] 的旧格子，加载队列会放弃失效目标。
func _clear(pane: Control) -> void:
	for child: Node in pane.get_children(): # 先离树，同帧也不会捕获输入。
		pane.remove_child(child)
		child.queue_free()

## 根据 [param enabled] 切换 [param pane] 及其后代的命中和键盘可达性。
func _set_input(pane: Control, enabled: bool) -> void:
	pane.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED if enabled else Control.MOUSE_BEHAVIOR_DISABLED
	pane.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED if enabled else Control.FOCUS_BEHAVIOR_DISABLED

## 格式化 [param value] 的千位分隔。
static func _number(value: int) -> String:
	var remainder := maxi(0, value) # 权威生命和金币均为非负数。
	var tail := "" # 从低位开始拼接千位组。
	while remainder >= 1000:
		tail = ",%03d" % (remainder % 1000) + tail
		remainder /= 1000
	return str(remainder) + tail

## 等比缩放前景排版，满幅海报始终与视口共边。
func _fit() -> void:
	if Global.mobile.enabled:
		_fit_mobile()
		return
	var scale_factor := minf(size.x / DESIGN.x, size.y / DESIGN.y) # 保持点击区域及字形的比例。
	_page.scale = Vector2.ONE * scale_factor
	_page.position = (size - DESIGN * scale_factor) * 0.5
	_notice_pin.fit_page(size)

## 左侧主视觉随原画铺满屏幕。右侧情报、奖励、动作统一靠右，保留原有动画与控件顺序。
func _prepare_mobile() -> void:
	for part: Control in _page.get_children(): # 两栏由原排版的分界线划分，控件入树时只分配一次锚点。
		if part.position.x >= COLUMN:
			part.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_back.position.y = 13
	_back.size.y = 69
	_health_value.position.y -= 8
	_health_value.size.y = 63
	for tab: Button in [_reward_tab, _guide_tab, _claimed]: # 调整触摸高度后仍与下方奖单留出间距。
		tab.position.y = 220
		tab.size.y = 60
	_claimed.size.x = 60

## 手持视口额外宽度留给海报，图钉仍连接海滨公告栏和挑战按钮上沿。
func _fit_mobile() -> void:
	var safe: Rect2 = Global.mobile.safe_rect(5) # 海报本身无需避让挖孔。
	var factor := minf(safe.size.x / 1232.0, safe.size.y / 700.0) # 原画布上、下边缘留有空白。
	factor = minf(factor, clampf(0.85 * Global.mobile.ui_scale, 0.8, 0.95))
	_page.size.x = maxf(DESIGN.x, safe.size.x / factor)
	_page.scale = Vector2.ONE * factor
	_page.position = safe.get_center() - _page.size * factor * 0.5
	_notice_pin.fit_page(size)
	_notice_pin.rule_span = (_page.position.x + (_start.position.x + _start.size.x) * factor - _notice_pin.position.x) / _notice_pin.scale.x
	_notice_pin.queue_redraw()

## 与当前示意图共用同一段文字，读取失败或离场时不保留旧的首领信息。
func _read_tactic() -> void:
	if not _routing and _show_guide and is_instance_valid(_guide_text):
		Global.mobile.reading.show_text(_guide, _boss_name.text, _guide_text.text)
