## 图鉴的只读目录投影。列表只取身份与画面，详情按需读取现有玩法定义。
extends RefCounted

## 本地化仅用于展示，不改写原始身份及规则。
const RiftText = preload("res://scripts/localization/rift_text.gd")

## 目录顺序与玩家可见分类。
const GROUPS: Dictionary = {"base": "基座", "projectile": "弹药", "affix": "词条", "trial": "试炼"}
## 读取稳定的发现键，不引入 UI 自己的解锁条件。
const Discovery = preload("res://scripts/rift/run/rift_almanac_discovery.gd")
## 卡片使用统一图示，只投影静态定义。
const ReadoutData = preload("res://scripts/rift/ui/production/card_readout/rift_card_readout_data.gd")

## [param snapshot] 仓库的只读视图，[param kind] 当前分类。锁定条目省略名称和说明。
static func entries(snapshot: Dictionary, kind: String) -> Array[Dictionary]:
	var rules: RiftRunRules = snapshot.rules # 已由仓库校验的正式定义。
	var known: Dictionary = snapshot.known # 按玩家档案绑定的发现记录。
	var definitions: Dictionary = _definitions(rules, kind) # 保持资源中的目录顺序。
	var result: Array[Dictionary] = [] # 只存轻量身份，纹理随当前页加载。
	for id: String in definitions:
		var definition: Dictionary = definitions[id] # 由玩法校验过的单个条目定义。
		if kind == "affix" and not ("base" in definition.targets or "projectile" in definition.targets):
			continue
		var found: Variant = known.get(Discovery.entry_key(kind, id), false) # 旧档只认真实布尔记录。
		var unlocked: bool = found is bool and bool(found) # 锁定项没有可读名称。
		result.append({
			"id": id, "unlocked": unlocked,
			"name": _name(kind, id, definition) if unlocked else "",
			"art": _art(kind, id, definition),
		})
	return result

## [param rules] 当前内容配置，[param kind] 基座或弹药，[param id] 已发现条目。图鉴只展示卡种的基础事实。
static func card_readout(rules: RiftRunRules, kind: String, id: String) -> Dictionary:
	return ReadoutData.definition(kind,id,_definitions(rules,kind)[id])

## [param rules] 当前内容配置，[param kind] 词条或试炼，[param id] 已发现条目。只返回实际效果。
static func effect(rules: RiftRunRules, kind: String, id: String) -> Dictionary:
	var definition: Dictionary = _definitions(rules, kind)[id] # 条目来自当前目录，不读取实例数值。
	match kind:
		"affix":
			return _affix_effect(rules.build_catalog.affix_catalog, id, definition)
		"trial":
			return {"key":"special","text":RiftText.trial_description(id, _trial_effect(definition))}
	return {}

## [param rules] 共享规则，[param kind] 分类。无需枚举实例、加载战斗场景或维护图鉴物种表。
static func _definitions(rules: RiftRunRules, kind: String) -> Dictionary:
	match kind:
		"base": return rules.build_catalog.bases
		"projectile": return rules.build_catalog.projectiles
		"affix": return rules.build_catalog.affix_catalog.definitions
		"trial": return rules.cycle.trials if rules.cycle != null else {}
	return {}

## [param kind] 条目类别，[param definition] 权威名称。试炼的效果另在详情中显示。
static func _name(kind: String, id: String, definition: Dictionary) -> String:
	if kind == "trial":
		return Global.localization.text("rift.trial.%s.name" % id, str(definition.label).get_slice(" · ", 0))
	if kind == "affix":
		return RiftText.affix_name(id, str(definition.name))
	return RiftText.card_name(kind, id, str(definition.name))

## [param kind] 条目类别，[param id] 目录键，[param definition] 美术身份来源。
static func _art(kind: String, id: String, definition: Dictionary) -> String:
	match kind:
		"base": return "base_%d" % int(definition.species)
		"projectile": return "ammo_" + id
		"affix": return "book"
		"trial": return "elite"
	return ""

## [param catalog] 词条定义，[param id] 已解锁词条，[param definition] 原始说明。
## 固定效果直接展示。可升级效果只补充首末等级的实际幅度。
static func _affix_effect(catalog: RiftAffixCatalog, id: String, definition: Dictionary) -> Dictionary:
	var first: Dictionary = ReadoutData.book(catalog,{"id":id,"quality":0}) # 最低档位投影及原有语义图标。
	var body: PackedStringArray = [RiftText.catalog_description(id, str(definition.description)).trim_suffix("。").replace("；","\n")] # 分开真正的并列效果。
	if bool(first.separate_trigger) and int(first.grades) > 1:
		var highest: Dictionary = RiftAssemblyAffix.describe(catalog, {"id": id, "quality": int(first.grades)-1}, "") # 最高档位投影。
		if str(first.summary) != str(highest.summary):
			body.append("%s → %s" % [RiftText.affix_field(first, "summary"), RiftText.affix_field(highest, "summary")])
	if not str(first.targets).is_empty():
		body.append(Global.localization.format_text("rift.almanac.affix_targets", "适用 {targets}", {"targets": RiftText.affix_field(first, "targets")}))
	return {"key":str(first.key),"text":"\n".join(body)}

## [param definition] 试炼目录。补全随取得进度变化的爆破范围。
static func _trial_effect(definition: Dictionary) -> String:
	var label: String = str(definition.label) # 名称与效果由正式选牌共用。
	var body: String = label.get_slice(" · ", 1) if label.contains(" · ") else label
	var grant: Dictionary = definition.get("grant", {}) # 敌人获得的附加机制。
	var damage: Array = definition.get("death_damage_by_cycle", grant.get("by_cycle", [])) # 各周期合法伤害。
	if not damage.is_empty():
		body += "\n死亡爆破 %d–%d 伤害" % [int(damage.min()), int(damage.max())]
	return body
