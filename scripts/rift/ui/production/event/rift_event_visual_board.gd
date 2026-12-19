## 纸上的机制图示。复用原有图标、弹药肖像与纸页墨色，不建立额外渲染视口。
extends RefCounted

const EventText = preload("res://scripts/localization/rift_event_text.gd")
const Folio=preload("res://scripts/rift/ui/production/event/rift_event_folio.gd")
const Facts=preload("res://scripts/rift/ui/production/event/rift_event_visual_facts.gd")
const Slots=preload("res://scripts/rift/battle/rift_slot_program.gd")
const POSITIVE=Color("345b43")
const NEGATIVE=Color("964d40")
const BRONZE=Color("8a6c3c")
const SURFACE=Color("d9c9a8")

static func picture(host: Control,art: String,extent: Vector2,portrait: Callable) -> TextureRect:
	var node:=TextureRect.new()
	node.custom_minimum_size=extent
	node.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	node.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	node.mouse_filter=Control.MOUSE_FILTER_IGNORE
	node.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
	node.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	host.add_child(node)
	portrait.call(art,node)
	return node

static func center(host: Control,value: String,px: int,tint: Color=Folio.INK) -> Label:
	var node: Label=Folio.words(host,value,px,tint)
	node.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	node.add_theme_constant_override("line_spacing",2)
	return node

static func band(host: Control) -> HBoxContainer:
	var row:=HBoxContainer.new()
	row.add_theme_constant_override("separation",10)
	row.mouse_filter=Control.MOUSE_FILTER_IGNORE
	host.add_child(row)
	return row

static func tile(host: Control,loss: bool=false) -> VBoxContainer:
	var panel:=PanelContainer.new()
	panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel",RiftAssemblyTheme.flat(Color("f7efd9"),Color("b29b76") if not loss else Color("b88d79"),8))
	host.add_child(panel)
	var stack:=VBoxContainer.new()
	stack.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation",4)
	panel.add_child(stack)
	return stack

## 三或四张互斥结果牌；概率来自原分支权重，不在文本中重复计算。
static func odds(host: Control,state: RiftRunState,choice: Dictionary,args: Dictionary,portrait: Callable,compact: bool=false) -> Control:
	var section:=VBoxContainer.new()
	section.mouse_filter=Control.MOUSE_FILTER_IGNORE
	section.add_theme_constant_override("separation",9)
	host.add_child(section)
	var id: String=str(state.data.event.id)
	if not compact:
		Folio.words(section,EventText.field(id, "fact.heading", str(Facts.HEADINGS.get(id,""))),29,Folio.ACTION)
	var options: Array[Dictionary]=Facts.rows(state,choice,args)
	if options.is_empty():
		return section
	var row: HBoxContainer=band(section)
	for item: Dictionary in options:
		var column: VBoxContainer=tile(row,bool(item.loss))
		var tone: Color=NEGATIVE if item.loss else POSITIVE
		center(column,str(int(item.probability))+"%" if is_equal_approx(float(item.probability),float(int(item.probability))) else String.num(float(item.probability),1)+"%",28,BRONZE)
		var rail:=ProgressBar.new()
		rail.max_value=100
		rail.value=float(item.probability)
		rail.show_percentage=false
		rail.custom_minimum_size.y=9
		rail.mouse_filter=Control.MOUSE_FILTER_IGNORE
		rail.add_theme_stylebox_override("background",RiftAssemblyTheme.flat(SURFACE,Color.TRANSPARENT,2))
		rail.add_theme_stylebox_override("fill",RiftAssemblyTheme.flat(tone,Color.TRANSPARENT,2))
		column.add_child(rail)
		var arts: Array=item.get("art",[])
		var pips: int=int(item.get("pips",0))
		if id=="gear" and args.has("target") and args.has("slot") and not compact:
			var ammo: String=state.build.sockets(str(args.target))[int(args.slot)]
			if not ammo.is_empty():
				arts=[RiftUiArt.card_key(state.build,state.build.inventory.card(ammo))]
		if pips>0 and not compact:
			var marks: RiftAssemblyGlyph=RiftAssemblyGlyph.marks(column,"slots",pips,pips,[],17)
			marks.tint=tone
			marks.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
		elif not arts.is_empty() and not compact:
			var icons: HBoxContainer=band(column)
			icons.alignment=BoxContainer.ALIGNMENT_CENTER
			for art: String in arts:
				picture(icons,art,Vector2(30,36),portrait)
		elif not compact:
			var icon: RiftAssemblyGlyph=RiftAssemblyGlyph.icon(column,str(item.glyph),37)
			icon.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
			icon.tint=tone
		center(column,str(item.value),36 if options.size()<4 else 32,tone)
		center(column,str(item.detail),23,Folio.MUTED)
	if not compact:
		Folio.words(section,EventText.field(id, "fact.note", str(Facts.NOTES.get(id,""))),24,Folio.MUTED)
	return section

## 真实物理槽；数量标签显示该槽在取弹序列中的权重，而不是新增容量。
static func socket_strip(host: Control,state: RiftRunState,uid: String,projection: Dictionary,portrait: Callable,repeat_slot: int=-1,extra: int=0) -> Control:
	var row: HBoxContainer=band(host)
	for index: int in projection.slots.size():
		var ammo: String=projection.slots[index]
		var cell: VBoxContainer=tile(row)
		if index==repeat_slot:
			(cell.get_parent() as PanelContainer).add_theme_stylebox_override("panel",RiftAssemblyTheme.flat(Color("e0e8cf"),POSITIVE,8))
		center(cell,"%02d"%(index+1),23,Folio.MUTED)
		if not ammo.is_empty():
			picture(cell,RiftUiArt.card_key(state.build,state.build.inventory.card(ammo)),Vector2(58,58),portrait)
		else:
			var hole: RiftAssemblyGlyph=RiftAssemblyGlyph.marks(cell,"slots",1,0,[],34)
			hole.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
		center(cell,("×1 → ×"+str(extra+1) if extra>0 else "选中") if index==repeat_slot else ("—" if ammo.is_empty() else "×1"),26,POSITIVE if index==repeat_slot else Folio.INK)
	return row

## 改造后在同一纸面展示真实弹仓前后，不使用虚构示例卡。
static func gear(host: Control,state: RiftRunState,uid: String,portrait: Callable) -> Control:
	var box:=VBoxContainer.new()
	host.add_child(box)
	var projection: Dictionary=Slots.project(RiftBattleLoadouts.new(state.build),uid)
	var card: Dictionary=state.build.inventory.card(uid)
	var repeat: Dictionary=card.get("event_mods",{}).get("repeat_slot",{})
	Folio.words(box,Global.localization.revision_text("ui.rift.rift_event_visual_board.gear", "取弹序列长度  %d → %d")%[projection.slots.size(),projection.sequence.size()],30,POSITIVE)
	socket_strip(box,state,uid,projection,portrait,int(repeat.slot),int(repeat.count))
	Folio.words(box,Global.localization.revision_text("ui.rift.rift_event_visual_board.gear", "%d个物理槽 · 容量不变")%projection.slots.size(),24,Folio.MUTED)
	return box

static func change_row(host: Control,state: RiftRunState,entry: Dictionary,portrait: Callable) -> Control:
	var uid: String=str(entry.get("uid",""))
	var card: Dictionary=state.build.inventory.card(uid)
	if card.is_empty():
		return null
	var values: Array[Dictionary]=Facts.changes(state,entry)
	if values.is_empty():
		return null
	var box:=VBoxContainer.new()
	var title: HBoxContainer=band(box)
	picture(title,RiftUiArt.card_key(state.build,card),Vector2(64,64),portrait)
	var name: Label=Folio.words(title,RiftCardText.display_name_for(state.build,card),29,Folio.INK)
	name.autowrap_mode=TextServer.AUTOWRAP_OFF
	name.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	name.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	if card.get("event_mods",{}).has("repeat_slot") and entry.get("before",{}).get("repeat_slot",{})!=card.event_mods.repeat_slot:
		gear(box,state,uid,portrait)
	elif str(state.data.event.id)=="nail" and card.get("event_mods",{}).has("socket_affixes"):
		_marked(box,state,uid,portrait)
	else:
		var row: HBoxContainer=band(box)
		for item: Dictionary in values:
			var col: VBoxContainer=tile(row,bool(item.loss))
			var arts: Array=item.get("art",[])
			if not arts.is_empty():
				var icons: HBoxContainer=band(col)
				icons.alignment=BoxContainer.ALIGNMENT_CENTER
				for art: String in arts:
					picture(icons,art,Vector2(53,53),portrait)
			else:
				var glyph: RiftAssemblyGlyph=RiftAssemblyGlyph.icon(col,str(item.glyph),36)
				glyph.tint=NEGATIVE if item.loss else POSITIVE
				glyph.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
			center(col,str(item.value),35,NEGATIVE if item.loss else POSITIVE)
			center(col,str(item.detail),24,Folio.MUTED)
	host.add_child(box)
	return box

## 刻印在真实物理槽上可视化；不把每个刻印拆成独立的泛用文字回执。
static func _marked(host: Control,state: RiftRunState,uid: String,portrait: Callable) -> void:
	var row: HBoxContainer=band(host)
	var slots: Array[String]=state.build.sockets(uid)
	var marks: Dictionary=state.build.inventory.card(uid).get("event_mods",{}).get("socket_affixes",{})
	for index: int in slots.size():
		var cell: VBoxContainer=tile(row)
		var marked: bool=marks.has(str(index))
		if marked:
			(cell.get_parent() as PanelContainer).add_theme_stylebox_override("panel",RiftAssemblyTheme.flat(Color("e0e8cf"),POSITIVE,8))
		center(cell,"%02d"%(index+1),23,Folio.MUTED)
		if not slots[index].is_empty():
			picture(cell,RiftUiArt.card_key(state.build,state.build.inventory.card(slots[index])),Vector2(46,46),portrait)
		else:
			var hole: RiftAssemblyGlyph=RiftAssemblyGlyph.marks(cell,"slots",1,0,[],30)
			hole.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
		if marked:
			var book: Dictionary=marks[str(index)]
			var glyph: RiftAssemblyGlyph=RiftAssemblyGlyph.marks(cell,"affix",1,1,[],23)
			glyph.tint=POSITIVE
			glyph.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
			center(cell,str(Global.localization.text("rift.affix.%s.name" % str(book.id), str(state.build.catalog.affix_catalog.definition_for(book.id).name))),20,POSITIVE)
		else:
			center(cell,"—",21,Folio.MUTED)
