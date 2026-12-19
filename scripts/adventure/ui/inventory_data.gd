## Adapter over existing UID card instances and ItemRegistry: no parallel inventory data.
extends RefCounted

## 技能书说明与图鉴、研究室、图书馆使用同一个语言键。
const PromotionText = preload("res://scripts/localization/promotion_text.gd")
const ItemArt = preload("res://scripts/adventure/ui/inventory_item_art.gd")
const Recipes = preload("res://scripts/adventure/research/research_recipe_catalog.gd")
## 肥料说明使用强化成功率计算中的倍率。
const Enhancement = preload("res://scripts/adventure/research/research_enhancement_rules.gd")
## 图鉴尚无条目的特殊植物中文名；不改变注册表使用的稳定索引。
const SPECIAL_PLANT_NAMES: Dictionary[int, String] = {
	CharacterRegistry.PlantType.P999Imitater: "模仿者",
	CharacterRegistry.PlantType.P1001WallNutBowling: "保龄球坚果",
}
## 植物展示共用的简明能力描述；新增未填写植物保持空白。
const PLANT_DESCRIPTIONS: Dictionary[int, String] = {
	CharacterRegistry.PlantType.P001PeaShooterSingle: "发射豌豆攻击前方的僵尸",
	CharacterRegistry.PlantType.P002SunFlower: "定期生产阳光，为种植其他植物提供资源",
	CharacterRegistry.PlantType.P003CherryBomb: "短暂引爆后炸伤周围一片区域内的僵尸",
	CharacterRegistry.PlantType.P004WallNut: "用坚硬的外壳阻挡僵尸，保护后方植物",
	CharacterRegistry.PlantType.P005PotatoMine: "埋入地下准备就绪后，在僵尸踩到时爆炸",
	CharacterRegistry.PlantType.P006SnowPea: "发射寒冰豌豆，攻击并减速前方的僵尸",
	CharacterRegistry.PlantType.P007Chomper: "吞噬普通僵尸后消化40秒；无法吞噬的目标持续撕咬，每次40伤害",
	CharacterRegistry.PlantType.P008PeaShooterDouble: "每次连续发射两颗豌豆攻击前方的僵尸",
	CharacterRegistry.PlantType.P009PuffShroom: "向前方喷射孢子，攻击近距离的僵尸",
	CharacterRegistry.PlantType.P010SunShroom: "定期生产阳光，长大后每次产出更多阳光",
	CharacterRegistry.PlantType.P011FumeShroom: "向前喷出烟雾，穿透僵尸的盾牌并攻击一排敌人",
	CharacterRegistry.PlantType.P012GraveBuster: "吞噬墓碑，清除被墓碑占据的种植位置",
	CharacterRegistry.PlantType.P013HypnoShroom: "被僵尸吃下后将其催眠，使其转身攻击其他僵尸",
	CharacterRegistry.PlantType.P014ScaredyShroom: "远距离发射孢子，僵尸靠近时躲起来停止攻击",
	CharacterRegistry.PlantType.P015IceShroom: "释放寒气，短暂冻结场上的僵尸",
	CharacterRegistry.PlantType.P016DoomShroom: "引发大范围爆炸，并留下暂时无法种植的弹坑",
	CharacterRegistry.PlantType.P017LilyPad: "漂浮在水面，为其他植物提供种植位置",
	CharacterRegistry.PlantType.P018Squash: "发现靠近的僵尸后跃起，将其压扁",
	CharacterRegistry.PlantType.P019ThreePeater: "同时射出三颗豌豆，边路朝外的豌豆并入本行",
	CharacterRegistry.PlantType.P020TangleKelp: "缠住靠近的水中僵尸，将其拖入水底",
	CharacterRegistry.PlantType.P021Jalapeno: "沿所在路线释放火焰，焚烧整行僵尸",
	CharacterRegistry.PlantType.P022Caltrop: "扎伤踩过的僵尸，并刺破车辆的轮胎",
	CharacterRegistry.PlantType.P023TorchWood: "使实际经过的友方合格弹药伤害提高40%，豌豆点燃后具有有限溅射。投掷、喷雾等不受影响。",
	CharacterRegistry.PlantType.P024TallNut: "用高大坚固的身躯阻挡僵尸，并拦截跳跃越过的敌人",
	CharacterRegistry.PlantType.P025SeaShroom: "生长在水面，向前方近距离的僵尸喷射孢子",
	CharacterRegistry.PlantType.P026Plantern: "照亮周围区域，驱散附近的迷雾",
	CharacterRegistry.PlantType.P027Cactus: "发射尖刺，攻击地面僵尸和空中的气球僵尸",
	CharacterRegistry.PlantType.P028Blover: "吹走气球僵尸，并暂时驱散迷雾",
	CharacterRegistry.PlantType.P029SplitPea: "向前后两个方向发射豌豆，后方使用双发攻击",
	CharacterRegistry.PlantType.P030StarFruit: "向五个方向发射星星，攻击不同方向的僵尸",
	CharacterRegistry.PlantType.P031Pumpkin: "套在其他植物外侧，为其提供额外保护",
	CharacterRegistry.PlantType.P032MagnetShroom: "吸走附近僵尸携带的铁制装备，削弱其防护或能力",
	CharacterRegistry.PlantType.P033CabbagePult: "抛出卷心菜，越过障碍攻击前方的僵尸",
	CharacterRegistry.PlantType.P034FlowerPot: "为屋顶等无法直接种植的地面提供种植位置",
	CharacterRegistry.PlantType.P035CornPult: "投掷玉米粒攻击僵尸，偶尔投出黄油将其定住",
	CharacterRegistry.PlantType.P036CoffeeBean: "唤醒白天沉睡的蘑菇，使其恢复行动",
	CharacterRegistry.PlantType.P037Garlic: "被僵尸啃咬后，迫使其转向相邻路线",
	CharacterRegistry.PlantType.P038UmbrellaLeaf: "保护附近的植物，拦截蹦极僵尸和空中投掷物",
	CharacterRegistry.PlantType.P039MariGold: "定期生产钱币，为你积累财富",
	CharacterRegistry.PlantType.P040MelonPult: "投掷西瓜，对命中的僵尸及附近敌人造成范围伤害",
	CharacterRegistry.PlantType.P041GatlingPea: "每次连续发射四颗豌豆，密集攻击前方的僵尸",
	CharacterRegistry.PlantType.P042TwinSunFlower: "定期生产双份阳光，提供更多种植资源",
	CharacterRegistry.PlantType.P043GloomShroom: "向周围持续喷射烟雾，同时攻击多个方向的僵尸",
	CharacterRegistry.PlantType.P044Cattail: "发射追踪尖刺，攻击场上不同路线的僵尸和气球僵尸",
	CharacterRegistry.PlantType.P045WinterMelon: "投掷冰西瓜，对一片僵尸造成范围伤害并减速",
	CharacterRegistry.PlantType.P046GoldMagnet: "自动吸引附近的钱币和钻石，帮助收集掉落财富",
	CharacterRegistry.PlantType.P047SpikeRock: "用坚硬尖刺持续扎伤踩过的僵尸，并抵御车辆碾压",
	CharacterRegistry.PlantType.P048CobCannon: "点击选定目标区域，发射玉米炮弹造成大范围爆炸",
	CharacterRegistry.PlantType.P050LightningReed: "电击前方三行内最近的僵尸或墓碑，并将闪电传给附近的其他目标",
	CharacterRegistry.PlantType.P051Bloomerang: "向同行投出回旋镖，去程最多命中三个目标，返程可再次命中",
	CharacterRegistry.PlantType.P052ElectricPeashooter: "发射缓慢前进的穿透电球，并持续向同行和相邻行的附近敌人放电",
	CharacterRegistry.PlantType.P053HeathSeeker: "种下后散射九枚追踪飞镖，穿透全场敌人并对最后一个目标造成更高伤害",
	CharacterRegistry.PlantType.P054Dandelion: "轮流向本行和相邻行发射爆炸种子，三叶草的风可吹出一轮小型种子",
	CharacterRegistry.PlantType.P055Snapdragon: "向本行和相邻行前方喷火，对范围内的敌人造成伤害并解除普通冰冻和减速",
	CharacterRegistry.PlantType.P056Citron: "蓄满能量后向本行发射高伤害等离子球，空场可保留满蓄能状态",
	CharacterRegistry.PlantType.P057MagicShroom: "向同行前方或后方投掷扑克，优先攻击后方敌人，每轮只朝一个方向攻击",
	CharacterRegistry.PlantType.P058Pamegranate: "向前方扇形区域连续喷吐六颗石榴籽，近距离可命中更多子弹",
	CharacterRegistry.PlantType.P059PepperPult: "抛掷燃烧的辣椒，落点3×3范围溅射；免疫寒冷，每6秒温暖周围植物",
	CharacterRegistry.PlantType.P060GoldBloom: "零阳光种植，三朵蓓蕾依次绽放，产出共200阳光后消失",
	CharacterRegistry.PlantType.P061TurkeyPult: "向本行抛掷豆腐火鸡；落地造成伤害并生成可受击的友军，持续前进啄食敌人",
	CharacterRegistry.PlantType.P062Sapfling: "向本行敌人前方投掷松果，落地生成持续7秒的树脂，地面敌人移动速度减半，不造成伤害",
	CharacterRegistry.PlantType.P063AppleMortar: "向本行及相邻两行独立抛射苹果，普通苹果只造成单体伤害。每转增加一种宝石弹，各占25%，附加状态溅射一格",
	CharacterRegistry.PlantType.P064Pokra: "戳刺本行前方两格，四轮连击逐步加速，十次戳刺后发射贯穿毒刺；命中造成非寒冷迟缓",
	CharacterRegistry.PlantType.P065ThymeWarp: "一次性将全场可传送的敌方僵尸送回原行右端，同时恢复其本体生命，已损坏的护具不会修复",
	CharacterRegistry.PlantType.P999Imitater: "种下后变成选定的植物，模仿其能力",
	CharacterRegistry.PlantType.P1001WallNutBowling: "沿路线滚动撞击僵尸，碰撞后弹向其他路线",
}

## 按背包顺序返回 [param category] 中匹配 [param search] 的展示行。
static func rows(category: String, search: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if Global.adventure_inventory == null:
		return result
	if category == "plants":
		for card: Dictionary in Global.adventure_inventory.list_cards():
			result.append(plant_row(card))
	else:
		var counts: Dictionary = Global.adventure_inventory.get_items()
		for id: String in counts:
			var definition: Dictionary = ItemRegistry.get_item_definition(id)
			var group: String = str(definition.get("category", ""))
			if category == "recipes" and group != "recipe":
				continue
			if category == "materials" and group != "material":
				continue
			if category == "items" and group != "key" and group != "consumable" and group != "promotion_book":
				continue
			result.append(item_row(id, int(counts[id]), definition))
	if not search.strip_edges().is_empty():
		var needle := search.strip_edges().to_lower()
		var filtered: Array[Dictionary] = []
		for row: Dictionary in result:
			var hay := (str(row.get("title", "")) + " " + str(row.get("uid", row.get("id", "")))).to_lower()
			if hay.contains(needle):
				filtered.append(row)
		result = filtered
	return result

## 把 [param card] 转成背包格可读的展示行，保留卡片独立 UID 和转职数据。
static func plant_row(card: Dictionary) -> Dictionary:
	if card.is_empty():
		return {}
	var row: Dictionary = card.duplicate(true) # 展示层持有副本，不修改库存快照。
	var plant_type: int = int(row["plant_type"]) # 中文名称和描述均按物种查询。
	row["kind"] = "plant"
	row["title"] = plant_name(plant_type)
	row["description"] = plant_description(plant_type)
	return row

## 把 [param id] 和展示数量 [param quantity] 转成背包格展示行。[param definition] 可传入已查到的目录项。
static func item_row(id: String, quantity: int, definition: Dictionary = {}) -> Dictionary:
	var item: Dictionary = ItemRegistry.get_item_definition(id) if definition.is_empty() else definition # 目录提供美术分类与名称。
	if item.is_empty():
		return {}
	var category: String = str(item.get("category", "")) # 与背包共用配方、材料及道具样式。
	var source_description: String = str(item.get("description", "")) # 物品目录保留原始规则说明。
	var description: String = PromotionText.summary(id, source_description) if category == "promotion_book" else Global.localization.text("item.%s.description" % id, source_description)
	var row := {"kind": "item", "id": id, "title": _item_name(id, item),
		"qty": quantity, "category": category, "description": description} # 一次展示所需的字段。
	if category == "recipe":
		var recipe: Dictionary = Recipes.definition(id) # 预览物种和所需材料读取同一个合成定义。
		row["plant_type"] = int(recipe.get("plant_type", 0))
		var material_names := PackedStringArray() # 按配方顺序列出中文材料名。
		for material_id: String in recipe.get("materials", []): # 材料数量由合成规则处理。
			material_names.append(_item_name(material_id, ItemRegistry.get_item_definition(material_id)))
		if not material_names.is_empty():
			row["description"] = Global.localization.format_text("inventory.recipe_materials", "所需材料：{materials}", {"materials": Global.localization.text("common.list_separator", "、").join(material_names)})
	elif item.has("fertilizer_level"):
		var multiplier: float = Enhancement.fertilizer_multiplier(id) # 与研究室使用肥料时的计算一致。
		row["description"] = Global.localization.format_text("inventory.fertilizer_effect", "升星成功率 ×{multiplier}，最高 100%。", {"multiplier": String.num(multiplier, 1)})
		if id == ItemRegistry.S_FERTILIZER:
			row["description"] += Global.localization.text("inventory.workshop_exclusive", "家园实验台专属。")
	return row

## [param id] 为物品稳定 ID，[param item] 为真实目录条目；只解析展示名。
static func _item_name(id: String, item: Dictionary) -> String:
	return Global.localization.text("item.%s.name" % id, str(item.get("name", id)))

## 返回 [param type_id] 的显示名；图鉴内部英文键只用于查询，不用于 UI。
static func plant_name(type_id: int) -> String:
	if SPECIAL_PLANT_NAMES.has(type_id):
		return Global.localization.text("character.plant.%d.name" % type_id, str(SPECIAL_PLANT_NAMES[type_id]))
	if Global.character_registry == null or Global.global_read_data == null:
		return Global.localization.text("character.plant.%d.name" % type_id, "植物 #%d" % type_id)
	Global.global_read_data.ensure_almanac_loaded()
	var key: String = str(Global.character_registry.get_plant_info(type_id as CharacterRegistry.PlantType,
		CharacterRegistry.PlantInfoAttribute.PlantName)) # 保留注册表中的图鉴索引。
	var entry: Dictionary = Global.global_read_data.data_almanac.get("Plant", {}).get(key, {}) # 复用现有中文名称。
	return Global.localization.text("character.plant.%d.name" % type_id, str(entry.get("名字", "植物 #%d" % type_id)))

## 返回 [param type_id] 对应的植物描述；未填写的物种返回空字符串。
static func plant_description(type_id: int) -> String:
	return Global.localization.text("character.plant.%d.inventory_description" % type_id, str(PLANT_DESCRIPTIONS.get(type_id, "")))

## ItemRegistry validates ownership; the art manifest decides only visual resources.
static func item_icon(row: Dictionary) -> String:
	return ItemArt.icon_uri(str(row.get("id", "")))

static func item_backing(row: Dictionary) -> String:
	return ItemArt.backing_uri(str(row.get("id", "")))

## 获取 [param record] 已学习的技能标题与说明，无转职的物品不创建占位行。
static func learned_skills(record: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = [] # 内部 ID 仅用于决定技能文本颜色。
	for field: String in PlantCardInstance.PROMOTION_FIELDS: # 先一转，再依次追加高阶技能。
		var book_id := str(record.get(field, "")) # 使用展示物品自身的学习记录。
		if not book_id.is_empty():
			var skill: Dictionary = PromotionText.definition(book_id) # 同研究室共用技能定义。
			if not skill.is_empty():
				result.append({"id": book_id, "caption": "%s：%s" % [skill.title, skill.summary]})
	return result

## 返回 [param record] 的可读说明。背包与研究室都按档案实际技能拼接，空说明回退到名称。
static func long_description(record: Dictionary) -> String:
	var sections := PackedStringArray() # 只收录物品自身的说明与已学习技能。
	if not str(record.get("description", "")).is_empty():
		sections.append(str(record.description))
	if str(record.get("kind", "")) == "plant":
		for skill: Dictionary in learned_skills(record): # 不在阅读页泄露内部 ID 或展示未学技能。
			sections.append(skill.caption)
	var title := str(record.get("title", "")) # 没有描述时仍能查看完整名称。
	return "\n\n".join(sections) if not sections.is_empty() else title
