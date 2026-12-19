## 分页收纳区；选择/排序只改变展示。三类条目使用各自模板。
extends VBoxContainer
class_name RiftAssemblyCollection

signal category_changed(kind: String)
signal selected(value: Variant)
signal returned_ammo(uid: String)
signal drag_candidate(uid: String)
signal drag_finished
## 排序、翻页或替换条目后触发，调用方可刷新实际可交互的提示目标。
signal rows_changed
## 在销毁行之前通知唯一的手势宿主，旧输入不得继续生效。
signal rows_replacing
const Source = preload("res://scripts/rift/ui/production/rift_assembly_source.gd")
var _source: Source
var _build: RiftBuildState:
	get: return _source.build_state() if _source!=null else null
var _state: RiftRunState:
	get: return _source.run_state() if _source!=null else null
const Gesture = preload("res://scripts/rift/ui/production/rift_assembly_gesture.gd")
const Order = preload("res://scripts/rift/ui/production/rift_assembly_order.gd")
var _gesture: Gesture
var _index := Order.new()
var _kind: String="base"
var _page: int=0
var _page_size: int:
	get: return _index.page_size
var _compact: bool=false
var _selected: Variant
var _sort: int=0
var _locate_selected: bool=false
var _list: VBoxContainer
var _tabs: Dictionary={}
var _pager: Label
var _prev: Button
var _next: Button
var _owners: Dictionary={}
var _sort_button: OptionButton
var _return_zone: RiftAssemblyDrag
var _return_active: bool=false
var _order: Dictionary:
	get: return _index.positions

func setup(gesture: Gesture,compact: bool,allow_books: bool) -> void:
	_gesture=gesture
	_compact=compact
	add_theme_constant_override("separation",8)
	var tabs:=HBoxContainer.new()
	tabs.add_theme_constant_override("separation",4)
	add_child(tabs)
	for kind: String in ["base","projectile","book"]:
		if not allow_books and kind=="book": continue
		var button:=RiftUiStyle.button(tabs,{"base":"基座","projectile":"弹药","book":"附魔书"}[kind],_switch.bind(kind))
		button.custom_minimum_size.y=42 if not compact else 36
		button.add_theme_font_size_override("font_size",22 if not compact else 18)
		button.toggle_mode=true
		button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		_tab_style(button,false)
		_tabs[kind]=button
	var tools:=HBoxContainer.new()
	add_child(tools)
	var caption:=Control.new()
	tools.add_child(caption)
	caption.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_sort_button=OptionButton.new()
	for value: String in ["最近获取","稀有度","名称","获取顺序"]: _sort_button.add_item(value)
	_sort_button.add_theme_font_size_override("font_size",17 if not compact else 15)
	_sort_button.custom_minimum_size.y=34
	var clear:=RiftAssemblyTheme.flat(Color(0,0,0,0))
	_sort_button.add_theme_stylebox_override("normal",clear)
	tools.add_child(_sort_button)
	_sort_button.item_selected.connect(_change_sort)
	RiftAssemblyHover.bind(_sort_button,{"kind":"fact","title":"排序","body":"默认最新取得的物品在前，也可按稀有度、名称或获取顺序排列。"},false)
	_list=VBoxContainer.new()
	_list.add_theme_constant_override("separation",3)
	_list.size_flags_vertical=Control.SIZE_EXPAND_FILL
	add_child(_list)
	var nav:=HBoxContainer.new()
	add_child(nav)
	_prev=RiftUiStyle.button(nav,"‹",_move.bind(-1))
	_pager=RiftUiStyle.label(nav,"",17 if not compact else 15,RiftAssemblyTheme.MUTED)
	_pager.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_pager.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	_pager.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	_next=RiftUiStyle.button(nav,"›",_move.bind(1))
	for button: Button in [_prev,_next]:
		button.custom_minimum_size=Vector2(44,37)
		_tab_style(button,false)

## 只在数据身份或分类变化时重建顺序；战场构筑可原地修改，须重新投影。
func update(source: Source,kind: String,value: Variant,owners: Dictionary,locate: bool=false) -> void:
	var changed_category: bool=_kind!=kind
	var rebuild: bool=_source!=source or changed_category or source.run_state()==null
	var received: bool=false
	if rebuild:
		var next_ids: Array=source.ids(kind)
		received=_source!=null and not changed_category and _sort==0 and (next_ids.size()>_order.size() or next_ids.any(func(id): return not _order.has(id)))
		_index.rebuild(source,kind,next_ids,_compact)
		_index.sort(_sort)
	_source=source
	if changed_category or received: _page=0
	_locate_selected=locate or (not changed_category and not received and str(_selected)!=str(value))
	_kind=kind
	_selected=value
	_owners=owners
	refresh()

func _switch(kind: String) -> void:
	if _gesture.enabled: category_changed.emit(kind)

func _move(delta: int) -> void:
	if not _gesture.enabled: return
	_page=maxi(0,_page+delta)
	refresh()
	RiftUiFeedback.reveal(_list,0.12)
	RiftUiFeedback.cue(self,"page")

func _change_sort(index: int) -> void:
	if not _gesture.enabled or index<0 or index>3 or _source==null: return
	_sort=index
	_page=0
	_index.sort(_sort)
	refresh()

func refresh() -> void:
	if _source==null: return
	rows_replacing.emit()
	RiftUiStyle.clear(_list)
	for key: String in _tabs:
		_tabs[key].set_pressed_no_signal(key==_kind)
		_tab_style(_tabs[key],key==_kind)
	var ids: Array=_index.ids
	if _locate_selected and ids.has(_selected): _page=int(ids.find(_selected)/_page_size)
	_locate_selected=false
	_page=clampi(_page,0,maxi(0,ceili(ids.size()/float(_page_size))-1))
	_pager.text="%d · %d/%d"%[ids.size(),_page+1,maxi(1,ceili(ids.size()/float(_page_size)))]
	_pager.tooltip_text="当前分类物品总数 · 当前页/总页数"
	_prev.disabled=_page==0
	_next.disabled=(_page+1)*_page_size>=ids.size()
	for i: int in range(_page*_page_size,mini(ids.size(),(_page+1)*_page_size)):
		var value: Variant=ids[i]
		var m: Dictionary=_model(value)
		if m.is_empty(): continue
		var item:=RiftAssemblyRow.add(_list,m,value,str(value)==str(_selected),_gesture,_compact,selected.emit,drag_candidate.emit)
		item.drag_ended.connect(drag_finished.emit)
	if ids.is_empty(): RiftUiStyle.label(_list,"暂无此类物品",22,RiftAssemblyTheme.DIM)
	_return_zone=RiftAssemblyDrag.new()
	_return_zone.size_flags_vertical=Control.SIZE_EXPAND_FILL
	_return_zone.mouse_filter=Control.MOUSE_FILTER_PASS
	_list.add_child(_return_zone)
	_return_zone.add_theme_font_size_override("font_size",19 if not _compact else 16)
	_return_zone.add_theme_stylebox_override("normal",RiftAssemblyTheme.flat(Color(0,0,0,0)))
	_return_zone.add_theme_stylebox_override("hover",RiftAssemblyTheme.flat(Color(0,0,0,0)))
	_return_zone.configure(_gesture,"","","",func(uid: String): return _return_active and _owners.has(uid),returned_ammo.emit)
	show_return(false)
	rows_changed.emit()

## 返回当前页中第一个能通过 [param accepts] 校验的弹药条目。只有可见且能拖出的实物可被用作演示。
func visible_projectile_for(accepts: Callable) -> RiftAssemblyDrag:
	if _kind != "projectile":
		return null
	for child: Node in _list.get_children(): # 范围限制在当前实际渲染的一页。
		var row: RiftAssemblyDrag = child as RiftAssemblyDrag # 卸下区没有弹药身份。
		if row != null and row.is_visible_in_tree() and not row.disabled and not row._uid.is_empty() and accepts.call(row._uid):
			return row
	return null

## 空白收纳区在装配拖拽期间才显露卸下提示；整个收纳区接收合法卸下。
func show_return(active: bool) -> void:
	_return_active=active
	if is_instance_valid(_return_zone):
		_return_zone.text="↙ 卸下" if active else ""
		if not active: _return_zone.clear_preview()

func _can_drop_data(_at: Vector2,data: Variant) -> bool:
	return _return_active and _gesture.accepts(data) and _owners.has(str(data.rift_ammo))

func _drop_data(at: Vector2,data: Variant) -> void:
	if _can_drop_data(at,data): returned_ammo.emit(str(data.rift_ammo))

func _model(value: Variant) -> Dictionary:
	return RiftAssemblyModel.book(_state,int(value)) if _kind=="book" else RiftAssemblyModel.card(_build,str(value),_owners)

static func _tab_style(button: Button,selected: bool) -> void:
	var normal:=RiftAssemblyTheme.flat(Color("3a3027") if selected else Color(0,0,0,0))
	normal.border_color=RiftAssemblyTheme.GOLD if selected else RiftAssemblyTheme.LINE
	normal.border_width_bottom=2 if selected else 1
	button.add_theme_stylebox_override("normal",normal)
	button.add_theme_stylebox_override("pressed",normal)
	button.add_theme_stylebox_override("hover",RiftAssemblyTheme.flat(Color("43372c")))
