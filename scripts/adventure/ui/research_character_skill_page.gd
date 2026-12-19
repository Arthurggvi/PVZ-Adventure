## 研究所角色页的选项与图形报价。购买写入仍由宿主窗口交给档案事务。
extends Control

## 技能格仅翻译标题，保持原资源和角色成长状态。
const SkillText = preload("res://scripts/localization/skill_text.gd")

## 玩家按了此页的学习或升级按钮，宿主使用当前选项走正式保存流程。
signal purchase_requested

## 研究所的原始贴图和版式。
const Art = preload("res://scripts/adventure/ui/inventory_skin.gd")
## 背包中真实的专属晶石贴图和色泽。
const ItemArt = preload("res://scripts/adventure/ui/inventory_item_art.gd")
## 三个羊皮纸区域和操作栏共用研究所的设计坐标。
const Layout = preload("res://scripts/adventure/ui/research_panel_skin.gd")
## 原生选项及其木框、小章、等级图形。
const Tile = preload("res://scripts/adventure/ui/research_growth_tile.gd")
## 内容和操作按钮共享的图章。
const Glyph = preload("res://scripts/adventure/ui/research_growth_glyph.gd")
## 选中技能的数值对比和完整说明。
const Readout = preload("res://scripts/adventure/ui/research_growth_readout.gd")
## 真实交易成功后从钱包飞向技能的晶石效果。
const Motion = preload("res://scripts/adventure/ui/research_growth_motion.gd")
## 用于选角的轻量头像路径；整幅立绘只由当前角色装配。
const AVATAR_ROOT := "res://assets/adventure/ui/player/outfit_icons/"
## 让培养页和试穿页共享同一套外观待机表现。
const PortraitArt := preload("res://scripts/adventure/ui/player_portrait_art.gd")
## 全档共用的羊皮纸墨色。
const INK := Color("382719")
## 角色页内关闭、无报价或正在保存时只保留当前显示。
var _busy: bool = false
## 当前有效档案服务，失效时撤下上一档的按钮。
var _service: CharacterSkillResearch
## 目前可培养的角色名单与出战标记。
var _characters: Array[StringName] = []
## 此档当前装配的角色。
var _equipped: StringName
## 当前出战的外观，切换皮肤时刷新同一角色的图标和立绘。
var _equipped_outfit: StringName
## 所选角色的稳定身份。
var _character_id: StringName
## 所选技能的目录身份。
var _skill_id: StringName
## 已读取立绘和原技能的时装身份。
var _prepared_outfit: StringName
## 上一轮显示过的技能，区分选中切换和交易重绘。
var _shown_skill: StringName
## 当前展示的三个主动及两个被动。
var _skills: Array[Dictionary] = []
## 当前角色的初始技能资源及其原版演出立绘。
var _original: CharacterSkillDefinition
## 当前选中角色的专属主动定义，换角时释放其图标与立绘引用。
var _skill_definitions: Dictionary[StringName, CharacterSkillDefinition] = {}
## 供点击验证的实时材料报价。
var _offer: Dictionary = {}
## 按实际档案身份构成的头像格。
var _roles: Dictionary[StringName, Tile] = {}
## 技能区的五个原生按钮。
var _skill_tiles: Array[Tile] = []
## 头像滚动区内的三列网格。
var _gallery: GridContainer
## 滚动区在打开时让默认出战头像可见。
var _gallery_scroll: ScrollContainer
## 左边用来展示真实角色立绘的铜框。
var _hero: Control
## 服装和角色名同属一张可进场的内页。
var _portrait_layer: Control
## 原版技能立绘，始终保持等比居中，不参与整景材质和裁切。
var _portrait: TextureRect
## 整景时装专用画面，与原版立绘共享入场动画和名字牌。
var _outfit_portrait: TextureRect
## 角色名是左栏唯一常驻文字。
var _portrait_caption: Label
## 仅在角色变更时使用的短入场动画。
var _portrait_motion: Tween
## 用于映射当前角色的高光，消费时沿用晶石色。
var _tone := Color("d5a65e")
## 当前技能的详情与数值组件。
var _readout: Readout
## 无有效档案时唯一需要显示的提示。
var _empty: Label
## 晶石余额及费用所在的确认栏。
var _footer: Control
## 属于所选角色的币种图标。
var _wallet_icon: TextureRect
## 背包实际可用数量。
var _wallet_quantity: Label
## 用交叉图章表达晶石不足。
var _missing: ResearchGrowthGlyph
## 单份费用，与真实确认行为显示在同一按钮中。
var _action: TextureButton
## 学习、升级、满级以不同符号区分。
var _action_mark: ResearchGrowthGlyph
## 确认动词只保留两个字。
var _action_verb: Label
## 对应给出费用的晶石图标。
var _cost_icon: TextureRect
## 本次报价需要的枚数。
var _cost_label: Label
## 成交时的图章高光与晶石飞行。
var _motion: Motion

## 三栏共享原有研究所内容区，轻量资源只在进入角色页时创建。
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Layout.DESIGN
	_build_hero()
	_build_skills()
	_readout = Readout.new()
	_readout.position = Layout.INFO_REGION.position + Vector2(19, 22)
	_readout.size = Layout.INFO_REGION.size - Vector2(38, 44)
	add_child(_readout)
	_empty = Art.label(self, Global.localization.revision_text("ui.adventure.ui.research_character_skill_page._ready", "暂无可培养角色"), Layout.INFO_REGION.get_center() - Vector2(190, 27), Vector2(380, 54), 32)
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_build_footer()
	_motion = Motion.new()
	_motion.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_motion.size = size
	_motion.hide()
	add_child(_motion)
	modulate.a = 0.62
	create_tween().tween_property(self, "modulate:a", 1.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

## 以当前 [param service] 更新档案，复用同一批角色与技能节点。
func render(service: CharacterSkillResearch) -> void:
	var roles: Array[StringName] = service.characters() if service != null else [] # 失效档案只有空态。
	var outfit := service.equipped_outfit() if service != null else &"" # 同角色换装也会使预览失效。
	var equipped := EquipmentCatalog.role_for(outfit) # 由同一份有效装备读取出战徽记，避免重复检查时效。
	if _service != service or _characters != roles or _equipped != equipped or _equipped_outfit != outfit:
		if _service != service:
			_character_id = &""
			_skill_id = &""
			_motion.stop()
		_service = service
		_characters = roles
		_equipped = equipped
		_equipped_outfit = outfit
		_render_roster()
	_render_choice()

## 供宿主用同一报价版本提交购买，选择副本与显示数据隔离。
func selection() -> Dictionary:
	var snapshot: Dictionary = _offer.duplicate() # 对比传入角色及技能后，宿主才执行交易。
	snapshot["character_id"] = _character_id
	snapshot["skill_id"] = _skill_id
	return snapshot

## 如当前打开了技能说明，先收起说明并返回 true。
func close_skill_details() -> bool:
	return _readout.close_details()

## [param value] 为当前确认栏是否锁定，防止保存或退出期间重复点击。
func set_busy(value: bool) -> void:
	_busy = value
	_action.disabled = value or not _offer.get("ready", false)

## [param choice] 已保存成功后，让晶石飞向该技能并点亮所得的等级。
func show_purchase(choice: Dictionary) -> void:
	if choice.character_id != _character_id or choice.skill_id != _skill_id:
		return
	for index: int in _skills.size(): # 将飞行目标绑定到本次完成交易的具体铭牌。
		if _skills[index].id == _skill_id:
			var tile: Tile = _skill_tiles[index] # 只有当前技能获取动作。
			var local_from: Transform2D = get_global_transform().affine_inverse() # 消去研究所随窗口缩放的坐标。
			_motion.play_transfer(local_from * _wallet_icon.get_global_rect().get_center(),
				tile, _wallet_icon.texture,
				_wallet_icon.self_modulate, _tone, _light_rank.bind(tile))
			return

## 只在当前技能仍可见时点亮 [param tile] 与右侧新刻度。
func _light_rank(tile: Tile) -> void:
	tile.emphasize_gain()
	_readout.emphasize_gain()

## 左栏的放大立绘与六枚可见头像共用一个独立滚动区。
func _build_hero() -> void:
	var area: Rect2 = Layout.SELECTION_REGION.grow(-21.0) # 铜框保留外层羊皮纸留白。
	_hero = Control.new()
	_hero.name = "GrowthPortrait"
	_hero.position = area.position
	_hero.size = Vector2(area.size.x, 354)
	_hero.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hero.clip_contents = true
	_hero.draw.connect(_draw_hero)
	add_child(_hero)
	_portrait_layer = Control.new()
	_portrait_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait_layer.size = _hero.size
	_portrait_layer.pivot_offset = _hero.size * 0.5
	_hero.add_child(_portrait_layer)
	_portrait = Art.image(_portrait_layer, "", Vector2(8, -2), Vector2(area.size.x - 16.0, 350))
	_outfit_portrait = Art.image(_portrait_layer, "", Vector2(5, 5), _hero.size - Vector2(10, 10))
	var plaque := StyleBoxFlat.new() # 真实角色名处的阴影与金边保持阅读对比度。
	plaque.bg_color = Color("2b281ded")
	plaque.border_color = Color("b98a51")
	plaque.set_border_width_all(2)
	plaque.set_corner_radius_all(15)
	_portrait_caption = Art.label(_portrait_layer, "", Vector2(25, 293), Vector2(area.size.x - 50.0, 50), 34, Color("fff0bf"))
	_portrait_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_portrait_caption.add_theme_stylebox_override("normal", plaque)
	_portrait_caption.add_theme_color_override("font_shadow_color", Color("1a120d"))
	_gallery_scroll = ScrollContainer.new() # 本机滚轮、手柄焦点和手机拖动使用引擎原生行为。
	_gallery_scroll.name = "GrowthRoster"
	_gallery_scroll.position = area.position + Vector2(0, 368)
	_gallery_scroll.size = Vector2(area.size.x, area.size.y - 364.0)
	_gallery_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_gallery_scroll.follow_focus = true
	add_child(_gallery_scroll)
	_gallery = GridContainer.new()
	_gallery.columns = 3
	_gallery.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_gallery.add_theme_constant_override("h_separation", 10)
	_gallery.add_theme_constant_override("v_separation", 11)
	_gallery_scroll.add_child(_gallery)

## 技能格的两层结构以形状、两个短类名及位置分组。
func _build_skills() -> void:
	var area: Rect2 = Layout.WORK_REGION.grow(-24.0) # 技能盘与左右栏对齐。
	_section_badge(area.position + Vector2(0, 3), area.size.x, "主动", Glyph.Kind.BOLT, Color("ffe29c"))
	_section_badge(area.position + Vector2(0, 297), area.size.x, "被动", Glyph.Kind.SHIELD, Color("cde8ac"))
	var group := ButtonGroup.new() # 鼠标、触摸和键盘仍使用原生选项。
	var card_width: float = 202.0 # 三张主动牌在研究所原栏内完整展示。
	for index: int in range(CharacterSkillRoster.SKILL_COUNT): # 顺序与角色目录一致。
		var active: bool = index < CharacterSkillRoster.ACTIVE_COUNT # 上三张、下两张居中。
		var slot: int = index if active else index - CharacterSkillRoster.ACTIVE_COUNT # 组内位置。
		var tile := Tile.new() # 五个铜章固定存在，选择只替换内容。
		tile.button_group = group
		tile.position = area.position + Vector2((219.0 if active else 225.0) * slot + (6.0 if active else 111.5),
			64.0 if active else 358.0)
		tile.size = Vector2(card_width, 211)
		tile.pressed.connect(_choose_skill.bind(index))
		add_child(tile)
		_skill_tiles.append(tile)

## 在 [param at] 处绘制 [param width] 宽的小分栏，令 [param emblem] 与 [param title] 强化类别语义。
## [param tone] 为暖金主动或浅绿被动，仅用于表现。
func _section_badge(at: Vector2, width: float, title: String, emblem: Glyph.Kind, tone: Color) -> void:
	var bar: NinePatchRect = Art.panel(self, "panels/wood_ninepatch.png", at, Vector2(width, 49), 16) # 与研究所操作栏同木材。
	var left: float = width * 0.5 - 62.0 # 小章与两个字组成一组，居中对齐。
	Glyph.mount(bar, Rect2(left, 5, 39, 39), emblem, tone)
	var label: Label = Art.label(bar, title, Vector2(left + 45.0, 0), Vector2(86, 49), 29, Color("fff0be")) # 确保不了解图章也能辨认。
	label.add_theme_color_override("font_shadow_color", Color("352317"))

## 复用绿金按钮与木质钱包，在同一眼动线上对比余额和费用。
func _build_footer() -> void:
	_footer = Control.new()
	_footer.name = "GrowthFooter"
	_footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_footer.size = Layout.DESIGN
	add_child(_footer)
	var wallet_rect := Rect2(1192, 908, 274, 66) # 余额紧邻右侧确认按钮。
	var wallet: NinePatchRect = Art.panel(_footer, "buttons/action_neutral_normal.png", wallet_rect.position, wallet_rect.size, 20)
	wallet.mouse_filter = Control.MOUSE_FILTER_PASS # 允许查询材料名，钱包自身没有点击交易。
	_wallet_icon = Art.image(wallet, "", Vector2(17, 5), Vector2(55, 55))
	_wallet_quantity = Art.label(wallet, "", Vector2(84, 2), Vector2(164, 61), 38, Color("fff0c6"))
	_wallet_quantity.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_wallet_quantity.add_theme_color_override("font_shadow_color", Color("3d291c"))
	_missing = Glyph.mount(wallet, Rect2(49, 31, 29, 29), Glyph.Kind.CROSS, Color("ffb58d"))
	_action = Art.button(_footer, "buttons/action_confirm", Layout.ACTION_REGION.position, Layout.ACTION_REGION.size, purchase_requested.emit)
	_action.name = "GrowthPurchase"
	_action.texture_disabled = Art.texture("buttons/action_confirm_disabled.png")
	_action.texture_focused = Art.texture("buttons/action_confirm_hover.png")
	_action.focus_mode = Control.FOCUS_ALL
	_action_mark = Glyph.mount(_action, Rect2(13, 21, 40, 40), Glyph.Kind.UNLOCK)
	_action_verb = Art.label(_action, "", Vector2(57, 9), Vector2(91, 64), 32, Color("fff1bd"))
	_action_verb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_action_verb.add_theme_color_override("font_shadow_color", Color("2f301b"))
	_cost_icon = Art.image(_action, "", Vector2(151, 21), Vector2(40, 40))
	_cost_label = Art.label(_action, "", Vector2(195, 10), Vector2(64, 62), 32, Color("fff1bd"))
	_cost_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_cost_label.add_theme_color_override("font_shadow_color", Color("2f301b"))

## 按真实持有的角色更新头像，保留能继续操作的选择。
func _render_roster() -> void:
	for child: Node in _gallery.get_children(): # 切档时必须立即释放旧档案的入口。
		_gallery.remove_child(child)
		child.queue_free()
	_roles.clear()
	if not _characters.has(_character_id):
		_character_id = _equipped if _characters.has(_equipped) else (_characters[0] if not _characters.is_empty() else &"")
		_skill_id = &""
	var group := ButtonGroup.new() # 图形名单仍支持键盘单选和焦点。
	for id: StringName in _characters: # 只准备轻量头像，当前角色的全身立绘另由技能资源提供。
		var character: Dictionary = CharacterSkillRoster.CHARACTERS[id] # 名称和专属色均取目录。
		var tile := Tile.new() # 三列头像和超过两行时的垂直滚动。
		tile.name = "GrowthRole_%s" % id
		tile.custom_minimum_size = Vector2(110, 110)
		tile.button_group = group
		tile.pressed.connect(_choose_role.bind(id))
		_gallery.add_child(tile)
		var outfit := _equipped_outfit if id == _equipped else id # 不新增重复的皮肤培养格。
		tile.show_role(character.name, _avatar(outfit), character.tint, id == _equipped)
		_roles[id] = tile
	_scroll_to_selected_role.call_deferred()

## 布局更新后滚到已选头像，确保列表较长时仍能看到高亮出处。
func _scroll_to_selected_role() -> void:
	var tile: Tile = _roles.get(_character_id) # 延迟期间可能已换档，按此刻的名单重新取目标。
	if is_instance_valid(tile):
		_gallery_scroll.ensure_control_visible(tile)

## 只定位已拥有且使用晶石的角色 [param id]；成功返回 true，不替玩家学习技能。
func focus_character(id: StringName) -> bool:
	if _busy or id not in _characters:
		return false
	_choose_role(id)
	_scroll_to_selected_role.call_deferred()
	return true

## 点击头像 [param id] 时切换角色并选中其初始技能。
func _choose_role(id: StringName) -> void:
	if _busy or id == _character_id:
		return
	_character_id = id
	_skill_id = &""
	_motion.stop()
	SoundManager.play_other_SFX(&"tap")
	_render_choice()

## 点击 [param index] 对应的技能，未学技能也能打开报价。
func _choose_skill(index: int) -> void:
	if _busy or index >= _skills.size() or _skills[index].id == _skill_id:
		return
	_skill_id = _skills[index].id
	_motion.stop()
	SoundManager.play_other_SFX(&"tap")
	_render_choice()

## 从真实档案的角色与技能选择生成图形视图和可提交报价。
func _render_choice() -> void:
	var outfit := _equipped_outfit if _character_id == _equipped else _character_id # 预览身份与选中的培养角色分开。
	if _prepared_outfit != outfit:
		_prepared_outfit = outfit
		_skills = CharacterSkillRoster.skills_for(outfit)
		_original = CharacterSkillCatalog.original_for(outfit)
		_skill_definitions.clear()
		for spec: Dictionary in _skills: # 只查该角色需要的独立资源，通用技能没有独立定义。
			var definition: CharacterSkillDefinition = CharacterSkillCatalog.authored_for(spec, _original) # 与战斗装配共用来源。
			if definition != null:
				_skill_definitions[spec.id] = definition
		_present_portrait()
	if _skill_id.is_empty() and not _skills.is_empty():
		_skill_id = _skills[0].id
	for id: StringName in _roles: # 描边高亮与当前角色保持一致。
		_roles[id].select_visual(id == _character_id)
	for index: int in _skill_tiles.size(): # 原生节点复用固定的五个位置。
		var tile: Tile = _skill_tiles[index] # 当前槽位可能随档案失效而隐藏。
		tile.visible = index < _skills.size()
		if tile.visible:
			var spec: Dictionary = _skills[index] # 成长定义已按主动和被动排序。
			var definition: CharacterSkillDefinition = _skill_definitions.get(spec.id) # 专属主动直接显示战斗用图。
			var passive: bool = spec.trigger != CharacterSkillRoster.Trigger.ACTIVE # 被动统一采用氧化铜绿。
			var tile_name := StringName("GrowthSkill_%s" % spec.id) # 跨角色时物理格才改绑。
			if tile.name != tile_name:
				tile.clear_gain()
				tile.name = tile_name
			tile.show_skill(SkillText.display_name(str(spec.id), definition.display_name if definition != null else str(spec.get("name", ""))),
				Glyph.for_effect(spec.effect), CharacterSkillCatalog.preview_icon(spec, definition),
				Color("add292") if passive else Color("edbd68"), _service.rank_for(spec), passive)
			tile.select_visual(spec.id == _skill_id)
	_offer = _service.quote(_character_id, _skill_id) if _service != null else {}
	_readout.present(_offer, _skill_definitions.get(_skill_id), _tone, _shown_skill != _skill_id)
	_shown_skill = _skill_id
	_empty.visible = _characters.is_empty()
	_hero.visible = not _empty.visible
	_render_footer()

## 让当前装扮从画框底部浮入。研究所独立取景，避免把战斗动画当作横幅。
func _present_portrait() -> void:
	if _portrait_motion != null:
		_portrait_motion.kill()
	var role: Dictionary = CharacterSkillRoster.CHARACTERS.get(_character_id, {}) # 唯一角色名和专属色。
	_tone = role.get("tint", Color("d5a65e"))
	var outfit := EquipmentCatalog.definition(_prepared_outfit) if _prepared_outfit in EquipmentCatalog.CITY_LIFE else null # 装扮缺失时仍可显示原技能立绘。
	# 两种构图各自持有固定的画框和采样方式。切走只释放贴图，不让普通角色依赖时装脚本清场。
	_portrait.visible = outfit == null
	_outfit_portrait.visible = outfit != null
	if outfit != null:
		_portrait.texture = null
		PortraitArt.show_city(_outfit_portrait, outfit, PortraitArt.View.RESEARCH)
	else:
		_outfit_portrait.texture = null
		_portrait.texture = _original.cut_in_portrait if _original != null else null
	_portrait_caption.text = str(role.get("name", ""))
	_hero.queue_redraw()
	_portrait_layer.position = Vector2(0, 12)
	_portrait_layer.modulate.a = 0.24
	_portrait_motion = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_portrait_motion.tween_property(_portrait_layer, "position:y", 0.0, 0.25)
	_portrait_motion.tween_property(_portrait_layer, "modulate:a", 1.0, 0.24)

## 当前报价、货币种类和操作三态均由正式服务决定。
func _render_footer() -> void:
	_footer.visible = _offer.has("spec")
	if not _footer.visible:
		return
	var item: String = _offer.crystal_id # 同一币种展示在钱包及操作按钮。
	var uri: String = ItemArt.icon_uri(item) # 背包图形由现有物品美术目录解析。
	var material: Texture2D = Art.texture(uri) # 所有角色共用同一底图。
	var icon_tint: Color = ItemArt.tint(item) # 余额、费用和消费演出使用同一图标色。
	var quantity: String = str(_offer.balance) # 保留数量的精确读数。
	var learning: bool = _offer.rank == 0 # 打开的锁与升级箭头无需段落说明。
	var full: bool = _offer.cost == 0 # 满级以刻度全亮和勾号表现。
	var short: bool = _offer.balance < _offer.cost # 余额不足时两处都用交叉图章，不依赖颜色判断。
	_missing.visible = short
	_wallet_icon.texture = material
	_wallet_icon.self_modulate = icon_tint
	var wallet: Control = _wallet_icon.get_parent() as Control # 鼠标可查询专属材料身份。
	wallet.tooltip_text = str(ItemRegistry.get_item_definition(item).get("name", item))
	_fit_footer_text(_wallet_quantity, quantity, 38)
	_action_mark.position.x = 114.0 if full else 13.0
	var mark: Glyph.Kind = Glyph.Kind.UNLOCK if learning else Glyph.Kind.CHEVRON # 正常从打开的锁切到升级箭头。
	var ink := Color("fff0ba") # 可确认时与绿色铜框共用暖金。
	if full:
		mark = Glyph.Kind.CHECK
		ink = Color("e0eab5")
	elif short:
		mark = Glyph.Kind.CROSS
		ink = Color("ffbb92")
	_action_mark.set_glyph(mark, ink)
	var verb: String = Global.localization.revision_text("ui.adventure.ui.research_character_skill_page._render_footer", "学习") if learning else Global.localization.revision_text("ui.adventure.ui.research_character_skill_page._render_footer", "升级") # 真实购买动词与不足状态分离。
	var caption: String = Global.localization.revision_text("ui.adventure.ui.research_character_skill_page._render_footer", "不足") if short else verb # 禁用原因无需长按或鼠标悬停即可辨认。
	_fit_footer_text(_action_verb, "" if full else caption, 32)
	_cost_icon.texture = material
	_cost_icon.self_modulate = icon_tint
	_cost_icon.visible = not full
	_fit_footer_text(_cost_label, "" if full else str(_offer.cost), 32)
	_action_verb.add_theme_color_override("font_color", ink)
	_cost_label.add_theme_color_override("font_color", ink)
	_action.disabled = _busy or not _offer.ready
	_action.tooltip_text = str(_offer.message)
	_action.accessibility_name = Global.localization.revision_text("ui.adventure.ui.research_character_skill_page._render_footer", "技能已满级") if full else verb + Global.localization.revision_text("ui.adventure.ui.research_character_skill_page._render_footer", "技能")
	_action.accessibility_description = Global.localization.revision_text("ui.adventure.ui.research_character_skill_page._render_footer", "%s，持有 %d 枚，本次需要 %d 枚。%s") % [
		wallet.tooltip_text, _offer.balance, _offer.cost, _offer.message]

## 按 [param label] 的实际主题字体测量 [param value]，从 [param preferred] 字号向下适配固定栏位。
## 保留全部数字和译文，不依赖固定字符数猜测宽度；仅报价刷新时计算。
static func _fit_footer_text(label: Label, value: String, preferred: int) -> void:
	var face: Font = label.get_theme_font("font") # 使用真实绘制字体，包括语言回退字形。
	var available: float = maxf(1.0, label.size.x - 4.0) # 为字形边缘和阴影保留余量。
	var fitted: int = preferred # 优先保持原版字号。
	while fitted > 1 and face.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, fitted).x > available:
		fitted -= 1
	label.add_theme_font_size_override("font_size", fitted)
	label.text = value

## 为时装 [param id] 解析头像；皮肤与档案框共用同一张裁切，原版角色读原有缩略图。
static func _avatar(id: StringName) -> Texture2D:
	if EquipmentCatalog.role_for(id) != id:
		return EquipmentCatalog.definition(id).icon
	return Art.texture(AVATAR_ROOT + String(id) + ".png")

## 左栏铜框的暗面与放射光复用温室里原有的暖绿、蜜金和阴影。
func _draw_hero() -> void:
	var extent: Vector2 = _hero.size # 绘制限制在立绘框内。
	var style := StyleBoxFlat.new() # 保留外角压深、边沿提亮的原纸面语言。
	style.bg_color = Color("302c20")
	style.border_color = Color("997448")
	style.set_corner_radius_all(19)
	style.set_border_width_all(4)
	_hero.draw_style_box(style, Rect2(Vector2.ZERO, extent))
	var center := Vector2(extent.x * 0.5, 158) # 光心位于胸像上方，避免遮暗眼睛。
	for i: int in range(12): # 少量半透明同心层形成柔和光晕，无需额外大纹理。
		var radius: float = 148.0 - i * 8.5 # 从外沿往内逐渐加亮。
		_hero.draw_circle(center, radius, Color(_tone.lerp(Color("71592d"), 0.60), 0.041), true, -1.0, true)
	_hero.draw_arc(center, 127.0, PI * 0.96, PI * 2.04, 36, Color("d8ab6750"), 2.0, true)
	_hero.draw_arc(center, 113.0, PI * 0.95, PI * 2.05, 36, Color("c497623b"), 2.0, true)
	for x: float in [20.0, extent.x - 20.0]: # 裱框铆钉与研究所外框呼应。
		_hero.draw_circle(Vector2(x, 19), 3.4, Color("d5a671"), true, -1.0, true)
