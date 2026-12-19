## 冒险帮助只解释现有规则；短提示与手动重看共用同一份文案。
extends RefCounted

## 手册顺序与持久提示身份分离，翻页不会改变业务进度。
const PAGES := ["start", "craft", "enhance", "promotion", "library", "equipment", "character", "night", "nightmare",
	"water", "church", "snow", "airship", "mushroom", "school", "ladder"]
## 标题只是展示文字，不作为任务或关卡身份。
const TITLES := {"start": "初来乍到", "craft": "自力更生", "enhance": "循序渐进", "promotion": "脱胎换骨",
	"library": "开卷有益", "equipment": "物尽其用", "character": "拿手好戏", "nightmare": "再接再厉", "night": "未雨绸缪",
	"water": "乘风破浪", "church": "拨云见日", "snow": "步步为营", "airship": "腾云驾雾",
	"mushroom": "死灰复燃", "school": "光阴似箭", "ladder": "更上一层楼"}
## 战前只公开地形准备，不提前泄露仍封存的敌人与掉落情报。
const STAGE_PAGES := {"wonderland.psychedelic_current": "water", "wonderland.zombie_church": "church",
	"wonderland.snow_mountains": "snow", "wonderland.garden_airship": "airship",
	"wonderland.mushroom_forest": "mushroom", "wonderland.abandoned_school": "school"}

## [param id] 为稳定页身份，只解析手册标题。
static func title(id: String) -> String:
	return Global.localization.revision_text("guide.page.%s.title" % id, str(TITLES.get(id, "")))

## [param id] 为稳定页身份；只在实际打开帮助时拼接当前费用。
static func text(id: String) -> String:
	match id:
		"start": return Global.localization.revision_text("ui.guide.journey_guide_catalog.text", "向日葵供阳光，豌豆负责攻击。\n先选进卡槽，这局才能种。\n\n打赢草坪后，去领第一份任务奖励。")
		"craft": return Global.localization.revision_text("ui.guide.journey_guide_catalog.text", "选配方，看齐材料，再合成。\n本次消耗配方、材料和 %d 金币。\n\n新卡到手后，下次备战记得选上。") % AdventureRecipeCatalog.COST
		"enhance": return Global.localization.revision_text("ui.guide.journey_guide_catalog.text", "主卡留下，耗材会消耗；每次强化花费 %d 金币。\n生长剂要与本次升星匹配，成功率以当前报价为准。\n\n4星起失败会掉星。放足育苗花盆，失败时保住星级和耗材。") % AdventureEnhancementRules.COST
		"promotion": return Global.localization.revision_text("ui.guide.journey_guide_catalog.text", "一至四转分别需要 5、7、9、10 星。\n每次消耗对应转职书和 %d 金币。\n\n先比较技能；本阶路线选定后不能更换。") % AdventurePromotionCatalog.COST
		"library": return Global.localization.revision_text("ui.guide.journey_guide_catalog.text", "四星开馆，五星一转。\n买书前看清适用植物与转职阶数。\n\n转换：两本同阶书随机换一本；定向需要三本。\n合成：三本同植物、同阶书换下一阶书。")
		"equipment": return Global.localization.revision_text("ui.guide.journey_guide_catalog.text", "在角色页选中装备，再点“装备”。\n换上时装，也会切换对应角色技能。\n\n限时装备从领取起计时，以当前剩余时间为准。\n冒险者勋章只作装饰。")
		"character": return Global.localization.revision_text("ui.guide.journey_guide_catalog.text", "专属晶石用来学习或升级对应角色的技能。\n可在天梯商店兑换晶石。\n\n园丁使用固定能力；堂吉诃德随实际胜场成长。")
		"night": return Global.localization.revision_text("ui.guide.journey_guide_catalog.text", "本场没有自然阳光时，先备好产阳光的植物。\n不同夜场仍以本场规则为准。")
		"nightmare": return Global.localization.revision_text("ui.guide.journey_guide_catalog.text", "先完成本次普通阶段，再在结算选择继续噩梦。\n续战前看清钥匙用量和地形变化。")
		"water": return Global.localization.revision_text("ui.guide.journey_guide_catalog.text", "全水战场，先准备能在水面展开的卡组。\n陆生植物可放在睡莲上。\n\n洋流继续噩梦时，水面变陆地；最右一列连同植物退场，其余保留。")
		"church": return Global.localization.revision_text("ui.guide.journey_guide_catalog.text", "圣堂会周期性熄灯，路灯花能照亮周围。\n亡影占格，持续照射可清除。\n\n黑暗中铲除也会留下亡影；首领阻断时，净化暂时停止。")
		"snow": return Global.localization.revision_text("ui.guide.journey_guide_catalog.text", "坡面会挡住平射弹，先看射线路径。\n留意关卡中的地块变化。")
		"airship": return Global.localization.revision_text("ui.guide.journey_guide_catalog.text", "浮台会移动，草皮上才能种植。\n敌人仍沿五条进攻线前进。")
		"mushroom": return Global.localization.revision_text("ui.guide.journey_guide_catalog.text", "菌尸会放孢子，伤害植物并感染附近僵尸。\n被感染的僵尸死后，还会留下菌尸。")
		"school": return Global.localization.revision_text("ui.guide.journey_guide_catalog.text", "以本场正在生效的时相为准。\n双相作战启用时：黑白蓄攻，胶片释放；敌人在黑白态仍会前进。")
		"ladder": return Global.localization.revision_text("ui.guide.journey_guide_catalog.text", "每日%d次。正式开战后扣1次并开始计时。\n通关得积分，首通更多。\n商店兑换物品，%d积分可换1枚角色晶石。\n开战后退出不返还次数。") % [LadderCheckpoint.DAILY_LIMIT, LadderShopCatalog.CRYSTAL_PRICE]
	return ""

## [param stage_id] 只选出备战需要的一句；[param school_enabled] 必须来自本场真实策略。
static func stage_hint(stage_id: String, school_enabled: bool = false) -> String:
	match STAGE_PAGES.get(stage_id, ""):
		"water": return Global.localization.revision_text("ui.guide.journey_guide_catalog.stage_hint", "全水战场，先准备能在水面展开的卡组。")
		"church": return Global.localization.revision_text("ui.guide.journey_guide_catalog.stage_hint", "圣堂会周期性熄灯，路灯花能照亮周围。")
		"snow": return Global.localization.revision_text("ui.guide.journey_guide_catalog.stage_hint", "坡面会挡住平射弹，先看射线路径。")
		"airship": return Global.localization.revision_text("ui.guide.journey_guide_catalog.stage_hint", "浮台会移动，草皮上才能种植。")
		"mushroom": return Global.localization.revision_text("ui.guide.journey_guide_catalog.stage_hint", "菌尸会放孢子，伤害植物并感染附近僵尸。")
		"school": return Global.localization.revision_text("ui.guide.journey_guide_catalog.stage_hint", "黑白时蓄攻，胶片时释放；敌人仍会前进。") if school_enabled else ""
	return ""

## [param id] 为页身份或 guide_ 提示身份；未知节点回到入门页。
static func page_for(id: String) -> String:
	var clean: String = id.trim_prefix("guide_") # 提示节点可直接定位手册对应章。
	for page: String in PAGES: # 只接受已登记页，避免任意字串成为资源路径。
		if clean == page or clean.begins_with(page + "_"):
			return page
	return "start"

## 返回所有已登记的正式手册页。
static func available_pages() -> Array[String]:
	var result: Array[String] = [] # 独立数组，调用者不能改变静态目录。
	for page: String in PAGES: # 按正式目录顺序展示。
		result.append(page)
	return result
