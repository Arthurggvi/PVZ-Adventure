## 角色面板纯表现：持有独立展示快照，只发出选择和装配意图，不读取玩家全局状态。
extends Control
class_name PlayerPanelView

## 用户请求关闭面板。
signal close_requested
## 用户请求切换 [param uid] 的装配状态。
signal toggle_requested(uid: String)
## 请求翻看都市人生整景图。传出的是时装定义 ID，不是可操作的装备实例。
signal album_requested(outfit: StringName)
## 复用已有木框、羊皮纸和按钮，保持冒险界面统一。
const Art = preload("res://scripts/adventure/ui/inventory_skin.gd")
## 装备库存通过原生滚动区接收滚轮和滑动。
const ContentScroll = preload("res://scripts/ui/content_scroll.gd")
## 背包原生格子，装备只提供独立图标投影。
const Tile = preload("res://scripts/adventure/ui/inventory_tile.gd")
## 按装备槽位组合通用底图，与档案头像共用有效时装选择。
const EquipmentArt = preload("res://scripts/adventure/ui/player_equipment_art.gd")
## 编号徽章的铭牌、格子和展台按其定义配置。
const CollectibleVisual = preload("res://scripts/adventure/ui/collectible_badge_visual.gd")
## 狸狸子的收藏铭牌，选中时才构建。
const LiliziCollectionDetail = preload("res://scripts/adventure/ui/lilizi_collection_detail.gd")
## 装备网格与普通背包使用同一原生格子尺寸。
const GRID_COLUMNS: int = 8
## 触控设备保留原生 GridContainer 的行定位，放大格内图标时由外层占据对应的栅格宽度。
const TOUCH_COLUMNS := 6
## 保留四排空槽，装备增多后完整行继续滚动。
const MIN_GRID_ROWS: int = 4
## 左栏试穿和展示完整立绘。
const PortraitArt = preload("res://scripts/adventure/ui/player_portrait_art.gd")
## 经验下方的技能图标条与悬停说明。
const SkillBrowser = preload("res://scripts/adventure/ui/player_character_skills.gd")
## 左侧羊皮卡的边界。底部信息组以此确定对齐和留白。
const CHARACTER_CARD := Rect2(32, 111, 450, 712)
## 从羊皮卡外沿预留的底部空间，越过内边线后仍留一段纸面。
const FOOTER_BOTTOM_INSET: float = 30.0
## 经验进度条、经验读数和技能图标之间的统一行距。
const FOOTER_GAP: float = 5.0
## 同一组底部控件的宽度和三层进度条的原始高度。
const EXPERIENCE_BAR_SIZE := Vector2(370, 20)
## 玩家名称在角色卡页首使用的完整范围。
const PROFILE_NAME_BOUNDS := Rect2(171, 140, 282, 50)
## 试穿状态在页首右侧使用的宽度，正常状态仍给姓名完整范围。
const PREVIEW_TAG_WIDTH: float = 86.0
## 设计坐标，外层窗口负责按视口等比缩放。
const DESIGN := Vector2(1520, 860)
## 装备背包下方、操作按钮上方的共用详情区域。
const DETAIL_BOUNDS := Rect2(704, 624, 752, 108)
## 普通装备说明沿用详情区的原高度。
const DETAIL_DESCRIPTION_HEIGHT: float = 52.0
## 划线说明留出两行中文及行距，以免末行被控件裁去。
const STRUCK_DESCRIPTION_HEIGHT: float = 68.0
## 收藏铭牌位于背包与操作按钮之间。
const COLLECTIBLE_DETAIL_BOUNDS := Rect2(704, 617, 752, 121)
## 选中编号徽章时，角色立绘区临时切换成收藏展台。
const COLLECTIBLE_STAGE_BOUNDS := Rect2(55, 203, 404, 502)
## 玩家名称文字。
var _name_label: Label
## 等级角标组件。
var _badge: PlayerLevelBadge
## 左栏立绘，展示当前装配或背包里选中的时装。
var _portrait: TextureRect
## 当前图册起始页，普通立绘时使用系列第一张。
var _city_id: StringName = &""
## 普通角色按平台留出的全身范围，切走整景图时原样归还。
var _standard_frame: Rect2
## 与当前立绘角色同步的技能图标条。
var _skill_browser: SkillBrowser
## 由本次档案投影提供的独立技能等级快照。
var _skill_progress: CharacterSkillProgress
## 展台容器；不占用装备格或经验条的空间。
var _stage_root: Control
## 已挂载的展台；直到完整退场才释放，以便快速重选时衔接。
var _stage_view: ColorRect
## 尚未退场的舞台对应的款式 ID，同款不同编号共用展台。
var _stage_id: StringName = &""
## 退场后要展示的最新徽章定义；空表示切回角色立绘。
var _requested_stage: EquipmentDefinition
## 当前铭牌的藏品实例 UID。
var _collectible_uid: String = ""
## 左栏过渡进度，0 为角色立绘，1 为完整展台。
var _stage_progress: float = 0.0
## 在途动画目标，防止切换目的徽章时重播同一段退场。
var _stage_goal: float = 0.0
## 由角色面板持有唯一过渡动画，反向切换时旧动画不会执行收尾。
var _stage_tween: Tween
## 仅预览未装配的时装时显示，区分预览与当前装配。
var _preview_label: Label
## 当前等级内经验进度条。
var _experience_bar: TextureProgressBar
## 当前等级内经验文字。
var _experience_label: Label
## 装配摘要仅在立绘上静止悬停时出现。
var _effects_hint: StationaryHoverHint
## 六个槽位的表现容器。
var _slots: Control
## 装备库存网格，滚动支持更多装备。
var _grid: GridContainer
## 普通装备使用的详情布局。
var _details: VBoxContainer
## 编号徽章的镌刻铭牌，与普通详情占用同一块区域。
var _collectible_details: Control
## 狸狸子的专属铭牌，切走时隐藏并回收在途动画。
var _lilizi_details: LiliziCollectionDetail
## 铭牌的装配标记；刷新同一枚徽章时只更新此处，避免打断揭幕。
var _collectible_status: Label
## 当前选择的装备名称与状态。
var _details_title: Label
## 限时装备的红色剩余天数。
var _details_expiry: Label
## 当前选择的装备说明。
var _details_description: Label
## 当前说明划去的字符区间，右端不包含；空区间表示普通装备说明。
var _description_strike: Vector2i
## 当前选择的到期 Unix 秒，0 表示没有倒计时。
var _selected_deadline: int = 0
## 装备或卸下按钮。
var _action: Button
## 过期装备的唯一操作，复用普通背包的丢弃按钮。
var _discard: Button
## 服务提供的独立投影列表，不含可写玩家状态。
var _rows: Array[Dictionary] = []
## 当前选中装备 UID，仅属于界面。
var _selected: String = ""
## 分类过滤，-1 表示全部。
var _filter_slot: int = -1
## 外部定位时同步筛选显示，避免目标被旧分类隐藏。
var _filter_control: InventoryFilterButton

## 创建面板；窗口只需调用 [method present] 提供显示数据。
func _ready() -> void:
	size = DESIGN
	Art.panel(self, "panels/wood_ninepatch.png", Vector2.ZERO, DESIGN, 35)
	Art.panel(self, "panels/outer_frame_ninepatch.png", Vector2.ZERO, DESIGN, 42)
	Art.image(self, "res://assets/adventure/ui/bottom_bar/icons/icon_player.png", Vector2(35, 24), Vector2(65, 65))
	Art.label(self, Global.localization.revision_text("ui.adventure.ui.player_panel_view._ready", "角色"), Vector2(112, 25), Vector2(300, 65), 40, Color("ffe8b0"))
	Art.action_button(self, "都市人生", "buttons/action_neutral", Vector2(1196, 27), Vector2(198, 64), _open_album)
	Art.button(self, "controls/close", Vector2(1416, 27), Vector2(65, 65), func(): close_requested.emit())
	Art.panel(self, "panels/parchment_ninepatch.png", CHARACTER_CARD.position, CHARACTER_CARD.size, 30)
	Art.panel(self, "panels/parchment_ninepatch.png", Vector2(501, 111), Vector2(986, 712), 30)
	_badge = PlayerLevelBadge.new()
	_badge.position = Vector2(56, 133)
	_badge.size = Vector2(104, 68)
	add_child(_badge)
	_name_label = Art.label(self, "", PROFILE_NAME_BOUNDS.position, PROFILE_NAME_BOUNDS.size, 27)
	var portrait_shading := Gradient.new() # 暖棕色从人物身后向外淡出，保留底下的羊皮纸纹理。
	portrait_shading.offsets = PackedFloat32Array([0.0, 0.45, 0.75, 1.0])
	portrait_shading.colors = PackedColorArray([
		Color(0.34, 0.21, 0.12, 0.58),
		Color(0.34, 0.21, 0.12, 0.52),
		Color(0.34, 0.21, 0.12, 0.30),
		Color(0.34, 0.21, 0.12, 0.0),
	])
	var portrait_texture := GradientTexture2D.new() # 让深色延伸到人物两侧，再向四边渐隐。
	portrait_texture.gradient = portrait_shading
	portrait_texture.fill = GradientTexture2D.FILL_SQUARE
	portrait_texture.fill_from = Vector2(0.5, 0.5)
	portrait_texture.fill_to = Vector2(1.0, 0.5)
	var portrait_backdrop: TextureRect = Art.image(self, "", Vector2(55, 190), Vector2(404, 510)) # 背景边缘留出渐隐空间。
	portrait_backdrop.texture = portrait_texture
	portrait_backdrop.stretch_mode = TextureRect.STRETCH_SCALE
	# 在 3:4 的预览框内按原图比例显示全身，头像裁切仅用于装备格和档案。
	_portrait = Art.image(self, "", Vector2(75, 201), Vector2(360, 480))
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.mouse_filter = Control.MOUSE_FILTER_STOP
	_portrait.gui_input.connect(_on_portrait_input)
	# 都市人生铺满整张人物卡。身份、徽章和经验层必须始终在画面前方。
	move_child(_badge, -1)
	move_child(_name_label, -1)
	_stage_root = Control.new()
	_stage_root.name = "CollectibleStage"
	_stage_root.position = COLLECTIBLE_STAGE_BOUNDS.position
	_stage_root.size = COLLECTIBLE_STAGE_BOUNDS.size
	_stage_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_root.hide()
	add_child(_stage_root)
	_preview_label = Art.label(self, Global.localization.revision_text("ui.adventure.ui.player_panel_view._ready", "时装预览"), Vector2(PROFILE_NAME_BOUNDS.end.x - PREVIEW_TAG_WIDTH,
		PROFILE_NAME_BOUNDS.position.y), Vector2(PREVIEW_TAG_WIDTH, PROFILE_NAME_BOUNDS.size.y), 17)
	_preview_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_preview_label.hide()
	_build_character_footer()
	Art.label(self, Global.localization.revision_text("ui.adventure.ui.player_panel_view._ready", "已装备"), Vector2(526, 132), Vector2(143, 44), 27)
	var divider := ColorRect.new() # 在两栏之间留出清晰分界，颜色沿用面板的暖棕色调。
	divider.color = Color(0.56, 0.36, 0.20, 0.62)
	divider.position = Vector2(668, 132)
	divider.size = Vector2(3, 668)
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(divider)
	Art.label(self, Global.localization.revision_text("ui.adventure.ui.player_panel_view._ready", "装备背包"), Vector2(705, 132), Vector2(240, 44), 29)
	var filter := InventoryFilterButton.new() # 筛选框和弹出菜单统一使用背包现有素材。
	_filter_control = filter
	filter.position = Vector2(1221, 134)
	filter.size = Vector2(233, 44)
	add_child(filter)
	var options := PackedStringArray(["全部装备"]) # 首项对应不过滤，后续索引对应装备槽。
	options.append_array(EquipmentCatalog.SLOT_NAMES)
	filter.configure(options)
	filter.option_selected.connect(_filter_changed)
	_slots = Control.new()
	_slots.position = Vector2(553, 190)
	add_child(_slots)
	var scroll := ContentScroll.new() # 装备数量增加时纵向滚动，避免把窗口做得更宽。
	scroll.position = Vector2(700, 194)
	scroll.size = Vector2(756, 420)
	add_child(scroll)
	_grid = GridContainer.new()
	_grid.columns = TOUCH_COLUMNS if Global.mobile.enabled else GRID_COLUMNS
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(_grid)
	_details = VBoxContainer.new() # 名称、期限和说明各自换行，期限独立着色。
	_details.position = DETAIL_BOUNDS.position
	_details.size = DETAIL_BOUNDS.size
	_details.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_details)
	_details_title = Art.label(_details, "", Vector2.ZERO, Vector2.ZERO, 21)
	_details_expiry = Art.label(_details, "", Vector2.ZERO, Vector2.ZERO, 21, Color("a12920"))
	_details_description = Art.label(_details, "", Vector2.ZERO, Vector2.ZERO, 21)
	_details_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_details_description.custom_minimum_size.y = DETAIL_DESCRIPTION_HEIGHT
	_details_description.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_details_description.draw.connect(_draw_description_strikethrough)
	_collectible_details = Control.new()
	_collectible_details.name = "CollectibleBadgeDetails"
	_collectible_details.position = COLLECTIBLE_DETAIL_BOUNDS.position
	_collectible_details.size = COLLECTIBLE_DETAIL_BOUNDS.size
	_collectible_details.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_collectible_details)
	_action = Art.action_button(self, "装备", "buttons/action_confirm", Vector2(1232, 744), Vector2(225, 60), _toggle)
	_discard = Art.action_button(self, "丢弃", "buttons/action_danger", Vector2(1232, 744), Vector2(225, 60), _toggle)
	_effects_hint = StationaryHoverHint.new()
	add_child(_effects_hint)
	_effects_hint.watch(_portrait)
	if Global.mobile.enabled:
		_adapt_mobile(scroll)
	_standard_frame = _portrait.get_rect()

## [param scroll] 继续使用装备库存的原生滑动和快速定位。角色加成、技能、装配分别提供独立操作。
func _adapt_mobile(scroll: ScrollContainer) -> void:
	_portrait.position = Vector2(93, 203)
	_portrait.size = Vector2(324, 432)
	_name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_name_label.add_theme_font_size_override("font_size", mini(35, roundi(27 * Global.mobile.text_scale)))
	_experience_label.add_theme_font_size_override("font_size", mini(32, roundi(24 * Global.mobile.text_scale)))
	# 原图标和锁一体缩放。横排五个技能都在羊皮卡内，底部与原有图鉴对齐。
	var zoom := minf(1.85, 1.80 * Global.mobile.ui_scale) # 控件原始中心距随技能条一起放大。
	_skill_browser.pivot_offset = Vector2(_skill_browser.size.x * 0.5, _skill_browser.size.y)
	_skill_browser.scale = Vector2.ONE * zoom
	_layout_character_footer()
	var effects := Art.action_button(self, Global.localization.text("mobile.equipment_effects", "角色加成"), "buttons/action_neutral", Vector2(270, 25), Vector2(210, 70), _effects_hint.open_reading) # 手机上明确显示加成入口。
	effects.add_theme_font_size_override("font_size", 30)
	_filter_control.position = Vector2(1155, 124)
	_filter_control.size = Vector2(293, 66)
	scroll.position.y = 202
	scroll.size.y = 386
	var notes := ContentScroll.new() # 说明单独滚动，时限与完整说明均可阅读，装备操作固定在下方。
	add_child(notes)
	notes.position = Vector2(704, 598)
	notes.size = Vector2(752, 134)
	_details.reparent(notes)
	_details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_details.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	for line: Label in [_details_title, _details_expiry, _details_description]: # 内容高度由实际行数撑开。
		line.add_theme_font_size_override("font_size", roundi(25 * Global.mobile.text_scale))
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.clip_text = false
	for action: Button in [_action, _discard]: # 过期装备的丢弃依然经过原确认流程。
		action.position = Vector2(1213, 735)
		action.size = Vector2(242, 74)
		action.add_theme_font_size_override("font_size", 31)

## 从纸面底部向上布置技能、经验读数和进度条，统一居中并避开边线。
func _build_character_footer() -> void:
	var left: float = CHARACTER_CARD.get_center().x - EXPERIENCE_BAR_SIZE.x * 0.5 # 三行沿同一水平范围居中。
	var strip_top: float = CHARACTER_CARD.end.y - FOOTER_BOTTOM_INSET - SkillBrowser.SLOT_SIZE # 图标下方留出整段纸面。
	_experience_bar = TextureProgressBar.new()
	_experience_bar.texture_under = preload("res://assets/adventure/ui/player/exp_bar_bg.png")
	_experience_bar.texture_progress = preload("res://assets/adventure/ui/player/exp_bar_fill.png")
	_experience_bar.texture_over = preload("res://assets/adventure/ui/player/exp_bar_frame.png")
	_experience_bar.fill_mode = TextureProgressBar.FILL_LEFT_TO_RIGHT
	_experience_bar.nine_patch_stretch = true # 运行时三层资源均为 370×20，避免原生最小尺寸撑大面板。
	_experience_bar.stretch_margin_left = 12
	_experience_bar.stretch_margin_right = 12
	_experience_bar.stretch_margin_top = 6
	_experience_bar.stretch_margin_bottom = 6
	_experience_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_experience_bar)
	_experience_bar.position.x = left
	_experience_bar.size = EXPERIENCE_BAR_SIZE
	_experience_label = Art.label(self, "", Vector2(left, 0), Vector2(EXPERIENCE_BAR_SIZE.x, 0), 22)
	_experience_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_skill_browser = SkillBrowser.new()
	_skill_browser.name = "PlayerCharacterSkills"
	_skill_browser.position = Vector2(left, strip_top)
	_skill_browser.size = Vector2(EXPERIENCE_BAR_SIZE.x, SkillBrowser.SLOT_SIZE)
	_skill_browser.hide()
	add_child(_skill_browser)
	_experience_label.minimum_size_changed.connect(_layout_character_footer)
	_layout_character_footer()

## 按实际字体高度计算经验行，图标与羊皮框的间距固定。
## 收藏展示和没有技能目录的时装使用原有的经验区，避免压住展台。
func _layout_character_footer() -> void:
	var with_skills: bool = _skill_browser.has_skills() and _stage_view == null # 看当前展示的是角色还是展品。
	_skill_browser.visible = with_skills
	var text_height: float = _experience_label.get_combined_minimum_size().y # 读取实际字体行高，兼顾中文字形。
	_experience_label.size.y = text_height
	if with_skills:
		_experience_label.position.y = _skill_browser.position.y - (_skill_browser.scale.y - 1.0) * SkillBrowser.SLOT_SIZE - FOOTER_GAP - text_height
		_experience_bar.position.y = _experience_label.position.y - FOOTER_GAP - EXPERIENCE_BAR_SIZE.y
	else:
		_experience_bar.position.y = COLLECTIBLE_STAGE_BOUNDS.end.y + 6.0
		_experience_label.position.y = _experience_bar.get_rect().end.y + 8.0

## 显示 [param player_name]、[param progression]、[param rows]、[param effects] 及 [param skills] 的独立投影。
func present(player_name: String, progression: Dictionary, rows: Array[Dictionary],
		effects: PlayerEffects, skills: CharacterSkillProgress) -> void:
	_rows = rows
	_skill_progress = skills if skills != null else CharacterSkillProgress.new()
	_name_label.text = player_name
	_badge.present(int(progression.level))
	_experience_bar.max_value = maxi(1, int(progression.required))
	_experience_bar.value = int(_experience_bar.max_value) if progression.capped else int(progression.current)
	_experience_label.text = Global.localization.revision_text("ui.adventure.ui.player_panel_view.present", "已达到经验存储上限") if progression.capped else Global.localization.revision_text("ui.adventure.ui.player_panel_view.present", "经验  %d / %d") % [progression.current, progression.required]
	var summary: String = "角色加成\n经验 ×[color=#8ecaff]%s[/color]\n掉落数量 ×[color=#8ecaff]%d[/color]\n掉落概率 ×[color=#8ecaff]%s[/color]\n战场金币面额 ×[color=#8ecaff]%s[/color]" % [str(effects.experience_multiplier),
		effects.loot_multiplier, str(effects.drop_chance_multiplier), str(effects.coin_multiplier)] # 单独显示概率类加成。
	if effects.coin_drop_chance_multiplier > 1.0:
		summary += "\n金币掉落率 ×[color=#8ecaff]%s[/color]" % str(effects.coin_drop_chance_multiplier)
	if effects.material_drop_chance_multiplier > 1.0:
		summary += "\n材料掉落率 ×[color=#8ecaff]%s[/color]" % str(effects.material_drop_chance_multiplier)
	_effects_hint.set_text(summary)
	_render_items()

## 收起技能提示，返回左侧是否有在显示的提示。
func dismiss_skill_hint() -> bool:
	return _skill_browser.dismiss_hint()

## 清理 [param root] 的旧表现节点；先移出容器，避免本帧重复布局。
func _clear(root: Node) -> void:
	for child: Node in root.get_children(): # 不影响外部业务对象。
		root.remove_child(child)
		child.queue_free()

## 从当前快照刷新装备槽、过滤列表、预览和选中状态。
func _render_items() -> void:
	_clear(_slots)
	_clear(_grid)
	var shown: int = 0 # 当前分类下的装备数量。
	var selected_row: Dictionary = {} # 当前详情必须来自本次权威投影。
	for index: int in range(EquipmentCatalog.SLOT_NAMES.size()): # 六个槽位始终保留，即使没有装备。
		var equipped_row: Dictionary = {} # 每槽最多一件，业务层已经校验。
		for row: Dictionary in _rows: # 快照中查找装配标记，不读取存档。
			if row.equipped and row.definition.slot == index:
				equipped_row = row
		var cell: Control = _cell(equipped_row, true) # 槽位与库存共用视觉单元。
		_slots.add_child(cell)
		cell.position = Vector2(0, index * 102)
		cell.set_slot_hint(EquipmentCatalog.SLOT_NAMES[index])
	for row: Dictionary in _rows: # 库存仍包含已装配装备，用标记显示，不复制持有记录。
		if row.uid == _selected:
			selected_row = row
		if _filter_slot >= 0 and row.definition.slot != _filter_slot:
			continue
		_grid.add_child(_cell(row, false))
		shown += 1
	var rows: int = 3 if Global.mobile.enabled else MIN_GRID_ROWS # 触控大格显示三整行，空槽同真实装备对齐。
	var capacity: int = maxi(_grid.columns * rows, ceili(float(shown) / _grid.columns) * _grid.columns) # 填满尾行和基础四排。
	for empty_index: int in range(shown, capacity): # 空槽复用背包材质，不能触发装备操作。
		_grid.add_child(_cell({}, false))
	var expired: bool = selected_row.get("expired", false) # 两种操作不会同时出现。
	_action.visible = not selected_row.is_empty() and not expired and not selected_row.get("time_unavailable", false)
	_discard.visible = expired
	_action.text = "卸下" if selected_row.get("equipped", false) else "装备"
	var selected_item: EquipmentDefinition = selected_row.get("definition") # 空选中时由当前装配决定立绘。
	var preview_outfit: bool = selected_item != null and selected_item.slot == EquipmentDefinition.Slot.OUTFIT and not expired and not selected_row.get("time_unavailable", false) # 只有有效时装参与试穿预览。
	var outfit: EquipmentDefinition = selected_item if preview_outfit else EquipmentArt.equipped_outfit(_rows) # 预览和当前装配都读取整张立绘。
	var character_id: StringName = outfit.id if outfit != null else CharacterSkillRoster.DEFAULT_CHARACTER # 与当前展示的立绘同款。
	_show_outfit(outfit)
	# 这套技能图集从大图缩到 32 像素，读取缩略层以保留金边。
	_skill_browser.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if character_id == EquipmentCatalog.BUBBLE_CAFE else CanvasItem.TEXTURE_FILTER_PARENT_NODE
	_skill_browser.present(character_id, _skill_progress)
	_preview_label.visible = preview_outfit and not selected_row.equipped
	_name_label.size.x = PROFILE_NAME_BOUNDS.size.x - (PREVIEW_TAG_WIDTH + 10.0 if _preview_label.visible else 0.0)
	_show_equipment_details(selected_row)
	_layout_character_footer()

## 把 [param outfit] 放进角色卡，空值回到园丁。两种构图共用悬停、试穿和收藏展台过渡。
func _show_outfit(outfit: EquipmentDefinition) -> void:
	_city_id = outfit.id if outfit != null and outfit.id in EquipmentCatalog.CITY_LIFE else &""
	var scene := not _city_id.is_empty() # 只有系列插画替换整张卡面。
	var box := CHARACTER_CARD.grow(-9.0) if scene else _standard_frame # 留出原有铜边。
	_portrait.position = box.position
	_portrait.size = box.size
	_portrait.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if scene else Control.CURSOR_ARROW
	if scene:
		PortraitArt.show_city(_portrait, outfit, PortraitArt.View.CARD)
	else:
		PortraitArt.show_standard(_portrait, outfit.portrait if outfit != null else PortraitArt.DEFAULT_PORTRAIT)
	_set_card_ink(scene and _stage_view == null)

## [param dark] 表示文字下方为深色插画，展台与普通纸面共用原有墨色。
func _set_card_ink(dark: bool) -> void:
	for caption: Label in [_name_label, _experience_label, _preview_label]: # 三处文字都直接压在底色上。
		caption.add_theme_color_override("font_color", Color("fff1d6") if dark else Color("382719"))
		caption.add_theme_color_override("font_shadow_color", Color("171322") if dark else Color("d6ba88"))

## [param event] 来自角色图。普通立绘保留原有悬停，整景图可点开对应页。
func _on_portrait_input(event: InputEvent) -> void:
	if _city_id.is_empty() or _stage_view != null:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_portrait.accept_event()
		_open_album()

## 收起浮层后通知窗口展示系列。图册不改变当前筛选和选中的装备。
func _open_album() -> void:
	_effects_hint.dismiss()
	_skill_browser.dismiss_hint()
	album_requested.emit(_city_id if not _city_id.is_empty() else EquipmentCatalog.CITY_LIFE[0])

## 更新所选 [param row] 的详情；收藏款式使用铭牌，限时装备显示剩余天数。
func _show_equipment_details(row: Dictionary) -> void:
	var item: EquipmentDefinition = row.get("definition") # 空选中时没有详情。
	var show_badge: bool = CollectibleVisual.is_definition(item) # 只有配置了展台的徽章使用专属视效。
	var show_lilizi: bool = item != null and item.id == &"lilizi" and not row.get("expired", false) # 只能从持有列表选中。
	var badge_uid: String = str(row.uid) if show_badge else "" # 普通装备选中时还原角色立绘。
	var reveal: bool = badge_uid != _collectible_uid # 同一实例装配刷新时保留铭牌。
	if reveal:
		_collectible_uid = badge_uid
		_requested_stage = item if show_badge else null
		_sync_stage()
	_details.visible = not show_badge and not show_lilizi
	if Global.mobile.enabled:
		var notes := _details.get_parent() as ScrollContainer # 展品自己的铭牌和动作不能被空滚动区挡住。
		notes.visible = _details.visible
		notes.scroll_vertical = 0
	_collectible_details.visible = show_badge
	if not show_lilizi and is_instance_valid(_lilizi_details):
		_lilizi_details.dismiss()
	_selected_deadline = 0
	_details_title.text = ""
	_details_description.text = ""
	_details_description.custom_minimum_size.y = DETAIL_DESCRIPTION_HEIGHT
	_description_strike = Vector2i.ZERO
	_details_expiry.hide()
	if show_badge:
		if reveal:
			_clear(_collectible_details)
			_collectible_status = CollectibleVisual.draw_detail(_collectible_details, row, Rect2(Vector2.ZERO, _collectible_details.size))
		_collectible_status.visible = row.get("equipped", false)
		return
	_clear(_collectible_details)
	_collectible_status = null
	if item == null:
		return
	if row.get("expired", false):
		_details_title.text = Global.localization.revision_text("ui.adventure.ui.player_panel_view._show_equipment_details", "%s · 已过期") % item.display_name
		_details_description.text = Global.localization.revision_text("ui.adventure.ui.player_panel_view._show_equipment_details", "有效期已结束。")
		return
	if show_lilizi:
		if not is_instance_valid(_lilizi_details):
			_lilizi_details = LiliziCollectionDetail.new()
			_lilizi_details.position = COLLECTIBLE_DETAIL_BOUNDS.position
			_lilizi_details.size = COLLECTIBLE_DETAIL_BOUNDS.size
			add_child(_lilizi_details)
		_lilizi_details.present(item, row.equipped)
		return
	var series := "都市人生  /  " if item.id in EquipmentCatalog.CITY_LIFE else "" # 套系只出现在详情，不改变角色和商品名。
	_details_title.text = series + item.display_name + (Global.localization.revision_text("ui.adventure.ui.player_panel_view._show_equipment_details", " · 已装备") if row.equipped else "")
	_details_description.text = item.description
	_selected_deadline = row.get("expires_at", 0)
	if row.get("time_unavailable", false) and _selected_deadline == 0:
		_details_description.text += Global.localization.revision_text("ui.adventure.ui.player_panel_view._show_equipment_details", "\n有效期等待确认。")
	var excerpt: String = item.description_strikethrough # 只有显式配置的说明才有划线。
	if not excerpt.is_empty():
		var start: int = _details_description.text.find(excerpt) # 对准首次出现的原文片段。
		if start >= 0:
			_description_strike = Vector2i(start, start + excerpt.length())
			_details_description.custom_minimum_size.y = STRUCK_DESCRIPTION_HEIGHT
	refresh_remaining_time()

## 按现有说明控件的实际字形范围划线，换行时逐行收笔。
func _draw_description_strikethrough() -> void:
	if _description_strike == Vector2i.ZERO:
		return
	var lines: Dictionary[float, Rect2] = {} # 用字形行框的上边界合并同一行。
	for index: int in range(_description_strike.x, _description_strike.y): # 偏移与标签一致，按字符计。
		var glyph: Rect2 = _details_description.get_character_bounds(index) # 取实际排版范围，跳过不可见字符。
		if not glyph.has_area():
			continue
		var row: Rect2 = lines.get(glyph.position.y, glyph) # 保留已覆盖的同一行字形。
		lines[glyph.position.y] = row.merge(glyph)
	for row: Rect2 in lines.values(): # 一行只画一笔，界面缩小后依然连续。
		var y: float = row.get_center().y # 从字形行框中间穿过去。
		_details_description.draw_line(Vector2(row.position.x, y + 0.8),
			Vector2(row.end.x, y - 0.6), Color("9a3953"), 2.8, true)


## 同款从当前帧继续；不同款先让已显示的舞台退场，再展示最新选择。
func _sync_stage() -> void:
	if _stage_view == null:
		if _requested_stage == null:
			return
		_stage_id = _requested_stage.id
		_stage_view = CollectibleVisual.draw_stage(_stage_root, _requested_stage)
	var show_stage: bool = _requested_stage != null and _requested_stage.id == _stage_id # 同款重选可接续退场进度。
	var target: float = 1.0 if show_stage else 0.0 # 从已显示的款式决定当前动画是否回到立绘。
	if _stage_tween != null:
		if _stage_goal == target:
			return
		_stage_tween.kill()
		_stage_tween = null
	elif show_stage and is_equal_approx(_stage_progress, 1.0):
		return
	_stage_goal = target
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait.show()
	_effects_hint.dismiss()
	_apply_stage_progress(_stage_progress)
	_stage_root.show()
	var distance: float = absf(target - _stage_progress) # 半途反向时按剩下的幅度缩短时长。
	if is_zero_approx(distance):
		_finish_stage_transition(show_stage)
		return
	var seconds: float = (1.3 if show_stage else 0.74) * distance # 退场留出背景收束和立绘复现的时间。
	_stage_tween = create_tween().set_ignore_time_scale(true)
	_stage_tween.tween_method(_apply_stage_progress, _stage_progress, target, seconds) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT if show_stage else Tween.EASE_IN_OUT)
	_stage_tween.tween_callback(_finish_stage_transition.bind(show_stage))

## 将 [param progress] 同时应用到展台材质、透明度和立绘，维持同一连续画面。
func _apply_stage_progress(progress: float) -> void:
	_stage_progress = progress
	var cover: float = smoothstep(0.0, 0.70, progress) # 展台收束后再淡进底下的立绘。
	_stage_root.modulate.a = cover
	var alpha := 1.0 - smoothstep(0.32, 0.77, progress) # 角色卡在展台升起时淡回纸色。
	if not _city_id.is_empty() and (_portrait.modulate.a > 0.5) != (alpha > 0.5):
		_set_card_ink(alpha > 0.5)
	_portrait.modulate.a = alpha
	_preview_label.modulate.a = 1.0 - cover
	CollectibleVisual.set_stage_progress(_stage_view, progress)

## [param show_stage] 确定稳定画面；退场完成后释放旧展台，并接上最新选择。
func _finish_stage_transition(show_stage: bool) -> void:
	_stage_tween = null
	if show_stage:
		_portrait.hide()
		return
	_stage_root.hide()
	_clear(_stage_root)
	_stage_view = null
	_stage_id = &""
	if _requested_stage == null:
		_portrait.mouse_filter = Control.MOUSE_FILTER_STOP
		_layout_character_footer()
	else:
		_sync_stage()

## 按整天向上取整刷新当前详情，不重新构建背包网格。
func refresh_remaining_time() -> void:
	if _selected_deadline <= 0:
		_details_expiry.hide()
		return
	var now: int = GameTimeService.hot_unix_seconds()
	if now <= 0:
		_details_expiry.text = Global.localization.revision_text("ui.adventure.ui.player_panel_view.refresh_remaining_time", "时间暂不可用")
		_details_expiry.show()
		return
	var seconds_left: int = _selected_deadline - now # 逻辑时钟计算剩余秒数。
	_details_expiry.visible = seconds_left > 0
	if seconds_left > 0:
		var days_left: int = ceili(float(seconds_left) / EquipmentDefinition.SECONDS_PER_DAY) # 不足一天仍显示 1 天。
		_details_expiry.text = Global.localization.revision_text("ui.adventure.ui.player_panel_view.refresh_remaining_time", "剩余到期：%d天") % days_left

## 把 [param row] 转成背包格的纯图标投影；[param in_slot] 控制是否显示已装备角标。
func _cell(row: Dictionary, in_slot: bool) -> Control:
	var tile: Control = Tile.new() # 复用背包格子的普通、悬停和选中边框，不复制交互实现。
	var projection: Dictionary = {} # 装备服务状态不进入普通道具目录。
	if not row.is_empty():
		var item: EquipmentDefinition = row.definition # 只投影图标与文本，不让格子了解装备规则。
		if item.id in EquipmentCatalog.CITY_LIFE:
			tile.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		var show_badge: bool = CollectibleVisual.is_definition(item) # 编号徽章使用独立底板。
		projection = {"kind": "icon", "uid": str(row.uid), "title": item.display_name, "icon": item.icon,
			"backing": null if show_badge else EquipmentArt.backing_texture(item.slot),
			"inset_icon": item.slot == EquipmentDefinition.Slot.OUTFIT,
			"badge": "已装备" if row.equipped and not in_slot else ""}
		if show_badge:
			projection["collectible_badge_id"] = item.id
			projection["edition_uid"] = row.get("edition_uid", 0)
			projection["reward_authorization"] = row.get("reward_authorization", "")
		if row.get("expired", false):
			projection["badge"] = "已过期"
		elif row.get("time_unavailable", false):
			projection["badge"] = "时间未确认"
	tile.setup(projection, -1, false, false, not row.is_empty() and row.uid == _selected)
	tile.set_meta("equipment_uid", str(row.get("uid", ""))) # 仅用于重绘后定位本次真实实例。
	tile.custom_minimum_size = Vector2(86, 96)
	if not in_slot:
		tile.enable_scrollable_selection(tile)
	tile.chosen.connect(_choose_tile, CONNECT_DEFERRED)
	if Global.mobile.enabled and not in_slot:
		var slot := Control.new() # GridContainer 只调整外壳，真实格子仍使用原生点击与滚动判断。
		slot.custom_minimum_size = Vector2(115, 122)
		slot.mouse_filter = Control.MOUSE_FILTER_PASS
		slot.set_meta("equipment_uid", tile.get_meta("equipment_uid"))
		tile.scale = Vector2.ONE * 1.27
		tile.position.x = 3
		slot.add_child(tile)
		return slot
	return tile

## 按真实 [param uid] 选中、展开详情并滚入视野；不会执行装备操作。
func focus_equipment(uid: String) -> bool:
	if not _rows.any(func(row: Dictionary) -> bool: return str(row.uid) == uid):
		return false
	_filter_slot = -1
	_filter_control.text = Global.localization.revision_text("ui.adventure.ui.player_panel_view.focus_equipment", "全部装备  ▾")
	_select(uid)
	_scroll_to_equipment.call_deferred(uid)
	return true

## 容器完成排版后定位 [param uid]；若期间刷新或切档，只查当前实际格子。
func _scroll_to_equipment(uid: String) -> void:
	if _selected != uid:
		return
	var scroll: ScrollContainer = _grid.get_parent() as ScrollContainer # 沿用原滚动容器，不创建第二份背包。
	if scroll == null:
		return
	for tile: Control in _grid.get_children(): # 当前网格按真实实例身份定位，不按排列序号猜测。
		if str(tile.get_meta("equipment_uid", "")) == uid:
			scroll.ensure_control_visible(tile)
			tile.grab_focus()
			return

## 接收 [param record] 的格子投影；等当前输入处理完再刷新，避免离树后继续消费同一输入。
func _choose_tile(record: Dictionary) -> void:
	_select(str(record.get("uid", "")))

## 选择 [param uid] 刷新详情和时装预览，不执行装备事务。
func _select(uid: String) -> void:
	_selected = uid
	_render_items()

## [param index] 为下拉索引，首项表示全部。
func _filter_changed(index: int) -> void:
	_filter_slot = index - 1
	_selected = ""
	_render_items()

## 把当前选择交给窗口控制器再次校验和提交。
func _toggle() -> void:
	if not _selected.is_empty():
		toggle_requested.emit(_selected)
