## 图鉴目录。先显示全名，角色缩略图按可见范围装配，状态按实际类别分组。
extends Control

## 向宿主通知选中的稳定条目编号。
signal selected(type_id: int)

## 阅读颜色及原生交互外观。
const Style = preload("res://scripts/adventure/ui/almanac_style.gd")
## 无战斗行为的角色缩略图。
const Preview = preload("res://scripts/adventure/ui/character_static_preview.gd")
## 首领只读小图及战斗共用的铜框肖像。
const BossArt = preload("res://scripts/adventure/ui/boss_portrait_art.gd")
## 铜框肖像不会预加载战斗角色。
const BossPortrait = preload("res://scripts/ui/boss_portrait.gd")
## 目录滚动区延伸到左栏底边上方，给最后一个条目保留边距。
const VIEW := Rect2(0, 0, 293, 592)
## 横排条目给全名足够宽度。
const ENTRY_SIZE := Vector2(280, 66)
## 一列首领条目在常规视口仍可同时容纳八名。
const BOSS_SIZE := Vector2(280, 60)
## 和其他目录一样横向展开，保留铜框的完整方形构图。
const BOSS_PORTRAIT := Rect2(10, 7, 46, 46)

## 当前目录类别决定头像绘制方式。
var _kind := "plant"
## 接受滚轮、焦点导航及触摸拖动。
var _scroll: ScrollContainer
## 各分类共用单列扫描次序。
var _grid: GridContainer
## 无收录或搜索无结果时的状态。
var _empty: Label
## 可单独移除的首阅胶囊；不动条目按钮或头像，保留滚动和焦点。
var _reward_badges: Dictionary[int, Label] = {}
## 一个目录的未读标签共享同一个样式，无常驻动画。
var _reward_mark: StyleBoxFlat
## 当前目录每个未读条目的金币数，0 表示无需呈现首阅提示。
var _reward_coins: int = 0
## 本轮目录的紧凑金额与无障碍提示，避免逐行拼装本地化文本。
var _reward_caption: String
## 条目供读屏使用的完整领取规则。
var _reward_help: String
## 按稳定编号访问当前的条目按钮。
var _tiles: Dictionary[int, Button] = {}
## 当前已处理过头像的条目，失败也登记以免重复请求。
var _drawn: Dictionary[int, bool] = {}
## 可随滚动独立释放的头像节点。
var _portraits: Dictionary[int, Control] = {}

## 建立目录滚动区，条目数据由宿主随后传入。
func _ready() -> void:
	size = VIEW.size
	_scroll = Style.scroll(self, VIEW, false)
	if Global.mobile.enabled:
		_scroll.size.y = minf(VIEW.size.y, 797.0 - position.y)
	_grid = GridContainer.new()
	_grid.add_theme_constant_override(&"v_separation", 8)
	_scroll.add_child(_grid)
	_empty = Style.label(self, Rect2(0, 180, ENTRY_SIZE.x, 60), "", Style.BODY_SIZE, Style.MUTED)
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reward_mark = Style.surface(Style.REWARD_FILL, Style.REWARD_EDGE, 8)
	_reward_mark.content_margin_left = 3
	_reward_mark.content_margin_right = 3
	_reward_mark.content_margin_top = 0
	_reward_mark.content_margin_bottom = 0

## 用 [param entries] 重建 [param kind] 目录。[param search] 区分筛选无结果和目录为空。
## [param reward_coins] 为正时标注可首阅领取的条目。
func rebuild(entries: Array[Dictionary], kind: String, search: String, reward_coins: int = 0) -> void:
	Style.clear(_grid)
	_kind = kind
	_tiles.clear()
	_drawn.clear()
	_portraits.clear()
	_reward_badges.clear()
	_reward_coins = reward_coins
	_reward_caption = "+%d" % reward_coins
	_reward_help = Global.localization.format_text("almanac.reward.unread_help", "未读 · 首次查看可获得 {coins} 金币", {"coins": reward_coins})
	var searching: bool = not search.strip_edges().is_empty() # 状态文案提示可清空搜索。
	_empty.visible = entries.is_empty()
	_empty.text = Global.localization.text("almanac.empty.search" if searching else "almanac.empty.entries",
			"没有匹配的条目" if searching else "暂未收录条目")
	if kind == "buff":
		_add_status_groups(entries)
	else:
		for entry: Dictionary in entries: # 角色仍沿用原有目录顺序。
			_add_entry(entry)
	_scroll.queue_sort()

## 按 [param entries] 中各类别首次出现的顺序分组，组内保留原顺序和条目编号。
func _add_status_groups(entries: Array[Dictionary]) -> void:
	var groups: Dictionary[String, Array] = {} # 字典按插入顺序保留类别的阅读顺序。
	for entry: Dictionary in entries: # 同类别可来自不同只读资料分册。
		var category: String = str(entry.get("category", "")) # 使用已本地化的类别名。
		if not groups.has(category):
			groups[category] = []
		groups[category].append(entry)
	for category: String in groups: # 每个类别只出现一个小节标题。
		if not category.is_empty():
			_add_category(category)
		for entry: Dictionary in groups[category]: # 条目保留目录提供的稳定编号。
			_add_entry(entry)

## 为状态目录放置不可交互的 [param category] 小节名。
func _add_category(category: String) -> void:
	var header: Label = Style.label(_grid, Rect2(), category, Style.META_SIZE, Style.MUTED, true) # 不与状态名称竞争主层级。
	header.custom_minimum_size = Vector2(ENTRY_SIZE.x, 34)

## 用 [param entry] 创建带完整可访问名称的点击目标。
func _add_entry(entry: Dictionary) -> void:
	var type_id: int = int(entry.type_id) # 稳定号不会随搜索结果变化。
	var title: String = str(entry.title) # 始终用完整条目名称。
	var bounds: Vector2 = BOSS_SIZE if _kind == "boss" else ENTRY_SIZE # 同一选中槽内对齐头像和全名。
	if Global.mobile.enabled:
		bounds.y = roundf(80.0 * Global.mobile.ui_scale)
	var button: Button = Style.button(_grid, Rect2(Vector2.ZERO, bounds), "", selected.emit.bind(type_id), true) # 点击头像与标题选择同一条目。
	button.custom_minimum_size = bounds
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.accessibility_name = title
	Style.list_state(button, Style.accent_for(_kind))
	var name_label: Label = Style.label(button, Rect2(72, 4, bounds.x - 82, bounds.y - 8), title, 23, Style.INK, true) # 横排中文全名可以用满行宽，不抢占头像位。
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_label.add_theme_constant_override(&"line_spacing", 1)
	if _kind == "buff":
		_draw_buff_symbol(button, entry)
		_drawn[type_id] = true
	if _reward_coins > 0 and entry.get("unread_reward", false):
		# 奖励标记叠在头像下沿，保留完整名称及触摸点击范围。
		var badge: Label = Style.label(button, Rect2(7, bounds.y - 23, 60, 22), _reward_caption, 18, Style.REWARD_GOLD)
		badge.add_theme_stylebox_override(&"normal", _reward_mark)
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge.z_index = 1 # 延迟装配的头像不得盖住奖励提示。
		button.accessibility_description = (button.accessibility_description + "\n" + _reward_help).strip_edges()
		_reward_badges[type_id] = badge
	_tiles[type_id] = button

## 移除 [param type_id] 的未读提示，返回夹在当前滚动视口内的动画起点（全局画布坐标）。
func remove_reward_badge(type_id: int) -> Vector2:
	var badge: Label = _reward_badges.get(type_id) # 未出现标签时回到目录顶部的头像列。
	if badge == null:
		return _scroll.get_global_transform() * Vector2(36, 18)
	var anchor: Vector2 = badge.get_global_rect().get_center() # 先记住标记中心，再从可见行移除。
	var visible_bounds: Rect2 = _scroll.get_global_rect() # 键盘滚动未完成时，起点保持在目录范围内。
	anchor.y = clampf(anchor.y, visible_bounds.position.y, visible_bounds.end.y)
	var button: Button = _tiles[type_id] # 清除奖励说明，保留原有条目名称和类别。
	button.accessibility_description = button.accessibility_description.trim_suffix(_reward_help).strip_edges()
	_reward_badges.erase(type_id)
	badge.hide()
	badge.queue_free()
	return anchor

## 返回当前目录是否有 [param type_id]，屏蔽旧目录的点击。
func has_type(type_id: int) -> bool:
	return _tiles.has(type_id)

## 高亮 [param type_id]，传入 0 时清空全部选择态。
func set_selected(type_id: int) -> void:
	for candidate: int in _tiles: # 保留按钮实例和原生焦点。
		_tiles[candidate].set_pressed_no_signal(candidate == type_id)

## 在切换分类或过滤范围时滚回起点。
func reset_scroll() -> void:
	_scroll.scroll_vertical = 0

## 搜索重排后，让仍选中的 [param type_id] 回到可见目录，焦点留在当前输入控件。
func reveal_selected(type_id: int) -> void:
	await get_tree().process_frame
	var item: Button = _tiles.get(type_id) # 排版期间若切换了条目，忽略已经过期的请求。
	if is_instance_valid(item) and item.button_pressed:
		_scroll.ensure_control_visible(item)

## 返回一个可见且尚未装配的头像编号；0 表示本视口不再需要资源。
func next_portrait_id() -> int:
	var bounds: Rect2 = _scroll.get_global_rect() # 请求限定在实际可见范围。
	var row_height: float = BOSS_SIZE.y if _kind == "boss" else ENTRY_SIZE.y # 滚动留出一行缓冲。
	var retained: Rect2 = bounds.grow((row_height + 8.0) * _scroll.get_global_transform_with_canvas().get_scale().y)
	for id: int in _portraits.keys(): # 远离当前视口的头像释放，保留条目文字。
		if not retained.intersects(_tiles[id].get_global_rect()):
			var stale: Control = _portraits[id] # 当帧移除，重新进入视口时可安全装配。
			_tiles[id].remove_child(stale)
			stale.queue_free()
			_portraits.erase(id)
			_drawn.erase(id)
	for type_id: int in _tiles: # 每帧仍由宿主限制装配次数。
		if not _drawn.has(type_id) and bounds.intersects(_tiles[type_id].get_global_rect()):
			return type_id
	return 0

## 为 [param type_id] 放置已经准备的头像；[param loaded] 为 false 时继续使用文字条目。
func draw_portrait(type_id: int, loaded: bool) -> void:
	if not _tiles.has(type_id):
		return
	_drawn[type_id] = true
	if not loaded or _kind == "buff":
		return
	var holder := Control.new() # 只持有可回收的美术，点击由列表项负责。
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tiles[type_id].add_child(holder)
	_portraits[type_id] = holder
	if _kind == "boss":
		var portrait := BossPortrait.new() # 复用铜框和角色原画取景。
		holder.add_child(portrait)
		portrait.position = BOSS_PORTRAIT.position
		portrait.size = BOSS_PORTRAIT.size
		portrait.present(type_id, BossArt.texture_for(type_id))
	else:
		Preview.draw_thumbnail(holder, _kind, type_id, Rect2(10, 6, 54, 54))

## 在 [param button] 使用 [param entry] 的原符号和颜色，类别另由小节名传达。
func _draw_buff_symbol(button: Button, entry: Dictionary) -> void:
	var cast: Color = entry.get("color", Style.BUFF_ACCENT) # 原状态色只保留在可辨认的小图章内。
	var stamp: Color = cast.lerp(Style.TITLE_INK, 0.44) # 在暗面提亮笔划，避免纯色降低文字对比。
	Style.panel(button, Rect2(13, 13, 40, 40), Style.tinted(stamp, 0.16), Style.tinted(stamp, 0.45), 5)
	var symbol: Label = Style.label(button, Rect2(13, 13, 40, 40), str(entry.get("symbol", "效")), Style.META_SIZE, stamp, true) # 色弱时仍能从字形和分组辨认。
	symbol.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.accessibility_description = str(entry.get("category", ""))
