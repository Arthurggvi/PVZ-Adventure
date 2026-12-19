## 带原生筛选的分格物料匣。最多四个实体，筛选与分页只改变展示，不写入工件选择。
extends Control
class_name RiftForgeDrawer

## [param value] 库存 UID、书本索引或词条索引。
signal item_selected(value: Variant)
## [param action] 同一热压工具的书夹或镶片夹。
signal quality_selected(action: String)
## 每页最多可见的独立实体数。
const PER: int=4
## 与背包一致的物件称呼，共用同一语义分类。
const KINDS: Dictionary={"base":"基座","projectile":"弹药"}
## 轨道和工位共用开放式文字热区，柜体凹槽自带真实边沿。
const InkAction:=preload("res://scripts/rift/ui/production/rift_forge_ink_action.gd")
## 同一工作位中的两种夹具。
var quality: HBoxContainer
## 当前打开的物料名。
var title: Label
## 共用的三维舞台和附魔嵌片。
var physical: RiftPhysicalStage
## 将卡上词条画成真正嵌片。
var inlays: RiftForgeInlays
## 已签收入库件的提示。
var notice:=RiftForgeReturnNotice.new()
## 四个常驻的可选择货格，供入库回执定位。
var rows: Array[InkAction]=[]
## 每个实体旁的只读属性行。
var _marks: Array[HBoxContainer]=[]
## 页码与前后把手。
var paging: Array[Button]=[]
## 有多页时才提示当前页。
var page_label: Label
## 空匣时的一句状态。
var _empty: Label
## 筛选后的空状态可直接恢复全部。
var _reset: Button
## 工序相关的种类、星级或效果筛选。
var _family: OptionButton
## 通用稀有度筛选。
var _rarity: OptionButton
## 自由筛选键，空值表示全部。
var _group: String=""
## 当前稀有度；负数表示全部。
var _tier: int=-1
## 分页前的相容材料，变动时才重建下拉项。
var _all: Array[Dictionary]=[]
## 工具正在付款或加工时，分页与物料选择保持原状。
var blocked: Callable
## 当前选择模型。
var model: RiftForgeSelection
## 当前工序、匣位与筛选依赖。
var location: String=""
## 零起始页，保持在实际筛选结果内。
var page: int=0
## 当前经过筛选的、带真实身份的材料。
var entries: Array[Dictionary]=[]
## 上一次读取的账本身份，避免为选态变化重复取卡。
var _shown_state: RiftRunState
## 中断旧的分帧排版；晚到的旧任务无权更新当前货格。
var _revision: int=0
## 跨帧换格期间只锁住材料点击，不锁定筛选入口。
var _painting: bool=false
## 手势起点，使用设计像素。
var _touch_at: Vector2
## 正在分页滑动的触点编号。
var _finger: int=-1
## 滑动后的松手不能再触发点击选择。
var _dragged: bool=false

## 按实际木柜和凹槽的尺寸放置标题、滤器和固定热区。
func build() -> void:
	mouse_filter=Control.MOUSE_FILTER_PASS
	if Global.mobile.enabled:
		Global.mobile.input_interrupted.connect(_reset_swipe)
	title=RiftForgeSkin.label(self,"",Global.mobile.font_size(19,23,25),Color("e9dabd"))
	RiftForgeSkin.place(title,Vector2(18,5),Vector2(242,31))
	_family=_filter(Vector2(17,39),"按种类筛选")
	_rarity=_filter(Vector2(144,39),"按品阶筛选")
	_rarity.add_item("全部品阶")
	_rarity.set_item_metadata(0,-1)
	for tier: int in RiftRarity.LABELS.size(): # 采用背包的顺序和品阶称呼。
		_rarity.add_item(str(RiftRarity.LABELS[tier]))
		_rarity.set_item_metadata(tier+1,tier)
	quality=HBoxContainer.new()
	quality.add_theme_constant_override("separation",6)
	add_child(quality)
	RiftForgeSkin.place(quality,Vector2(17,80) if Global.mobile.enabled else Vector2(17,75),
		Vector2(244,42) if Global.mobile.enabled else Vector2(244,29))
	for action: String in ["upgrade_book","upgrade_affix"]: # 同一工具在两个实体夹具之间切换。
		var b:=RiftForgeSkin.ink(quality,"附魔书" if action=="upgrade_book" else "词条槽",quality_selected.emit.bind(action),Global.mobile.font_size(15,21,24)) # 短名仅在淬质出现。
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	for local: int in PER: # 托槽、名字和属性行作为一个热区。
		var b:=RiftForgeSkin.ink(self,"",_pick.bind(local)) # 实体和字面用一个原生热区。
		rows.append(b)
		b.line_shift=35.0
		b.clip_contents=true
		var label:=RiftForgeSkin.label(b,"",Global.mobile.font_size(19,22,24)) # 物件短名一行，可通过悬停或长按看全。
		label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		RiftForgeSkin.place(label,Vector2(85,15),Vector2(159,29))
		b.light_face(label)
		var summary:=HBoxContainer.new() # 与背包使用同一星印、弹槽及语义图标。
		summary.mouse_filter=Control.MOUSE_FILTER_IGNORE
		summary.add_theme_constant_override("separation",5)
		b.add_child(summary)
		RiftForgeSkin.place(summary,Vector2(86,47),Vector2(157,22))
		_marks.append(summary)
		var copy:=RiftAssemblyTheme.number(b,"",Global.mobile.font_size(12,16,18),Color("c7b794") if Global.mobile.enabled else Color("b0a388")) # 副本小号只在右下角，和名称、品质刻度分开。
		copy.name="CopyMark"
		copy.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		RiftForgeSkin.place(copy,Vector2(208,62) if Global.mobile.enabled else Vector2(208,67),Vector2(31,22) if Global.mobile.enabled else Vector2(31,16))
		copy.hide()
	for i: int in 2: # 把手只在同页类型有更多实际结果时出现。
		var b:=RiftForgeSkin.ink(self,"‹" if i==0 else "›",_change.bind(-1 if i==0 else 1),24) # 与背包翻页符号一致。
		paging.append(b)
		RiftForgeSkin.place(b,Vector2(18+i*183,492) if Global.mobile.enabled else Vector2(18+i*190,509),Vector2(65,53) if Global.mobile.enabled else Vector2(53,32))
	page_label=RiftForgeSkin.label(self,"",Global.mobile.font_size(15,21,24))
	page_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	RiftForgeSkin.place(page_label,Vector2(83,496) if Global.mobile.enabled else Vector2(69,508),Vector2(118,45) if Global.mobile.enabled else Vector2(142,32))
	_empty=RiftForgeSkin.label(self,"",Global.mobile.font_size(17,22,25),Color("bdbaaa"))
	_empty.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	_reset=RiftForgeSkin.ink(self,"清除筛选",_clear_filters,Global.mobile.font_size(15,22,24))
	RiftForgeSkin.place(_reset,Vector2(55,490) if Global.mobile.enabled else Vector2(66,508),
		Vector2(166,54) if Global.mobile.enabled else Vector2(145,32))
	notice.build(self)

## [param at] 相对柜面坐标，[param hint] 控件的可访问名称。
func _filter(at: Vector2,hint: String) -> OptionButton:
	var button:=OptionButton.new() # 采用原生下拉，鼠标、触屏和手柄都可直接操作。
	button.accessibility_name=hint
	button.tooltip_text=hint
	button.fit_to_longest_item=false
	button.clip_text=true
	button.add_theme_font_size_override("font_size",Global.mobile.font_size(16,22,23))
	if Global.mobile.enabled:
		RiftAssemblyTheme.mobile_menu(button.get_popup())
	var empty:=StyleBoxEmpty.new() # 下拉箭头、筛选文字和真实柜体就足以表示操作入口。
	empty.content_margin_left=4 if Global.mobile.enabled else 7
	empty.content_margin_right=3 if Global.mobile.enabled else 8
	for key: String in ["normal","hover","pressed","hover_pressed","disabled","focus"]: # 保留原生弹出菜单。
		button.add_theme_stylebox_override(key,empty)
	button.add_theme_color_override("font_color",Color("ecdcb9") if Global.mobile.enabled else Color("beb092"))
	button.add_theme_color_override("font_hover_color",Color("ffe4ac"))
	button.add_theme_color_override("font_focus_color",Color("ffe4ac"))
	button.add_theme_color_override("font_pressed_color",Color("f0cf91"))
	add_child(button)
	RiftForgeSkin.place(button,at-Vector2(2,7) if Global.mobile.enabled else at,Vector2(122,48) if Global.mobile.enabled else Vector2(116,26))
	button.item_selected.connect(_filtered.bind(button))
	return button

## [param context] 实际已选工件和库存，[param stagger] 首装可把不同实体分到相邻帧。
func refresh(context: RiftForgeSelection,stagger: bool=false) -> void:
	model=context
	visible=model.state.data.commerce.pending.is_empty()
	if not visible:
		_revision+=1
		_painting=false
		for i: int in PER: _remove_sample(i) # 对照时将真正的纸片和五金收入匣中。
		return
	var here: String=model.action+":"+model.field # 同一槽位保留自己的筛选，同一工序的不同槽不继承。
	var moved: bool=here!=location # 打开时可以直接找到原来手上的物品。
	if moved:
		_group=""
		_tier=-1
		page=0
		location=here
	title.text=str(RiftForgeSelection.LABELS[model.field])
	quality.visible=model.action in ["upgrade_book","upgrade_affix"]
	for i: int in 2: # 实际夹具操作与当前工位贴合。
		var choice:=quality.get_child(i) as InkAction # 只在当前夹具下留铜刻线。
		choice.lined=(i==0)==(model.action=="upgrade_book")
		choice.queue_redraw()
	var candidates: Array[Dictionary]=model.options(model.field) # 上游物料变更时自动重算合法集合。
	if moved or _all!=candidates:
		_all=candidates
		_fill_families()
	_rarity.select(_tier+1)
	_apply_filter()
	if moved:
		for i: int in entries.size(): # 只定位，翻页和筛选不会换掉手里的工件。
			if entries[i].value==model.args.get(model.field):
				page=floori(float(i)/PER)
				break
	await _paint(stagger)

## 重建与此工序相关的一个分类过滤器。
func _fill_families() -> void:
	var names:=PackedStringArray() # 第一个项保留完整候选集。
	var stars: bool=model.action in ["upgrade","fusion"] # 只有基座的工序按现有星数找。
	var cards: bool=model.field in ["target","material"] # 其余字段按词条效果筛。
	_family.clear()
	_family.add_item("全部星级" if stars else ("全部种类" if cards else "全部效果"))
	_family.set_item_metadata(0,"")
	for entry: Dictionary in _all: # 空槽及不用材料是行为入口，不参加归类。
		var key: String=_family_for(entry) # 当前工序所用的键。
		if not key.is_empty() and not names.has(key): names.append(key)
	if stars: names.sort()
	var selected: int=0 # 若旧分组已消失，正常回到全部。
	for key: String in names: # 该组的实际合法选项至少有一件。
		var caption: String=key+" 星" if stars else str(KINDS.get(key,RiftAssemblyAffix.CATEGORIES.get(key,key))) # 沿用背包效果名。
		var index: int=_family.item_count # 下拉值从自身元数据恢复。
		_family.add_item(caption)
		_family.set_item_metadata(index,key)
		if _group==key: selected=index
	if selected==0: _group=""
	_family.select(selected)
	_family.accessibility_name="按星级筛选" if stars else ("按种类筛选" if cards else "按效果筛选")
	_family.tooltip_text=_family.accessibility_name
	_family.disabled=names.is_empty()

## [param entry] 可见行。虚位始终返回空键，普通条目按工序读取实际属性。
func _family_for(entry: Dictionary) -> String:
	if int(entry.tier)<0: return ""
	return str(entry.stars) if model.action in ["upgrade","fusion"] else str(entry.group)

## [param index] 原生下拉序号，[param button] 触发筛选的控件。
func _filtered(index: int,button: OptionButton) -> void:
	if _unavailable():
		_family.select(0 if _group.is_empty() else _selected_family())
		_rarity.select(_tier+1)
		return
	if button==_family: _group=str(button.get_item_metadata(index))
	else: _tier=int(button.get_item_metadata(index))
	page=0
	_apply_filter()
	_paint(true)

## 返回当前保留的分类下拉位置，用于加工时恢复原选择。
func _selected_family() -> int:
	for index: int in _family.item_count: # 最多为本次可见的语义分类数。
		if _family.get_item_metadata(index)==_group: return index
	return 0

## 回到实际相容材料列表，选择保持在台上。
func _clear_filters() -> void:
	if _unavailable(): return
	_group=""
	_tier=-1
	page=0
	_family.select(0)
	_rarity.select(0)
	_apply_filter()
	_paint(true)

## 手动筛选只在当前相容范围内进行；不用材料及空槽仍可点选。
func _apply_filter() -> void:
	entries=[]
	_rarity.disabled=_all.is_empty()
	_rarity.self_modulate=Color.WHITE if _tier<0 else Color.WHITE.lerp(RiftAssemblyTheme.TIER[_tier],.34)
	for row: Dictionary in _all: # 只比较用于筛选的轻量字段。
		if int(row.tier)<0 or ((_tier<0 or int(row.tier)==_tier) and (_group.is_empty() or _family_for(row)==_group)):
			entries.append(row)

## [param local] 当前展示格，只提交实际对应的库存 ID。
func _pick(local: int) -> void:
	if _painting or _dragged or _unavailable(): return
	var index: int=page*PER+local # 经过筛选后的行映射。
	if index<entries.size(): item_selected.emit(entries[index].value)

## [param step] 页差，越界时不唤醒原有场景。
func _change(step: int) -> void:
	if _unavailable(): return
	var goal: int=clampi(page+step,0,maxi(0,ceili(float(entries.size())/PER)-1)) # 以当前筛选为准。
	if page==goal: return
	page=goal
	_paint(true)

## 是否有实际抓取、加工或付款在途。
func _unavailable() -> bool:
	return not is_instance_valid(physical) or physical.is_grabbing() or (blocked.is_valid() and blocked.call())

## [param stagger] 仅在格子真正换物时才等待下一帧。选态和同页筛选无需重复取版。
func _paint(stagger: bool=false) -> void:
	_revision+=1
	var serial: int=_revision # 过时的分帧刷新不能覆盖新筛选。
	var tree: SceneTree=get_tree() # 在房间离树时安全放弃等待。
	var pages: int=maxi(1,ceili(float(entries.size())/PER)) # 空页没有分页控件。
	var first: float=_first_shelf() # 同一格的图像、按钮和手势共用这个起点。
	var show_stars: bool=model.action in ["upgrade","fusion"] # 两道升星工序可共用相同的货格。
	page=clampi(page,0,pages-1)
	page_label.text="%d / %d"%[page+1,pages]
	page_label.visible=pages>1
	_empty.text="暂无物料" if _all.is_empty() else "无匹配物料"
	_empty.visible=entries.is_empty()
	_reset.visible=entries.is_empty() and not _all.is_empty()
	RiftForgeSkin.place(_empty,Vector2(13,first),Vector2(251,88))
	for i: int in 2: # 只有实际需要翻页时才展示箭头。
		paging[i].visible=pages>1
		paging[i].disabled=page==0 if i==0 else page==pages-1
	if _shown_state!=model.state:
		_shown_state=model.state
		for b: Button in rows: b.set_meta(&"material_row",[])
	_painting=true
	for local: int in PER: # 页内最多四份图像和实体资料。
		var b: InkAction=rows[local] # 固定行被实际候选更新。
		var at: int=page*PER+local # 空项只保留三维木格。
		var y: float=first+_shelf_step()*local # 与台面四格对齐。
		RiftForgeSkin.place(b,Vector2(12,y),Vector2(253,90))
		b.visible=at<entries.size()
		if not b.visible:
			_remove_sample(local)
			continue
		var entry: Dictionary=entries[at] # 对应这行唯一的库存选择。
		var identity: Array=[model.field,first,show_stars,model.args.get("target") if model.field=="affix" else null,entry] # 同一库存快照中只重绘实际变化的货格。
		b.lined=model.args.get(model.field)==entry.value
		var word:=b.get_child(0) as Label # 其它货位可读但不和手上的材料抢亮。
		word.self_modulate.a=1.0 if b.lined else .84
		_marks[local].modulate.a=1.0 if b.lined else .82
		b.relight()
		if b.get_meta(&"material_row",[])==identity: continue
		if stagger:
			await tree.process_frame
			if not is_inside_tree() or serial!=_revision: return
		await _draw_row(local,b,entry,y,serial,stagger)
		if not is_inside_tree() or serial!=_revision: return
		b.set_meta(&"material_row",identity)
	notice.queue_redraw()
	physical.request_layout_update()
	_painting=false

## [param local] 格子序号，[param button] 热区，[param entry] 物料，[param y] 格缘，[param serial] 此次刷新，[param stagger] 允许后台合版。
func _draw_row(local: int,button: Button,entry: Dictionary,y: float,serial: int,stagger: bool) -> void:
	var slot: String="forge_drawer_%d"%local # 实体以格子的稳定键原位复用。
	var field: String=model.field # 在等待中保持实体与名称使用同一槽型。
	var rec: Dictionary=model.lookup(field,entry.value) # 可见行才读取完整实际卡。
	var sample:=RiftPhysicalDescriptor.from_record(model.state,rec,field in ["affix","book","donor_book"],entry.value) # 详情与实物使用同一版。
	var resources: RiftPhysicalStage.DisplayBatch # 保持正面资源直到小样实际使用。
	var plate: Texture2D # 书册用原印花，纸面需要合成立绘。
	if stagger and field!="affix" and not sample.is_empty():
		var current := func() -> bool: return is_inside_tree() and serial==_revision # 新的筛选会撤销画外这批读取。
		resources=await physical.prepare_display(sample,true,current)
		if not is_inside_tree() or serial!=_revision: return
		if sample.kind!="book":
			plate=await physical.prepare_print_background(sample)
			if not is_inside_tree() or serial!=_revision: return
	var label:=button.get_child(0) as Label # 主行只读物件的名字。
	var tint: Color=RiftAssemblyTheme.TIER[int(entry.tier)] if int(entry.tier)>=0 else RiftAssemblyTheme.MUTED # 同背包稀有度。
	label.text=str(entry.title)
	label.add_theme_color_override("font_color",tint)
	var copy:=button.get_node("CopyMark") as Label # 同样的图案与属性才需要备用辨识。
	copy.visible=entry.has("copy_mark")
	copy.text="%02d"%int(entry.get("copy_mark",0)) if copy.visible else ""
	button.accessibility_name=label.text+("，副本 "+copy.text if copy.visible else "")
	var detail: Dictionary={"kind":"fact","title":label.text,"body":str(entry.get("detail",""))} # 空槽有明白的行为说明。
	if field=="affix":
		inlays.put(slot,position+Vector2(53,y+44),sample)
		physical.remove_object(slot)
		detail=sample.get("hover",detail)
	elif rec.is_empty():
		physical.remove_object(slot)
		inlays.drop(slot)
	else:
		inlays.drop(slot)
		var obj:=physical.set_object(slot,sample,position+Vector2(54,y+44),77,plate,true) # 缩小的立体样品不装配不可操作的内件。
		if resources!=null: resources=null # 只保留场上可见样品的实际贴图。
		obj.rotation=Vector3(-.10,-.21,-.06)
		detail=sample.hover
	_draw_marks(_marks[local],entry,rec,detail,tint)
	RiftForgeSkin.info(button,detail)

## [param row] 属性行，[param entry] 筛选事实，[param rec] 实例，[param hint] 权威详情，[param tint] 稀有度色。
func _draw_marks(row: HBoxContainer,entry: Dictionary,rec: Dictionary,hint: Dictionary,tint: Color) -> void:
	RiftUiStyle.clear(row)
	if rec.is_empty():
		if model.field=="affix": RiftAssemblyGlyph.marks(row,"affix",1,0,[],13)
		return
	if rec.get("kind")=="base":
		var stars: int=int(rec.stars) # 背包同一组星形在同一位置显示。
		if model.action in ["upgrade","fusion"]:
			if stars>0: RiftAssemblyRow.stars(row,stars,true)
			else: RiftAssemblyGlyph.marks(row,"stars",1,0,[RiftAssemblyTheme.MUTED],11)
		elif int(rec.get("slot_count",0))>0:
			RiftAssemblyGlyph.marks(row,"slots",int(rec.slot_count),0,hint.get("slot_colors",[]),9)
	elif rec.get("kind")=="projectile":
		RiftAssemblyGlyph.icon(row,"damage",17)
		RiftAssemblyTheme.number(row,str(hint.get("damage",0)),15,RiftAssemblyTheme.color("damage"))
		if bool(hint.get("equipped",false)): RiftAssemblyGlyph.icon(row,"link",17)
	else:
		RiftAssemblyGlyph.icon(row,str(entry.group),21)
		if int(entry.quality)>=0:
			RiftAssemblyTheme.number(row,RiftAssemblyPopover.roman(int(entry.quality)),17,tint)
		var summary: String=str(hint.get("summary","")) # 有实际数值时放在图标旁。
		if not summary.is_empty() and summary!=str(hint.get("category","")):
			RiftForgeSkin.label(row,summary,14,RiftAssemblyTheme.color(str(entry.group)))
		return
	var cap: int=int(rec.get("affix_limit",0)) # 空槽和已安装槽用背包现有菱形表达。
	if cap>0:
		var colors: Array=[] # 镶片只按自身品质着色。
		for book: Dictionary in rec.affixes: colors.append(RiftCardText.book_accent(model.state,book))
		RiftAssemblyGlyph.marks(row,"affix",cap,rec.affixes.size(),colors,9)

## 工具改选或开始离场时撤销尚未完成的印面工作，已显示的货格留到下一帧接管。
func cancel_refresh() -> void:
	_revision+=1
	_painting=false

## [param local] 已空或者离开当前页的货格。
func _remove_sample(local: int) -> void:
	var key: String="forge_drawer_%d"%local # 同格实体及悬停缓存一并失效。
	physical.remove_object(key)
	inlays.drop(key)
	rows[local].set_meta(&"material_row",[])

## 返回筛选下方第一格的纵坐标。淬质还需要一排书和词条按钮。
func _first_shelf() -> float:
	if Global.mobile.enabled:
		return 122.0 if quality.visible else 80.0
	return 104.0 if quality.visible else 72.0

## 触控淬质页略收窄柜格之间的空隙，将四格留在翻页按钮上方。
func _shelf_step() -> float:
	return 92.0 if Global.mobile.enabled and quality.visible else 98.0

## 系统打断触摸时忘记旧手指，避免翻页和点选沿用上次的起点。
func _reset_swipe() -> void:
	_finger=-1
	_dragged=false

## [param event] 只在四格材料内接收滚轮与触摸翻页，原生下拉继续接管自己的菜单。
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or _unavailable() or entries.size()<=PER:
		_finger=-1
		return
	if not (event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventScreenDrag): return
	var point: Vector2=get_global_transform_with_canvas().affine_inverse()*event.position # 与绘制使用同样的缩放坐标。
	var inside: bool=Rect2(11,_first_shelf(),255,_shelf_step()*PER).has_point(point) # 排除筛选控制区。
	if event is InputEventMouseButton and event.pressed and inside:
		if event.button_index in [MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_UP]:
			_change(1 if event.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1)
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch:
		if event.pressed and _finger<0 and inside:
			_finger=event.index
			_touch_at=point
			_dragged=false
		elif not event.pressed and event.index==_finger:
			_finger=-1
			if _dragged: set_deferred("_dragged",false)
	elif event is InputEventScreenDrag and event.index==_finger and not _dragged and absf(point.y-_touch_at.y)>38:
		_dragged=true
		_change(1 if point.y<_touch_at.y else -1)
		get_viewport().set_input_as_handled()
