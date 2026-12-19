## 台面抽屉混排本次库存的独立卡册。货品较多时可点翻页、滚轮或纵向划动。
extends Control

## 三维物品的透明标签。
const Ticket=preload("res://scripts/rift/ui/production/rift_shop_ticket.gd")
## 木签和价格文字的共用样式。
const Counter=preload("res://scripts/rift/ui/production/rift_shop_counter.gd")
## 本页热区已更换，需要更新外部的键盘焦点邻居。
signal refilled
## 确认后暂时冻结抽屉输入，避免影响收款尾声。
var locked: bool=false
## 当页最多六件，只实例化可见库存。
const LIMIT:=6
## 当前交互热区；序号和身份存于按钮元数据。
var buttons: Array[Button]=[]
## 已读出的完整库存，如为订购则每个已有品种一项。
var entries: Array[Dictionary]=[]
## 稳定的局内库存快照。
var state: RiftRunState
## 共用的三维房间。
var physical: RiftPhysicalStage
## 选择货品后的事务路由。
var picked: Callable
## 当前抽屉展示的页码。
var page_index: int=0
## 上下翻页入口和页码。
var back: Button
## 后一页入口。
var forward: Button
## 当前页码。
var number: Label
## 手指起点与独占标识；负数表示空闲。
var origin: Vector2
## 当前按住抽屉的手指。
var finger: int=-1
## 是否已由滚动手势消费。
var dragged: bool=false
## 当前交易所选库存身份；翻页后仍能找回选态。
var selection: Dictionary={}

## [param source] 快照，[param world] 室内模型，[param order] 订购仅列已有品种，[param intent] 用户选择回调。
func setup(source: RiftRunState,world: RiftPhysicalStage,order: bool,intent: Callable) -> void:
	state=source
	physical=world
	picked=intent
	size=Vector2(1440,810)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	var cards: Array[Dictionary]=RiftTargetChoices.cards(state,"base" if order else "card") # 真实 UID 或已有品种代表。
	var books: Array[Dictionary]=[] # 书籍按实际书目序号；订购只列已有基座。
	if not order: books=RiftTargetChoices.books(state)
	var seen: Dictionary={} # 同品种的两张基座只需一个订购入口。
	for i: int in maxi(cards.size(),books.size()): # 交错装入，卡书可在同一抽屉中查看。
		if i<cards.size():
			var uid: String=cards[i].value # 仓库独立实例号。
			var record: Dictionary=state.build.inventory.card(uid) # 品种去重只用于订购。
			if not order or not seen.has(record.definition):
				entries.append({"field":"target","value":uid,"title":cards[i].title,"species":order})
				seen[record.definition]=true
		if i<books.size():
			entries.append({"field":"book","value":books[i].value,"title":books[i].title,"species":false})
	back=Counter.button(self,"‹",Rect2(248,624,56,44),turn.bind(-1))
	forward=Counter.button(self,"›",Rect2(421,624,56,44),turn.bind(1))
	number=Counter.caption(self,"",20,Rect2(307,624,111,42))
	if entries.is_empty():
		Counter.caption(self,"没有可选物品",23,Rect2(100,360,512,60))
	render()

## [param step] 翻页方向，达到边界时不移动原有实物。
func turn(step: int) -> void:
	if locked: return
	var next: int=clampi(page_index+step,0,maxi(0,ceili(entries.size()/float(LIMIT))-1)) # 限制在有物品的页。
	if next==page_index: return
	page_index=next
	render()

## 将可见的六件物品各自对应到固定格，翻页不改变选中的交易目标。
func render() -> void:
	clear_models()
	for old: Button in buttons: # 去掉上一页热区，防止误选另一件。
		remove_child(old)
		old.queue_free()
	buttons.clear()
	for local: int in mini(LIMIT,entries.size()-LIMIT*page_index): # 只为可见实物生成模型。
		var entry: Dictionary=entries[page_index*LIMIT+local] # 独立字段和具体 UID 或册号。
		var book: bool=entry.field=="book" # 三维书册使用真实封板。
		var record: Dictionary=state.data.books[int(entry.value)] if book else state.build.inventory.card(str(entry.value)) # 从局内快照读取。
		var desc: Dictionary=RiftPhysicalDescriptor.from_record(state,record,book,entry.value) # 不把品种名当唯一身份。
		var rect:=Rect2(87+(local%3)*190,205+floori(local/3.0)*192,162,176) # 卡册下边留足贴签空间。
		physical.set_object("trade_drawer_%d"%local,desc,rect.get_center()-Vector2(0,14),134)
		var label: String=entry.title if entry.species else ("书册 %02d"%(int(entry.value)+1) if book else "#"+str(entry.value)) # 同名实例仍可区分。
		var entry_button:=Ticket.new() # 真实可聚焦、可长按的热区。
		add_child(entry_button)
		entry_button.position=rect.position
		entry_button.size=rect.size
		entry_button.setup(desc.hover,label,desc.tint)
		entry_button.set_meta("field",entry.field)
		entry_button.set_meta("value",entry.value)
		entry_button.set_selected(selection.get(entry.field)==entry.value)
		entry_button.pressed.connect(_pick.bind(entry))
		buttons.append(entry_button)
	var pages: int=ceili(entries.size()/float(LIMIT)) # 小库存无需显示翻页控件。
	back.visible=pages>1
	forward.visible=pages>1
	number.visible=pages>1
	back.disabled=page_index==0
	forward.disabled=page_index+1>=pages
	number.text="%d / %d"%[page_index+1,pages]
	refilled.emit()

## [param index] 抽屉初次打开时展出的库存序号。
func select_entry(index: int) -> void:
	if index>=0 and index<entries.size(): _pick(entries[index])

## [param entry] 短按选中的实例；划动的释放不得改变选择。
func _pick(entry: Dictionary) -> void:
	if dragged or locked: return
	selection={entry.field:entry.value}
	for item: Button in buttons: # 保留同页其他按钮和焦点。
		item.call("set_selected",item.get_meta("field")==entry.field and item.get_meta("value")==entry.value)
	picked.call(entry.field,entry.value)

## [param args] 已选择的册号或货位，[param slots] 实际可替换热区。返回实物进入灯下前的位置。
func source_for(args: Dictionary,slots: Dictionary) -> Vector2:
	if args.has("slot") and slots.has(args.slot):
		var item: Control=slots[args.slot] # 订购试样从实际目标槽位抬起。
		return item.position+item.size*.5-Vector2(0,14)
	for item: Button in buttons: # 回收实例对应的抽屉格。
		if args.get(item.get_meta("field"))==item.get_meta("value"):
			return item.position+item.size*.5-Vector2(0,14)
	return Vector2(615,402)

## [param args] 仓库已收下的具体实例；只从当前可见抽屉移去这一个小样。
func take(args: Dictionary) -> void:
	for i: int in buttons.size(): # 如果玩家已翻页，售出物可能没有可见小样。
		var item: Button=buttons[i] # 册号或 UID 与签字对象一致才移走。
		if args.get(item.get_meta("field"))==item.get_meta("value"):
			item.hide()
			physical.remove_object("trade_drawer_%d"%i)
			return

## 清除本抽屉可见的临时模型。
func clear_models() -> void:
	for i: int in LIMIT: # 格数固定，与总库存大小无关。
		physical.remove_object("trade_drawer_%d"%i)

## [param event] 仅在抽屉范围内接管滚动；中间检视托始终由实体舞台处理。
func _input(event: InputEvent) -> void:
	if locked or physical.is_grabbing() or not is_visible_in_tree() or entries.size()<=LIMIT: return
	if not (event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventScreenDrag): return
	var local: Vector2=get_global_transform_with_canvas().affine_inverse()*event.position # 适应窗口缩放。
	var inside: bool=Rect2(64,186,609,425).has_point(local) # 只接管库存物品区域。
	if event is InputEventMouseButton and event.pressed and inside:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			turn(1 if event.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1)
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch:
		if event.pressed and finger<0 and inside:
			finger=event.index
			origin=local
			dragged=false
		elif not event.pressed and event.index==finger:
			finger=-1
			if dragged: set_deferred("dragged",false) # 让原生按钮收到释放，当前手势仍由 _pick 排除。
	elif event is InputEventScreenDrag and finger==event.index and not dragged and absf(local.y-origin.y)>30:
		dragged=true
		turn(1 if local.y<origin.y else -1)
		get_viewport().set_input_as_handled()
