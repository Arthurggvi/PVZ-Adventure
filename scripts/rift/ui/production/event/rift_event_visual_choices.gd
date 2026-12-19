## 直接操作真实槽位和合订材料。仍使用原按钮、纸页、图片加载和事务回调。
extends RefCounted
const Board=preload("res://scripts/rift/ui/production/event/rift_event_visual_board.gd")
const Folio=preload("res://scripts/rift/ui/production/event/rift_event_folio.gd")
const Tiles=preload("res://scripts/rift/ui/production/event/rift_event_tiles.gd")

static func slot_buttons(host: Control,state: RiftRunState,uid: String,items: Array[Dictionary],portrait: Callable,action: Callable,marking: bool=false) -> Array[Button]:
	var buttons: Array[Button]=[]
	var card: Dictionary=state.build.inventory.card(uid)
	var sockets: Array[String]=state.build.sockets(uid)
	var marks: Dictionary=card.get("event_mods",{}).get("socket_affixes",{})
	var heading: HBoxContainer=Board.band(host)
	Board.picture(heading,RiftUiArt.card_key(state.build,card),Vector2(64,64),portrait)
	var label: Label=Folio.words(heading,RiftAssemblyModel.base_name(state.build,uid),27)
	label.autowrap_mode=TextServer.AUTOWRAP_OFF
	label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	label.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var row: HBoxContainer=Board.band(host)
	for index: int in sockets.size():
		var value: Variant="%s:%d"%[uid,index] if marking else index
		var item: Dictionary={}
		for candidate: Dictionary in items:
			if candidate.value==value:
				item=candidate
				break
		var btn: Button=Folio.link(row,"")
		btn.custom_minimum_size=Vector2(0,120)
		btn.add_theme_stylebox_override("normal",RiftAssemblyTheme.flat(Color("f2e9cf"),Color("b19c76"),8))
		btn.add_theme_stylebox_override("hover",RiftAssemblyTheme.flat(Color("e0e8cf"),Board.POSITIVE,8))
		btn.add_theme_stylebox_override("pressed",RiftAssemblyTheme.flat(Color("d1e0bd"),Board.POSITIVE,8))
		btn.add_theme_stylebox_override("disabled",RiftAssemblyTheme.flat(Color("d5c6aa"),Color("b7a58a"),8))
		btn.disabled=item.is_empty()
		btn.accessibility_name=Global.localization.revision_text("ui.rift.rift_event_visual_choices.slot_buttons", "第%d槽")%(index+1)
		var column:=VBoxContainer.new()
		column.mouse_filter=Control.MOUSE_FILTER_IGNORE
		btn.add_child(column)
		column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		column.add_theme_constant_override("separation",1)
		Board.center(column,"%02d"%(index+1),22,Folio.MUTED)
		var ammo: String=sockets[index]
		if not ammo.is_empty():
			Board.picture(column,RiftUiArt.card_key(state.build,state.build.inventory.card(ammo)),Vector2(57,57),portrait)
		else:
			var glyph: RiftAssemblyGlyph=RiftAssemblyGlyph.marks(column,"slots",1,0,[],34)
			glyph.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
		var name: String=Global.localization.revision_text("ui.rift.rift_event_visual_choices.slot_buttons", "空槽") if ammo.is_empty() else RiftCardText.display_name_for(state.build,state.build.inventory.card(ammo))
		if marks.has(str(index)):
			name=Global.localization.revision_text("ui.rift.rift_event_visual_choices.slot_buttons", "已刻印")
		var caption: Label=Board.center(column,name,19,Board.POSITIVE if marks.has(str(index)) else Folio.INK)
		caption.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		caption.autowrap_mode=TextServer.AUTOWRAP_OFF
		caption.clip_text=true
		if not item.is_empty():
			btn.set_meta("target_value",item.value)
			btn.pressed.connect(action.bind(btn,item))
		buttons.append(btn)
	return buttons

## 赌注的实际阳光筹码；玩家不需要先读一串金额文本。
static func stakes(host: Control,items: Array[Dictionary],action: Callable) -> Array[Button]:
	var result: Array[Button]=[]
	var grid:=GridContainer.new()
	grid.columns=4
	grid.add_theme_constant_override("h_separation",10)
	grid.add_theme_constant_override("v_separation",10)
	host.add_child(grid)
	for item: Dictionary in items:
		var button: Button=Folio.link(grid,"")
		button.custom_minimum_size=Vector2(0,108)
		button.add_theme_stylebox_override("normal",RiftAssemblyTheme.flat(Color("f5e9cd"),Board.BRONZE,8))
		button.add_theme_stylebox_override("hover",RiftAssemblyTheme.flat(Color("ead9b0"),Board.BRONZE,8))
		var column:=VBoxContainer.new()
		column.mouse_filter=Control.MOUSE_FILTER_IGNORE
		button.add_child(column)
		column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var sun: RiftAssemblyGlyph=RiftAssemblyGlyph.icon(column,"economy",34)
		sun.tint=Board.BRONZE
		sun.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
		Board.center(column,str(int(item.value)),34,Folio.INK)
		button.set_meta("target_value",item.value)
		button.accessibility_name=str(item.title)
		button.pressed.connect(action.bind(button,item))
		result.append(button)
	return result

## 合订过程显示已选材料、剩余孔位和唯一成品；材料真实身份不丢失。
static func compound_progress(host: Control,state: RiftRunState,portrait: Callable) -> Control:
	var pending: Dictionary=state.data.event.pending
	var row: HBoxContainer=Board.band(host)
	for index: int in int(pending.count):
		var col: VBoxContainer=Board.tile(row)
		if index<pending.picked.size():
			var book: Dictionary=state.data.books[int(pending.picked[index])]
			var art: TextureRect=Board.picture(col,"book",Vector2(44,57),portrait)
			art.modulate=RiftCardText.book_accent(state,book).lightened(.30)
			Board.center(col,Global.localization.text("rift.affix.%s.name" % str(book.id), str(state.rules.build_catalog.affix_catalog.definition_for(book.id).name)),20,Board.POSITIVE)
		else:
			var glyph: RiftAssemblyGlyph=RiftAssemblyGlyph.marks(col,"affix",1,0,[],36)
			glyph.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
			Board.center(col,Global.localization.revision_text("ui.rift.rift_event_visual_choices.compound_progress", "待选"),20,Folio.MUTED)
	var arrow: Label=Board.center(row,"→",38,Board.BRONZE)
	arrow.autowrap_mode=TextServer.AUTOWRAP_OFF
	arrow.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var result: VBoxContainer=Board.tile(row)
	Board.picture(result,"book",Vector2(56,70),portrait)
	Board.center(result,Global.localization.revision_text("ui.rift.rift_event_visual_choices.compound_progress", "1个附魔位"),22,Board.POSITIVE)
	return row

static func compound_result(host: Control,state: RiftRunState,entry: Dictionary,portrait: Callable) -> Control:
	var parts: Array[Dictionary]=RiftEventComposite.parts(str(entry.id))
	if parts.is_empty():
		return null
	var col:=VBoxContainer.new()
	var row: HBoxContainer=Board.band(col)
	for book: Dictionary in parts:
		var slot: VBoxContainer=Board.tile(row)
		Board.picture(slot,"book",Vector2(40,52),portrait)
		Board.center(slot,Global.localization.text("rift.affix.%s.name" % str(book.id), str(state.rules.build_catalog.affix_catalog.definition_for(book.id).name)),20)
	var arrow: Label=Board.center(col,"↓",35,Board.BRONZE)
	arrow.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
	var product: HBoxContainer=Board.band(col)
	product.alignment=BoxContainer.ALIGNMENT_CENTER
	var art: TextureRect=Board.picture(product,"book",Vector2(85,95),portrait)
	art.modulate=RiftCardText.book_accent(state,entry).lightened(.3)
	var copy:=VBoxContainer.new()
	copy.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	product.add_child(copy)
	var title: Label=Folio.words(copy,Global.localization.revision_text("ui.rift.rift_event_visual_choices.compound_result", "复合魔典"),35,Board.POSITIVE)
	title.autowrap_mode=TextServer.AUTOWRAP_OFF
	var subtitle: Label=Folio.words(copy,Global.localization.revision_text("ui.rift.rift_event_visual_choices.compound_result", "%d项效果  /  1个附魔位")%parts.size(),26,Folio.INK)
	subtitle.autowrap_mode=TextServer.AUTOWRAP_OFF
	host.add_child(col)
	return col
