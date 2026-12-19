## 纸页里的书、真实物件和资源读数。悬停与长按沿用卡牌详情。
extends RefCounted

const EventText = preload("res://scripts/localization/rift_event_text.gd")

## 事件所有小卡和正文使用同一组墨色。
const Folio := preload("res://scripts/rift/ui/production/event/rift_event_folio.gd")
## 附魔效果由原卡牌详情提供。
const Readout := preload("res://scripts/rift/ui/production/card_readout/rift_card_readout_data.gd")
## 消耗和收入使用纸上仍清楚的两种色温。
const GAIN: Color = Color("455e43")
const LOSS: Color = Color("874b3e")

## [param state] 已揭晓的真实物品和试炼，[param entry] 单个结构化回执。
static func outcome(state: RiftRunState,entry: Dictionary) -> Dictionary:
	var key: String = str(entry.key) # 视觉语义与资源类型绑定。
	if key=="event_mod":
		return {"title":str(entry.title),"detail":str(entry.detail),"symbol":"link","tint":GAIN}
	var amount: int = int(entry.get("amount",0)) # 收支或升到的真实星级。
	var sign_text: String = "+" if amount>0 else "−" # 使用纸上清晰的减号。
	if key in ["sun","life","capacity","income","loan"]:
		var glyph: String = {"life":"heal","capacity":"capacity"}.get(key,"economy") # 复用背包与路线工具图案。
		var name: String = EventText.resource_name(key) # 供读屏与鼠标查看。
		var caption: String = "" # 尚未兑现的合同要保留次数。
		if entry.has("turns"):
			caption = Global.localization.text("rift.event.outcome.turns", "每胜一场 · 共 %d 次") % int(entry.turns)
		return {"title":sign_text+str(absi(amount)),"detail":caption,"symbol":glyph,"access":name,"tint":GAIN if amount>0 else LOSS}
	if key=="trial":
		var trial: Dictionary = state.data.trials[int(entry.index)] # 登记过的真实契约。
		var definition: Dictionary = state.rules.cycle.trial_definition(str(trial.id),int(trial.floor)) # 使用原试炼名称。
		return {"title":EventText.trial_label(str(trial.id), str(definition.label).get_slice(" · ",0)),"detail":Global.localization.text("rift.event.outcome.trial_pause", "暂停 %d 场非首领战") % int(entry.turns),"route_icon":"trial"}
	if key in ["book","affix"]:
		var item: Dictionary
		var record: Dictionary={"id":entry.id,"quality":entry.quality}
		if state.valid_book(record):
			item=book(state,record)
		else:
			# 历史物品不打开当前可装备的详情，也不显示已不存在的生效效果。
			var definition: Dictionary=preload("res://scripts/rift/run/rift_draw_archive.gd").receipt_definition(state,record)
			item={"title":str(definition.get("name","旧版附魔书")),"detail":"历史回执","portrait":"book"}
		item["mark"] = "↑" if key=="affix" else sign_text
		item["tint"] = GAIN if amount>0 else LOSS
		return item
	var record := {"kind":entry.kind,"definition":entry.id} # 被消耗的卡仍能保有自己的印图。
	var art: String = RiftUiArt.card_key(state.build,record) # 真实品种的小型肖像。
	var payload: Dictionary = RiftAssemblyModel.card(state.build,str(entry.uid),RiftAssemblyModel.owner_map(state.build)) # 在库物品复用完整详情。
	var facts := {"title":RiftCardText.display_name_for(state.build,record),"portrait":art,"readout":payload,"mark":sign_text,"tint":GAIN if amount>0 else LOSS} # 默认是一件收入或消耗。
	if key=="star":
		facts["mark"] = str(amount)
		facts["star"] = true
	if key=="strategy":
		facts["mark"] = ""
		facts["detail"] = EventText.strategy_name(str(entry.mode))
		facts["symbol"] = "link"
	return facts

## [param state] 局内词条目录，[param record] 已揭晓或在库的书目及品质。
static func book(state: RiftRunState,record: Dictionary) -> Dictionary:
	var detail: Dictionary = Readout.book(state.rules.build_catalog.affix_catalog,record) # 真实效果也可固定查看。
	var title: String = str(detail.name) # 同名多级书保留实际品质档位。
	if int(detail.grades)>1:
		title += " "+RiftAssemblyPopover.roman(int(record.quality))
	return {"title":title,"portrait":"book","readout":detail}

## [param line] 旧存档冻结的结果，能辨认的资源读数仍按图标呈现。
static func legacy(line: String) -> Dictionary:
	var names: Dictionary = {"阳光 ":"economy","容错 ":"heal","永久容量 ":"capacity"} # 兼容正式旧回执的前缀。
	for prefix: String in names: # 使用已经保存的数值及符号。
		if line.begins_with(prefix) and line.trim_prefix(prefix).is_valid_int():
			var value: String = line.trim_prefix(prefix) # 不重新计算旧事件。
			return {"title":value,"symbol":names[prefix],"access":EventText.legacy_resource(prefix.strip_edges()),"tint":LOSS if value.begins_with("-") else GAIN}
	var title: String = line.get_slice(" · 附魔上限",0) # 旧卡的长属性保留在背包真实详情中。
	return {"title":title.replace("获得：","＋ ").replace("失去：","− ").replace("交出：","− ")}

## [param host] 纸上的行或网格，[param item] 公开物项，[param portrait] 登记缩略图并交给当前页分批加载。
## [param picked] 是否已兑现，[param action] 可选点击操作。
static func add(host: Control,item: Dictionary,portrait: Callable,picked: bool=false,action: Callable=Callable()) -> Button:
	var tile: Button = Folio.link(host,"") # 图和短名称保持一致的命中范围。
	var enlarged: bool=bool(item.get("visual_large",false))
	tile.custom_minimum_size.y = 108 if enlarged else 76
	if enlarged:
		tile.add_theme_stylebox_override("normal",RiftAssemblyTheme.flat(Color("f0e4ca"),item.get("accent",Color("b5a07d")).darkened(.20),5))
		tile.add_theme_stylebox_override("hover",RiftAssemblyTheme.flat(Color("e0e8cf"),Color("657c55"),5))
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.accessibility_name = str(item.get("access",""))+" "+str(item.title)
	var inner := MarginContainer.new() # 压边与字列间的纸上留白。
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_child(inner)
	inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inner.offset_left = 9
	inner.offset_right = -12
	var row := HBoxContainer.new() # 已有物象、文字、实际变化依次可扫读。
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation",10)
	inner.add_child(row)
	var art: String = str(item.get("portrait","")) # 读物封页或植物印图。
	var symbol: String = str(item.get("symbol","")) # 读数与发射策略的语义图。
	if not art.is_empty():
		var image := TextureRect.new() # 先保留原图尺寸，读盘结束后也不改变文字位置。
		image.custom_minimum_size = Vector2(76,76) if enlarged else Vector2(54,54)
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		image.mouse_filter = Control.MOUSE_FILTER_IGNORE
		image.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(image)
		portrait.call(art,image)
	elif item.has("route_icon"):
		var image := TextureRect.new() # 原路线工具的契约印记。
		image.custom_minimum_size = Vector2(34,34)
		image.texture = RiftRouteConfig.icon(str(item.route_icon))
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		image.modulate = Folio.ACTION
		image.mouse_filter = Control.MOUSE_FILTER_IGNORE
		image.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(image)
	elif not symbol.is_empty():
		_icon(row,symbol)
	var words := VBoxContainer.new() # 条件只在真实延迟收益、暂停或策略中出现。
	words.add_theme_constant_override("separation",1)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(words)
	Folio.words(words,str(item.title),29 if enlarged else 26,item.get("tint",Folio.INK))
	var note: String = str(item.get("detail","")) # 空文案不占行。
	if not note.is_empty():
		if not symbol.is_empty() and not art.is_empty():
			_icon(row,symbol)
		Folio.words(words,note,21,Folio.MUTED)
	var mark: String = "✓" if picked else str(item.get("mark","")) # 已拿走的书原位置留下一枚勾。
	if bool(item.get("star",false)):
		var star: RiftAssemblyGlyph = RiftAssemblyGlyph.marks(row,"stars",1,1,[],23) # 强化沿用原来的星标。
		star.tint = Color("8e6632")
	if not mark.is_empty():
		var sign: Label = Folio.words(row,mark,26,item.get("tint",GAIN)) # 成本、获取读数独立于书名。
		sign.autowrap_mode = TextServer.AUTOWRAP_OFF
		sign.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var readout: Dictionary = item.get("readout",{}) # 只有在库实例或已揭晓书才绑定完整详情。
	if not readout.is_empty():
		RiftAssemblyHover.bind(tile,readout,not action.is_valid())
		if action.is_valid() and not picked:
			var hold := RiftCommerceHold.new() # 长按详情会消费松手动作。
			tile.add_child(hold)
			hold.setup(tile)
	if action.is_valid():
		tile.pressed.connect(action.bind(tile))
	elif readout.is_empty():
		tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.focus_mode = Control.FOCUS_NONE
	tile.disabled = picked
	if picked:
		inner.modulate.a = .60
	return tile

## [param row] 放置图形的内容行，[param key] 现有语义图标键。
static func _icon(row: Control,key: String) -> void:
	var icon: RiftAssemblyGlyph = RiftAssemblyGlyph.icon(row,key,33) # 图案与卡面和资源读数一致。
	icon.tint = icon.tint.darkened(.48)
