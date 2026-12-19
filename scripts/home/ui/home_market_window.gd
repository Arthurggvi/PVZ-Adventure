## 皮卡家居百货。原城镇继续显示，统一模态宿主持有窗口与输入层。
extends Control

## 通知工具栏释放本次唯一的模态请求。
signal closed
## 和原有商店共用文本、货币与控件原语。
const Style := preload("res://scripts/adventure/shop/shop_skin.gd")
## 货牌只负责预览、价格和视觉反馈。
const MarketCard := preload("res://scripts/home/ui/home_market_card.gd")
## 百货首次浏览尊重冒险短提示的关闭设置。
const Tip := preload("res://scripts/adventure/tutorial/journey_tip.gd")
## 已浏览每日货架的记录写入同一正式档案。
const Progress := preload("res://scripts/adventure/tutorial/tutorial_progress.gd")
## 客厅与试铺脚本只在玩家请求时加载。
const TRIAL_PATH := "res://scripts/home/ui/home_finish_trial.gd"
## 正式金币图标，只在打开窗口后持有。
const COIN_ART := "res://assets/adventure/ui/player/icons/coin_badge.png"
## 设计尺寸为逻辑像素，窄屏缩放时六格和购买按钮仍完整显示。
const BOARD := Vector2(648, 576)
## 货架的列数固定，第二行接续第一行。
const COLUMNS := 3
## 各货架从统一标签栏下方开始。
const SHELF_TOP := 130
## 前两栏按经济日补货，墙纸和地板各自常驻。
const CATEGORIES := ["furniture", "special", "wall", "floor"]
## 两组实物家具共用购买确认与每日限购。
const DAILY := ["furniture", "special"]
## 一个经济日的秒数。日期取自统一时钟的 UTC+8 日界。
const DAY_SECONDS := 86_400
## 钱包及家园修改由绑定当前有效档案的仓库处理。
var _repository: HomeRepository
## 只读正式家具图集，所有货牌共用。
var _atlas: Texture2D
## 收藏货牌的补充图集，仅有对应当日商品时持有。
var _collection_art: Texture2D
## 单独的小图集只在切换至特殊家具时载入。
var _workshop_art: Texture2D
## 共用金币图，钱包和每个货位附同样的货币提示。
var _coin: Texture2D
## 按 viewport 布局和等比缩放的锚点。
var _mount: Control
## 能独立滑入的货架面板。
var _board: Panel
## 保留主城的透明背景遮罩。
var _shade: ColorRect
## 四种货架的分类按钮。
var _tabs: Dictionary[String, Button] = {}
## 每日的六个模型货位。
var _furniture_cards: Array[Button] = []
## 固定售卖的四张横向货牌。
var _special_cards: Array[Button] = []
## 两个较宽的饰面样品货位，墙纸和地板共用。
var _finish_cards: Array[Button] = []
## 当前陈列的原生按钮。
var _cards: Array[Button] = []
## 浏览饰面时创建并复用的真实材质样板。
var _palette := HomeFinishPalette.new()
## 当前已展示的货品及金币报价。
var _offers: Array[Dictionary] = []
## 当前陈列及切换目标分类，动效交接完成前可能不同。
var _category := "furniture"
var _incoming_category := "furniture"
## 货架当前已展示的经济日期。
var _day := ""
## 换货补间正在交接的目标日。
var _incoming_day := ""
## 当前货位的零基序号，-1 时未查看任何订单。
var _selected := -1
## 页首钱包的漆面底板。
var _wallet: Panel
## 当前档案的金币数。
var _balance: Label
## 家具的换货倒计时，饰面分类下显示买断范围。
var _restock: Label
## 底栏的商品名称、货架状态或成交标题。
var _order_title: Label
## 底栏的金额、送达位置或简短错误。
var _order_detail: Label
## 提交报价的原生确认按钮。
var _confirm: Button
## 返回货架浏览的取消按钮。
var _cancel: Button
## 饰面订单中的只读试铺入口。
var _try_finish: Button
## 页首关闭按钮和默认键盘焦点。
var _close: Button
## 只对应当前查看货位的交易错误，换位后清空。
var _notice := ""
## 当前所选货位是否刚成交，用于区别订单和送达反馈。
var _delivered := false
## 整板开合共用的补间。
var _entrance: Tween
## 分类或日更货牌交接时的共用补间。
var _rotation: Tween
## 金币与送达提示只在成功时点亮。
var _receipt: Tween
## 试铺保留货架及选中的报价，舞台整个生命周期都属于本窗口。
var _trial: Control
var _trial_motion: Tween
var _trial_returning := false
## 首次公开后只播放一次。
var _entered := false
## 已在公开窗口中提示过今日货品，正常关闭时记录浏览完成。
var _showed_browse_guide := false
## 淡出旧货到新货完全亮起期间拒绝提交。
var _changing := false
## 同步保存期间拒绝重入。
var _busy := false
## 淡出期间继续阻止背景点击穿透。
var _closing := false

## 首屏只需一张家具图集和金币图，不读取 3D 模型或家园场景。
static func get_initial_resource_paths() -> PackedStringArray:
	var paths := PackedStringArray([HomeDecorCatalog.ART_PATH, COIN_ART]) # 原图集供标题与原有商品显示。
	var repo := HomeRepository.current_profile() # 首屏仅准备实际将展示的每日商品。
	if repo != null:
		for offer: Dictionary in repo.market_offers(repo.market_day()):
			if not HomeDecorCatalog.BASE_ASSETS.has(StringName(offer.id)):
				paths.append(HomeDecorCatalog.COLLECTION_ART_PATH)
				break
	return paths

## 在工具栏发布窗口前装配各类货位，隐藏期间不启动入场。
func _ready() -> void:
	name = "HomeMarketWindow"
	set_meta("covers_toolbar", true)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	_repository = HomeRepository.current_profile()
	# 由统一资源批次持有到首屏装配完成，命中缓存时无磁盘读取。
	_atlas = load(HomeDecorCatalog.ART_PATH) as Texture2D
	_coin = load(COIN_ART) as Texture2D
	_build_board()
	Global.mobile.bind_modal(self, _fit)
	resized.connect(_fit)
	visibility_changed.connect(_begin_entrance)
	_fit()
	if _repository != null:
		Global.global_game_state.coin_value_changed.connect(_refresh_balance, CONNECT_DEFERRED)
	Global.user_manager.signal_users_update.connect(_check_profile)
	var clock := Timer.new() # 一秒检查一次换货，平常不重建货架。
	clock.wait_time = 1.0
	clock.ignore_time_scale = true
	clock.timeout.connect(_tick)
	add_child(clock)
	clock.start()
	_tick()
	_begin_entrance()

## 共享排版与本店的漆面、展台及订单条。保持从窗头到货架再到订单的阅读顺序。
func _build_board() -> void:
	_shade = ColorRect.new()
	_shade.mouse_filter = MOUSE_FILTER_IGNORE
	_shade.color = Color(0.055, 0.083, 0.073, 0.57 if Global.mobile.enabled else 0.40)
	_shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(_shade)
	_mount = Control.new()
	_mount.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_mount)
	_board = Style.panel(_mount, Rect2(Vector2.ZERO, BOARD), Color("203b36"), Color("ad8c60"), 22)
	_board.mouse_filter = MOUSE_FILTER_STOP
	var frame := _board.get_theme_stylebox("panel") as StyleBoxFlat # 柔阴影让暖色货架覆盖原城镇。
	frame.shadow_size = 18
	frame.shadow_offset = Vector2(0, 9)
	frame.set_border_width_all(2)
	Style.panel(_board, Rect2(20, 18, 49, 49), Color("87543b"), Color("c69965"), 13)
	_texture(_board, HomeDecorCatalog.thumbnail(_atlas, 0), Rect2(21, 19, 47, 47))
	var heading := Style.label(_board, Global.localization.revision_text("ui.home.home_market_window._build_board", "家居百货"), Rect2(82, 15, 245, 38), 32, Color("fff1d3")) # 城镇店名沿用手绘标题字。
	heading.add_theme_font_override("font", Style.FONT)
	heading.position.y = 23
	_wallet = Style.panel(_board, Rect2(363, 20, 198, 44), Color("172e29"), Color("647362"), 12)
	_texture(_wallet, _coin, Rect2(10, 7, 30, 30))
	_balance = Style.label(_wallet, "", Rect2(46, 0, 141, 44), 22, Style.GOLD)
	_balance.add_theme_font_override("font", Style.NUMBER_FONT)
	_balance.autowrap_mode = TextServer.AUTOWRAP_OFF
	_balance.clip_text = true
	_close = HomeCloseButton.new()
	_close.name = "Close"
	_close.tooltip_text = Global.localization.revision_text("ui.home.home_market_window._build_board", "关闭家居百货")
	for color_key: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color"]: # 图形笔画取真实主题颜色。
		_close.add_theme_color_override(color_key, Style.CREAM)
	_close.add_theme_stylebox_override("normal", Style.box(Color("2a4942"), Color("698276"), 10))
	_close.add_theme_stylebox_override("hover", Style.box(Color("456055"), Color("c6a47a"), 10))
	_close.add_theme_stylebox_override("pressed", Style.box(Color("182e2a"), Style.GOLD, 10))
	_close.add_theme_stylebox_override("focus", Style.box(Color.TRANSPARENT, Style.GOLD, 10))
	_board.add_child(_close)
	_close.position = Vector2(578, 16) if Global.mobile.enabled else Vector2(584, 21)
	_close.size = Vector2(42, 42)
	_close.pressed.connect(request_close)
	_build_tabs()
	_build_shelf()
	_build_order()

## 分类与货架提示留在同一行，切换时钱包和下方订单位置固定。
func _build_tabs() -> void:
	var phone := Global.mobile.enabled # 货架上方留出整排四个拇指点击区与换货时钟。
	var rail := Style.panel(_board, Rect2(20, 72, 427, 52) if phone else Rect2(20, 78, 393, 40), Color("172e29"), Color("5b7361"), 11) # 与订单栏共用深色底座。
	for index: int in CATEGORIES.size(): # 按从左到右的浏览顺序进入焦点环。
		var category: String = CATEGORIES[index] # 货架及饰面目录使用同一分类键。
		var tab := Style.button(rail, HomeDisplayText.category_name(StringName(category)),
				Rect2(4 + index * 105, 3, 102, 46) if phone else Rect2(4 + index * 97, 4, 94, 32), _switch_category.bind(category)) # 留出间距容纳 hover 缩放。
		tab.name = "Category_" + category
		tab.toggle_mode = true
		tab.add_theme_font_size_override("font_size", Global.mobile.font_size(18, 20, 23))
		if phone:
			tab.add_theme_font_override("font", Style.FONT)
		tab.add_theme_color_override("font_pressed_color", Color("2b362a"))
		tab.add_theme_color_override("font_hover_pressed_color", Color("2b362a"))
		tab.add_theme_stylebox_override("pressed", Style.box(Color("dec28c"), Color("e7cb9a"), 8))
		tab.add_theme_stylebox_override("hover_pressed", Style.box(Color("e7cf9e"), Color("f4d9a3"), 8))
		_tabs[category] = tab
	_refresh_tabs()
	_restock = Style.label(_board, "", Rect2(419, 78, 208, 40), 17, Color("c8cdb0"))
	_restock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if phone:
		_restock.add_theme_font_size_override("font_size", Global.mobile.font_size(17, 18, 21))
		_restock.add_theme_font_override("font", Style.NUMBER_FONT)
		_restock.autowrap_mode = TextServer.AUTOWRAP_OFF

## 六格共用柔化到透明的局部暖光，保留模型与纸卡边缘的明暗层次。
func _build_shelf() -> void:
	var paper := GradientTexture2D.new() # 只创建一次小尺寸底色资源。
	paper.width = 96
	paper.height = 72
	paper.fill = GradientTexture2D.FILL_RADIAL
	paper.fill_from = Vector2(0.5, 0.48)
	paper.fill_to = Vector2(0.5, 1.0)
	paper.gradient = Gradient.new()
	paper.gradient.colors = PackedColorArray([Color("99764a42"), Color("99764a00")])
	for index: int in HomeMarket.OFFER_COUNT: # 座位与自然阅读及键盘导航方向一致。
		var origin := Vector2(20 + (index % COLUMNS) * 207, SHELF_TOP + int(index >= COLUMNS) * 171) # 保持每日货架的三列布局。
		_furniture_cards.append(_add_slot(index, origin, paper))
	for index: int in HomeMarket.SPECIAL_IDS.size(): # 四种固定货品保留两列，展品旁标明用途。
		var origin := Vector2(20 + index % 2 * 310, SHELF_TOP + int(index >= 2) * 171) # 两行对齐普通货架。
		_special_cards.append(_add_slot(index, origin, paper, false, true))
	for index: int in 2: # 每个饰面分类使用两个横向样品位。
		var origin := Vector2(20 + index * 310, SHELF_TOP) # 样品底缘和家具第二行对齐。
		_finish_cards.append(_add_slot(index, origin, paper, true))

## 在 [param origin] 创建 [param index] 号货位。[param paper] 是底光，[param sample] 为饰面，[param special] 为特殊家具。
func _add_slot(index: int, origin: Vector2, paper: Texture2D, sample := false, special := false) -> Button:
	var card := MarketCard.new() # 固定座位只更新报价、预览与库存状态。
	card.name = ("SpecialOffer%d" if special else ("FinishOffer%d" if sample else "Offer%d")) % (index + 1)
	_board.add_child(card)
	card.configure(paper, _coin, sample, special)
	card.position = origin
	card.pressed.connect(_select.bind(card, index))
	card.hide()
	return card

## 当前货牌的订单和交易结果共用一处，避免成功或失败后按钮移位。
func _build_order() -> void:
	var tray := Style.panel(_board, Rect2(20, 474, 608, 82), Color("192f2a"), Color("5b7361"), 13) # 稳定底栏作二次确认。
	_order_title = Style.label(tray, "", Rect2(16, 11, 272, 27), 20, Style.CREAM)
	_order_detail = Style.label(tray, "", Rect2(16, 43, 272, 26), 18, Color("c7ceb6"))
	_try_finish = Style.button(tray, Global.localization.revision_text("ui.home.home_market_window._build_order", "试铺"), Rect2(288, 20, 76, 42), _open_trial)
	_try_finish.name = "TryFinish"
	_try_finish.add_theme_font_size_override("font_size", 18)
	_try_finish.hide()
	_cancel = Style.button(tray, Global.localization.revision_text("ui.home.home_market_window._build_order", "取消"), Rect2(377, 20, 76, 42), _cancel_order)
	_cancel.name = "CancelPurchase"
	_cancel.add_theme_font_size_override("font_size", 18)
	_confirm = Style.button(tray, Global.localization.revision_text("ui.home.home_market_window._build_order", "确认购买"), Rect2(466, 20, 128, 42), _purchase, true)
	_confirm.name = "ConfirmPurchase"
	_confirm.add_theme_font_size_override("font_size", 18)
	if Global.mobile.enabled:
		for line: Label in [_order_title, _order_detail]: # 预留一行较长的制作时长或余额不足提示。
			line.add_theme_font_override("font", Style.NUMBER_FONT if line == _order_detail else Style.FONT)
			line.add_theme_font_size_override("font_size", Global.mobile.font_size(18, 19, 22))
			line.autowrap_mode = TextServer.AUTOWRAP_OFF
			line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		for action: Button in [_try_finish, _cancel, _confirm]: # 确认按钮还需容纳特殊家具的实时价格。
			action.add_theme_font_override("font", Style.NUMBER_FONT if action == _confirm else Style.FONT)
			action.add_theme_font_size_override("font_size", Global.mobile.font_size(18, 20, 22))
			action.position.y = 13
			action.size.y = 56
			action.pivot_offset = action.size * .5
	_cancel.hide()
	_confirm.hide()

## [param parent] 的 [param rect] 内显示 [param art]，预览不接管原生按钮输入。
static func _texture(parent: Node, art: Texture2D, rect: Rect2) -> void:
	var image := TextureRect.new() # 直接复用已加载的透明资源。
	image.mouse_filter = MOUSE_FILTER_IGNORE
	image.texture = art
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.position = rect.position
	image.size = rect.size
	parent.add_child(image)

## 面板在宽屏靠右，给皮卡留出空间；较窄画布则等比居中。
func _fit() -> void:
	if Global.mobile.enabled:
		Global.mobile.fit(_mount, BOARD, 10.0, 1.30 * Global.mobile.ui_scale)
		return
	var factor := minf(1.0, minf(size.x / (BOARD.x + 38.0), size.y / (BOARD.y + 38.0))) # 保留触控安全边距。
	var spare := size.x - BOARD.x * factor # 宽画布把余量留给实际主城。
	_mount.scale = Vector2.ONE * factor
	_mount.position = Vector2(spare - 28.0 if spare >= 324.0 else spare * 0.5, (size.y - BOARD.y * factor) * 0.5)

## 只在统一宿主发布后开始侧滑。分类交接另由货牌补间处理。
func _begin_entrance() -> void:
	if not is_visible_in_tree() or _entered:
		return
	_entered = true
	_refresh_order()
	_board.position = Vector2(-28, 6)
	_board.modulate.a = 0.0
	_shade.modulate.a = 0.0
	_entrance = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_entrance.tween_property(_board, "position", Vector2.ZERO, 0.29)
	_entrance.tween_property(_board, "modulate:a", 1.0, 0.23)
	_entrance.tween_property(_shade, "modulate:a", 1.0, 0.22)
	_close.grab_focus.call_deferred()

## [param motion] 以 [param delay] 为起点逐格显示。基础货位无需重排。
func _reveal_cards(motion: Tween, delay: float) -> void:
	for index: int in _offers.size(): # 左到右、上到下沿看货路线快速交接。
		var card := _cards[index] # 按钮本身留在货位，仅表现发生淡入。
		card.modulate.a = 0.0
		motion.tween_property(card, "modulate:a", 1.0, 0.15).set_delay(delay + index * 0.016)

## 真实档案更换或失效时关闭原订单。
func _check_profile() -> void:
	if _repository == null or not _repository.is_current():
		request_close()

## 时钟和库存的低频输入。资金另由钱包信号即时刷新。
func _tick() -> void:
	if _closing:
		return
	if _repository == null or not _repository.is_current():
		_check_profile()
		return
	if _incoming_category not in DAILY:
		return
	var current := _repository.market_day() # 日期已由统一经济时钟确认。
	if not _entered:
		_apply_shelf("furniture", current)
	elif current != (_incoming_day if _changing else _day):
		_change_shelf(_incoming_category, current)
	if _category in DAILY:
		_update_countdown(current)

## 用统一经济日 [param day] 更新家具倒计时。
func _update_countdown(day: String) -> void:
	var now := GameTimeService.hot_unix_seconds() # 显示与上面同帧读取。
	var boundary := int(Time.get_unix_time_from_datetime_string(day + "T00:00:00")) - GameTimeService.DAY_OFFSET_SECONDS + DAY_SECONDS if not day.is_empty() else -1 # UTC 秒。
	var left := maxi(0, boundary - now) # 库存日期因回退保持时仍显示其真实截止日。
	var template: String = HomeDisplayText.caption("special.restock", "重置  %02d:%02d:%02d") if _category == "special" else Global.localization.revision_text("ui.home.home_market_window._update_countdown", "换货  %02d:%02d:%02d") # 固定款只重置购买资格。
	@warning_ignore("integer_division")
	_restock.text = template % [left / 3600, (left / 60) % 60, left % 60] if boundary > 0 else Global.localization.revision_text("ui.home.home_market_window._update_countdown", "换货时间暂不可用")

## [param category] 选择货架。[param day] 仅用于每日家具，无有效日时保留分类入口。
func _apply_shelf(category: String, day: String) -> void:
	for card: Button in _cards: # 卸下原分类的报价和焦点。
		card.hide()
	_category = category
	_day = day
	_selected = -1
	_delivered = false
	_notice = ""
	var furniture := category in DAILY # 常驻饰面由家园饰面库存判断拥有。
	_cards = _special_cards if category == "special" else (_furniture_cards if furniture else _finish_cards)
	_offers = _repository.market_offers(day, category == "special") if furniture else _repository.finish_offers(category)
	if furniture:
		_update_countdown(day)
	else:
		_restock.text = Global.localization.revision_text("ui.home.home_market_window._apply_shelf", "全屋通用")
	var ids := HomeDecorCatalog.ASSETS.keys() # 正式图集的列序与家园抽屉一致。
	for index: int in _cards.size(): # 共用的货位节点只重新绑定新货牌。
		var card := _cards[index] # 只更新节点中的报价和贴图区域。
		card.visible = index < _offers.size()
		card.modulate.a = 1.0
		if card.visible:
			var offer := _offers[index] # 原子交接后才绑定新一批货品。
			var preview: Resource # 每种货品沿用实际的家园图集或纹理。
			if furniture:
				var ordinal := ids.find(StringName(offer.id)) # 所有图集沿用目录实际顺序。
				preview = _furniture_thumbnail(ordinal)
			else:
				preview = _palette.sample(category, offer.id)
			card.bind_offer(offer, _offer_title(offer), preview)
	_refresh_balance(_repository.coin_balance())

## 为目录序号 [param ordinal] 选择当天货位需要的图集。
func _furniture_thumbnail(ordinal: int) -> Texture2D:
	if HomeDecorCatalog.art_path(ordinal) == HomeDecorCatalog.WORKSHOP_ART_PATH:
		if _workshop_art == null:
			_workshop_art = load(HomeDecorCatalog.WORKSHOP_ART_PATH) as Texture2D
		return HomeDecorCatalog.thumbnail(_workshop_art, ordinal)
	if ordinal < HomeDecorCatalog.BASE_ASSETS.size():
		return HomeDecorCatalog.thumbnail(_atlas, ordinal)
	if _collection_art == null:
		_collection_art = load(HomeDecorCatalog.COLLECTION_ART_PATH) as Texture2D
	return HomeDecorCatalog.thumbnail(_collection_art, ordinal)

## 选中 [param category]。连点会从当前画面接续到最后一次选择。
func _switch_category(category: String) -> void:
	if _closing or _busy or category == _incoming_category:
		_refresh_tabs()
		return
	SoundManager.play_other_SFX(&"tap")
	_change_shelf(category, _repository.market_day() if category in DAILY else "")

## 标签立即回应，货架交接期间等待新货牌可见再接单。
func _refresh_tabs() -> void:
	for category: String in _tabs: # 只有最新按下的分类使用选中态。
		_tabs[category].set_pressed_no_signal(category == _incoming_category)

## 淡出原货架，再用 [param category]、[param day] 的货牌补上。
func _change_shelf(category: String, day: String) -> void:
	_changing = true
	_incoming_category = category
	_incoming_day = day
	_refresh_tabs()
	var focus := get_viewport().gui_get_focus_owner() # 键盘焦点不会随撤下的货牌掉回主城。
	if focus in _cards or focus == _confirm or focus == _cancel:
		_tabs[category].grab_focus()
	_selected = -1
	_delivered = false
	_refresh_order()
	if is_instance_valid(_rotation):
		_rotation.kill()
	_rotation = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	for index: int in _offers.size(): # 快速熄掉旧批次，暗场只局限在各自货位。
		_rotation.tween_property(_cards[index], "modulate:a", 0.0, 0.09).set_delay(index * 0.010)
	_rotation.chain().tween_callback(_swap_shelf.bind(category, day))

## 在淡出的格位载入 [param category] 和 [param day]，随后亮起新报价。
func _swap_shelf(category: String, day: String) -> void:
	_apply_shelf(category, day)
	_rotation = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_reveal_cards(_rotation, 0.0)
	_rotation.chain().tween_callback(_end_shelf_change)

## 交接完成，恢复订单和购买入口。
func _end_shelf_change() -> void:
	_changing = false
	_refresh_order()

## [param amount] 是钱包提交后的真实余额，金币变化不影响架上报价。
func _refresh_balance(amount: int) -> void:
	if _closing:
		return
	_balance.text = Style.money(amount) if amount >= 0 else "—"
	_refresh_order()

## [param card] 仍在当前货架的 [param index] 号位时才切换订单。
func _select(card: Button, index: int) -> void:
	if index >= _cards.size() or _cards[index] != card:
		return
	if _closing or _busy or _changing or index >= _offers.size() or not _repository.is_current():
		card.set_pressed_no_signal(_selected == index)
		return
	_selected = index
	_notice = ""
	_delivered = false
	for slot: int in _offers.size(): # 保持整个货架只出现一个连续选中态。
		_cards[slot].set_selected(slot == _selected)
	SoundManager.play_other_SFX(&"tap")
	_refresh_order()

## 取消尚未提交的旧订单，并把焦点归还原货位。
func _cancel_order() -> void:
	if _selected < 0:
		return
	var previous := _selected # 取消期间保留原有键盘位置。
	_selected = -1
	_delivered = false
	_notice = ""
	_cards[previous].set_selected(false)
	_cards[previous].grab_focus()
	_refresh_order()

## 从已有报价与正式余额计算能否确认。售罄或买断后仍可查看货品。
func _refresh_order() -> void:
	var offer: Dictionary = _offers[_selected] if _selected >= 0 else {} # 空订单时显示货架剩余信息。
	var furniture := _category in DAILY # 店内两种交易共用订单栏。
	var category: String = HomeDisplayText.category_name(StringName(_category)) # 提示与编辑器使用相同的分类名称。
	var claimed := _is_claimed(offer) # 已拥有饰面与售完家具都不能重复买。
	var active: bool = not offer.is_empty() and not claimed and not _changing # 交接或成交后没有可确认货品。
	_cancel.visible = active
	_confirm.visible = active
	if active:
		_confirm.text = HomeDisplayText.caption("special.buy", "购买 %s") % Style.money(int(offer.price)) if _category == "special" else Global.localization.revision_text("ui.home.home_market_window._build_order", "确认购买")
	_confirm.disabled = not active or _busy or _closing or _trial != null
	_try_finish.visible = not furniture and not offer.is_empty() and not _changing
	_try_finish.disabled = _trial != null or _closing
	_order_detail.modulate = Color.WHITE
	if not _delivered and is_instance_valid(_receipt) and _receipt.is_running():
		_receipt.kill()
		_order_title.self_modulate = Color.WHITE
		(_wallet.get_theme_stylebox("panel") as StyleBoxFlat).border_color = Color("647362")
	if _changing:
		_order_title.text = Global.localization.revision_text("ui.home.home_market_window._refresh_order", "正在换货") if _category == _incoming_category and furniture else HomeDisplayText.category_name(StringName(_incoming_category))
		_order_detail.text = ""
	elif offer.is_empty():
		var available := _remaining() # 只统计当前分类的可购买商品。
		if _offers.is_empty():
			_order_title.text = Global.localization.revision_text("ui.home.home_market_window._refresh_order", "货架暂不可用")
			_order_detail.text = Global.localization.revision_text("ui.home.home_market_window._refresh_order", "请稍后再试")
		elif _category == "special":
			_order_title.text = HomeDisplayText.caption("special.limit", "每款每天限购 1 件")
			_order_detail.text = ""
		elif furniture:
			_order_title.text = Global.localization.revision_text("ui.home.home_market_window._refresh_order", "今日剩余 %d 件") % available
			_order_detail.text = ""
			if _entered and _repository.is_current() \
					and Tip.pending(Global.global_game_state.adventure_state, Progress.HOME_MARKET_GUIDE):
				_order_detail.text = Global.localization.revision_text("ui.home.home_market_window._refresh_order", "点家具查看价格")
				_showed_browse_guide = true
		else:
			_order_title.text = Global.localization.revision_text("ui.home.home_market_window._refresh_order", "可购买 %d 款%s") % [available, category] if available > 0 else Global.localization.revision_text("ui.home.home_market_window._refresh_order", "已拥有全部%s") % category
			_order_detail.text = ""
	else:
		var title := _offer_title(offer) # 成交前后保留同一商品名称。
		var shortfall := maxi(0, int(offer.price) - _repository.coin_balance()) # 已选商品还差多少金币。
		_order_title.text = title
		if _delivered:
			_order_title.text += Global.localization.revision_text("ui.home.home_market_window._refresh_order", "  已入库") if furniture else Global.localization.revision_text("ui.home.home_market_window._refresh_order", "  已解锁")
		_confirm.disabled = _confirm.disabled or shortfall > 0
		_order_detail.text = Global.localization.revision_text("ui.home.home_market_window._refresh_order", "%s 金币") % Style.money(int(offer.price))
		if _delivered:
			_order_detail.text = ""
		elif not _notice.is_empty():
			_order_detail.text = _notice
			_order_detail.modulate = Color("ffb995")
		elif claimed:
			_order_detail.text = Global.localization.revision_text("ui.home.home_market_window._refresh_order", "今日售罄" if furniture else "已拥有")
		elif shortfall > 0:
			_order_detail.text = Global.localization.revision_text("ui.home.home_market_window._refresh_order", "还差 %s 金币") % Style.money(shortfall)
			_order_detail.modulate = Color("ffc39f")
		elif _category == "special" and offer.id == "lab_bench":
			_order_detail.text = HomeDisplayText.caption("special.bench_duration", "普通 6 小时 · S 级 12 小时")
		elif _category == "special" and offer.id != String(HomePlantingRules.POT_ASSET):
			_order_detail.text = HomeDisplayText.caption("special.duration", "20 份材料 · 6 小时")
	if Global.mobile.enabled:
		var wide_buy := _category == "special" # 标出付款数额的按钮让出原先试铺按钮的空位。
		_confirm.position.x = 428 if wide_buy else 466
		_confirm.size.x = 166 if wide_buy else 128
		_confirm.pivot_offset = _confirm.size * .5
		_cancel.position.x = _confirm.position.x - 89
		var available := 576.0 # 试铺、取消和购买按当前可见性从右向左占位。
		for action: Button in [_try_finish, _cancel, _confirm]: # 当前未售罄的订单可能同时出现三个按钮。
			if action.visible:
				available = minf(available, action.position.x - 24.0)
		_order_title.size.x = available
		_order_detail.size.x = available
	_order_title.position.y = 27 if _order_detail.text.is_empty() else 11
	_route_tab_focus()

## 读取当前货架 [param offer] 的正式商品名。
func _offer_title(offer: Dictionary) -> String:
	if _category in DAILY:
		return HomeDisplayText.asset_name(StringName(offer.id))
	return HomeDisplayText.finish_name(_category, str(offer.id))

## [param offer] 已买断或已经售罄时不能再次提交订单。
static func _is_claimed(offer: Dictionary) -> bool:
	return bool(offer.get("owned", offer.get("sold", false)))

## 原生 Tab 循环保留在实际可见的窗口控件里，隐藏订单键时不跳回主城。
func _route_tab_focus() -> void:
	var stops: Array[Button] = [_close] # 窗口始终至少有关闭入口。
	for category: String in CATEGORIES: # 分类与货牌的顺序跟随面板阅读路线。
		stops.append(_tabs[category])
	var mode := Control.FOCUS_NONE if _changing else Control.FOCUS_ALL # 淡出和淡入中的货牌暂不接受方向键及 Tab。
	for card: Button in _cards: # 货位用与视觉一致的横向顺序。
		card.focus_mode = mode
		if card.visible and not _changing:
			stops.append(card)
	if _try_finish.visible and not _try_finish.disabled:
		stops.append(_try_finish)
	if _cancel.visible:
		stops.append(_cancel)
	if _confirm.visible and not _confirm.disabled:
		stops.append(_confirm)
	for index: int in stops.size(): # 明确连接回首尾，背景控制区不进入循环。
		var button := stops[index] # 相对路径随统一模态重新实例化时重新建立。
		button.focus_next = button.get_path_to(stops[(index + 1) % stops.size()])
		button.focus_previous = button.get_path_to(stops[posmod(index - 1, stops.size())])

## 统计当前货架的可购买数。
func _remaining() -> int:
	var stock := 0 # 每个货位仅有一件。
	for offer: Dictionary in _offers: # 饰面买断后也从可购买数量中划掉。
		stock += 0 if _is_claimed(offer) else 1
	return stock

## 成交前提交所见报价，由同一仓库核验时间或拥有状态，并原子保存支出。
func _purchase() -> void:
	if _closing or _changing or _busy or _selected < 0 or _trial != null:
		return
	var offer := _offers[_selected] # 玩家确认的是这张货牌上的固定价格。
	if _is_claimed(offer):
		return
	_busy = true
	var furniture := _category in DAILY # 家具日更报价才传入日期。
	var error: StringName # 同步保存返回成功才播放回执。
	if furniture:
		error = _repository.buy_furniture(offer.id, offer.day, offer.price)
	else:
		error = _repository.buy_finish(_category, offer.id, offer.price)
	_busy = false
	if error == &"":
		offer["sold" if furniture else "owned"] = true
		_delivered = true
		_notice = ""
		_cards[_selected].mark_claimed()
		_cards[_selected].grab_focus()
		_refresh_balance(_repository.coin_balance())
		_animate_receipt()
		Global.mobile.confirm()
		SoundManager.play_other_SFX(&"coin")
	elif error in [&"changed", &"sold", &"owned"]:
		# 已呈现的报价失效时更新视图。跨午夜使用同一换货演出。
		var day := _repository.market_day() if furniture else "" # 只有每日家具可能跨越日期边界。
		if day == _day:
			_apply_shelf(_category, day)
			_tabs[_category].grab_focus()
		else:
			_change_shelf(_category, day)
	else:
		var errors := {&"coins": Global.localization.revision_text("ui.home.home_market_window._purchase", "金币不足"), &"clock": Global.localization.revision_text("ui.home.home_market_window._purchase", "游戏时间暂不可用"), &"save": Global.localization.revision_text("ui.home.home_market_window._purchase", "保存失败，金币已退回"),
			&"stock": Global.localization.revision_text("ui.home.home_market_window._purchase", "该家具的持有数量已达上限"), &"unavailable": Global.localization.revision_text("ui.home.home_market_window._purchase", "档案暂不可用")} # 确认失败保留同一订单。
		_notice = errors.get(error, Global.localization.revision_text("ui.home.home_market_window._purchase", "购买未完成，请重试"))
		_refresh_balance(_repository.coin_balance())

## 从当前饰面订单打开只读试铺。始终把已保存的室内布置作为比较基准。
func _open_trial() -> void:
	if _closing or _busy or _changing or _trial != null or _selected < 0 or _category in DAILY or not _repository.is_current():
		return
	var trial_script := load(TRIAL_PATH) as Script # 百货首屏和家具分类都不读三维预览依赖。
	if trial_script == null or not trial_script.can_instantiate():
		_on_trial_failed()
		return
	_notice = ""
	_trial = trial_script.new()
	_trial.size = BOARD
	_trial.modulate.a = 0.0
	_set_trial_input(false)
	_trial.prepared.connect(_present_trial)
	_trial.failed.connect(_on_trial_failed)
	_trial.dismissed.connect(_back_from_trial)
	_set_board_input(false)
	_try_finish.text = Global.localization.revision_text("ui.home.home_market_window._open_trial", "准备中")
	_refresh_order()
	SoundManager.play_other_SFX(&"tap")
	_mount.add_child(_trial)
	_trial.start(_repository.view(), _category, _offers[_selected].id)

## 真正绘制客厅后才用试铺盖住货架，两者共用原面板的锚。
func _present_trial() -> void:
	if _closing or _trial_returning or _trial == null:
		return
	if not _repository.is_current():
		request_close()
		return
	_trial.position = _board.position + Vector2(0, 7)
	_trial_motion = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_trial_motion.tween_property(_trial, "modulate:a", 1.0, .23)
	_trial_motion.tween_property(_trial, "position", _board.position, .23)
	_trial_motion.chain().tween_callback(_finish_trial_open)

## 入场结束后才让输入进入试铺货样和房间。
func _finish_trial_open() -> void:
	_board.hide()
	_set_trial_input(true)
	_trial.activate()

## 返回原货架。制作中的舞台直接撤销，已可见的样板从当前画面淡出。
func _back_from_trial() -> void:
	if _trial == null or _trial_returning or _closing:
		return
	_trial_returning = true
	_stop_trial()
	_board.show()
	if _trial.modulate.a <= .001:
		_discard_trial()
		return
	SoundManager.play_other_SFX(&"tap")
	_trial_motion = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_trial_motion.tween_property(_trial, "modulate:a", 0.0, .20)
	_trial_motion.tween_property(_trial, "position", _board.position + Vector2(0, 7), .20)
	_trial_motion.chain().tween_callback(_discard_trial)

## 试铺资源或图形首帧失败则保留同一订单，允许重新请求。
func _on_trial_failed() -> void:
	if _closing or _trial_returning:
		return
	_notice = Global.localization.revision_text("ui.home.home_market_window._on_trial_failed", "试铺暂时无法打开，请重试")
	_discard_trial()

## 关闭或返回之前即刻收回三维输入，保留最后的展示帧作出场。
func _stop_trial() -> void:
	if is_instance_valid(_trial_motion):
		_trial_motion.kill()
	_set_trial_input(false)
	_trial.stop()

## 释放试铺实例，恢复原报价和试铺入口的键盘焦点。
func _discard_trial() -> void:
	if _trial != null:
		_trial.queue_free()
		_trial = null
	_trial_returning = false
	_board.show()
	_set_board_input(true)
	_try_finish.text = Global.localization.revision_text("ui.home.home_market_window._discard_trial", "试铺")
	_refresh_order()
	if _try_finish.visible:
		_try_finish.grab_focus()

## [param enabled] 表示货架是否接管鼠标和键盘焦点。
func _set_board_input(enabled: bool) -> void:
	_board.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED if enabled else Control.MOUSE_BEHAVIOR_DISABLED
	_board.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED if enabled else Control.FOCUS_BEHAVIOR_DISABLED

## [param enabled] 只在试铺淡入结束后开放，切换层时输入不会落到透明按钮上。
func _set_trial_input(enabled: bool) -> void:
	_trial.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED if enabled else Control.MOUSE_BEHAVIOR_DISABLED
	_trial.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED if enabled else Control.FOCUS_BEHAVIOR_DISABLED

## 短促点亮钱包与送达内容，售罄动效由对应货牌各自完成。
func _animate_receipt() -> void:
	if is_instance_valid(_receipt):
		_receipt.kill()
	var frame := _wallet.get_theme_stylebox("panel") as StyleBoxFlat # 钱包边缘短亮后回到原绿漆。
	frame.border_color = Style.GOLD
	_order_title.self_modulate = Color("a9e5bb")
	_receipt = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_receipt.tween_property(frame, "border_color", Color("647362"), 0.42)
	_receipt.tween_property(_order_title, "self_modulate", Color.WHITE, 0.55)

## [param event] 在面板外按下时关闭窗口。面板本身和货牌阻止点击穿透。
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		if _trial != null:
			var point: Vector2 = get_global_transform() * event.position # 交接时透明内容的点击也由本窗吸收。
			if not _trial.get_global_rect().has_point(point) and not _board.get_global_rect().has_point(point):
				_back_from_trial()
		else:
			request_close()
		accept_event()

## [param event] 在两层都暂不接受焦点时不能把 Tab 传给主城。
func _input(event: InputEvent) -> void:
	if _trial != null and _trial.focus_behavior_recursive == Control.FOCUS_BEHAVIOR_DISABLED \
			and (event.is_action_pressed("ui_focus_next") or event.is_action_pressed("ui_focus_prev")):
		get_viewport().set_input_as_handled()

## [param event] 的菜单返回优先撤下当前待确认订单，其余情况关闭。
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		get_viewport().set_input_as_handled()
		if _trial != null:
			_back_from_trial()
		elif _cancel.visible:
			_cancel_order()
		else:
			request_close()

## 渐出时保留模态屏障，直到画面和输入一起还给主城。
func request_close() -> void:
	if _closing or _busy:
		return
	if _showed_browse_guide and _repository.is_current():
		Progress.mark_step(Global.global_game_state.adventure_state, Global.global_game_state,
			Global.save_service.save_now, Progress.HOME_MARKET_GUIDE)
	_closing = true
	for motion: Tween in [_entrance, _rotation, _receipt]: # 中途关闭立即收拢现有演出。
		if is_instance_valid(motion):
			motion.kill()
	_confirm.disabled = true
	_cancel.disabled = true
	_try_finish.disabled = true
	_entrance = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	if _trial != null:
		_stop_trial()
		_entrance.tween_property(_trial, "modulate:a", 0.0, .16)
	_entrance.tween_property(_board, "position", Vector2(-20, 4), 0.16)
	_entrance.tween_property(_board, "modulate:a", 0.0, 0.16)
	_entrance.tween_property(_shade, "modulate:a", 0.0, 0.15)
	_entrance.chain().tween_callback(_finish_close)

## 通过原模态协议归还焦点。若主城已离开，原入口的弱引用会失效。
func _finish_close() -> void:
	var focus_source: WeakRef = get_meta("modal_opener_focus") if has_meta("modal_opener_focus") else null # 宿主记录的皮卡入口。
	var opener: Control = focus_source.get_ref() if focus_source != null else null # 释放模态后再恢复原生焦点。
	closed.emit()
	if is_instance_valid(opener):
		opener.grab_focus.call_deferred()
	queue_free()
