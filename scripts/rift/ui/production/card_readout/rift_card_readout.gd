## 一排关键数值和一小块效果图示。供各处卡牌详情使用，不读取或改写存档。
extends RefCounted

## 本地化仅用于展示，不改写原始身份及规则。
const RiftText = preload("res://scripts/localization/rift_text.gd")

## 弹道可通过一个轻量、一过性的解释图来呈现。
const Diagram = preload("res://scripts/rift/ui/production/card_readout/rift_card_shot_diagram.gd")
## 深色桌面和暖纸详情使用不同墨色，语义图案保持相同。
const DARK_INK: Color = Color("e8ddc5")
const PAPER_INK: Color = Color("4a3e2e")
## 次要标注与正文仍保持可读对比度。
const DARK_MUTED: Color = Color("c3bba7")
const PAPER_MUTED: Color = Color("695945")
## 卡面、浮窗及锻样以同一方式呈现词条触发与代价。
const Data = preload("res://scripts/rift/ui/production/card_readout/rift_card_readout_data.gd")

## [param host] 摘要所在列，[param model] 已准备的卡片事实，[param paper] 是否使用暖纸配色。
## [param show_tooltips] 控制数值、星级和附魔图案的悬停说明，展示数据也可通过 [code]show_tooltips[/code] 关闭提示。
static func fill(host: VBoxContainer, model: Dictionary, paper: bool = false, show_tooltips: bool = true) -> void:
	var tooltips_enabled: bool = show_tooltips and bool(model.get("show_tooltips", true)) # 图鉴纸页沿用三参数调用也能关闭提示。
	metrics(host, model, paper, tooltips_enabled)
	if model.has("rarity"):
		_traits(host, model, paper, tooltips_enabled)
	if not model.firing.is_empty():
		var diagram := Diagram.new() # 只有具有弹道的基座才显示发射卡片。
		host.add_child(diagram)
		diagram.setup(model.firing,paper)
	if model.has("mount"):
		if model.mount.is_empty():
			RiftUiStyle.label(host,Global.localization.revision_text("ui.rift.ui.production.card_readout.rift_card_readout.fill", "未装配"),17,_muted(paper))
		else:
			_mount(host,model.mount,paper)
	for fact: Dictionary in model.effects: # 每个效果独占一行，复杂条件可换行。
		var value: String = str(fact.get("value","")) # 从正式能力投影保留数值和限制。
		effect_line(host,str(fact.key),str(fact.title)+(" "+value if not value.is_empty() else ""),paper)
	for affix: Dictionary in model.get("affixes",[]): # 实装词条的名称和效果直接可读。
		_affix(host,affix,paper)

## [param host] 摘要所在列，[param model] 实物或目录事实，[param paper] 是否为暖纸。可独立用于卡牌列表。
## [param show_tooltips] 控制数值上是否显示悬停说明。
static func metrics(host: VBoxContainer, model: Dictionary, paper: bool = false, show_tooltips: bool = true) -> void:
	var row := _flow(host,8) # 数值同一行，窄窗自动折到下一行。
	var label: String = "容量" # 立方和数字配固定名称。
	var hint: String = label # 组合拆分可另外查看。
	if model.has("capacity_split"):
		label = "组合容量"
		hint = "基座 %d + 弹药 %d%s"%[int(model.capacity_split[0]),int(model.capacity_split[1]),(" - %d"%int(model.capacity_split[2])) if model.capacity_split.size()>2 and int(model.capacity_split[2])>0 else ""]
	_metric(row, "capacity", "" if bool(model.get("compact_capacity", false)) else label, str(model.cost), hint, paper, show_tooltips)
	if int(model.damage)>=0:
		_metric(row, "damage", "基础伤害", str(model.damage), "基础伤害", paper, show_tooltips)

## [param host] 摘要所在列，[param gap] 项间距。窄屏只在组间折行。
static func _flow(host: VBoxContainer,gap: int) -> HFlowContainer:
	var metrics := HFlowContainer.new() # 由自然宽高安排数字和短标签。
	metrics.mouse_filter = Control.MOUSE_FILTER_IGNORE
	metrics.add_theme_constant_override("h_separation",gap)
	metrics.add_theme_constant_override("v_separation",5)
	host.add_child(metrics)
	return metrics

## [param host] 摘要列，[param model] 实例属性，[param paper] 配色。固定次序用于横向比较卡片。
## [param show_tooltips] 控制星级与附魔位的悬停说明。
static func _traits(host: VBoxContainer, model: Dictionary, paper: bool, show_tooltips: bool) -> void:
	var traits: HFlowContainer = _flow(host,16) # 品质和成长状态较主要数值更轻。
	_short(traits,str(model.rarity),16,_tint(model.rarity_color,paper))
	var stars: int = int(model.get("stars",0)) # 零星没有需要展示的强化。
	if stars>0:
		var rank: Control = RiftAssemblyGlyph.marks(traits,"stars",stars,stars,[],16) # 实际星数由星形直接说明。
		if show_tooltips:
			rank.tooltip_text = Global.localization.revision_text("ui.rift.ui.production.card_readout.rift_card_readout._traits", "强化 %d 星")%stars
		rank.tint = _tint(rank.tint,paper)
		rank.mouse_filter = Control.MOUSE_FILTER_PASS
	var affixes: Array = model.get("affixes",[]) # 空附魔位仍能说明卡牌的潜力。
	var limit: int = int(model.get("affix_limit",0)) # 图鉴中的静态定义没有附魔上限。
	if limit>0:
		var colors: Array[Color] = [] # 实装的每条词条的品质色。
		for item: Dictionary in affixes: # 彩色实心节点对应已安装词条。
			colors.append(_tint(item.color,paper))
		while colors.size()<limit:
			colors.append(Color("907955") if paper else Color("9f8d68"))
		var enchant := HBoxContainer.new() # 文字和菱形作为整体移动。
		enchant.mouse_filter = Control.MOUSE_FILTER_IGNORE
		enchant.add_theme_constant_override("separation",5)
		traits.add_child(enchant)
		_short(enchant,"附魔",16,_muted(paper))
		var sockets: Control = RiftAssemblyGlyph.marks(enchant,"affix",limit,affixes.size(),colors,16) # 空菱形比原桌面装饰更清晰。
		if show_tooltips:
			sockets.tooltip_text = Global.localization.revision_text("ui.rift.ui.production.card_readout.rift_card_readout._traits", "附魔 %d / %d")%[affixes.size(),limit]
		sockets.mouse_filter = Control.MOUSE_FILTER_PASS

## [param parent] 数值栏，[param key] 属性图案，[param caption] 固定名称，[param value] 数值。
## [param hint] 细分计算，[param paper] 配色，[param show_tooltips] 控制是否在悬停时显示细分计算。
static func _metric(parent: Control, key: String, caption: String, value: String, hint: String, paper: bool, show_tooltips: bool) -> void:
	var pill := PanelContainer.new() # 浅描边区分容量和伤害，每项只显示一次。
	pill.mouse_filter = Control.MOUSE_FILTER_PASS
	if show_tooltips:
		pill.tooltip_text = hint
	if caption.is_empty():
		pill.accessibility_name = Global.localization.revision_text("ui.rift.ui.production.card_readout.rift_card_readout._metric", "容量 ")+value
	pill.add_theme_stylebox_override("panel",RiftAssemblyTheme.flat(
		Color("#543e2713") if paper else Color("#c9ad7022"),
		Color("#7d5e3b38") if paper else Color("#b7a26b45"),5))
	parent.add_child(pill)
	var row := HBoxContainer.new() # 图案与数字共用同一基线。
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation",6)
	pill.add_child(row)
	_icon(row,key,22,paper)
	if not caption.is_empty():
		_short(row,caption,17,_muted(paper))
	RiftAssemblyTheme.number(row,value,24,_tint(RiftAssemblyTheme.color(key),paper))

## [param parent] 内容列，[param mount] 已装配的基座及实际槽位，[param paper] 配色。
static func _mount(parent: Control,mount: Dictionary,paper: bool) -> void:
	var row := HBoxContainer.new() # 用基座肖像和实际槽号表达归属。
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation",9)
	parent.add_child(row)
	_short(row,"已装",17,_muted(paper))
	RiftUiArt.picture(row,str(mount.art),Vector2(26,26))
	_short(row,str(mount.name),18,_tint(RiftAssemblyTheme.color("positive"),paper))
	_short(row,"%d 槽"%int(mount.slot),17,_muted(paper))

## [param row] 文案所在行，[param text] 不能拆开的词，[param px] 设计字号，[param ink] 文字颜色。
static func _short(row: Control,text: String,px: int,ink: Color) -> void:
	var label: Label = RiftUiStyle.label(row,text,px,ink) # 窄布局在整组之间折行。
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER

## [param host] 当前详情，[param item] 实装词条的权威投影，[param paper] 配色。
## 名称独立于触发和效果，长条件按自然标点分行。
static func _affix(host: VBoxContainer,item: Dictionary,paper: bool) -> void:
	var row := HBoxContainer.new() # 每条附魔有自己的图标和两级正文。
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation",8)
	host.add_child(row)
	_icon(row,str(item.key),21,paper).size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var body := VBoxContainer.new() # 数值效果排在附魔名下方。
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation",1)
	row.add_child(body)
	RiftAssemblyTheme.heading(body,RiftText.affix_field(item, "name"),18,_tint(item.color,paper))
	var note: Label = RiftUiStyle.label(body,Data.effect(item),17,PAPER_INK if paper else DARK_INK) # 条件和代价直接可读。
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

## [param parent] 内容列，[param key] 语义图案，[param text] 最短完整描述，[param paper] 配色。
static func effect_line(parent: Control,key: String,text: String,paper: bool = false) -> HBoxContainer:
	var row := HBoxContainer.new() # 需要换行的真实机制仍可读全。
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation",8)
	parent.add_child(row)
	_icon(row,key,21,paper).size_flags_vertical=Control.SIZE_SHRINK_BEGIN
	var label: Label = RiftUiStyle.label(row,text,18,PAPER_INK if paper else DARK_INK) # 效果文字弱于标题、强于辅助标记。
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return row

## [param row] 图标所在行，[param key] 语义键，[param edge] 设计尺寸，[param paper] 配色。
static func _icon(row: Control,key: String,edge: float,paper: bool) -> RiftAssemblyGlyph:
	var glyph := RiftAssemblyGlyph.icon(row,key,edge) # 与装配页同一套图案。
	glyph.tint = _tint(glyph.tint,paper)
	return glyph

## [param color] 语义色，[param paper] 暖纸上压深，以保留阅读对比度。
static func _tint(color: Color,paper: bool) -> Color:
	return color.darkened(.48) if paper else color

## [param paper] 暖纸和深底对应的辅助文字。
static func _muted(paper: bool) -> Color:
	return PAPER_MUTED if paper else DARK_MUTED
