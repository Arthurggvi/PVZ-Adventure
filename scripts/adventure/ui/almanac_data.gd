## 冒险图鉴只读投影：物种、阶级和技能均读取玩法目录，不维护第二份内容清单。
extends RefCounted

## 与静态缩略图共享的轻量身份门面。
const PreviewSource = preload("res://scripts/adventure/ui/character_preview_source.gd")

## 转职说明的语言投影与研究室共用。
const PromotionText = preload("res://scripts/localization/promotion_text.gd")

## 植物中文名和缺省能力说明复用背包入口。
const InventoryData = preload("res://scripts/adventure/ui/inventory_data.gd")
## 植物转职分支的权威定义。
const Promotions = preload("res://scripts/adventure/research/research_promotion_catalog.gd")
## 僵尸基础倍率及阶级顺序。
const Tiers = preload("res://scripts/adventure/adventure_zombie_tier_catalog.gd")

## 返回 [param state] 已发现的 [param kind] 物种；[param search] 按中文名过滤，顺序跟随注册表。
static func rows(state: AdventureState, kind: String, search: String = "") -> Array[Dictionary]:
	var result: Array[Dictionary] = [] # 只返回视图数据，不向界面暴露可写存档引用。
	if state == null:
		return result
	var registry: Dictionary = CharacterRegistry.PlantInfo if kind == "plant" else CharacterRegistry.ZombieInfo # 新增物种自动进入候选目录。
	var needle: String = search.strip_edges().to_lower() # 搜索不区分大小写。
	for type_id: int in registry: # 只展示真正发现的物种，不通过预览或关卡表解锁。
		if not state.almanac_discoveries.get("%s:%d" % [kind, type_id], false):
			continue
		var title: String = character_name(kind, type_id) # 中文名同样来自现有目录。
		if needle.is_empty() or title.to_lower().contains(needle):
			result.append({"kind": kind, "type_id": type_id, "title": title})
	return result

## 返回 [param kind]、[param type_id] 的原版基础资料；缺失条目时返回空字典。
static func entry(kind: String, type_id: int) -> Dictionary:
	Global.global_read_data.ensure_almanac_loaded()
	var registry: Dictionary = CharacterRegistry.PlantInfo if kind == "plant" else CharacterRegistry.ZombieInfo # 使用角色注册表中的稳定英文键。
	var info: Dictionary = registry.get(type_id, {}) # 防御更新后已移除的角色。
	var attribute: int = (int(CharacterRegistry.PlantInfoAttribute.PlantName)
		if kind == "plant" else int(CharacterRegistry.ZombieInfoAttribute.ZombieName)) # 两种枚举统一按字典的整数键读取。
	return Global.global_read_data.data_almanac.get("Plant" if kind == "plant" else "Zombie", {}).get(str(info.get(attribute, "")), {})

## 返回 [param kind]、[param type_id] 的中文名称；尚无翻译时显示明确编号。
static func character_name(kind: String, type_id: int) -> String:
	if kind == "plant":
		return InventoryData.plant_name(type_id)
	return Global.localization.text("character.zombie.%d.name" % type_id, str(entry(kind, type_id).get("名字", "僵尸 #%d" % type_id)))

## 返回 [param kind]、[param type_id] 的展示身份，与卡牌工厂共用编号。
static func card_reference(kind: String, type_id: int) -> ResourceCardReference:
	return PreviewSource.card_reference(kind, type_id)

## 返回 [param tier]（1–5）对应的僵尸阶级 ID。
static func tier_id(tier: int) -> StringName:
	return PreviewSource.tier_id(tier)

## 返回 [param kind]、[param type_id] 的注册场景。
static func scene_for(kind: String, type_id: int) -> PackedScene:
	return PreviewSource.scene_for(kind, type_id)

## 将 [param kind]、[param type_id] 在 [param tier] 的说明、数值和效果分开供详情面板排版。
static func detail(kind: String, type_id: int, tier: int) -> Dictionary:
	var data: Dictionary = entry(kind, type_id) # 基础说明和战斗阶级说明分开读取。
	var summary: String = str(data.get("描述", "")) # 缺资料时优先复用背包已有植物说明。
	if summary.is_empty() and kind == "plant":
		summary = InventoryData.plant_description(type_id)
	elif not summary.is_empty():
		summary = Global.localization.text("character.%s.%d.almanac_description" % [kind, type_id], summary)
	var stats: Dictionary = {} # 数值名称与显示值分别绘制。
	var effects: Array[Dictionary] = [] # 分组保留各转职阶的效果，按当前阶到低阶排序。
	if kind == "plant":
		var info: Dictionary = CharacterRegistry.PlantInfo.get(type_id, {}) # 转职变化显示在独立效果组。
		stats = {
			"基础阳光": str(info.get(CharacterRegistry.PlantInfoAttribute.SunCost, "—")),
			"基础冷却": "%s 秒" % info.get(CharacterRegistry.PlantInfoAttribute.CoolTime, "—"),
		}
		for rank: int in range(tier - 1, 0, -1): # 一转对应二阶，优先显示当前阶。
			var options: Dictionary = {} # 分支名和效果分别显示。
			var option_titles: Dictionary = {} # 译名仅供显示，不参与分支去重。
			for book_id: String in Promotions.BOOKS: # 新技能沿用玩法目录。
				var book: Dictionary = Promotions.BOOKS[book_id] # 只读取当前书目字段。
				if int(book.get("plant_type", 0)) == type_id and int(book.get("tier", 0)) == rank:
					var description: String = PromotionText.summary(book_id, str(book.get("summary", ""))).strip_edges() # 空效果统一显示“无”。
					var source_title: String = str(book.get("title", book_id)) # 保留原版分支键及排序。
					options[source_title] = description if not description.is_empty() else "无"
					option_titles[source_title] = PromotionText.title(book_id, source_title)
			if rank == tier - 1 or not options.is_empty():
				effects.append({"title": "%d 阶" % (rank + 1), "options": options, "option_titles": option_titles})
	else:
		var id: StringName = tier_id(tier) # 当前阶实际战斗所用配置。
		var values: Dictionary = Tiers.get_tier(id) # 实战使用的本体、防具和啃咬倍率。
		stats = {
			"本体生命": "×%s" % values.get("hp", 1),
			"防具生命": "×%s" % values.get("armor", 1),
			"普通啃咬": "×%s" % values.get("attack", 1),
			"基础韧性": "%d%%" % roundi(float(values.get("resilience", 0.0)) * 100.0),
		}
		if type_id == CharacterRegistry.ZombieType.Z028StoneStatue:
			# 石壳不接受等阶防具倍率；阶级只决定破壳后的普通僵尸。
			stats.erase("防具生命")
			stats["石壳生命"] = "3000 点（各阶固定）"
			stats["破壳本体"] = "%d 阶普通僵尸" % tier
		elif type_id == CharacterRegistry.ZombieType.Z029LargeFusion:
			# 融合体不啃咬，碰撞伤害也不使用普通攻击的等阶倍率。
			stats.erase("普通啃咬")
			stats["碰撞伤害"] = "1000 点（各阶固定）"
		if type_id in [CharacterRegistry.ZombieType.Z065Loom, CharacterRegistry.ZombieType.Z066StandingClock]:
			# 钟壳直接承担伤害，不拿座钟或八足机套用装备、啃咬和韧性条。
			var moving := type_id == CharacterRegistry.ZombieType.Z065Loom # 座钟没有前进，也不参与碾压。
			stats.erase("防具生命")
			stats.erase("普通啃咬")
			stats.erase("基础韧性")
			stats["攻击方式"] = "碾压" if moving else "报时"
			stats["强制位移"] = "免疫"
			var lock := "外部控制无法改变机体的行动。命中会使齿轮受阻，移速立即降低 80%，一秒内恢复。" if moving else "落地后固定在原位。摧毁机芯才会停止报时。" # 受击造成的机械阻力与外来控制分别结算。
			effects.append({"title": "机芯", "options": {"": lock}})
		else:
			var push_factor: float = 0.75 if type_id == CharacterRegistry.ZombieType.Z024Gargantuar else 1.0 # 与巨人实战位移配置一致。
			effects.append({"title": "韧性", "options": {"": "韧性降低减速强度。眩晕、冻结、黄油、抛飞、恐惧和行动停止共享 %.1f 秒耐受，重叠只计一次，耗尽后保护1秒，长期覆盖率上限约 %d%%。击退独立计算，初始 %.2f 格，自主前进距离的 %d%% 转为位移额度。" % [
				float(values.get("hard_capacity", 0.0)), roundi(float(values.get("hard_coverage", 0.0)) * 100.0),
				float(values.get("push_cells", 0.0)) * push_factor, roundi(float(values.get("push_recovery", 0.0)) * push_factor * 100.0)]}})
			var ability: String = AdventureZombieTierTraits.description_for(type_id, id) # 和战斗特性系统共享现有说明接口。
			if not ability.is_empty():
				effects.append({"title": "", "options": {"": ability}})
	return {
		"summary": summary if not summary.is_empty() else "无",
		"stats": stats,
		"effects": effects,
		"traits": data.get("参数", {}),
	}
