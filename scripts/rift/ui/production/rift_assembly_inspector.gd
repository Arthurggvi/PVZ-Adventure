## 常态只显示词条与少量图形化核心属性；无滚动、无长说明。候选时切换内容。
extends VBoxContainer
class_name RiftAssemblyInspector

var _body: VBoxContainer
var _actions: VBoxContainer
var _preview: RiftAssemblyPreviewView
var _compact: bool
var _equip_button: Button
var _model: Dictionary={}
var _equip: Callable
var _action_token: RefCounted

func setup(compact: bool=false) -> void:
	_compact=compact
	add_theme_constant_override("separation",12)
	_body=VBoxContainer.new()
	_body.size_flags_vertical=Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation",12 if not compact else 8)
	add_child(_body)
	_preview=RiftAssemblyPreviewView.new()
	_preview.size_flags_vertical=Control.SIZE_EXPAND_FILL
	add_child(_preview)
	_preview.setup()
	_actions=VBoxContainer.new()
	add_child(_actions)

func show_object(model: Dictionary,equip: Callable,quote: Dictionary={}) -> void:
	_model=model
	_equip=equip
	RiftUiStyle.clear(_body)
	if not model.is_empty(): _summary(model)
	show_preview(quote)

func _summary(m: Dictionary) -> void:
	var header:=HBoxContainer.new()
	_body.add_child(header)
	var title:=RiftAssemblyTheme.heading(header,"词条" if m.kind=="base" else str(m.name),27 if not _compact else 23,m.color if m.kind!="base" else RiftAssemblyTheme.TEXT)
	title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var info:=RiftUiStyle.button(header,"ⓘ",func(): pass)
	info.custom_minimum_size=Vector2(63,62) if Global.mobile.enabled else Vector2(42,40)
	info.add_theme_font_size_override("font_size",34 if Global.mobile.enabled else 25)
	info.add_theme_stylebox_override("normal",RiftAssemblyTheme.flat(Color(0,0,0,0)))
	RiftAssemblyHover.bind(info,m,true)
	if m.kind=="book":
		var book:=RiftUiArt.picture(_body,"book",Vector2(0,100 if _compact else 140))
		book.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var payload: Dictionary=m.duplicate()
		payload.kind="affix"
		RiftAssemblyTerms.chip(_body,payload,21 if not _compact else 19,true,true)
		return
	if m.kind=="projectile":
		var metrics:=HBoxContainer.new()
		metrics.add_theme_constant_override("separation",18)
		_body.add_child(metrics)
		_metric(metrics,"damage",str(m.damage),"基础伤害","")
		_metric(metrics,"capacity",str(m.cost),"弹药容量","已计容量词条。")
		if m.equipped:
			var owner:=_icon_button(metrics,"link",m)
			owner.size_flags_horizontal=Control.SIZE_SHRINK_END
	if not m.affixes.is_empty():
		for item: Dictionary in m.affixes:
			RiftAssemblyTerms.chip(_body,item,21 if not _compact else 18,true,true)
	elif int(m.affix_limit)>0:
		RiftAssemblyGlyph.marks(_body,"affix",int(m.affix_limit),0,[],16 if not _compact else 13)
	var facts:=HFlowContainer.new()
	facts.add_theme_constant_override("h_separation",6)
	facts.add_theme_constant_override("v_separation",5)
	_body.add_child(facts)
	if m.kind=="base":
		_metric(facts,"capacity",str(m.capacity.total),"组合容量","基座 %d + 弹药 %d%s"%[m.capacity.base,m.capacity.ammo,(" - %d"%int(m.capacity.discount)) if int(m.capacity.discount)>0 else ""])
		if not str(m.strategy).is_empty():
			_icon_button(facts,"link",m)
	var seen: Dictionary={}
	for fact: Dictionary in m.mechanics:
		var key: String=str(fact.key)
		if seen.has(key): continue
		seen[key]=true
		if m.kind=="base" and key in ["control","link"] and not m.definition.get("emission_sites",[]).is_empty():
			if key!="link" or str(m.strategy).is_empty():
				_icon_button(facts,key,m)
			continue
		var lines: PackedStringArray=[]
		for other: Dictionary in m.mechanics:
			if str(other.key)==key: lines.append(str(other.title)+("："+str(other.detail) if not str(other.detail).is_empty() else ""))
		_icon_button(facts,key,{"kind":"fact","key":key,"title":str(fact.title),"body":"\n".join(lines)})

func _metric(host: Node,key: String,value: String,title: String,body: String) -> void:
	var b:=Button.new()
	host.add_child(b)
	b.add_theme_stylebox_override("normal",RiftAssemblyTheme.flat(Color(0,0,0,0)))
	b.add_theme_stylebox_override("hover",RiftAssemblyTheme.flat(Color("3c3129")))
	var row:=HBoxContainer.new()
	row.mouse_filter=Control.MOUSE_FILTER_IGNORE
	b.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left=4
	row.offset_right=-4
	RiftAssemblyGlyph.icon(row,key,24 if _compact else 28)
	RiftAssemblyTheme.number(row,value,26 if _compact else 32,RiftAssemblyTheme.color(key))
	b.custom_minimum_size=row.get_combined_minimum_size()+Vector2(8,7)
	if Global.mobile.enabled:
		b.custom_minimum_size.y=maxf(60, b.custom_minimum_size.y)
	RiftAssemblyHover.bind(b,{"kind":"fact","key":key,"title":title,"body":value if body.is_empty() else value+" · "+body},true)

func _icon_button(host: Node,key: String,data: Dictionary) -> Button:
	var b:=Button.new()
	b.custom_minimum_size=Vector2(60,60) if Global.mobile.enabled else Vector2(38,38)
	host.add_child(b)
	b.add_theme_stylebox_override("normal",RiftAssemblyTheme.flat(Color(0,0,0,0)))
	b.add_theme_stylebox_override("hover",RiftAssemblyTheme.flat(Color("3b3027")))
	var side := 33 if Global.mobile.enabled else 24 # 图标按比例居中，余量留给指腹。
	var icon:=RiftAssemblyGlyph.icon(b,key,side) # 同图鉴的词条标记。
	icon.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	icon.position-=Vector2.ONE*side*.5
	icon.size=Vector2.ONE*side
	RiftAssemblyHover.bind(b,data,true)
	return b

func show_preview(quote: Dictionary,dragging: bool=false) -> void:
	var active: bool=not quote.is_empty() and not bool(quote.get("same",false))
	_body.visible=not active
	_preview.update(quote)
	_action_token=null
	RiftUiStyle.clear(_actions)
	_equip_button=null
	if active and not dragging and _model.get("kind")=="projectile":
		_action_token=RefCounted.new()
		var intent: Callable=_equip.bind(int(quote.slot),str(quote.uid))
		_equip_button=RiftUiStyle.button(_actions,Global.localization.revision_text("ui.rift.ui.production.rift_assembly_inspector.show_preview", "装配"),_execute.bind(_action_token,intent),bool(quote.allowed))
		_equip_button.custom_minimum_size.y=65 if Global.mobile.enabled else 43
		_equip_button.add_theme_font_size_override("font_size",Global.mobile.font_size(21 if not _compact else 18,25,30))


## 每次报价仅拥有本轮按钮的执行资格；迟到信号不能沿用另一份报价。
func _execute(token: RefCounted,intent: Callable) -> void:
	if token!=_action_token or not is_instance_valid(_equip_button) or not _equip_button.is_visible_in_tree() or _equip_button.disabled:
		return
	_action_token=null
	intent.call()
