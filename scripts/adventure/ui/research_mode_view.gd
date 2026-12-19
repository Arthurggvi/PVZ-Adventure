## Work-area widgets for upgrade and promotion; selection only, no business mutations.
extends RefCounted

## 选中转职的展示语言不进入报价或事务。
const PromotionText = preload("res://scripts/localization/promotion_text.gd")
const Art = preload("res://scripts/adventure/ui/inventory_skin.gd")
## 转职技能标题与背包名称共用文字配色。
const ItemName = preload("res://scripts/adventure/ui/item_name_style.gd")
## 信息区文字与三个面板使用同一套边界。
const Layout = preload("res://scripts/adventure/ui/research_panel_skin.gd")
## 槽位组件负责复用背包格并派发点击。
const Slots = preload("res://scripts/adventure/ui/research_slot_view.gd")
## 合成产物与工作槽共用植物悬停预览。
const Face = preload("res://scripts/adventure/ui/research_card_face.gd")
## 槽位类型与当前选择状态。
const Picker = preload("res://scripts/adventure/ui/research_slot_picker.gd")
## 耗材槽数量与强化规则一致。
const Enhancement = preload("res://scripts/adventure/research/research_enhancement_rules.gd")
## 战斗与强化预览共用的星级加成。
const Growth = preload("res://scripts/adventure/adventure_plant_growth_catalog.gd")
## 这些植物通过爆炸组件或炮弹使用战斗伤害倍率；寒冰菇的冻结不消耗该倍率。
const BLAST_PLANTS := [CharacterRegistry.PlantType.P003CherryBomb, CharacterRegistry.PlantType.P005PotatoMine,
	CharacterRegistry.PlantType.P016DoomShroom, CharacterRegistry.PlantType.P021Jalapeno, CharacterRegistry.PlantType.P048CobCannon]
## 不挂通用 AttackComponent、由植物脚本直接结算或自建投射物的伤害来源。
## 仅声明强化预览展示项；实际星级倍率统一由出战配方应用。
const CUSTOM_ATTACK_PLANTS: Array[int] = [
	CharacterRegistry.PlantType.P007Chomper,
	CharacterRegistry.PlantType.P018Squash,
	CharacterRegistry.PlantType.P020TangleKelp,
	CharacterRegistry.PlantType.P022Caltrop,
	CharacterRegistry.PlantType.P047SpikeRock,
	CharacterRegistry.PlantType.P050LightningReed,
	CharacterRegistry.PlantType.P051Bloomerang,
	CharacterRegistry.PlantType.P052ElectricPeashooter,
	CharacterRegistry.PlantType.P053HeathSeeker,
	CharacterRegistry.PlantType.P054Dandelion,
	CharacterRegistry.PlantType.P055Snapdragon,
]

## 转职工作槽按原始宽高的 60% 绘制。
const PROMOTION_SLOT_SCALE: float = 0.60

## 在 [param parent] 的 [param pos] 和 [param dimensions] 内展示 [param type_id] 的合成产物。
## 有效产物可悬停查看基础卡牌，空槽显示占位图。
static func plant(owner: Control, parent: Control, type_id: int, pos: Vector2, dimensions: Vector2) -> void:
	Art.image(parent, "slots/plant_slot_normal.png", pos, dimensions)
	if not PlantCardInstance.is_plant_type(type_id):
		Art.image(parent, "slots/empty_plant_symbol.png", pos + dimensions * 0.22, dimensions * 0.55)
		return
	var target := Control.new()
	target.position = pos
	target.size = dimensions
	target.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(target)
	var record := {"plant_type": type_id}
	owner.visual_queue.enqueue(target, Face.paths(record), _draw_plant.bind(target, record))

static func _draw_plant(target: Control, record: Dictionary) -> void:
	var dimensions: Vector2 = target.size * 0.88
	Face.mount(target, record, Rect2((target.size - dimensions) * 0.5, dimensions))
	Slots.register_hover(target, record)

## 用 [param preview] 绘制强化信息，在 [param parent] 以 [param picker] 和 [param inventory] 展示可选工作槽。
## [param owner] 接收主卡、耗材、花盆、肥料和生长剂的槽位交互；[param coin_balance] 用于价格提示。
static func upgrade(owner: Control, work: Control, parent: Control, preview: Dictionary,
		picker: Picker, inventory: AdventureInventoryService, coin_balance: int, refresh_info: bool) -> void:
	var pot_required: int = int(preview.get("pot_required", 0)) # 报价按目标星级给出的保护用量。
	# 上排四槽按宽度缩放到与下排三张耗材卡接近的显示尺寸。
	var tool_scale: float = 0.92
	Slots.work(owner, work, "upgrade", picker, inventory, Picker.Slot.POT,
		Slots.work_cell(4, 2, 0, tool_scale), 0, pot_required)
	Slots.work(owner, work, "upgrade", picker, inventory, Picker.Slot.MAIN_CARD,
		Slots.work_cell(4, 2, 1, tool_scale))
	Slots.work(owner, work, "upgrade", picker, inventory, Picker.Slot.FERTILIZER,
		Slots.work_cell(4, 2, 2, tool_scale))
	Slots.work(owner, work, "upgrade", picker, inventory, Picker.Slot.GROWTH_AGENT,
		Slots.work_cell(4, 2, 3, tool_scale))
	for index: int in range(Enhancement.MAX_MATERIAL_CARDS):
		Slots.work(owner, work, "upgrade", picker, inventory, Picker.Slot.MATERIAL_CARD,
			Slots.work_cell(3, 2, index + 3, Slots.COMPACT_SLOT_SCALE), index)
	if not refresh_info:
		return
	var bounds: Rect2 = Layout.INFO_REGION.grow(-42.0) # 概率、效果和价格沿同一内边距对齐。
	var chance: Variant = preview.get("chance") # 缺少有效材料时没有概率报价。
	var probability_text := "概率：—" # 未知时显示占位，不显示虚构的零概率。
	var probability_color := Color("382719") # 未知概率沿用普通文字色。
	if chance != null:
		var rate: float = float(chance) # 服务返回 0 到 1，颜色按概率阈值判断。
		if not str(preview.get("growth_agent", "")).is_empty():
			probability_text = "概率：100%（生长剂保底）"
		else:
			probability_text = "概率：%.2f%%" % (rate * 100.0)
		if rate < 0.30:
			probability_color = Color("a32824")
		elif rate < 0.60:
			probability_color = Color("965900")
		else:
			probability_color = Color("286838")
	Art.label(parent, probability_text, bounds.position, Vector2(bounds.size.x, 52), 32, probability_color)
	_divider(parent, bounds.position + Vector2(0, 72), bounds.size.x)
	var plant_type: int = int(preview.get("type", 0)) # 没有主卡时不显示星级效果。
	if PlantCardInstance.is_plant_type(plant_type):
		var stars: int = int(preview.stars) # 当前主卡的实际星级，包括零星。
		var next_star: int = int(preview.target_star) # 已封顶时等于当前星级。
		var effects := Control.new() # 本次选卡的属性区，重绘或换卡时旧目标随之失效。
		effects.position = bounds.position + Vector2(0, 105)
		effects.size = Vector2(bounds.size.x, 260)
		effects.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(effects)
		_draw_star_effects(effects, plant_type, stars, next_star)
		if next_star > stars:
			# 沿用实际结算规则预览失败后的星级，选定主卡后即可提示风险。
			var failure_star: int = Enhancement.result_star(stars, false, bool(preview.get("use_pot", false)))
			if failure_star < stars and (chance == null or float(chance) < 1.0):
				_star_loss_warning(parent, bounds, stars - failure_star)
	price(parent, bounds, int(preview.get("fee", Enhancement.COST)), coin_balance)

## 在 [param parent] 的 [param bounds] 内、价格上方提示失败将掉 [param stars_lost] 星。
static func _star_loss_warning(parent: Control, bounds: Rect2, stars_lost: int) -> void:
	var note: Label = Art.label(parent, Global.localization.revision_text("ui.adventure.ui.research_mode_view._star_loss_warning", "未使用育苗花盆，失败将掉 %d 星") % stars_lost,
		Vector2(bounds.position.x, bounds.end.y - 118), Vector2(bounds.size.x, 52),
		26, Color("74391f")) # 与价格左对齐，在星级效果下方独立成行。
	var style := StyleBoxFlat.new() # 半透明赭色保留羊皮纸纹理，左侧细边标出风险。
	style.bg_color = Color("aa62252e")
	style.border_color = Color("9b542c")
	style.border_width_left = 4
	style.set_corner_radius_all(6)
	style.content_margin_left = 16.0
	style.content_margin_right = 16.0
	note.add_theme_stylebox_override("normal", style)

## 直接读取构建阶段从战斗场景提取的属性标志；星级倍率仍由 Growth 提供。
static func _draw_star_effects(parent: Control, plant_type: int, stars: int, next_star: int) -> void:
	var stats: Dictionary[String, String] = _star_stat_labels(plant_type)
	_star_effect(parent, plant_type, stars, stats, Vector2.ZERO, parent.size.x, Color("382719"))
	if next_star > stars:
		_star_effect(parent, plant_type, next_star, stats, Vector2(0, 140), parent.size.x, Color("24558c"))

static func _star_stat_labels(plant_type: int) -> Dictionary[String, String]:
	var labels: Dictionary[String, String] = {}
	var flags: Dictionary = Face.traits(plant_type)
	var has_attack: bool = flags.get("attack", false)
	var produces_sun: bool = flags.get("sun", false)
	if plant_type in BLAST_PLANTS:
		labels["damage"] = "爆炸伤害"
	elif has_attack or plant_type in CUSTOM_ATTACK_PLANTS:
		labels["damage"] = "伤害"
	labels["max_health"] = "生命"
	if produces_sun:
		labels["sun_production_rate"] = "后续产阳光频率"
	return labels

## 在 [param parent] 的 [param pos] 展示 [param plant_type]、[param stars] 对应的 [param stats]，按 [param width] 换行并使用 [param color]。
static func _star_effect(parent: Control, plant_type: int, stars: int, stats: Dictionary[String, String], pos: Vector2, width: float, color: Color) -> void:
	var modifiers: Dictionary = Growth.modifiers(stars, plant_type) # 与战斗读取同一套物种成长数据。
	var summary: String = "%d星效果：基础属性" % stars # 零星没有星级加成。
	if not modifiers.is_empty():
		var effects := PackedStringArray() # 只列出当前植物实际用到的加成。
		for stat: String in stats: # 使用同一成长表中的百分比。
			if modifiers.has(stat):
				effects.append("%s +%.2f%%" % [stats[stat], float(modifiers[stat].percent) * 100.0])
		if not effects.is_empty():
			summary = "%d星效果：%s" % [stars, "、".join(effects)]
		else:
			summary = "%d星效果：无属性加成" % stars
	var label: Label = Art.label(parent, summary, pos, Vector2(width, 120), Global.mobile.font_size(25, 28, 32), color) # 长百分比也可换行显示。
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	if Global.mobile.enabled:
		label.mouse_filter = Control.MOUSE_FILTER_STOP
		Global.mobile.reading.watch(label, func() -> void:
			Global.mobile.reading.show_text(label, Slots.Data.plant_name(plant_type), label.text))

## 在 [param parent] 的 [param bounds] 底部显示报价 [param fee]，仅当 [param coin_balance] 不足时标红。
static func price(parent: Control, bounds: Rect2, fee: int, coin_balance: int) -> void:
	var color: Color = Color("a32824") if coin_balance < fee else Color("382719") # 材料不足不影响价格颜色。
	Art.label(parent, "$%d" % fee, Vector2(bounds.position.x, bounds.end.y - 52), Vector2(bounds.size.x, 52), 32, color)

## 在 [param parent] 的 [param pos] 绘制宽 [param width] 像素的面板分割线。
static func _divider(parent: Control, pos: Vector2, width: float) -> void:
	var line := ColorRect.new() # 羊皮纸信息区共用的细线。
	line.position = pos
	line.size = Vector2(width, 2)
	line.color = Color("997749")
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(line)

## 根据 [param preview] 展示下一阶转职，在 [param parent] 放置 [param picker] 与 [param inventory] 对应的主卡和书槽。
## [param owner] 接收槽位交互，分支由左侧选择区填入；[param coin_balance] 用于显示价格颜色。
static func promotion(owner: Control, work: Control, parent: Control, preview: Dictionary,
		picker: Picker, inventory: AdventureInventoryService, coin_balance: int, refresh_info: bool) -> void:
	Slots.work(owner, work, "promotion", picker, inventory, Picker.Slot.MAIN_CARD,
		Slots.work_cell(2, 1, 0, PROMOTION_SLOT_SCALE))
	Slots.work(owner, work, "promotion", picker, inventory, Picker.Slot.PROMOTION_BOOK,
		Slots.work_cell(2, 1, 1, PROMOTION_SLOT_SCALE))
	if not refresh_info:
		return
	var current: String = picker.key_for(Picker.Slot.PROMOTION_BOOK) # 与当前报价的转职分支匹配。
	var skill_name := "—" # 未放入转职书时不展示具体技能。
	var effect_text := "" # 复用转职目录的技能描述。
	for branch: Dictionary in preview.get("branches", []):
		if str(branch.id) == current:
			skill_name = PromotionText.title(str(branch.id), str(branch.title))
			effect_text = PromotionText.summary(str(branch.id), str(branch.summary))
			break
	var bounds: Rect2 = Layout.INFO_REGION.grow(-42.0) # 右侧内容使用统一内边距。
	var long_title: bool = skill_name.length() > 15 # 保留超长转职书名，避免标题裁切或覆盖效果说明。
	var title_height: float = 80.0 if long_title else 52.0
	ItemName.draw(parent, skill_name, current, Rect2(bounds.position, Vector2(bounds.size.x, title_height)), 24 if long_title else 34, long_title)
	_divider(parent, bounds.position + Vector2(0, title_height + 20.0), bounds.size.x)
	var effect_bounds := Rect2(bounds.position + Vector2(0, title_height + 48.0),
		Vector2(bounds.size.x, bounds.size.y - title_height - 196.0)) # 技能效果在两条分割线之间自动换行。
	ItemName.draw_description(parent, effect_text, current, effect_bounds, Global.mobile.font_size(26, 30, 38), Color("24558c"))
	if Global.mobile.enabled and not effect_text.is_empty():
		var reading_area := Button.new() # 不改变四阶技能文字的渐变，直接点击原说明区域阅读全文。
		reading_area.flat = true
		reading_area.position = effect_bounds.position
		reading_area.size = effect_bounds.size
		reading_area.accessibility_name = skill_name
		reading_area.pressed.connect(Global.mobile.reading.show_text.bind(parent, skill_name, effect_text))
		parent.add_child(reading_area)
	_divider(parent, Vector2(bounds.position.x, bounds.end.y - 128), bounds.size.x)
	price(parent, Rect2(bounds.position, bounds.size - Vector2(0, 46)),
		int(preview.get("fee", AdventurePromotionCatalog.COST)), coin_balance)
	Art.label(parent, Global.localization.revision_text("ui.adventure.ui.research_mode_view.promotion", "转职后将无法撤销"), Vector2(bounds.position.x, bounds.end.y - 40),
		Vector2(bounds.size.x, 40), Global.mobile.font_size(24, 27, 32), Color("a32824"))
