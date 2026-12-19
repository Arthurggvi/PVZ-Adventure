## 收纳条目：彩色名称、星级、词条。其它属性只在主动检视时出现。
extends RefCounted
class_name RiftAssemblyRow

## 本地化仅用于展示，不改写原始身份及规则。
const RiftText = preload("res://scripts/localization/rift_text.gd")
const Gesture = preload("res://scripts/rift/ui/production/rift_assembly_gesture.gd")

static func add(host: Node,m: Dictionary,value: Variant,selected: bool,gesture: Gesture,compact: bool,choose: Callable,drag: Callable) -> RiftAssemblyDrag:
	var item:=RiftAssemblyDrag.new()
	item.clip_contents=true
	host.add_child(item)
	var accent: Color=m.color
	var selected_color: Color=Color("302820").lerp(accent,.10)
	item.add_theme_stylebox_override("normal",RiftAssemblyTheme.flat(selected_color if selected else Color(0,0,0,0)))
	item.add_theme_stylebox_override("pressed",RiftAssemblyTheme.flat(selected_color))
	item.add_theme_stylebox_override("hover",RiftAssemblyTheme.flat(Color("342b23").lerp(accent,.07)))
	var row:=HBoxContainer.new()
	row.mouse_filter=Control.MOUSE_FILTER_IGNORE
	item.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left=8
	row.offset_right=-6
	row.offset_top=5
	row.offset_bottom=-5
	row.add_theme_constant_override("separation",8)
	var image:=RiftUiArt.picture(row,str(m.art),Vector2(60,60) if not compact else Vector2(44,44))
	image.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var words:=VBoxContainer.new()
	words.mouse_filter=Control.MOUSE_FILTER_IGNORE
	words.alignment=BoxContainer.ALIGNMENT_CENTER
	words.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation",3)
	row.add_child(words)
	var identity:=HBoxContainer.new()
	identity.mouse_filter=Control.MOUSE_FILTER_IGNORE
	identity.add_theme_constant_override("separation",4)
	words.add_child(identity)
	var name:=RiftAssemblyTheme.heading(identity,RiftText.affix_field(m, "name") if m.kind == "book" else str(m.name),24 if not compact else 19,m.color)
	name.autowrap_mode=TextServer.AUTOWRAP_OFF
	name.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	name.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	if m.kind=="base" and int(m.stars)>0:
		RiftAssemblyRow.stars(identity,int(m.stars),compact)
	elif m.kind=="projectile" and m.equipped:
		RiftAssemblyGlyph.icon(identity,"link",18 if compact else 21)
	elif m.kind=="book" and int(m.get("grades",1))>1:
		RiftAssemblyTheme.number(identity,RiftAssemblyPopover.roman(int(m.quality)),17 if compact else 19,m.color)
	if m.kind=="book":
		var effect:=HBoxContainer.new()
		effect.mouse_filter=Control.MOUSE_FILTER_IGNORE
		words.add_child(effect)
		RiftAssemblyGlyph.icon(effect,str(m.key),19 if compact else 21)
		RiftUiStyle.label(effect,RiftText.affix_field(m, "summary"),16 if compact else 19,RiftAssemblyTheme.color(str(m.key)))
	elif not m.affixes.is_empty():
		RiftAssemblyTerms.grid(words,m.affixes,2,15 if compact else 18)
	elif m.kind=="base":
		var marks:=HBoxContainer.new()
		marks.mouse_filter=Control.MOUSE_FILTER_IGNORE
		words.add_child(marks)
		if not m.sockets.is_empty(): RiftAssemblyGlyph.marks(marks,"slots",m.sockets.size(),0,m.slot_colors,9 if compact else 12)
		if int(m.affix_limit)>0: RiftAssemblyGlyph.marks(marks,"affix",int(m.affix_limit),0,[],9 if compact else 11)
	elif m.kind=="projectile" and int(m.affix_limit)>0:
		RiftAssemblyGlyph.marks(words,"affix",int(m.affix_limit),0,[],10 if compact else 12)
	item.custom_minimum_size.y=maxf(62 if compact else 74,row.get_combined_minimum_size().y+10)
	item.configure(gesture,str(value) if m.kind=="projectile" else "",str(m.name),str(m.art))
	item.drag_started.connect(drag)
	RiftAssemblyHover.bind(item,m)
	RiftUiFeedback.bind_button(item,null,"card")
	item.pressed.connect(func():
		if item.is_inside_tree(): choose.call(value))
	return item

static func stars(host: Node,count: int,compact: bool) -> void:
	if count<=5:
		RiftAssemblyGlyph.marks(host,"stars",count,count,[],10 if compact else 13)
	else:
		RiftAssemblyGlyph.marks(host,"stars",1,1,[],14)
		RiftAssemblyTheme.number(host,str(count),16 if compact else 19,RiftAssemblyTheme.GOLD)
