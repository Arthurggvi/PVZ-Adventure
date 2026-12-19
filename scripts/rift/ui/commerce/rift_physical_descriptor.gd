## 实体印刷的只读资料：同一库存身份映射为一张可翻面的卡或一本可开合的书。
extends RefCounted
class_name RiftPhysicalDescriptor

## 本地化仅用于展示，不改写原始身份及规则。
const RiftText = preload("res://scripts/localization/rift_text.gd")

## 实物、悬停和长按使用同一份卡片及词条事实。
const ReadoutData = preload("res://scripts/rift/ui/production/card_readout/rift_card_readout_data.gd")

## [param state] 权威快照，[param record] 冻结商品或库存记录，[param book] 是否书籍，[param identity] 实例或书目编号。
## 返回纯展示字段；不会改写库存、弹槽、词条及稀有度。签名变化时才重新印刷。
static func from_record(state: RiftRunState,record: Dictionary,book: bool=false,identity: Variant="") -> Dictionary:
	if state==null or record.is_empty(): return {}
	var result: Dictionary={"kind":"book" if book else str(record.kind),"art":RiftCommerceArt.item_texture(state,record,book),"title":"","tint":Color.WHITE,"stars":0,"affixes":[],"sockets":[],"detail":"","signature":"","optional_rendering_disabled":false} # 当前物件的独立展示资料。
	result.identity=str(identity)
	result.rarity=RiftCommerceInventory.book_tier(state,record) if book else RiftRarity.tier(int(record.get("score",0)))
	result.finish_id=RiftFinishProfile.finish_id(result.kind,result.rarity)
	result.quality=int(record.get("quality",-1))
	result.quality_count=state.rules.build_catalog.affix_catalog.quality_count(record.id) if book else 0
	result.affix_limit=int(record.get("affix_limit",0))
	result.star_limit=PlantCardInstance.MAX_STARS
	result.socket_facts=[]
	if book:
		result.title=RiftCardText.display_book_name(state,record)
		result.tint=RiftCardText.book_accent(state,record)
		result.affixes.append(_affix(state,record))
		result.detail=str(result.affixes[0].detail)
		result["hover"]=ReadoutData.book(state.rules.build_catalog.affix_catalog,record)
	else:
		result.title=RiftCardText.display_name_for(state.build,record)
		result.tint=RiftCardText.accent(record)
		result.stars=int(record.get("stars",0))
		var uid: String = str(identity) # 未购买样品的货位键不能代替库存实例。
		if state.build.inventory.card(uid)==record:
			var owners: Dictionary = RiftAssemblyModel.owner_map(state.build) if record.kind=="projectile" else {} # 基座无需查其他卡的装配归属。
			result["hover"]=RiftAssemblyModel.card(state.build,uid,owners)
		else:
			result["hover"]=ReadoutData.specimen(state.build,record,str(result.title))
		var base:bool=record.kind=="base" # 实物属性采用读卡面板同一数值投影。
		var hover:Dictionary=result.hover # 冻结货品的摘要与已装配卡片的结构不同。
		var readout:Dictionary=hover.get("readout",{}) # 未入库货品的预览摘要。
		if base:
			var capacity:Dictionary=hover.get("capacity",{}) # 玩家持有的卡使用最终装配容量。
			result.attribute=["容量",str(capacity.get("total",readout.get("cost","")))]
		else:
			result.attribute=["伤害",str(hover.get("damage",readout.get("damage","")))]
		for affix: Dictionary in record.get("affixes",[]): # 每块嵌片保留自己的真实品质色。
			result.affixes.append(_affix(state,affix,str(record.kind)))
		if str(record.kind)=="base": _sockets(state,record,str(identity),result)
	var loop: MainLoop=Engine.get_main_loop() # 只读取现有会话设置，不产生新的全局服务。
	if loop is SceneTree:
		var global: Node=(loop as SceneTree).root.get_node_or_null("Global") # 正式工程的原设置入口。
		if global!=null:
			var config: Variant=global.get("config_service") # 外部孤立美术预览可不安装自动加载。
			if config!=null: result.optional_rendering_disabled=bool(config.get("optional_rendering_disabled"))
	result.signature=JSON.stringify(record)+"|"+str(identity)+"|"+str(result.get("socket_signature",""))+"|"+str(result.optional_rendering_disabled)
	return result

## [param state] 当前目录，[param record] 基座记录，[param uid] 实例身份，[param result] 返回的展示资料。未购买货品仅印空槽。
static func _sockets(state: RiftRunState,record: Dictionary,uid: String,result: Dictionary) -> void:
	var installed: Array[String]=[] # 不能让冻结货品借用同种卡的弹药，空库存仍保留强类型。
	if not state.build.inventory.card(uid).is_empty(): installed=state.build.sockets(uid)
	var marks: PackedStringArray=[] # 将弹药身份及记录纳入印刷签名。
	for index: int in int(record.get("slot_count",0)): # 槽的个数直接尊重权威记录。
		var ammo: String=installed[index] if index<installed.size() else "" # 空槽具有真实空嵌位。
		var cartridge: Dictionary=state.build.inventory.card(ammo) if not ammo.is_empty() else {} # 不改写装备归属。
		var art:Texture2D=null if cartridge.is_empty() else RiftCommerceArt.item_texture(state,cartridge) # 旧接口与嵌件共用原图。
		var tier:int=RiftRarity.tier(int(cartridge.get("score",0))) # 不借宿主框的工艺。
		result.sockets.append(art)
		result.socket_facts.append({} if cartridge.is_empty() else {"uid":ammo,"art":art,"rarity":tier,"finish_id":RiftFinishProfile.finish_id("ammo",tier),"kind":"ammo"})
		marks.append(ammo+JSON.stringify(cartridge))
	result.socket_signature="|".join(marks)

## [param state] 当前真实词条目录，[param book] 词条身份与品质，[param owner] 安装对象。嵌片名与说明来自同一展示投影。
static func _affix(state: RiftRunState,book: Dictionary,owner:String="book") -> Dictionary:
	var details: Dictionary=RiftAssemblyAffix.describe(state.rules.build_catalog.affix_catalog,book,owner) # 同正式详情的当前数值。
	var tier:int=RiftCommerceInventory.book_tier(state,book) # 评分来自当前品质的目录项。
	return {"rarity":tier,"finish_id":RiftFinishProfile.finish_id("affix",tier),"quality_count":int(details.grades),"kind":"affix","category":str(details.key),"title":RiftText.affix_field(details, "name"),"tint":details.color,"detail":effect_text(details),"quality":int(book.quality),"id":str(book.id)}

## [param facts] 由正式词条投影提供的当前品质，[param context] 是否包含适用对象与品质。数值前保留真正触发条件。
static func effect_text(facts: Dictionary,context: bool=true) -> String:
	var effect: String=ReadoutData.effect(facts) # 印样、读卡和锻样共用时机描述。
	return RiftText.affix_field(facts, "grade")+"　"+RiftText.affix_field(facts, "owner")+"\n"+effect if context else effect
