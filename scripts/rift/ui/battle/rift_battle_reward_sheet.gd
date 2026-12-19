## 承接已入账的事实，为实物舞台和刻度准备真实物件，不在此处发放。
extends RefCounted
class_name RiftBattleRewardSheet

## 确实获得的卡书与原详情共用冻结实例。
const Readout = preload("res://scripts/rift/ui/production/card_readout/rift_card_readout_data.gd")
## 拆账时只显示真实发生的来源。
const PORTIONS := {"room":"房间","field":"战场","bounty":"赏金","interest":"利息","bundle":"额外奖励",
	"contract_income":"合同收益","repayment":"还款"}

## [param receipt] 已提交回执。零差额不会占用展陈位置。
static func metrics(receipt: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = [] # 短标签由图标替代，来源留在主动查看。
	for spec: Array in [["sun","本场阳光","economy"],["xp","本场经验","stars"],
		["capacity_delta","部署容量","capacity"],["bonus_sun_delta","常驻胜利阳光","economy"]]:
		var value: int = int(receipt.get(spec[0], 0)) # 保留净入账的实际正负。
		if value == 0:
			continue
		var body: PackedStringArray = [] # 阳光与经验仍可读到完整拆账。
		var parts: Dictionary = receipt.get(str(spec[0])+"_parts", {}) # 账本已经确认的部分。
		for key: String in parts:
			if int(parts[key]) != 0:
				body.append(str(PORTIONS.get(key,key))+"  "+signed(int(parts[key])))
		result.append({"uid":spec[0],"title":spec[1],"glyph":spec[2],"caption":signed(value),
			"body":"\n".join(body),"negative":value<0})
	var payout: Dictionary = receipt.get("payout", {}) # 主档收入只在真正结算时存在。
	if int(payout.get("coins",0)) > 0:
		result.append({"uid":"coins","title":"主档金币","glyph":"coin","caption":signed(int(payout.coins)),
			"body":"已存入玩家档案。"})
	if int(payout.get("score",0)) > 0:
		result.append({"uid":"score","title":"旅途积分","glyph":"stars","caption":str(payout.score)})
	return result

## [param receipt] 已提交回执，[param build] 原战场权威目录与仍存在的装备，仅用于读图和检视。
static func objects(receipt: Dictionary, build: RiftBuildState) -> Array[Dictionary]:
	var result: Array[Dictionary] = [] # 独立实例保留稳定顺序，并可按页看完。
	for entry: Dictionary in receipt.get("cards", []):
		result.append(_card(entry, build, false))
	for book: Dictionary in receipt.get("books", []):
		var uid: String = "book_%d" % result.size() # 同卷同品质也对应两次实物。
		var item: Dictionary = _object(uid, "book", book) # 使用冻结评分和真实书名。
		item.caption = ""
		item.physical.quality = int(book.get("quality", -1))
		item.physical.quality_count = int(book.get("grades", 1))
		if build != null and not build.catalog.affix_catalog.definition_for(str(book.id)).is_empty() and int(book.quality)>=0 and int(book.quality)<build.catalog.affix_catalog.quality_count(str(book.id)):
			item.detail = Readout.book(build.catalog.affix_catalog, book)
			item.physical.affixes.append(_inscription(build,book,"book"))
		result.append(item)
	for upgraded: Dictionary in receipt.get("upgrades", []):
		result.append(_card(upgraded, build, true))
	var payout: Dictionary = receipt.get("payout", {}) # 奖励和主档的实得物件都来自落盘回执。
	var catalog: Dictionary = payout.get("items", {}) # 包括多件同种实际消耗品。
	for key: String in catalog:
		var count: int = int(catalog[key]) # 不为未发放项造占位格。
		if count <= 0:
			continue
		var definition: Dictionary = ItemRegistry.get_item_definition(key) if ItemRegistry.has_item(key) else {} # 使用玩家物品自己的名和说明。
		var path: String = "res://assets/adventure/ui/items/consumables/"+key+".png" # 复用现有主档图标。
		result.append({"uid":"payout_"+key, "title":str(definition.get("name",key)), "caption":"×%d"%count,
			"body":str(definition.get("description","")), "icon_path":path})
	return result

## [param uid] 原物身份，[param kind] 卡或书的物理品类，[param record] 冻结回执。全页清单仅登记路径，不提前持有纹理。
static func _object(uid: String, kind: String, record: Dictionary) -> Dictionary:
	var rarity: int = RiftRarity.tier(int(record.score)) # 原评分而非结果页新增的品质。
	var art_path: String = RiftUiArt.uri(str(record.icon_key)) # 仅当前展示页解析真实目录图像。
	var facts: Dictionary = {"identity":uid,"title":str(record.name),"kind":kind,"art_path":art_path,"rarity":rarity,
		"finish_id":RiftFinishProfile.finish_id(kind,rarity),"tint":RiftBattleSkin.tier(int(record.score)),
		"stars":int(record.get("stars",0)),"affixes":[],"sockets":[],"socket_facts":[],
		"optional_rendering_disabled":Global.config_service!=null and Global.config_service.optional_rendering_disabled} # 3D 背板直接使用商店同工艺。
	return {"uid":uid,"title":str(record.name),"body":str(record.get("detail","")),"detail":{},"physical":facts,"icon_path":art_path}

## [param entry] 冻结物件，[param build] 本局借用的只读目录，[param upgrade] 是否实际改星。
static func _card(entry: Dictionary, build: RiftBuildState, upgrade: bool) -> Dictionary:
	var uid: String = str(entry.uid) # 同种卡不合并。
	var source: Dictionary = entry.get("instance", {}) # 发放时已经记录的正式物理规格。
	var item: Dictionary = _object(uid, str(entry.kind), entry) # 不从旧库存猜新获得的卡。
	item.caption = "%d → %d ★" % [int(entry.from_stars), int(entry.to_stars)] if upgrade else ""
	item.physical.affix_limit = int(source.get("affix_limit",0))
	item.physical.sockets.resize(int(source.get("slot_count",0)))
	if build != null and not source.is_empty():
		item.detail = Readout.specimen(build,source,str(entry.name))
		for affix: Dictionary in source.get("affixes",[]): # 真实已印上的词条也以实物显示。
			item.physical.affixes.append(_inscription(build,affix,str(entry.kind)))
		var fitted: Array[String] = build.sockets(uid) # 仅已有原卡可以保留实际装备。
		for index: int in range(mini(fitted.size(),item.physical.sockets.size())):
			var ammo: Dictionary = build.inventory.card(fitted[index]) # 空槽不显示印图。
			if not ammo.is_empty():
				item.physical.sockets[index] = RiftUiArt.uri(RiftUiArt.card_key(build,ammo)) # 冻结路径而非纹理。
	return item

## [param facts] 当前页的单件纯展示事实；只有可见页才取得真实纹理。
## 不修改冻结回执或物件顺序，返回由实体与热区在本页持有的独立副本。
static func materialize(facts: Dictionary) -> Dictionary:
	var item: Dictionary = facts.duplicate(true) # 冻结清单始终不持有 GPU 资源。
	item.icon = _texture(str(item.get("icon_path","")))
	if item.has("physical"):
		var physical: Dictionary = item.physical # 与实体卡使用同一个权威物件描述。
		physical.art = item.icon
		for index: int in physical.sockets.size(): # 仅可见卡的真实弹槽需要取图。
			var path: Variant = physical.sockets[index] # 空槽保持 null。
			physical.sockets[index] = _texture(path) if path is String else null
	return item

## [param path] 已登记的实际美术路径；缺图保持既有空图回退。
static func _texture(path: String) -> Texture2D:
	return load(path) as Texture2D if not path.is_empty() and ResourceLoader.exists(path,"Texture2D") else null

## [param build] 权威目录，[param affix] 冻结词条记录，[param target] 实物类型。给已有印刷机制传入真实品质。
static func _inscription(build: RiftBuildState, affix: Dictionary, target: String) -> Dictionary:
	var catalog: RiftAffixCatalog = build.catalog.affix_catalog # 只读已发布的合法定义。
	var detail: Dictionary = RiftAssemblyAffix.describe(catalog,affix,target) # 与卡面和悬停一致。
	var rarity: int = RiftRarity.tier(catalog.book_score(str(affix.id),int(affix.quality))) # 真实品质算出的工艺。
	return {"id":str(affix.id),"kind":"affix","title":str(detail.name),"tint":detail.color,"category":str(detail.key),
		"quality":int(affix.quality),"quality_count":int(detail.grades),"rarity":rarity,
		"finish_id":RiftFinishProfile.finish_id("affix",rarity),"detail":RiftPhysicalDescriptor.effect_text(detail)}

## [param amount] 已保存的符号差额。
static func signed(amount: int) -> String:
	return ("+" if amount > 0 else "") + str(amount)
