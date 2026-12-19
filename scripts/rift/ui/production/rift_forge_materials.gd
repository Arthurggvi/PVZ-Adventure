## 铁匠匣的只读候选。仅在账本换代或依赖工件变化时重算，详细卡片由可见货位再投影。
extends RefCounted

## 当前仓库快照，与候选缓存同时更换。
var _state: RiftRunState
## 实际 UID 到卡牌记录，用于当前工具的相容性判断。
var _cards: Dictionary={}
## 同一发放顺序中的卡牌候选；表面相同的物件才显示副本标记。
var _card_rows: Array[Dictionary]=[]
## 按原始背包索引排列的书籍，保留用于描边的轻量事实。
var _books: Array[Dictionary]=[]
## 同种基座供熔合查找，不扫描无关弹药。
var _matches: Dictionary={}
## 每种品阶里可能的洗炼书样，仅做有无判定，不抽取候选。
var _reroll_grades: Array[Array]=[]
## 每个字段仅保留当前依赖项的一份候选，避免浏览过的组合累积。
var _cached: Dictionary={}

## [param source] 本房已接纳的纯数据快照。
func _init(source: RiftRunState) -> void:
	_state=source

## [param action] 工序，[param field] 槽位，[param args] 已选依赖项。返回带筛选标签的材料候选。
func options(action: String,field: String,args: Dictionary) -> Array[Dictionary]:
	var uid: String=str(args.get("target","")) # 主卡及其派生候选共用稳定身份。
	var dependencies: Array=[action] # 同一工序下优先复用无关已选字段的结果。
	if field in ["affix","material"] or (field=="book" and action=="enchant") or (field=="donor_book" and action=="upgrade_affix"):
		dependencies.append(uid)
	if field=="affix" and action=="enchant" or field=="donor_book" and action=="upgrade_book":
		dependencies.append(args.get("book"))
	if field=="donor_book" and action=="upgrade_affix": dependencies.append(args.get("affix"))
	var old: Dictionary=_cached.get(field,{}) # 分页和筛选复用同一组合法材料。
	if old.get("key")==dependencies: return old.rows
	_index_stock()
	var rows: Array[Dictionary]=_eligible(action,field,uid,args) # 费用、次数由最终报价独立说明。
	_mark_copies(rows)
	_cached[field]={"key":dependencies,"rows":rows}
	return rows

## 索引本次生效库存。目录数据、效果说明和贴图只在实际可见项读取。
func _index_stock() -> void:
	if _cached.size()>0: return
	var fitted: Dictionary={} # 先读基座，利用真实弹药归属区别之后的弹药卡。
	for kind: String in ["base","projectile"]: # 与背包的同类发放序一致。
		var ids: Array[String]=_state.build.inventory.ids(kind) # 不按随机字典顺序分配编号。
		for index: int in ids.size(): # 候选始终使用真实仓库 UID。
			var uid: String=ids[index] # 本件原有实例号。
			var card: Dictionary=_state.build.inventory.card(uid) # 当前房间的独立记录快照。
			var caption: String=RiftCardText.display_name_for(_state.build,card) # 图像和名称沿用背包投影。
			var tier: int=RiftRarity.tier(int(card.score)) # 名称和卡缘已经体现的品阶。
			var slots:=PackedInt32Array() # 空弹槽使用 -1，实装弹药保留当前品阶色。
			for ammo: String in _state.build.sockets(uid): # 和实体卡及弹槽印记使用同一顺序。
				if not ammo.is_empty(): fitted[ammo]=true
				slots.append(RiftRarity.tier(int(_state.build.inventory.card(ammo).get("score",-1))))
			var inlays:=PackedInt32Array() # 已装镶片按实际颜色区分，数量和空位单独保留。
			for book: Dictionary in card.affixes: inlays.append(RiftCommerceInventory.book_tier(_state,book))
			var appearance: Array=[kind,card.definition,tier,int(card.stars),slots,int(card.affix_limit),inlays,fitted.has(uid)] # 只用玩家在货格能读到的特征。
			_cards[uid]=card
			_card_rows.append({"value":uid,"title":caption,"group":kind,"tier":tier,"stars":int(card.stars),"ordinal":index+1,"appearance":appearance})
			if kind=="base":
				if not _matches.has(card.definition): _matches[card.definition]=[]
				_matches[card.definition].append(uid)
	for index: int in _state.data.books.size(): # 真书索引与等价的卡上词条位置不混用。
		var book: Dictionary=_state.data.books[index] # 已校验背包书。
		_books.append(_book_row(book,index))

## [param rows] 同一匣位的相容材料。只有同图、同印记的货格留小号，保留原发放序号。
func _mark_copies(rows: Array[Dictionary]) -> void:
	var groups: Dictionary={} # 先分组，切换筛选或翻页不会重新编号。
	for i: int in rows.size(): # 空槽与可选材料无需标记。
		var look: Variant=rows[i].get("appearance") # 卡片读印记组合、书和词条读统一的词条身份与档位。
		if look==null: continue
		groups.get_or_add(look,[]).append(i)
	for peers: Array in groups.values(): # 仅在实际相容列表内需要区分两份相同外观的实例。
		if peers.size()<2: continue
		for i: int in peers: # 独立视图标记，不影响借用同一库存索引的其它工序。
			rows[i]=rows[i].duplicate()
			rows[i]["copy_mark"]=int(rows[i].ordinal)

## [param book] 词条及品质，[param index] 原始货位。语义种类复用背包的效果归类。
func _book_row(book: Dictionary,index: int) -> Dictionary:
	var catalog: RiftAffixCatalog=_state.rules.build_catalog.affix_catalog # 真正品质所在的目录。
	var def: Dictionary=catalog.definition_for(book.id) # 基础标题独立于品质和稀有度。
	var grade: int=int(book.quality) # 0 起始的实际档位。
	return {"value":index,"title":str(def.name),"group":RiftAssemblyAffix._category(def.qualities[grade].effects),
		"tier":RiftCommerceInventory.book_tier(_state,book),"quality":grade if catalog.quality_count(book.id)>1 else -1,"ordinal":index+1,"appearance":book}

## [param action] 加工工序，[param field] 选择槽，[param uid] 已选主卡，[param args] 已选槽或书。
func _eligible(action: String,field: String,uid: String,args: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary]=[] # 限制在真实材料及两个有意的虚位选项。
	var main: Dictionary=_cards.get(uid,{}) # 空工位无法派生材料。
	match field:
		"target":
			for row: Dictionary in _card_rows: # 工件必有一条可完成路径。
				if _target(action,str(row.value),_cards[row.value]): rows.append(row)
		"material":
			if main.is_empty(): return rows
			for row: Dictionary in _card_rows: # 熔合顺序与工件一致，排除同一实例及过高星级。
				if _donor_card(uid,main,str(row.value),_cards[row.value]): rows.append(row)
		"book":
			for row: Dictionary in _books: # 镶刻书需有合法的新增位或可覆盖的旧槽。
				var index: int=int(row.value) # 实际书本下标。
				if action=="enchant" and _can_inscribe(uid,main,_state.data.books[index]) or action=="upgrade_book" and not RiftForgePlan.quality_plan(_state,action,"",{}, {"book":index}).is_empty():
					rows.append(row)
		"affix":
			if main.is_empty(): return rows
			var book: Dictionary=_known_book(args.get("book")) # 未选书时无镶刻槽可选。
			if action=="enchant" and RiftForgePlan.inscription(_state,main,book,-1,uid)!=null:
				rows.append(_vacant("空槽", "加在空槽，保留已装词条"))
			for index: int in main.affixes.size(): # 使用台上实际镶片的独立下标。
				if not _slot(action,uid,main,index,book): continue
				rows.append(_book_row(main.affixes[index],index))
		"donor_book":
			var chosen: int=int(args.get("book",-1)) if action=="upgrade_book" else -1 # 目标册不能同时作为材料。
			var index: int=int(args.get("affix",-1)) # 或者由卡上的镶片确定材料书。
			var book: Dictionary=_known_book(chosen) if action=="upgrade_book" else (main.affixes[index] if RiftForgePlan.affix_index(main,index) else {}) # 折扣只接收等品质同名书。
			if book.is_empty(): return rows
			rows.append(_vacant("不用材料", "支付完整费用，保留背包书"))
			for row: Dictionary in _books: # 选藏书仍然按真实编号。
				if int(row.value)!=chosen and _state.data.books[int(row.value)]==book: rows.append(row)
	return rows

## [param action] 工序，[param uid] 卡身份，[param card] 真工件。过滤与该工位完全不相容的材料。
func _target(action: String,uid: String,card: Dictionary) -> bool:
	match action:
		"upgrade","fusion":
			if card.kind!="base" or _state.rules.economy.star_price(int(card.stars))<0: return false
			if action=="upgrade": return true
			for other: String in _matches.get(card.definition,[]): # 只检查此品种可能的熔合副件。
				if _donor_card(uid,card,other,_cards[other]): return true
		"enchant":
			if int(card.affix_limit)<=0: return false
			var tried: Dictionary={} # 等品质同款书无需重复判断兼容性。
			for book: Dictionary in _state.data.books: # 找到任一合法槽便可作为工件。
				if tried.has(book): continue
				tried[book]=true
				if _can_inscribe(uid,card,book): return true
		_:
			for index: int in card.affixes.size(): # 抽取、淬质和洗炼均按当前真槽判断。
				if _slot(action,uid,card,index,{}): return true
	return false

## [param uid] 工件 UID，[param card] 工件，[param other] 候选 UID，[param item] 候选材料卡。
func _donor_card(uid: String,card: Dictionary,other: String,item: Dictionary) -> bool:
	return other!=uid and not RiftEventMirrors.locked(_state.build.inventory,other) and item.kind=="base" and card.kind=="base" and item.definition==card.definition and int(item.stars)<=int(card.stars)

## [param card] 目标，[param book] 真实书。复用镶刻计划的空槽和覆盖判定。
func _can_inscribe(uid: String,card: Dictionary,book: Dictionary) -> bool:
	if card.is_empty() or not card.kind in _state.rules.build_catalog.affix_catalog.definition_for(book.id).targets: return false
	if RiftForgePlan.inscription(_state,card,book,-1,uid)!=null: return true
	for index: int in card.affixes.size(): # 空位不可用时检查真正可换的一枚。
		if RiftForgePlan.inscription(_state,card,book,index,uid)!=null: return true
	return false

## [param action] 工序，[param uid] 工件 UID，[param card] 工件，[param index] 现有槽，[param book] 可选的镶入书。
func _slot(action: String,uid: String,card: Dictionary,index: int,book: Dictionary) -> bool:
	match action:
		"enchant": return RiftForgePlan.inscription(_state,card,book,index,uid)!=null
		"upgrade_affix": return not RiftForgePlan.quality_plan(_state,action,uid,card,{"affix":index}).is_empty()
		"reroll": return _can_reroll(uid,card,index)
	return action=="extract"

## [param card] 真工件，[param index] 正在换样的槽。只看同品阶有无合法替换，付费仍走原抽取流程。
func _can_reroll(uid: String,card: Dictionary,index: int) -> bool:
	if _reroll_grades.is_empty(): _index_rerolls()
	var current: Dictionary=card.affixes[index] # 洗炼不能再次给到同一词条身份。
	var tier: int=RiftCommerceInventory.book_tier(_state,current) # 只使用权威品阶。
	if tier<0: return false
	var records: Array=card.affixes.duplicate() # 只替换当前候选的浅副本。
	for alternative: Dictionary in _reroll_grades[tier]: # 只搜同档已纳入洗炼权重的合法品质。
		if alternative.id==current.id: continue
		records[index]=alternative
		if RiftForgePlan.legal_records(_state,card,records,uid): return true
	return false

## 洗炼按同品阶等权选不同身份。按实际区域书池品质权重准备可检查的条目。
func _index_rerolls() -> void:
	_reroll_grades=[[],[],[],[]]
	var catalog: RiftAffixCatalog=_state.rules.build_catalog.affix_catalog # 先过滤非玩家书，避免逐卡重编整池。
	var book_pool: RiftBookLootProfile=_state.progression_profile("blacksmith").books # 当前铺的实际品质先验。
	if book_pool==null: return
	for id: String in RiftBookRollPool.eligible_ids(catalog,RiftBookRollPool.context(_state.build)): # 与实际洗炼资格同步。
		var count: int=catalog.quality_count(id) # 固定品质与多档品质各有原权重协议。
		for quality: int in count: # 与洗炼池采用相同的品质允许条件。
			var tier: int=RiftRarity.tier(catalog.book_score(id,quality)) # 同档替换。
			if tier>=0 and (count==1 or book_pool.quality_weights[quality]>0):
				_reroll_grades[tier].append({"id":id,"quality":quality})

## [param value] 可选的书本下标，返回已存在书或空。
func _known_book(value: Variant) -> Dictionary:
	return _state.data.books[int(value)] if RiftCommerceInventory.book_index(_state,value) else {}

## [param title] 短名，[param detail] 按需读取的原操作后果。虚位在任何手动筛选下都保持可用。
static func _vacant(title: String,detail: String) -> Dictionary:
	return {"value":-1,"title":title,"detail":detail,"group":"","tier":-1}
