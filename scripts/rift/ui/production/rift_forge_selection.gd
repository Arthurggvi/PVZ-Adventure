## 工台的临时选物状态；仅报价接口判断能否成交。
extends RefCounted
class_name RiftForgeSelection

## 工具及其玩家可见名称。
const NAMES: Dictionary={"upgrade":"锻星","fusion":"熔合","enchant":"镶刻","extract":"抽取","upgrade_book":"淬质","upgrade_affix":"淬质","reroll":"洗炼"}
## 加工字段及抽屉标签。
const LABELS: Dictionary={"target":"工件","material":"副卡","book":"附魔书","affix":"词条槽","donor_book":"材料书"}
## 工序为空时只点出需要的组合，留出完整工作台。
const EMPTY: Dictionary={"upgrade":"没有可锻星的基座","fusion":"需要同种基座","enchant":"没有可镶刻的组合","extract":"没有可抽取的词条","upgrade_book":"没有可淬质的书","upgrade_affix":"没有可淬质的词条","reroll":"没有可洗炼的词条"}
## 物料索引的生命周期仅限当前快照。
const Materials:=preload("res://scripts/rift/ui/production/rift_forge_materials.gd")
## 本次库存的轻量候选，不保存详细效果文本。
var _materials: Materials
## 当前工序与材料的报价缓存；换快照时同时清除。
var _last_quote: Dictionary={}
## 由房间替换的已提交快照。
var state: RiftRunState:
	set(value):
		state=value
		_materials=Materials.new(value) if value!=null else null
		_last_quote.clear()
## 当前实际操作身份。
var action: String="upgrade"
## 传递给权威交易的卡号、书号和槽位。
var args: Dictionary={}
## 刚完成加工的工件，可在达到上限或抽空词条后继续留在砧面。
var finished_target: String=""
## 当前展开的抽屉标签。
var field: String="target"

## 返回工具对应的选择部位，按依赖顺序排列。
func fields() -> Array[String]:
	match action:
		"fusion": return ["target","material"]
		"enchant": return ["target","book","affix"]
		"upgrade_affix": return ["target","affix","donor_book"]
		"upgrade_book": return ["book","donor_book"]
		"extract","reroll": return ["target","affix"]
	return ["target"]

## 返回 [param key] 当前所有真实选项；上游尚未选定时允许空集合。
func options(key: String) -> Array[Dictionary]:
	if _materials==null or not key in fields(): return []
	return _materials.options(action,key,args)

## 返回 [param key] 对应实例，未选或索引失效时返回空字典。
func record(key: String) -> Dictionary:
	return lookup(key,args.get(key))

## [param key] 工具部位，[param value] 选项的独立身份；未选或失效时为空。
func lookup(key: String,value: Variant) -> Dictionary:
	if value==null: return {}
	if key in ["target","material"]: return state.build.inventory.card(str(value))
	if int(value)<0: return {}
	if key=="affix":
		var main: Dictionary=record("target") # 词条所属卡。
		if not RiftForgePlan.affix_index(main,value): return {}
		return main.affixes[int(value)]
	return state.data.books[int(value)] if RiftCommerceInventory.book_index(state,value) else {}

## 校准下游槽位，优先保留现有可用的独立实例。
func normalize() -> void:
	for key: String in fields(): # 按依赖顺序处理的工具槽。
		var rows: Array[Dictionary]=options(key) # 该槽可使用的真实物料。
		var valid: bool=false # 原选择是否仍在库存。
		for row: Dictionary in rows: # 独立库存身份。
			if row.value==args.get(key):
				valid=true
				break
		if key=="target" and args.get(key)==finished_target and not state.build.inventory.card(finished_target).is_empty(): valid=true
		if not valid:
			args.erase(key)
			if not rows.is_empty(): args[key]=rows[0].value
	if not field in fields(): field=str(fields()[0])

## 返回公开报价和可预知的工件结果。付费前的洗炼只显示价格，不交出新纸样。
func offer() -> Dictionary:
	var ledger: Dictionary=state.data.commerce # 总次数与专项额度均由已提交账本给出。
	var limits: Vector2i=state.rules.commerce.forge_limits(int(state.data.floor)) # 本层锻造和升星上限。
	if int(ledger.used)>=limits.x: return _unavailable("加工次数已用完")
	if action in ["upgrade","fusion"] and int(ledger.stars)>=limits.y: return _unavailable("升星次数已用完")
	if action=="reroll" and int(ledger.rerolls)>=state.rules.commerce.reroll_count: return _unavailable("洗炼次数已用完")
	var chosen: Dictionary={} # 当前字段以外的选物不参与报价或缓存。
	for key: String in fields(): # 避免缺少必要槽位时隐式采用默认值。
		if not args.has(key): return _unavailable(EMPTY[action])
		chosen[key]=args[key]
	if _last_quote.get("action")==action and _last_quote.get("args")==chosen: return _last_quote.view
	var plan: Dictionary=RiftForgePlan.quote(state,action,chosen) # 付款仍由原仓库权威计划复核。
	if plan.is_empty(): return _unavailable(EMPTY[action])
	var public_plan: Dictionary={"cost":plan.cost} if action=="reroll" else plan # 纸样留在付费回执之后。
	var affordable: bool=int(state.data.sun)>=int(plan.cost) # 余额不足时仍能查看实际结果。
	var view: Dictionary={"enabled":affordable,"reason":"" if affordable else "阳光不足","cost":int(plan.cost),"plan":public_plan} # 工台按图标绘制变化。
	_last_quote={"action":action,"args":chosen,"view":view}
	return view

## [param reason] 当前不能付款的简短原因。
static func _unavailable(reason: String) -> Dictionary:
	return {"enabled":false,"reason":reason,"cost":-1,"plan":{}}
