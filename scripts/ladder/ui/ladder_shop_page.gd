## 塔底晶石商店。独立页面持有货架与展示台，兑换事务归天梯仓库。
extends Control

## 灯塔、商店背景扩展到屏幕边缘，内容面板采用同一套安全区。
func _enter_tree() -> void:
	Global.mobile.use_wide(self)

## 航海图、天梯和商店共用的颜色、数字、原生控件。
const Chrome = preload("res://scripts/ladder/ui/ladder_panel_skin.gd")
## 商店余额使用与天梯入口相同的青铜积分牌。
const PointsPlate = preload("res://scripts/ladder/ui/ladder_points_plate.gd")
## 展台将光场与商品状态封装在自己的生命周期中。
const Exhibit = preload("res://scripts/ladder/ui/ladder_shop_exhibit.gd")
## 航海图衬线标题及金色主按钮。
const AtlasStyle = preload("res://scripts/adventure/ui/adventure_atlas_style.gd")
## 商店和背包使用同一套专属晶石与花盆贴图。
const ItemArt = preload("res://scripts/adventure/ui/inventory_item_art.gd")
## 金币包沿用玩家界面的正式金币徽章。
const COIN_ART := "res://assets/adventure/ui/player/icons/coin_badge.png"

## 当前档案的天梯仓库。
var _repo: LadderRepository
## 设计坐标画布，和天梯页等比适配。
var _canvas: Control
## 返回天梯时还原的当前楼层，零表示默认定位。
var _floor_number := 0
## 返回天梯时是否重新展开图例。
var _show_help := false
## 统一切场受理后暂缓普通交互。
var _routing := false
## 当前禁止额外渲染效果。
var _reduced := false

## 目录的各页签和对应滚动货架。
var _tabs: Dictionary[int, Button] = {}
## 货架按页签索引，在本页生命周期内只构建一次。
var _shelves: Dictionary[int, ScrollContainer] = {}
## 只读商品条目索引和对应的真实可点击瓦片。
var _offers: Dictionary[StringName, Dictionary] = {}
## 每个商品的选择热区，用于焦点和当前选中态。
var _tiles: Dictionary[StringName, Button] = {}
## 本页面内已准备的实际货品美术。
var _textures: Dictionary[StringName, Texture2D] = {}
## 切换页签后记住玩家最后查看的商品。
var _last_selection: Dictionary[int, StringName] = {}
## 档案实际已持有的可培养角色。
var _owned_roles: Array[StringName] = []
## 入场所用角色，存在可兑晶石时作为首选。
var _equipped: StringName
## 初始展示角色晶石。
var _section := LadderShopCatalog.Section.CRYSTALS
## 当前选中的正式条目。
var _selected: StringName
## 当前真实报价；空字典表示暂不可购买。
var _terms: Dictionary = {}
## 本次要兑换的包数。
var _quantity := 1
## 仅在操作后显示的简短反馈。
var _feedback := ""
## 上次操作是否成功，决定反馈用色。
var _success := false

## 限定在各区域自身生命周期内的短过渡。
var _shelf_motion: Tween

## 界面标题与展品通用的衬线字形。
var _heading: Font
## 顶栏与报价通用的正体数字。
var _digits: Font
## 成功离开商店或失败重试的同一按钮。
var _back: Button
## 顶栏积分牌与精确悬停读数。
var _balance: PointsPlate
## 台面光路与当前货品的固定展位。
var _exhibit: Exhibit
## 当前展品的正式名称。
var _display_name: Label
## 当前档案真实持有量。
var _owned: Label
## 数量减少、增加与包数读数。
var _less: Button
## 数量增加，随当前报价动态禁用。
var _more: Button
## 玩家准备购买的包数。
var _count: Label
## 本次总价，使用与顶栏相同的积分图标。
var _price: Label
## 真正发起兑换的金色主按钮。
var _buy: Button
## 只在需要时解释受限状态或确认成功。
var _notice: Label

## 塔底石厅画面与水面材质。
@onready var _hall: TextureRect = $ExchangeHall
## 兼容选项切换时复用同一材质实例。
@onready var _atmosphere: Material = _hall.material
## 所有往返均走正式场景加载与海雾。
@onready var _transition: Node = $SceneTransition

## 只为商店首屏准备官方贴图，资源由统一切场器加载。
static func get_initial_resource_paths() -> PackedStringArray:
	var paths := PackedStringArray() # 同一贴图可能被多个备用条目共用。
	var offers := LadderShopCatalog.products(LadderShopCatalog.Section.CRYSTALS) # 默认货架。
	offers.append_array(LadderShopCatalog.products(LadderShopCatalog.Section.SUPPLIES))
	for offer: Dictionary in offers: # 两个货架使用同一批次，后续切页不等资源。
		var uri := _art_path(offer) # 小图与台上展品共享同一贴图。
		if not uri.is_empty() and not paths.has(uri):
			paths.append(uri)
	return paths

## [param floor_number] 和 [param show_help] 由成功的切场在本页揭幕前提供。
func set_return_context(floor_number: int, show_help: bool) -> void:
	_floor_number = floor_number
	_show_help = show_help

## 搭建正式货架，展示实际余额并保留统一过场。
func _ready() -> void:
	if Global.mobile.enabled:
		preload("res://scripts/ui/mobile/scenic_background.gd").attach(_hall, Rect2(0.464, 0.24, 0.39, 0.51), true)
		Global.mobile.layout_changed.connect(_fit_canvas)
	_repo = LadderEntry.repository()
	theme = AtlasStyle.make_theme()
	_heading = AtlasStyle.title_font(theme.default_font)
	_digits = Chrome.display_font(ThemeDB.fallback_font, 0.60)
	var state: AdventureState = Global.global_game_state.adventure_state # 只读取实际角色归属。
	if state != null and state.equipment != null and _repo != null:
		_owned_roles = PlayerEquipmentService.new(state.equipment).valid_owned_definition_ids(CharacterSkillRoster.CHARACTERS)
		_equipped = CharacterSkillLoadout.equipped_character(state.equipment)
	_reduced = Global.config_service.optional_rendering_disabled
	_build()
	_apply_display_settings(_reduced)
	Global.config_service.optional_rendering_changed.connect(_apply_display_settings)
	_transition.transition_failed.connect(_return_failed)
	_transition.revealed.connect(_on_revealed)
	resized.connect(_fit_canvas)
	_fit_canvas()
	_show_section(LadderShopCatalog.Section.CRYSTALS, false)

## 布置同一画布中的台面、货架与购买热区。
func _build() -> void:
	_canvas = Control.new()
	_canvas.name = "ShopCanvas"
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Chrome.place(self, _canvas, Rect2(Vector2.ZERO, Chrome.DESIGN))
	_build_header()
	_build_display()
	_build_shelf()

## 左上返回与标题，右上只显示可花费的积分。
func _build_header() -> void:
	_back = Chrome.icon_button(_canvas, Rect2(32, 30, 47, 46), &"back", Global.localization.revision_text("ui.ladder.ladder_shop_page._build_header", "返回天梯"))
	_back.name = "BackToLadder"
	_back.pressed.connect(_leave)
	var title := Chrome.label(_canvas, Rect2(94, 20, 332, 62), Global.localization.revision_text("ui.ladder.ladder_shop_page._build_header", "晶石商店"), 44, Chrome.CREAM, _heading) # 与天梯共用衬线字和安全区。
	title.add_theme_color_override(&"font_shadow_color", Color(Chrome.INK, 0.85))
	title.add_theme_constant_override(&"shadow_offset_y", 2)
	_balance = PointsPlate.new()
	_balance.name = "LadderPoints"
	Chrome.place(_canvas, _balance, Rect2(849, 25, 180, 54))
	_balance.build(_digits)
	if Global.mobile.enabled:
		_balance.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		_back.size = Vector2(54, 54)
		_back.position.y = 25

## 将真实货品投影到原画的石台上，只有选中时展示大图和持有量。
func _build_display() -> void:
	_exhibit = Exhibit.new()
	_exhibit.name = "ShopExhibit"
	Chrome.place(_canvas, _exhibit, Exhibit.BOUNDS)
	var plaque := Panel.new() # 暖金细边与石台边缘颜色一致。
	plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plaque.add_theme_stylebox_override(&"panel", Chrome.flat(Color(Chrome.INK, 0.92), Color("9b8970"), 8))
	Chrome.place(_canvas, plaque, Rect2(77, 448, 347, 82))
	_display_name = Chrome.label(plaque, Rect2(12, 5, 323, 45), "", 32, Chrome.CREAM, _heading)
	_display_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_display_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_owned = Chrome.label(plaque, Rect2(12, 49, 323, 24), "", 15, Chrome.MUTE)
	_owned.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if Global.mobile.enabled:
		_owned.add_theme_font_size_override("font_size", Global.mobile.font_size(15, 18, 20))

## 右侧货架用海青单面板承载分组、商品与确认。
func _build_shelf() -> void:
	var board := Panel.new() # 半透石青压低右侧原画，保留两栏清晰层级。
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shell := Chrome.flat(Color(Chrome.SURFACE, 0.95), Color("829185"), 9) # 与天梯详情栏同宽度的细线和投影。
	shell.shadow_color = Color(Chrome.INK, 0.48)
	shell.shadow_size = 13
	shell.shadow_offset = Vector2(0, 5)
	board.add_theme_stylebox_override(&"panel", shell)
	Chrome.place(_canvas, board, Rect2(478, 103, 551, 448))
	board.draw.connect(func() -> void:
		board.draw_line(Vector2(23, 73), Vector2(528, 73), Chrome.STEEL, 1.0, true)
		board.draw_line(Vector2(23, 343), Vector2(528, 343), Chrome.STEEL, 1.0, true))
	var tab_group := ButtonGroup.new() # 页签与商品选中各用自己的互斥组。
	var tile_group := ButtonGroup.new() # 跨页签任意时刻只有一个在售条目被选中。
	_add_section(board, LadderShopCatalog.Section.CRYSTALS, Global.localization.revision_text("ui.ladder.ladder_shop_page._build_shelf", "角色晶石"), Rect2(23, 19, 124, 43), tab_group, tile_group)
	_add_section(board, LadderShopCatalog.Section.SUPPLIES, Global.localization.revision_text("ui.ladder.ladder_shop_page._build_shelf", "花盆 · 金币"), Rect2(157, 19, 134, 43), tab_group, tile_group)
	_build_payment(board)
	if Global.mobile.enabled:
		board.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		board.size.y = 462

## 在 [param board] 的 [param bounds] 布置 [param title] 页签；[param section] 对应目录与 [param tab_group]、[param tile_group]。
func _add_section(board: Panel, section: LadderShopCatalog.Section, title: String, bounds: Rect2,
		tab_group: ButtonGroup, tile_group: ButtonGroup) -> void:
	var tab := AtlasStyle.button(board, bounds, title) # 触屏与方向键都沿用原生按钮。
	tab.toggle_mode = true
	tab.button_group = tab_group
	tab.add_theme_font_size_override(&"font_size", Global.mobile.font_size(17, 18, 20))
	if Global.mobile.enabled:
		tab.position.y -= 8
		tab.size.y = 54
	tab.add_theme_stylebox_override(&"pressed", Chrome.flat(Color("34473e"), Chrome.GOLD, 6))
	tab.pressed.connect(_choose_section.bind(section))
	_tabs[section] = tab
	var shelf := ScrollContainer.new() # 新角色增多后可以滚动，当前九枚晶石一屏完整展示。
	shelf.mouse_filter = Control.MOUSE_FILTER_PASS
	shelf.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	shelf.follow_focus = true
	Chrome.place(board, shelf, Rect2(23, 86, 505, 248))
	_shelves[section] = shelf
	var grid := GridContainer.new() # 实际商品数决定行数，不复制空货架。
	var is_supply := section == LadderShopCatalog.Section.SUPPLIES # 少量补给用双列大卡，和九枚晶石共用同一块货架。
	grid.columns = 2 if is_supply else 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override(&"h_separation", 9)
	grid.add_theme_constant_override(&"v_separation", 9)
	shelf.add_child(grid)
	for offer: Dictionary in LadderShopCatalog.products(section): # 只展示由仓库接受的正式商品。
		_add_tile(grid, offer, tile_group, is_supply)
	shelf.hide()

## 为 [param grid] 的 [param tile_group] 添加 [param offer]；[param is_supply] 对应大卡与固定包数。
func _add_tile(grid: GridContainer, offer: Dictionary, tile_group: ButtonGroup, is_supply: bool) -> void:
	var id: StringName = offer.id # UI 只向仓库传递稳定目录键。
	var uri := _art_path(offer) # 加载切场已准备过的实际道具资源。
	_textures[id] = load(uri) as Texture2D if not uri.is_empty() else null
	_offers[id] = offer
	var tile := Button.new() # 原生命中与焦点保留给按键，图标和正文不拦输入。
	tile.name = "Offer_%s" % id
	tile.custom_minimum_size = Vector2(244, 245) if is_supply else Vector2(155, 76)
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.toggle_mode = true
	tile.button_group = tile_group
	tile.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tile.accessibility_name = LadderDisplayText.product_title(offer)
	tile.tooltip_text = Global.localization.revision_text("ui.ladder.ladder_shop_page._add_tile", "%s · %d 积分") % [LadderDisplayText.product_title(offer), offer.price]
	tile.add_theme_stylebox_override(&"normal", Chrome.flat(Color("223437"), Color("405754"), 6))
	tile.add_theme_stylebox_override(&"hover", Chrome.flat(Color("2b4140"), Chrome.STEEL.lightened(0.20), 6))
	tile.add_theme_stylebox_override(&"pressed", Chrome.flat(Color("39483e"), Chrome.GOLD, 6))
	tile.add_theme_stylebox_override(&"hover_pressed", tile.get_theme_stylebox(&"pressed"))
	grid.add_child(tile)
	_tiles[id] = tile
	tile.pressed.connect(_choose_offer.bind(id))
	var bounds := Rect2(52, 24, 140, 126) if is_supply else Rect2(6, 9, 57, 57) # 完整呈现插画，不裁掉晶石切面。
	var item := _image(tile, bounds) # 触控区域仍由按钮独占。
	item.texture = _textures[id]
	item.modulate = _texture_tint(offer)
	if item.texture == null:
		var stamp := 59.0 if is_supply else 26.0 # 缺素材时同一宝石符号仍在展示区中心。
		tile.draw.connect(func() -> void: Chrome.icon(tile, &"crystal", bounds.get_center() - Vector2.ONE * stamp * 0.5, stamp, Chrome.GOLD))
	if is_supply:
		var caption := Chrome.label(tile, Rect2(0, 151, 244, 40), LadderDisplayText.product_title(offer), 24, Chrome.CREAM, _heading) # 补给包名称置于大图下方。
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var pack := Chrome.label(tile, Rect2(0, 195, 244, 28), "× %d" % offer.quantity, 18, Chrome.GOLD, _digits) # 标明单包面额。
		pack.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	else:
		var label := Chrome.label(tile, Rect2(65, 9, 85, 57), LadderDisplayText.product_title(offer, true), Global.mobile.font_size(16, 18, 20), Chrome.CREAM) # 晶石分类中使用较短的识别名。
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

## 在 [param board] 下方固定数量、总价、兑换与即时反馈。
func _build_payment(board: Panel) -> void:
	_less = AtlasStyle.button(board, Rect2(23, 359, 42, 45), "−")
	_less.accessibility_name = Global.localization.revision_text("ui.ladder.ladder_shop_page._build_payment", "减少一组")
	_less.pressed.connect(_change_quantity.bind(-1))
	_count = Chrome.label(board, Rect2(67, 359, 51, 45), "1", 22, Chrome.CREAM, _digits)
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_more = AtlasStyle.button(board, Rect2(120, 359, 42, 45), "+")
	_more.accessibility_name = Global.localization.revision_text("ui.ladder.ladder_shop_page._build_payment", "增加一组")
	_more.pressed.connect(_change_quantity.bind(1))
	var payment := Control.new() # 和顶栏用同一积分图形，数字只展示实际选中的总价。
	payment.mouse_filter = Control.MOUSE_FILTER_PASS
	Chrome.place(board, payment, Rect2(178, 359, 143, 45))
	payment.draw.connect(func() -> void: Chrome.icon(payment, &"gem", Vector2(8, 9.5), 26, Chrome.GOLD))
	_price = Chrome.label(payment, Rect2(39, 0, 100, 45), "—", 23, Chrome.GOLD, _digits)
	_price.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_buy = AtlasStyle.button(board, Rect2(332, 359, 196, 45), Global.localization.revision_text("ui.ladder.ladder_shop_page._build_payment", "兑换"), true)
	_buy.name = "Redeem"
	_buy.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_buy.add_theme_color_override(&"font_focus_color", Color("211b11"))
	_buy.pressed.connect(_exchange)
	_notice = Chrome.label(board, Rect2(23, 408, 505, 23), "", 15, Chrome.MUTE)
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if Global.mobile.enabled:
		_less.position = Vector2(23, 354)
		_count.position = Vector2(78, 358)
		_more.position = Vector2(130, 354)
		payment.position.x = 187
		for action: Button in [_less, _more]: # 允许连续点按调整数量。
			action.size = Vector2(54, 54)
			action.add_theme_font_size_override("font_size", 27)
		_buy.position = Vector2(346, 354)
		_buy.size = Vector2(182, 54)
		_buy.add_theme_font_size_override("font_size", Global.mobile.font_size(20, 21, 25))
		_notice.position.y = 414
		_notice.size.y = 36
		_notice.add_theme_font_size_override("font_size", Global.mobile.font_size(15, 18, 21))

## [param section] 由原生页签选择，切场期间保持货架稳定。
func _choose_section(section: LadderShopCatalog.Section) -> void:
	if _can_trade() and section != _section:
		_show_section(section, true)

## 切换至 [param section] 并恢复它上次查看的商品；[param animate] 控制短淡入。
func _show_section(section: LadderShopCatalog.Section, animate: bool) -> void:
	_section = section
	if _shelf_motion != null and _shelf_motion.is_valid():
		_shelf_motion.kill()
	for key: int in _shelves: # 只给当前页签的货架真实命中。
		_shelves[key].visible = key == section
		_shelves[key].modulate.a = 1.0
	_tabs[section].button_pressed = true
	var choices := LadderShopCatalog.products(section) # 取此分类的实际首项。
	if choices.is_empty():
		_sync_trade()
		return
	var id: StringName = _last_selection.get(section, choices[0].id) # 优先恢复玩家在此柜的选择。
	if section == LadderShopCatalog.Section.CRYSTALS and not _last_selection.has(section) and _offers.has(_equipped):
		id = _equipped
	_select_offer(id, animate)
	if animate and not _reduced:
		var shelf: ScrollContainer = _shelves[section] # 只淡入展品，数量栏和标题静止。
		shelf.modulate.a = 0.0
		_shelf_motion = create_tween().set_ignore_time_scale(true)
		_shelf_motion.tween_property(shelf, "modulate:a", 1.0, 0.20).set_trans(Tween.TRANS_SINE)

## 点击 [param id] 后才更换展示内容并清除之前的购买反馈。
func _choose_offer(id: StringName) -> void:
	if _can_trade() and _selected != id and _offers.has(id):
		_select_offer(id, true)

## [param id] 是已准备的商品；[param animate] 控制展品的材质揭幕。
func _select_offer(id: StringName, animate: bool) -> void:
	_selected = id
	_last_selection[_section] = id
	_tiles[id].button_pressed = true
	_quantity = 1
	_feedback = ""
	var offer: Dictionary = _offers[id] # 同一条目同时驱动货架、台面和价格。
	var accent := Chrome.MINT if id == LadderShopCatalog.POT else Chrome.GOLD # 花盆用青釉色，金币沿用暖金。
	if _section == LadderShopCatalog.Section.CRYSTALS:
		var role_tone: Color = CharacterSkillRoster.CHARACTERS[id].tint # 角色晶石用登记的专属颜色。
		accent = role_tone.lerp(Chrome.CREAM, 0.24)
	_exhibit.present(_textures[id], _texture_tint(offer), accent, animate)
	_refresh_terms()

## 根据真实可购买组数调整 [param delta]，避免越过余额或库存上限。
func _change_quantity(delta: int) -> void:
	if not _can_trade():
		return
	_refresh_terms()
	_quantity = clampi(_quantity + delta, 1, maxi(1, int(_terms.get("maximum", 0))))
	_feedback = ""
	_sync_trade()

## 唯一提交入口。仓库成功保存之后才给出光效和到账状态。
func _exchange() -> void:
	if not _can_trade() or _buy.disabled or _repo == null:
		return
	var bundles := _quantity # 保留玩家点击时的真实数量，用于成功回执。
	_success = _repo.exchange_offer(_selected, bundles)
	_feedback = Global.localization.revision_text("ui.ladder.ladder_shop_page._exchange", "已兑换 ×%d") % bundles if _success else Global.localization.revision_text("ui.ladder.ladder_shop_page._exchange", "兑换未完成，积分未扣除")
	_refresh_terms()
	if _success:
		Global.mobile.confirm()
		_exhibit.celebrate()

## 从仓库同步当前选项的新报价，再更新数量、余额及不足原因。
func _refresh_terms() -> void:
	_terms = _repo.quote_offer(_selected) if _repo != null else {}
	_quantity = clampi(_quantity, 1, maxi(1, int(_terms.get("maximum", 0))))
	_sync_trade()

## 无效档案或余额不足时只显示必要原因，正常页面留给原画、商品与操作。
func _sync_trade() -> void:
	var valid := not _terms.is_empty() # 报价只读，不创建或消耗任何资产。
	var maximum: int = int(_terms.get("maximum", 0)) # 仓库验证的可兑组数。
	_balance.set_points(str(_terms.points) if valid else "—")
	_count.text = str(_quantity)
	_count.accessibility_name = Global.localization.revision_text("ui.ladder.ladder_shop_page._sync_trade", "%s 组") % _quantity
	_less.disabled = _routing or _quantity <= 1
	_more.disabled = _routing or _quantity >= maximum
	_buy.disabled = _routing or maximum < _quantity
	_back.disabled = _routing
	var offer: Dictionary = _offers.get(_selected, {}) # 空货架时保持页面仍可返回。
	_price.text = str(int(offer.price) * _quantity) if not offer.is_empty() else "—"
	_price.accessibility_name = Global.localization.revision_text("ui.ladder.ladder_shop_page._sync_trade", "需 %s 积分") % _price.text
	_buy.accessibility_name = Global.localization.revision_text("ui.ladder.ladder_shop_page._sync_trade", "兑换 %s，需 %s 积分") % [LadderDisplayText.product_title(offer), _price.text]
	if not offer.is_empty():
		_display_name.text = Global.localization.revision_text("ui.ladder.ladder_shop_page._sync_trade", "%d 金币") % (int(offer.quantity) * _quantity) if _selected == LadderShopCatalog.COINS else LadderDisplayText.product_title(offer)
	var owned_caption := "持有 %s" % _terms.get("owned", "—") # 金币展示钱包余额，道具展示真实库存。
	if _section == LadderShopCatalog.Section.CRYSTALS and not _owned_roles.has(_selected):
		owned_caption += Global.localization.revision_text("ui.ladder.ladder_shop_page._sync_trade", " · 角色未拥有")
	_owned.text = owned_caption
	var reason := _blocked_message(valid, maximum) # 只解释当前受限的状态。
	_buy.tooltip_text = reason if not reason.is_empty() else _buy.accessibility_name
	_notice.text = _feedback if not _feedback.is_empty() else reason
	_notice.modulate = Chrome.MINT if _success and not _feedback.is_empty() else Color.WHITE

## 基于 [param valid] 和 [param maximum] 选择当前真实的受限原因。
func _blocked_message(valid: bool, maximum: int) -> String:
	if not valid:
		return Global.localization.revision_text("ui.ladder.ladder_shop_page._blocked_message", "档案不可用")
	if _terms.active:
		return Global.localization.revision_text("ui.ladder.ladder_shop_page._blocked_message", "挑战进行中")
	if _terms.at_capacity:
		return Global.localization.revision_text("ui.ladder.ladder_shop_page._blocked_message", "持有量已达上限")
	return Global.localization.revision_text("ui.ladder.ladder_shop_page._blocked_message", "积分不足") if maximum == 0 else ""

## [param disabled] 沿用现有可选渲染设置，停用水雾和展品动效时保留原画与交互。
func _apply_display_settings(disabled: bool) -> void:
	_reduced = disabled
	_hall.material = null if disabled else _atmosphere
	Chrome.style_curtain(_transition, disabled)
	if disabled:
		if _shelf_motion != null and _shelf_motion.is_valid():
			_shelf_motion.kill()
			_shelves[_section].modulate.a = 1.0
	_exhibit.set_reduced(disabled)

## 在正式揭幕后，聚焦当前选中商品，键盘仍可返回或继续换页。
func _on_revealed() -> void:
	if _routing:
		return
	if _feedback.is_empty() and _tiles.has(_selected):
		_tiles[_selected].grab_focus()
	else:
		_back.grab_focus()

## 场景已完全可交互，普通货架按钮才接受选择或消费。
func _can_trade() -> bool:
	return not _routing and not _transition.busy

## 通过原来的海雾切场回到已浏览的楼层。
func _leave() -> void:
	if not _can_trade():
		return
	_routing = true
	_sync_trade()
	if not LadderEntry.return_from_shop(_transition, _floor_number, _show_help):
		_return_failed()
		_back.grab_focus()

## 导航失败重新接受返回，先前已入账的兑换不受影响。
func _return_failed() -> void:
	_routing = false
	_success = false
	_feedback = Global.localization.revision_text("ui.ladder.ladder_shop_page._return_failed", "返回失败，请重试")
	_refresh_terms()

## [param event] 为平台返回键或 Escape，和左上按钮进入同一导航路径。
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		_leave()
		get_viewport().set_input_as_handled()

## 比例与天梯页一致，避免布局控件和渲染材料互相修改尺寸。
func _fit_canvas() -> void:
	if Global.mobile.enabled:
		Chrome.fit_mobile(_canvas)
		return
	var scale_factor := minf(size.x / Chrome.DESIGN.x, size.y / Chrome.DESIGN.y) * 0.96 # 与天梯独立页共用安全留白。
	_canvas.scale = Vector2.ONE * scale_factor
	_canvas.position = ((size - Chrome.DESIGN * scale_factor) * 0.5).round()

## 解析 [param offer] 的正式贴图路径；金币没有虚拟道具 ID。
static func _art_path(offer: Dictionary) -> String:
	if String(offer.item).is_empty():
		return COIN_ART if ResourceLoader.exists(COIN_ART, "Texture2D") else ""
	return ItemArt.icon_uri(String(offer.item))

## 返回 [param offer] 的正式图标色，有专属贴图的角色保持原色。
func _texture_tint(offer: Dictionary) -> Color:
	return Color.WHITE if String(offer.item).is_empty() else ItemArt.icon_tint(String(offer.item))

## 在 [param parent] 内的 [param bounds] 安放比例不变的道具图片。
func _image(parent: Control, bounds: Rect2) -> TextureRect:
	var image := TextureRect.new() # 供小瓦片和展品共享同一种过滤与比例。
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Chrome.place(parent, image, bounds)
	return image
