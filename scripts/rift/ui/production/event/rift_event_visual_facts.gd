## 只读事件图示：读取公开分支的配置，绝不调用随机、执行计划或预知结果。
extends RefCounted

const EventText = preload("res://scripts/localization/rift_event_text.gd")

const HEADINGS: Dictionary={
	"gear":"弹仓重编","watch":"节拍互换","ammo":"固有效果嫁接","scrap":"减轻卡牌重量",
	"vending":"混沌弹药","clockdoor":"找到静止的钟","coin":"赌局","nail":"弹槽铭刻",
	"copy":"共享培养","contract":"试炼反转","pages":"复合魔典","lamp":"战败回溯","road":"支路通行"
}
const NOTES: Dictionary={
	"gear":"增加取弹次数，不增加物理槽或容量","watch":"指定两株植物，交换攻击间隔；攻速提升最多50%",
	"ammo":"消耗材料弹药，保留目标弹药并移植一种固有效果","scrap":"消耗一张材料卡，目标卡最低减至0容量",
	"vending":"投入普通20伤、1容量弹药；成功后每次发射变换弹种","clockdoor":"猜中后生效3场非首领战，每8秒触发一次",
	"coin":"下注50～350阳光；以下均为净收益","nail":"取下一项附魔，刻入物理槽；不占弹药附魔位",
	"copy":"镜像共享星级、附魔；部署各自计费，禁止出售或再复制","contract":"永久改写试炼，只允许数值型试炼",
	"pages":"消耗所选书籍，合成一本书；只占一个附魔位","lamp":"非首领战败后可重打同一遭遇，不扣容错",
	"road":"返回同一分叉的其他非事件房间，不额外推进节点"
}
static func primary(state: RiftRunState) -> Dictionary:
	for choice: Dictionary in state.rules.events.events[state.data.event.id].choices:
		if choice.id!="leave":
			return choice
	return {}

static func rows(state: RiftRunState,choice: Dictionary,args: Dictionary={}) -> Array[Dictionary]:
	var out: Array[Dictionary]=[]
	for branch: Dictionary in choice.get("branches",[]):
		if branch.ops.is_empty():
			continue
		var item: Dictionary=_outcome(state,branch.ops[0],args)
		if not item.is_empty():
			item["probability"]=float(branch.weight)/10.0
			out.append(item)
	return out

static func _outcome(state: RiftRunState,op: Dictionary,args: Dictionary) -> Dictionary:
	match str(op.op):
		"gear": return counted("+"+str(int(op.count)),Global.localization.revision_text("ui.rift.rift_event_visual_facts._outcome", "次额外取弹"),"link",int(op.count))
		"clock":
			match str(op.mode):
				"swap": return fact(Global.localization.revision_text("ui.rift.rift_event_visual_facts._outcome", "互换"),Global.localization.revision_text("ui.rift.rift_event_visual_facts._outcome", "双方节拍"),"speed")
				"mean": return fact(Global.localization.revision_text("ui.rift.rift_event_visual_facts._outcome", "同步"),Global.localization.revision_text("ui.rift.rift_event_visual_facts._outcome", "取间隔均值"),"speed")
				"inherit": return fact(Global.localization.revision_text("ui.rift.rift_event_visual_facts._outcome", "继承"),Global.localization.revision_text("ui.rift.rift_event_visual_facts._outcome", "两株较快节拍"),"speed")
		"graft":
			var delta: int=int(op.delta)
			return fact("%+d"%delta,Global.localization.revision_text("ui.rift.rift_event_visual_facts._outcome", "容量 · 嫁接成功"),"capacity",delta>0)
		"recycle": return fact("−"+str(int(op.amount)),Global.localization.revision_text("ui.rift.rift_event_visual_facts._outcome", "目标容量"),"capacity")
		"chaos":
			if int(op.mode)<0:
				return fact(Global.localization.revision_text("ui.rift.rift_event_visual_facts._outcome", "失去"),Global.localization.revision_text("ui.rift.rift_event_visual_facts._outcome", "投入的弹药"),"death",true)
			var item: Dictionary=fact(Global.localization.revision_text("ui.rift.rift_event_visual_facts._outcome", "混沌") if int(op.mode)==0 else Global.localization.revision_text("ui.rift.rift_event_visual_facts._outcome", "进阶"),Global.localization.revision_text("ui.rift.rift_event_visual_facts._outcome", "每次发射随机"),"link")
			var art: Array[String]=[]
			for id: String in RiftEventCardMods.CHAOS[int(op.mode)]:
				art.append("ammo_"+id)
			item["art"]=art
			return item
		"wager":
			var n: int=int(op.multiplier)
			var stake: int=int(args.get("stake",0))
			return fact("%+d"%(n*stake) if stake>0 else Global.localization.revision_text("ui.rift.rift_event_visual_facts._outcome", "%+d倍")%n,Global.localization.revision_text("ui.rift.rift_event_visual_facts._outcome", "净阳光") if stake>0 else Global.localization.revision_text("ui.rift.rift_event_visual_facts._outcome", "净赌注"),"economy",n<0)
		"socket_marks": return counted(str(int(op.count)),Global.localization.revision_text("ui.rift.rift_event_visual_facts._outcome", "个永久刻印槽"),"link",int(op.count))
		"mirror_cards": return counted("+"+str(int(op.count)),Global.localization.revision_text("ui.rift.rift_event_visual_facts._outcome", "个共享培养镜像"),"link",int(op.count))
		"reverse_trial":
			match str(op.mode):
				"one": return fact(Global.localization.revision_text("ui.rift.rift_event_visual_facts._outcome", "反转 1"),Global.localization.revision_text("ui.rift.rift_event_visual_facts._outcome", "永久试炼"),"link")
				"erase": return fact(Global.localization.revision_text("ui.rift.rift_event_visual_facts._outcome", "反转 1"),Global.localization.revision_text("ui.rift.rift_event_visual_facts._outcome", "另抹除1项"),"link")
				"two": return fact(Global.localization.revision_text("ui.rift.rift_event_visual_facts._outcome", "反转 2"),Global.localization.revision_text("ui.rift.rift_event_visual_facts._outcome", "永久试炼"),"link")
		"stasis": return fact(String.num(float(op.seconds),1)+Global.localization.revision_text("ui.rift.rift_event_visual_facts._outcome", "秒"),Global.localization.revision_text("ui.rift.rift_event_visual_facts._outcome", "全场敌军时停"),"speed")
		"compound":
			var item: Dictionary=fact(str(int(op.count))+" → 1",Global.localization.revision_text("ui.rift.rift_event_visual_facts._outcome", "书籍合订"),"link")
			item["art"]=[]
			for index: int in int(op.count):
				item.art.append("book")
			return item
		"rewinds": return counted("+"+str(int(op.count)),Global.localization.revision_text("ui.rift.rift_event_visual_facts._outcome", "次免扣命重战"),"heal",int(op.count))
		"branch_passes": return counted("+"+str(int(op.count)),Global.localization.revision_text("ui.rift.rift_event_visual_facts._outcome", "次额外路线"),"link",int(op.count))
	return {}

static func fact(value: String,detail: String,glyph: String,loss: bool=false) -> Dictionary:
	return {"value":value,"detail":detail,"glyph":glyph,"loss":loss}

static func counted(value: String,detail: String,glyph: String,count: int) -> Dictionary:
	var item: Dictionary=fact(value,detail,glyph)
	item["pips"]=count
	return item

## 已确认的卡改造专用投影。只从实际库存与已保存的回执取值。
static func changes(state: RiftRunState,entry: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	var uid: String=str(entry.get("uid",""))
	var card: Dictionary=state.build.inventory.card(uid)
	if card.is_empty():
		return result
	var before: Dictionary=entry.get("before",{})
	var after: Dictionary=card.get("event_mods",{})
	if before.get("capacity_delta",0)!=after.get("capacity_delta",0):
		var value: int=state.build.inventory.capacity(uid)
		result.append(fact("%d → %d"%[int(entry.get("before_capacity",value)),value],Global.localization.revision_text("ui.rift.rift_event_visual_facts.changes", "容量"),"capacity",value>int(entry.get("before_capacity",value))))
	if before.get("attack_interval",0)!=after.get("attack_interval",0):
		var value: float=RiftEventCardMods.interval(state.build.catalog,card)
		var old: float=float(entry.get("before_interval",value))
		result.append(fact(Global.localization.revision_text("ui.rift.rift_event_visual_facts.changes", "%.2f → %.2f秒")%[old,value],Global.localization.revision_text("ui.rift.rift_event_visual_facts.changes", "攻击间隔"),"speed",value>old))
	if before.get("grafts",[])!=after.get("grafts",[]):
		for graft: Dictionary in after.get("grafts",[]):
			if graft not in before.get("grafts",[]):
				var rule: Dictionary=state.build.catalog.projectiles[graft.definition].effects[int(graft.index)]
				var label: String=EventText.effect_name(str(rule.kind))
				result.append(fact("＋"+label,Global.localization.revision_text("ui.rift.rift_event_visual_facts.changes", "固有效果"),"link"))
	if after.has("chaos") and before.get("chaos",-1)!=after.chaos:
		result.append(_outcome(state,{"op":"chaos","mode":after.chaos},{}))
	if before.get("repeat_slot",{})!=after.get("repeat_slot",{}):
		result.append(fact("+"+str(int(after.repeat_slot.count)),Global.localization.revision_text("ui.rift.rift_event_visual_facts.changes", "第%d槽额外取弹")%(int(after.repeat_slot.slot)+1),"link"))
	if before.get("socket_affixes",{})!=after.get("socket_affixes",{}):
		for slot: String in after.get("socket_affixes",{}):
			if not before.get("socket_affixes",{}).has(slot):
				var book: Dictionary=after.socket_affixes[slot]
				result.append(fact(Global.localization.revision_text("ui.rift.rift_event_visual_facts.changes", "%d号槽")%(int(slot)+1),Global.localization.text("rift.affix.%s.name" % str(book.id), str(state.build.catalog.affix_catalog.definition_for(book.id).name)),"link"))
	return result
