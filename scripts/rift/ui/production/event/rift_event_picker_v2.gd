## 新事件目标与后续选择的短标签；纯投影，不读取隐藏结果。
extends RefCounted

const EventText = preload("res://scripts/localization/rift_event_text.gd")

static func rows(args: Dictionary,state: RiftRunState,kind: String,field: String) -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	var build: RiftBuildState=state.build
	for value: Variant in RiftEventSelection.values(state,kind,field,args):
		var title: String=str(value)
		var detail: String=""
		var portrait: String=""
		match field:
			"target","donor":
				var card: Dictionary=build.inventory.card(str(value))
				title=RiftAssemblyModel.base_name(build,str(value)) if card.kind=="base" else RiftCardText.display_name_for(build,card)
				portrait=RiftUiArt.card_key(build,card)
				detail=Global.localization.revision_text("ui.rift.rift_event_picker_v2.rows", "%d物理槽 · %d容量")%[int(card.get("slot_count",0)),build.inventory.capacity(str(value))] if card.kind=="base" else Global.localization.revision_text("ui.rift.rift_event_picker_v2.rows", "%d伤害 · %d容量")%[int(build.projectile_definition(str(value)).damage),build.inventory.capacity(str(value))]
				if kind=="event_clock":
					detail=Global.localization.revision_text("ui.rift.rift_event_picker_v2.rows", "攻击间隔 %.2f 秒")%RiftEventCardMods.interval(build.catalog,card)
				elif kind=="event_recycle":
					detail=Global.localization.revision_text("ui.rift.rift_event_picker_v2.rows", "容量 %d")%build.inventory.capacity(str(value))
			"slot":
				var uid: String=build.sockets(str(args.target))[int(value)]
				title=Global.localization.revision_text("ui.rift.rift_event_picker_v2.rows", "第 %d 槽")%[int(value)+1]
				detail=RiftCardText.display_name_for(build,build.inventory.card(uid))
			"stake":
				title=Global.localization.revision_text("ui.rift.rift_event_picker_v2.rows", "%d 阳光")%int(value)
			"effect":
				var donor: Dictionary=build.inventory.card(str(args.donor))
				var effect: Dictionary=build.catalog.projectiles[donor.definition].effects[int(value)]
				title=EventText.effect_name(str(effect.kind))
			"affix":
				var book: Dictionary=build.inventory.card(str(args.target)).affixes[int(value)]
				title=RiftCardText.display_book_name(state,book)
			"trial","second_trial":
				var trial: Dictionary=state.data.trials[int(value)]
				title=EventText.trial_label(str(trial.id), str(state.rules.cycle.trial_definition(str(trial.id),int(trial.floor)).label))
		var item: Dictionary=RiftTargetChoices.item(value,title,detail,RiftUiStyle.GOLD,portrait)
		if field=="affix":
			var book: Dictionary=build.inventory.card(str(args.target)).affixes[int(value)]
			item["portrait"]="book"
			item["readout"]=preload("res://scripts/rift/ui/production/card_readout/rift_card_readout_data.gd").book(state.rules.build_catalog.affix_catalog,book)
		result.append(item)
	return result

static func compound(state: RiftRunState) -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	for index: int in RiftEventComposite.options(state):
		var book: Dictionary=state.data.books[index]
		var item: Dictionary=RiftTargetChoices.item(index,RiftCardText.display_book_name(state,book),"",RiftCardText.book_accent(state,book),"book")
		item["readout"]=preload("res://scripts/rift/ui/production/card_readout/rift_card_readout_data.gd").book(state.rules.build_catalog.affix_catalog,book)
		result.append(item)
	return result

static func sockets(state: RiftRunState) -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	for key: String in RiftEventSocketMarks.options(state.build):
		var uid: String=key.get_slice(":",0)
		var slot: int=int(key.get_slice(":",1))
		var card: Dictionary=state.build.inventory.card(uid)
		result.append(RiftTargetChoices.item(key,RiftCardText.display_name_for(state.build,card)+" · "+uid+Global.localization.revision_text("ui.rift.rift_event_picker_v2.sockets", " · %d槽")%(slot+1),"",RiftUiStyle.GOLD,RiftUiArt.card_key(state.build,card)))
	return result
