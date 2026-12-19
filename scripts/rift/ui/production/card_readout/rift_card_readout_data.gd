## 选牌、装配和图鉴共用的卡牌摘要。实例容量和目录中的基础能力保持独立。
extends RefCounted

## 本地化仅用于展示，不改写原始身份及规则。
const RiftText = preload("res://scripts/localization/rift_text.gd")

## 已由弹道图示表达的能力，不再打印一遍。
const TRAJECTORY_TITLES: Array[String] = ["直射攻击", "投掷攻击", "多路发射", "追踪弹道", "回旋弹道"]
## 保留玩家用于比较的词，把口径说明放到图标提示中。
const SHORT_TITLES: Dictionary = {
	"原生穿透":"穿透", "原生射程":"射程", "爆炸覆盖":"爆炸",
	"基础攻击间隔":"攻击间隔", "基础能力伤害":"能力伤害", "基础能力间隔":"能力间隔",
	"基础冻结":"冻结", "基础弹药伤害倍率":"弹药伤害", "火焰属性":"火焰",
	"一次性基座":"每场可用一次", "黄油控制":"定身",
}
## 这些基座的能力由原生实体负责，不能靠弹道或容量数值解释。
const NATIVE: Dictionary = {
	"wallnut":{"key":"defense","title":"阻挡僵尸"},
	"tallnut":{"key":"defense","title":"拦截跳跃"},
	"garlic":{"key":"control","title":"被啃咬时让僵尸换行"},
	"magnet":{"key":"control","title":"吸走金属装备"},
	"hypno":{"key":"control","title":"魅惑啃食者"},
	"jalapeno":{"key":"fire","title":"灼烧整行"},
}
## 缩短结算术语，保留真实目标及触发时机。
const SHORT_TRIGGERS: Dictionary = {
	"本场首颗实际主弹":"本场首颗主弹",
	"自身真实死亡":"自身死亡",
	"实际弹药造成伤害":"弹药造成伤害时",
	"实际本体伤害后":"伤及敌人本体后",
}

## [param kind] 卡种，[param id] 目录身份，[param facts] 已校验的静态定义。图鉴不猜测实例槽位。
static func definition(kind: String, id: String, facts: Dictionary) -> Dictionary:
	var firing: Dictionary = {} # 独立弹药没有自己的发射轨迹。
	if kind == "base" and not facts.get("emission_sites", []).is_empty():
		firing = {"path":str(facts.get("trajectory","linear")), "topology":str(facts.get("topology","")), "emissions":facts.emission_sites.size()}
	return {
		"cost":int(facts.capacity), "damage":int(facts.get("damage",-1)) if kind == "projectile" else -1,
		"firing":firing, "effects":_effects(kind,id,facts),
	}

## [param build] 当前目录，[param record] 未取得的候选。槽位及词条来自冻结记录。
static func offer(build: RiftBuildState, record: Dictionary) -> Dictionary:
	var kind: String = str(record.kind) # 基座及弹药共用卡牌实例格式。
	var catalog: Dictionary = build.catalog.bases if kind == "base" else build.catalog.projectiles # 当前种类的权威定义。
	var facts: Dictionary=catalog[record.definition].duplicate(true)
	RiftEventCardMods.project(build.catalog,record,facts)
	var data: Dictionary = definition(kind,str(record.definition),facts) # 先准备静态属性。
	var count: int = int(record.get("slot_count",0)) # 起手卡只印自己的实际空槽。
	var strategy: String = str(record.get("fire_strategy","")) # 仅基座实例拥有发射策略。
	var resolved: Variant = build.catalog.affix_catalog.resolve(record.affixes,kind,count,strategy) # 使用正式容量计算，不按星级猜测。
	if resolved is Array:
		data.cost = RiftAffixCatalog.capacity_for(resolved,int(data.cost))
	data.cost=maxi(0,int(data.cost)+int(record.get("event_mods",{}).get("capacity_delta",0)))
	data["rarity"] = RiftAssemblyTheme.rarity(int(record.score))
	data["rarity_color"] = RiftAssemblyTheme.tier(int(record.score))
	data["stars"] = int(record.get("stars",0))
	data["affix_limit"] = int(record.affix_limit)
	var affixes: Array[Dictionary] = [] # 唯一真实词条及当前品质。
	for item: Dictionary in record.affixes:
		affixes.append(RiftAssemblyAffix.describe(build.catalog.affix_catalog,item,kind))
	data["affixes"] = affixes
	if not data.firing.is_empty():
		data.firing["slots"] = count
		data.firing["strategy"] = strategy
		data.firing["magazine"] = RiftAffixCatalog.effect_map(resolved) if resolved is Array else {}
	return data

## [param build] 当前目录，[param record] 冻结的未入库物品，[param title] 已校验的名称。商品与战果共用浮层载荷。
static func specimen(build: RiftBuildState,record: Dictionary,title: String) -> Dictionary:
	return {"kind":"readout","title":title,"color":RiftAssemblyTheme.tier(int(record.score)),"readout":offer(build,record)}

## [param catalog] 词条目录，[param record] 真正品质记录。书、锻样和战果使用同一数据。
static func book(catalog: RiftAffixCatalog,record: Dictionary) -> Dictionary:
	var details: Dictionary = RiftAssemblyAffix.describe(catalog,record,"book") # 沿用原生词条分类及数值。
	details["kind"] = "book"
	return details

## [param item] 实例品质的词条投影。触发、收益及代价以自然段落呈现。
static func effect(item: Dictionary) -> String:
	var value: String = RiftText.affix_field(item, "plain").trim_suffix("。").replace("；","\n") # 在每个实际代价前自然换行。
	var trigger: String = str(item.trigger) # 固定词条已经包含触发条件。
	if bool(item.separate_trigger) and trigger not in ["常驻","效果",""]:
		value = RiftText.trigger(str(SHORT_TRIGGERS.get(trigger,trigger)))+" · "+value
	return value

## [param model] 已读出的库存模型。容量是整组部署代价，实际装入的槽位保留顺序。
static func assembly(model: Dictionary) -> Dictionary:
	var base: bool = model.kind == "base" # 弹药详情只显示弹药自己的容量。
	var data: Dictionary = definition(str(model.kind),str(model.definition_id),model.definition) # 复用目录效果和图示。
	data.cost = int(model.capacity.total) if base else int(model.cost)
	if base:
		data["capacity_split"] = [int(model.capacity.base),int(model.capacity.ammo),int(model.capacity.discount)]
	else:
		data["mount"] = model.get("mount",{})
	data["rarity"] = str(model.rarity)
	data["rarity_color"] = model.color
	data["stars"] = int(model.stars)
	data["affix_limit"] = int(model.affix_limit)
	data["affixes"] = model.affixes
	if base and not data.firing.is_empty():
		data.firing["slots"] = model.sockets.size()
		data.firing["installed"] = model.sockets
		data.firing["colors"] = model.slot_colors
		data.firing["strategy"] = str(model.strategy)
		data.firing["magazine"] = model.get("magazine",{})
	return data

## [param kind] 卡种，[param id] 目录身份，[param facts] 权威定义。数值和限制来自现有能力投影。
static func _effects(kind: String, id: String, facts: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = [] # 每个实际效果一枚图标和一条短语。
	if kind == "base" and NATIVE.has(id):
		result.append(NATIVE[id])
	if kind=="base" and facts.has("range_bonus_cells"):
		result.append({"key":"control","title":"短程弹药","value":"射程 +%s 格"%String.num(float(facts.range_bonus_cells),2)})
	for fact: Dictionary in RiftAssemblyMechanics.rows(kind,facts):
		var title: String = str(fact.title) # 原始能力所对应的玩家信息。
		if title in TRAJECTORY_TITLES:
			continue
		var value: String = str(fact.detail) # 保留秒数、比例及触发条件。
		if title=="一次性基座":
			value = ""
		elif title=="火焰属性":
			value = "· 命中解冻"
		elif title == "溅射":
			value = value.trim_prefix("基础伤害 ")
		result.append({"key":str(fact.key),"title":str(SHORT_TITLES.get(title,title)),"value":value})
	return result
