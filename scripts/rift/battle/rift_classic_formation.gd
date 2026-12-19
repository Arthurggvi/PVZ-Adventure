## 阵容候选的纯拓扑求值；不创建实体、不改写卡库存。
extends RefCounted
class_name RiftClassicFormation

## 原版种族分类；蘑菇直接使用唯一原生分类。
const PEAS: Array[int] = [1, 6, 8, 19, 29, 41, 52]
const NUTS: Array[int] = [4, 24, 31]

## [param board] 当前真实棋盘，[param build] 构筑，[param formation] 完整候选。菌落只读取永久已附词条。
static func capacity_bonus(board: BoardRuntime, build: RiftBuildState, formation: Dictionary) -> int:
	var bonus: int = 0 # 每个持有者的独立邻接关系相加。
	for uid: String in formation:
		var rate: int = int(RiftAffixCatalog.sum_effect(build.affixes(uid), "colony"))
		if rate <= 0:
			continue
		for other: String in neighbors(board, formation, uid): # 完整候选而非当前已提交格。
			if int(build.base_definition(other).species) in MushroomPlantQuery.SPECIES:
				bonus += rate
	return bonus

## [param board] 真实棋盘，[param formation] 候选格身份，[param uid] 来源。
static func neighbors(board: BoardRuntime, formation: Dictionary, uid: String) -> Array[String]:
	var result: Array[String] = [] # 原生拓扑去重。
	var origin: PlantCell = board.cell_by_id(formation.get(uid, &""))
	if origin == null:
		return result
	var adjacent: Array[PlantCell] = board.neighbors(origin)
	for other: String in formation:
		if other != uid and board.cell_by_id(formation[other]) in adjacent:
			result.append(other)
	result.sort()
	return result

## [param board] 真实棋盘，[param formation] 完整阵容，[param uid] 来源。无相邻前方基座时返回空。
static func front(board: BoardRuntime, formation: Dictionary, uid: String) -> String:
	var cell: PlantCell = board.right_of(board.cell_by_id(formation.get(uid, &"")))
	if cell == null:
		return ""
	for other: String in formation:
		if formation[other] == cell.cell_id:
			return other
	return ""

## 基座继承沿用永久附魔的完整资格/冲突检查，但不限制临时词条数量。
## 原有合法词条优先；不符合受体资格的书整本跳过，复合魔典不拆成伪造身份。
static func inherit_base(catalog: RiftAffixCatalog,own: Array,inherited: Array,slots: int,strategy: String) -> Array:
	# 整组先求解，允许模式使依赖词条同时合法。冲突时受体优先、模式优先、稳定ID次之。
	var ordered: Array=inherited.duplicate(true)
	ordered.sort_custom(func(a: Dictionary,b: Dictionary)->bool:
		var af: bool=a.effects.has("mag_full")
		var bf: bool=b.effects.has("mag_full")
		return af if af!=bf else str(a.id)<str(b.id))
	var result: Array=own.duplicate(true)
	var joint: Variant=_resolve_inheritance(catalog,RiftAffixCatalog.merge_effective(result,ordered),slots,strategy)
	if joint!=null and RiftAffixCatalog.effect_map(joint).size()>=RiftAffixCatalog.effect_map(result).size():
		# combine may discard conflicts; a fully valid joint selection is independent of input order.
		return joint
	for record: Dictionary in ordered:
		var resolved: Variant=_resolve_inheritance(catalog,RiftAffixCatalog.merge_effective(result,[record]),slots,strategy)
		if resolved!=null:
			result=resolved
	return result

static func _resolve_inheritance(catalog: RiftAffixCatalog,records: Array,slots: int,strategy: String)->Variant:
	var identities: Array=[]
	for item: Dictionary in records:
		identities.append({"id":item.id,"quality":item.quality})
	return catalog.resolve(identities,"base",slots,strategy)

## [param board] 棋盘，[param build] 已冻结候选。前方先执行，继承链单向；原开战资格不会被继承重放。
static func sacrifice_plan(board: BoardRuntime, build: RiftBuildState) -> Dictionary:
	var formation: Dictionary = build.formation() # 本场所有真实待部署者。
	var ordered: Array = formation.keys() # 只在开战前求值。
	ordered.sort_custom(func(a: String, b: String) -> bool:
		var ca: PlantCell = board.cell_by_id(formation[a])
		var cb: PlantCell = board.cell_by_id(formation[b])
		return a < b if ca.row_col.y == cb.row_col.y else ca.row_col.y > cb.row_col.y)
	var overlay: Dictionary = {} # 仅战斗配方，永久库存保持原值。
	var victims: Array[String] = [] # 每株最多被献祭一次。
	for uid: String in ordered:
		if uid in victims or bool(build.base_definition(uid).get("ash",false)) or RiftAffixCatalog.sum_effect(build.affixes(uid), "swallow") <= 0.0:
			continue
		var donor: String = front(board, formation, uid)
		if donor.is_empty() or donor in victims or bool(build.base_definition(donor).get("ash",false)):
			continue
		var recipient: Dictionary=build.inventory.card(uid)
		overlay[uid] = inherit_base(build.catalog.affix_catalog,build.affixes(uid),overlay.get(donor,build.affixes(donor)),int(recipient.slot_count),str(recipient.fire_strategy))
		victims.append(donor)
	return {"overlay": overlay, "victims": victims}
