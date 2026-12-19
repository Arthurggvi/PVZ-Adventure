## 锻台的短预览。与背包共用属性图案与词条数据，逐项指出确实会发生的变化。
extends RefCounted

## 效果、类别和实际品质沿用所有读卡入口的投影。
const Data:=preload("res://scripts/rift/ui/production/card_readout/rift_card_readout_data.gd")

## [param preview] 主结果条，[param costs] 直接后果，[param model] 当前合法物料，[param quote] 可公开的报价。
static func fill(preview: HBoxContainer,costs: HBoxContainer,model: RiftForgeSelection,quote: Dictionary) -> void:
	RiftUiStyle.clear(preview)
	RiftUiStyle.clear(costs)
	if int(quote.cost)<0: return
	var state: RiftRunState=model.state # 与当前工件使用同一仓库快照。
	var plan: Dictionary=quote.plan # 只有能够在付费前确定的结果。
	match model.action:
		"upgrade","fusion":
			_stars(preview,int(model.record("target").stars),int(plan.stars))
			if model.action=="fusion":
				var material: Dictionary=model.record("material") # 副卡确定销毁，返还的弹药保留真实数量。
				_badge(costs,"消耗副卡","",str(RiftCardText.display_name_for(state.build,material)),Color("d4c4a6"))
				var equipped: int=state.build.equipped(str(model.args.material)).size() # 空弹槽不计入。
				if equipped>0: _badge(costs,"返还","slots",str(equipped)+" 枚弹药",RiftAssemblyTheme.color("positive"),str(equipped))
				if not material.affixes.is_empty():
					var names:=PackedStringArray() # 玩家可主动查看会消失的每一条词条。
					for book: Dictionary in material.affixes: names.append(str(_fact(state,book).name))
					_badge(costs,"失去","affix","、".join(names),RiftAssemblyTheme.color("negative"),str(names.size()))
		"enchant":
			var prior: Dictionary=model.record("affix") # 新增和覆盖的前状态不同。
			var book: Dictionary=model.record("book") # 只展示确实会耗掉的书。
			_affix(preview,state,prior)
			_arrow(preview)
			_affix(preview,state,book)
			_badge(costs,"消耗书","",str(_fact(state,book).name),Color("d4c4a6"))
			if not prior.is_empty(): _badge(costs,"覆盖","affix",str(_fact(state,prior).name),RiftAssemblyTheme.color("negative"))
		"extract":
			_affix(preview,state,plan.return_book)
			_arrow(preview)
			var result: HBoxContainer=_sample(preview,str(_fact(state,plan.return_book).name)+"入包") # 保留与现有库存符号一致的书封。
			RiftForgeSkin.stamp(result,"book",27)
			RiftForgeSkin.label(result,Global.localization.revision_text("ui.rift.ui.production.rift_forge_readout.fill", "入包"),16,RiftAssemblyTheme.color("positive"))
		"upgrade_book","upgrade_affix":
			var old: Dictionary=model.record("book" if model.action=="upgrade_book" else "affix") # 使用真正的当前品质。
			var upgraded: Dictionary=plan.book if model.action=="upgrade_book" else plan.records[int(model.args.affix)] # 下一品质可在扣款前明确知道。
			_affix(preview,state,old)
			_arrow(preview)
			_affix(preview,state,upgraded)
			if int(plan.consume_book)>=0: _badge(costs,"消耗材料书","",str(_fact(state,model.record("donor_book")).name),Color("d4c4a6"))
		"reroll":
			var current: Dictionary=_fact(state,model.record("affix")) # 仅用现有词条的稀有度，不读取付费样品。
			_affix(preview,state,model.record("affix"))
			_arrow(preview)
			var hidden: HBoxContainer=_sample(preview,"同品阶新词条") # 未知位置保留本档色。
			RiftForgeSkin.label(hidden,"?",24,current.color)
			_badge(costs,"费用不退","economy","洗炼后可保留原词条",RiftAssemblyTheme.MUTED)
	if plan.has("records"): _capacity(costs,state,str(plan.target),plan.records)

## [param strip] 后果栏，[param state] 当前构筑，[param uid] 真卡，[param records] 权威的新词条。容量发生变化才展示同一立方图案和数值。
static func _capacity(strip: Control,state: RiftRunState,uid: String,records: Array) -> void:
	var card: Dictionary=state.build.inventory.card(uid) # 装配关系不会因本次改词条而变化。
	var definition: Dictionary=state.build.inventory.definition(uid) # 真实基础容量用来应用新的加算或覆盖。
	var catalog: RiftAffixCatalog=state.rules.build_catalog.affix_catalog # 与报价和背包使用同一套计算。
	var resolved: Variant=catalog.resolve(records,str(card.kind),int(card.get("slot_count",0)),str(card.get("fire_strategy",""))) # 只考虑当前确实合法的结果。
	if resolved==null: return
	var before: int=state.build.inventory.capacity(uid) # 当前卡的容量。
	var after: int=maxi(0,RiftAffixCatalog.capacity_for(resolved,int(definition.capacity))+int(card.get("event_mods",{}).get("capacity_delta",0)))
	if card.kind=="base":
		var slots: Array[String]=state.build.sockets(uid)
		before=int(state.build.inventory.loadout_capacity(uid,slots).total)
		after=int(state.build.inventory.loadout_capacity(uid,slots,resolved).total)
	if before==after: return
	var value: String="%d → %d"%[before,after] # 容量的同口径变化。
	var row: HBoxContainer=_sample(strip,"容量 "+value) # 用共享立方和数值，不再打印多次属性名。
	RiftAssemblyGlyph.icon(row,"capacity",18)
	_number(row,value,16,RiftAssemblyTheme.color("capacity"))

## [param parent] 结果条。方向图标统一表示从现在到加工后。
static func _arrow(parent: Control) -> void:
	RiftForgeSkin.label(parent,"→",24,Color("b8a985"))

## [param parent] 结果条，[param before] 当前星数，[param after] 加工后的星数。等量单位只出现一次。
static func _stars(parent: Control,before: int,after: int) -> void:
	var row: HBoxContainer=_sample(parent,"%d 星 → %d 星"%[before,after]) # 一枚公共星印标明整条变化。
	RiftAssemblyGlyph.marks(row,"stars",1,1,[],21)
	_number(row,str(before),22,Color("c8b79b"))
	_arrow(row)
	_number(row,str(after),24,Color("f1ce8c"))

## [param parent] 结果条，[param state] 当前局，[param book] 真词条，或代表待装的空槽。
static func _affix(parent: Control,state: RiftRunState,book: Dictionary) -> void:
	if book.is_empty():
		var empty: HBoxContainer=_sample(parent,"空词条槽") # 空心形状与袋内空槽一致。
		RiftAssemblyGlyph.marks(empty,"affix",1,0,[RiftAssemblyTheme.MUTED],20)
		return
	var data: Dictionary=_fact(state,book) # 真实作用、档位和语义色。
	var row: HBoxContainer=_sample(parent,str(data.name),data) # 前后都用同一个语义来源。
	RiftAssemblyGlyph.icon(row,str(data.key),22)
	if int(data.grades)>1:
		_number(row,RiftAssemblyPopover.roman(int(data.quality)),19,data.color)

## [param state] 当前局，[param book] 词条书或卡上已装记录。
static func _fact(state: RiftRunState,book: Dictionary) -> Dictionary:
	return Data.book(state.rules.build_catalog.affix_catalog,book)

## [param parent] 连续反馈栏，[param caption] 真正发生的动作，[param glyph] 已有图标，[param detail] 具体对象，[param ink] 提示颜色，[param count] 仅多件时显示数量。
static func _badge(parent: Control,caption: String,glyph: String,detail: String,ink: Color,count: String="") -> void:
	var row: HBoxContainer=_sample(parent,caption+" "+detail,{"kind":"fact","title":caption,"body":detail}) # 点按详情可看到具体代价。
	if not glyph.is_empty(): RiftForgeSkin.stamp(row,glyph,17)
	RiftForgeSkin.label(row,caption,15,ink)
	if not count.is_empty(): _number(row,count,16,ink)

## [param row] 同行图形，[param value] 实际读数，[param px] 字号，[param ink] 原属性色。浅木和暗处使用同一轮廓。
static func _number(row: Control,value: String,px: int,ink: Color) -> void:
	var label:=RiftAssemblyTheme.number(row,value,Global.mobile.font_size(px,maxi(px,21),maxi(px,25)),ink) # 数字沿用背包字体，只补少量暗描边。
	label.add_theme_constant_override("outline_size",4)
	label.add_theme_color_override("font_outline_color",Color("221913"))

## [param parent] 工位或后果栏，[param hint] 可访问名称，[param facts] 可点开或悬停的同源详情。
static func _sample(parent: Control,hint: String,facts: Dictionary={}) -> HBoxContainer:
	var cell:=MarginContainer.new() # 只负责内容与原生热区叠放，木面完全可见。
	cell.mouse_filter=Control.MOUSE_FILTER_PASS
	cell.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	cell.add_theme_constant_override("margin_top",5)
	cell.add_theme_constant_override("margin_bottom",5)
	parent.add_child(cell)
	var row:=HBoxContainer.new() # 图案和数字都沿同一水平读数线居中。
	row.mouse_filter=Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation",6)
	cell.add_child(row)
	if facts.is_empty():
		cell.tooltip_text=hint
		cell.accessibility_name=hint
	else:
		var target:=RiftForgeSkin.ink(cell,"",Callable()) # 悬停或点按读取准确的消耗、覆盖与词条。
		target.accessibility_name=hint
		target.light_face(row)
		RiftAssemblyHover.bind(target,facts,true)
	return row
