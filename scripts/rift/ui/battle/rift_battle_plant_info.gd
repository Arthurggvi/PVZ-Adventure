## 单次查询战场植物的实际装备、生命值和有效词条，不缓存战斗节点。
extends RefCounted
class_name RiftBattlePlantInfo

## 本地化仅用于展示，不改写原始身份及规则。
const RiftText = preload("res://scripts/localization/rift_text.gd")

## 临时本体用冻结的出生装备构建卡片，词条也遵循同一表达。
const ReadoutData = preload("res://scripts/rift/ui/production/card_readout/rift_card_readout_data.gd")

## [param port] 当前场景，[param uid] 来自战场拾取或永久本体索引。
static func for_uid(port: RiftBattleUiPort, uid: String) -> Dictionary:
	if port == null or port.build == null or uid.is_empty():
		return {}
	var state: Dictionary = port.target_state(uid) # 区分战斗身份、永久阵容留账和活体。
	if state.is_empty():
		return {}
	var lines: PackedStringArray = PackedStringArray() # 本次指针停留的独立输出。
	if bool(state.temporary):
		var recipe: Dictionary = state.definition # 此实例的战斗出生配方。
		lines.append("临时体 · 装备锁定")
		if state.has("hp"):
			lines.append(_health(state))
		if recipe.has("spawn_scale") and not is_equal_approx(float(recipe.spawn_scale), 1.0):
			lines.append("生命与伤害 ×%s" % String.num(float(recipe.spawn_scale), 2))
		var readout: Dictionary = _temporary(state,port.build.catalog.affix_catalog) # 克隆的槽位由出生快照决定。
		readout["compact_capacity"] = true
		_add_ammo(lines,state,port.build.catalog.affix_catalog)
		return {"title":str(recipe.name), "body":"\n".join(lines), "detail":{"kind":"readout","readout":readout}}
	var facts: Dictionary = RiftBattleCards.item(port.build, uid, "roster") # 永久卡沿用当前物件资料。
	if facts.is_empty():
		return {}
	if state.has("hp"):
		lines.append(_health(state))
	elif not bool(state.deployed):
		lines.append("尚未部署")
	elif port.fighting():
		lines.append("本场已投放" if bool(port.build.base_definition(uid).get("ash",false)) else "本体已离场")
	_add_inherited(lines, port.build, uid, state.get("effective_affixes", []))
	var readout: Dictionary = ReadoutData.assembly(facts.detail) # 场上的植物只把容量文字收进图标说明。
	readout["compact_capacity"] = true
	return {"title":str(facts.title), "body":"\n".join(lines), "detail":{"kind":"readout","readout":readout}}

## [param state] 本场冻结的本体及使用的弹药，[param catalog] 相同会话的词条定义。
static func _temporary(state: Dictionary,catalog: RiftAffixCatalog) -> Dictionary:
	var recipe: Dictionary = state.definition # 只使用实际临时体配方。
	var readout: Dictionary = ReadoutData.definition("base",str(recipe.get("definition_id","")),recipe) # 发射形状来自同一基座机制。
	readout["cost"]=int(state.capacity)
	readout["rarity"]=RiftAssemblyTheme.rarity(int(recipe.score))
	readout["rarity_color"]=RiftAssemblyTheme.tier(int(recipe.score))
	readout["stars"]=int(recipe.stars)
	readout["affix_limit"]=int(recipe.affix_limit)
	readout["affixes"]=[]
	for record: Dictionary in recipe.affixes: # 临时体实际有效的词条，不占原物品仓库。
		readout.affixes.append(RiftAssemblyAffix.describe(catalog,record,"base"))
	if not readout.firing.is_empty():
		readout.firing["slots"]=state.slots.size()
		readout.firing["installed"]=state.slots
		readout.firing["strategy"]=str(recipe.fire_strategy)
		var colors: Dictionary = {} # 真实弹药的品阶颜色。
		for ammo: Dictionary in state.equipped: # 冻结 UID 保证重复弹药也能精确区分。
			colors[ammo.uid]=RiftAssemblyTheme.tier(int(ammo.score))
		var pips: Array = [] # 与装配台一样，实装的槽使用弹药颜色。
		for uid: String in state.slots: # 保留未装的空位。
			pips.append(colors.get(uid,Color("685846")))
		readout.firing["colors"]=pips
	return readout

## [param state] 只有确实读到原生生命组件时才会送入此处。
static func _health(state: Dictionary) -> String:
	return "生命 %d / %d" % [int(state.hp), int(state.max_hp)]

## [param catalog] 单场目录，[param record] 冻结的真实品质，[param kind] 基座或弹药。
static func _trait(catalog: RiftAffixCatalog, record: Dictionary, kind: String) -> String:
	var description: Dictionary = RiftAssemblyAffix.describe(catalog, record, kind) # 当前品质解析出的具体效果。
	return "%s · %s" % [RiftText.affix_field(description, "name"),ReadoutData.effect(description)]

## [param lines] 浮签段落，[param state] 同一株的槽位与离手配方，[param catalog] 本场词条目录。
static func _add_ammo(lines: PackedStringArray, state: Dictionary, catalog: RiftAffixCatalog) -> void:
	var payloads: Dictionary = {} # 冻结弹药身份映射，允许同物种多实例。
	for item: Dictionary in state.equipped:
		payloads[item.uid] = item
	var slots: Array = state.slots # 保留空槽和物理槽序。
	for index: int in slots.size():
		var identity: String = str(slots[index]) # 此槽绑定的冻结身份。
		if identity.is_empty():
			continue
		var ammo: Dictionary = payloads.get(identity, {}) # 不回溯永久来源卡的当前装配。
		if ammo.is_empty():
			continue
		lines.append("%d 槽 · %s" % [index + 1,str(ammo.name)])
		for affix_record: Dictionary in ammo.affixes:
			lines.append("　" + _trait(catalog, affix_record, "projectile"))

## [param lines] 浮签，[param build] 永久构筑，[param uid] 本体，[param active] 实际有效词条。
static func _add_inherited(lines: PackedStringArray, build: RiftBuildState, uid: String, active: Array) -> void:
	if active.is_empty():
		return
	var own: Dictionary = {} # 本卡固有品质，不把自身已有的同品质重复标成继承。
	for affix_record: Dictionary in build.affixes(uid):
		own[affix_record.id] = int(affix_record.quality)
	for affix_record: Dictionary in active:
		if int(affix_record.quality) > int(own.get(affix_record.id, -1)):
			lines.append("本场继承 · " + _trait(build.catalog.affix_catalog, affix_record, "base"))
