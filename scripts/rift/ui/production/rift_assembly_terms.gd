## 词条名称是默认内容，解释属于按需浮层。列表词条不抢物品拖拽热区。
extends RefCounted
class_name RiftAssemblyTerms

## 本地化仅用于展示，不改写原始身份及规则。
const RiftText = preload("res://scripts/localization/rift_text.gd")

static func chip(host: Node,affix: Dictionary,px: int,interactive: bool=false,value: bool=false) -> Control:
	var row:=HBoxContainer.new()
	row.add_theme_constant_override("separation",4)
	row.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var control: Control=row
	if interactive:
		var button:=Button.new()
		button.add_theme_stylebox_override("normal",RiftAssemblyTheme.flat(Color(0,0,0,0)))
		button.add_theme_stylebox_override("hover",RiftAssemblyTheme.flat(Color("40352d")))
		button.add_theme_stylebox_override("pressed",RiftAssemblyTheme.flat(Color("493b30")))
		host.add_child(button)
		button.add_child(row)
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_left=4
		row.offset_right=-4
		row.offset_top=3
		row.offset_bottom=-3
		control=button
		var payload: Dictionary=affix.duplicate()
		payload.kind="affix"
		RiftAssemblyHover.bind(button,payload,true)
	else:
		host.add_child(row)
	RiftAssemblyGlyph.icon(row,str(affix.key),px+1)
	var name:=RiftAssemblyTheme.heading(row,RiftText.affix_field(affix, "name"),px,affix.color)
	name.autowrap_mode=TextServer.AUTOWRAP_OFF
	if value and bool(affix.get("separate_trigger",false)):
		var amount:=RiftUiStyle.label(row,RiftText.affix_field(affix, "summary"),px-1,RiftAssemblyTheme.color(str(affix.key)))
		amount.autowrap_mode=TextServer.AUTOWRAP_OFF
	if interactive:
		control.custom_minimum_size=row.get_combined_minimum_size()+Vector2(8,6)
	return control

static func grid(host: Node,affixes: Array,columns: int,px: int,interactive: bool=false,center: bool=false) -> GridContainer:
	var grid:=GridContainer.new()
	grid.columns=columns
	grid.add_theme_constant_override("h_separation",7)
	grid.add_theme_constant_override("v_separation",3)
	grid.mouse_filter=Control.MOUSE_FILTER_IGNORE
	if center: grid.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
	host.add_child(grid)
	for item: Dictionary in affixes: chip(grid,item,px,interactive)
	return grid
