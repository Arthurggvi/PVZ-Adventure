## 复合魔典的纯数据身份。组成书籍必须来自正式静态目录，禁止嵌套和重复机制。
extends RefCounted
class_name RiftEventComposite

const PREFIX: String="compound/"
const MAX_PARTS: int=5
const EXCLUDED: Array[String]=["classic_veteran","classic_treasure"]

static func parts(id: String) -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	if not id.begins_with(PREFIX) or id.length()>1024:
		return result
	for token: String in id.trim_prefix(PREFIX).split("+",false):
		var fields: PackedStringArray=token.split("~",false)
		if fields.size()!=2 or not fields[1].is_valid_int() or int(fields[1])<0:
			return []
		result.append({"id":fields[0],"quality":int(fields[1])})
	return result

## 身份只包含已冻结书目及品质，排序消除选择顺序差异。
static func identity(books: Array) -> String:
	var tokens: PackedStringArray=[]
	for book: Dictionary in books:
		tokens.append("%s~%d"%[str(book.id),int(book.quality)])
	tokens.sort()
	return PREFIX+"+".join(tokens)

## 局部组合也用于选书时的合法后续检查；同机制不合并，避免改变原有效果。
static func compose(catalog: RiftAffixCatalog,books: Array,revision: int=3) -> Dictionary:
	if books.is_empty() or books.size()>MAX_PARTS:
		return {}
	var targets: Array=["base","projectile"]
	var effects: Dictionary={}
	var seen: Dictionary={}
	var min_slots: int=0
	var ordered: bool=false
	var names: PackedStringArray=[]
	for book: Dictionary in books:
		var id: String=str(book.get("id",""))
		if seen.has(id) or id in EXCLUDED or not catalog.definitions.has(id) or not PlantCardInstance.is_nonnegative_integer(book.get("quality")):
			return {}
		var d: Dictionary=catalog.definitions[id]
		var q: int=int(book.quality)
		if q>=d.qualities.size():
			return {}
		seen[id]=true
		var common: Array=[]
		for target: String in targets:
			if target in d.targets:
				common.append(target)
		targets=common
		if targets.is_empty():
			return {}
		for key: String in d.qualities[q].effects:
			if effects.has(key):
				return {}
			effects[key]=d.qualities[q].effects[key]
		if not RiftAffixCatalog.Magazine.compatible(effects,revision):
			return {}
		min_slots=maxi(min_slots,int(d.get("min_slots",0)))
		ordered=ordered or bool(d.get("ordered_only",false))
		names.append(str(d.name)+" · "+str(q+1))
	return {"name":"复合魔典","description":"同槽并存："+ " / ".join(names),"targets":targets,"quality_policy":"fixed","min_slots":min_slots,"ordered_only":ordered,"qualities":[{"score":80+(books.size()-3)*5,"effects":effects}]}

static func definition(catalog: RiftAffixCatalog,id: String,revision: int=3) -> Dictionary:
	var books: Array[Dictionary]=parts(id)
	if books.size()<3 or books.size()>MAX_PARTS or identity(books)!=id:
		return {}
	return compose(catalog,books,revision)

## 递归深度最多5；先去除同身份/品质重复候选，找到第一组合法组合即停止。
static func can_complete(catalog: RiftAffixCatalog,inventory: Array,picked: Array,count: int) -> bool:
	var chosen: Array=[]
	var used: Dictionary={}
	for index: Variant in picked:
		if not PlantCardInstance.is_nonnegative_integer(index) or int(index)>=inventory.size() or used.has(int(index)):
			return false
		used[int(index)]=true
		chosen.append(inventory[int(index)])
	if not chosen.is_empty() and compose(catalog,chosen).is_empty():
		return false
	var candidates: Array=[]
	var seen: Dictionary={}
	for index: int in inventory.size():
		if used.has(index):
			continue
		var book: Dictionary=inventory[index]
		var id: String=str(book.id)
		if not catalog.definitions.has(id) or id in EXCLUDED or seen.has(id):
			continue
		seen[id]=true
		candidates.append(book)
	return _search(catalog,chosen,candidates,0,count)

static func _search(catalog: RiftAffixCatalog,chosen: Array,candidates: Array,from: int,count: int) -> bool:
	if chosen.size()==count:
		return true
	if candidates.size()-from<count-chosen.size():
		return false
	for index: int in range(from,candidates.size()):
		chosen.append(candidates[index])
		var valid: bool=not compose(catalog,chosen).is_empty()
		if valid and _search(catalog,chosen,candidates,index+1,count):
			chosen.pop_back()
			return true
		chosen.pop_back()
	return false

static func options(state: RiftRunState) -> Array[int]:
	var result: Array[int]=[]
	var pending: Dictionary=state.data.event.pending
	for index: int in state.data.books.size():
		if index in pending.picked:
			continue
		var next: Array=pending.picked.duplicate()
		next.append(index)
		if can_complete(state.rules.build_catalog.affix_catalog,state.data.books,next,int(pending.count)):
			result.append(index)
	return result

static func apply(state: RiftRunState,args: Dictionary) -> bool:
	var pending: Dictionary=state.data.event.pending
	var index: Variant=args.get("index")
	if not PlantCardInstance.is_nonnegative_integer(index) or int(index) not in options(state):
		return false
	pending.picked.append(int(index))
	if pending.picked.size()<int(pending.count):
		return true
	var chosen: Array=[]
	for selected: int in pending.picked:
		chosen.append(state.data.books[selected])
	var record: Dictionary={"id":identity(chosen),"quality":0}
	if not state.valid_book(record):
		return false
	var indices: Array=pending.picked.duplicate()
	indices.sort()
	indices.reverse()
	for selected: int in indices:
		state.data.books.remove_at(selected)
	state.data.books.append(record)
	state.data.event.receipt[0]="商人打了个结，合上最后一页。原本不同的书名在同一张封面上渐渐浮现。"
	state.data.event.receipt.append("复合魔典：%d项效果只占一个附魔位。"%chosen.size())
	state.data.event.pending={}
	return true

static func valid_pending(state: RiftRunState,pending: Dictionary,effect: Dictionary) -> bool:
	if pending.size()!=3 or not pending.get("picked") is Array or not PlantCardInstance.is_positive_integer(pending.get("count")) or int(pending.count)!=int(effect.count) or pending.picked.size()>=int(pending.count):
		return false
	if not can_complete(state.rules.build_catalog.affix_catalog,state.data.books,pending.picked,int(pending.count)):
		return false
	pending.count=int(pending.count)
	for index: int in pending.picked.size():
		pending.picked[index]=int(pending.picked[index])
	return true
