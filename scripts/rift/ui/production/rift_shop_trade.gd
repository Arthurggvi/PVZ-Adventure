## 回收抽屉与定向订购。实体和固定报价留在同一张桌面上，只有确认按钮可以提交。
extends Control
## 价签、原生文字和灯下区域。
const Counter=preload("res://scripts/rift/ui/production/rift_shop_counter.gd")
## 原货位订购工作面。
const OrderShelf=preload("res://scripts/rift/ui/production/rift_shop_order_shelf.gd")
## 抽屉的键盘焦点环。
const Focus=preload("res://scripts/rift/ui/production/rift_shop_focus.gd")
## 分页混合库存。
const Drawer=preload("res://scripts/rift/ui/production/rift_shop_drawer.gd")
## 绒面抽屉与收款盘。
const Furniture=preload("res://scripts/rift/ui/production/rift_shop_furniture.gd")
## 真实回收损失与定向样品。
const Facts=preload("res://scripts/rift/ui/production/rift_shop_trade_facts.gd")
## 所选实例冻结时对应的仓库。
var state: RiftRunState
## 事务提交回调。
var commit: Callable
## 当前提交指令。
var action: String
## 稳定货位、卡 UID 或该版本书册索引。
var args: Dictionary={}
## 画布和实际三维舞台。
var page: Control
## 三维舞台。
var physical: RiftPhysicalStage
## 房间货架。
var counter: Counter
## 当前混合库存。
var drawer: Drawer
## 地景装饰；必须与抽屉同时清除。
var furniture: Furniture
## 退出按钮及原先焦点。
var cancel: Button
## 打开抽屉前的键盘焦点。
var previous: Control
## 固定的最终报价。
var confirm_button: Button
## 当前可替换的真实货位。
var slot_buttons: Dictionary={}
## 上方步骤标题。
var heading: Label
## 选定物品的二维名称。
var title: Label
## 可滚动的全部实际代价。
var terms: RichTextLabel
## 切换品种或翻面的辅助入口。
var alternate: Button
## 检视托的显式翻面入口。
var flip: Button
## 展开与关闭书封。
var open: Button
## 锁定报价到仓库回执，防止重入。
var locked: bool=false
## 右侧展示品已选的实体签名。
var sample_id: String=""
## 关闭时恢复房间及原焦点。
signal closed

## [param source] 事务快照，[param kind] 操作，[param intent] 提交入口，[param display] 柜台。
func setup(source: RiftRunState,kind: String,intent: Callable,display: Counter) -> void:
	state=source
	action=kind
	commit=intent
	counter=display
	physical=counter.physical
	previous=get_viewport().gui_get_focus_owner()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	furniture=Furniture.new()
	furniture.sale=kind=="sell"
	furniture.mount(physical)
	page=self
	counter.set_mode("sell")
	drawer=Drawer.new()
	add_child(drawer)
	drawer.setup(source,physical,kind=="order",pick)
	drawer.refilled.connect(func(): Focus.wrap.call_deferred(self))
	heading=Counter.caption(self,"订购 · 选择已有品种" if kind=="order" else "库存 · 出售",25,Rect2(90,146,430,46))
	heading.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT
	cancel=Counter.button(self,Global.localization.revision_text("ui.rift.ui.production.rift_shop_trade.setup", "返回柜台"),Rect2(66,693,149,47),close)
	title=Counter.caption(self,"",26,Rect2(753,510,579,40))
	terms=RichTextLabel.new()
	add_child(terms)
	terms.position=Vector2(807,554)
	terms.size=Vector2(476,85)
	terms.add_theme_font_size_override("normal_font_size",20)
	terms.add_theme_color_override("default_color",Color("#ffedcd"))
	terms.add_theme_color_override("font_outline_color",Color("#31251d"))
	terms.add_theme_constant_override("outline_size",5)
	terms.mouse_filter=Control.MOUSE_FILTER_STOP
	confirm_button=Counter.button(self,"",Rect2(885,650,264,56),confirm,true)
	alternate=Counter.button(self,Global.localization.revision_text("ui.rift.ui.production.rift_shop_trade.setup", "改选品种"),Rect2(913,716,137,45),_alternate)
	flip=Counter.button(self,Global.localization.revision_text("ui.rift.ui.production.rift_shop_trade.setup", "翻面"),Rect2(1048,716,100,45),physical.flip)
	flip.hide()
	open=Counter.button(self,Global.localization.revision_text("ui.rift.ui.production.rift_shop_trade.setup", "开合书封"),Rect2(1157,716,135,45),physical.open_book)
	if Global.mobile.enabled:
		heading.add_theme_font_size_override("font_size",Global.mobile.font_size(25,27,31))
		title.add_theme_font_size_override("font_size",Global.mobile.font_size(26,29,33))
		terms.add_theme_font_size_override("normal_font_size",Global.mobile.font_size(20,24,27))
		terms.position=Vector2(747,554)
		terms.size=Vector2(584,86)
		cancel.position=Vector2(68,673)
		cancel.size=Vector2(189,68)
		confirm_button.position=Vector2(885,642)
		confirm_button.size=Vector2(300,68)
		alternate.position=Vector2(806,715)
		alternate.size=Vector2(200,64)
		flip.size=Vector2(122,64)
		open.size=Vector2(166,64)
	confirm_button.hide()
	alternate.hide()
	open.hide()
	get_viewport().gui_focus_changed.connect(_guard_focus)
	physical.held.connect(_held)
	cancel.grab_focus()
	Focus.wrap.call_deferred(self)
	if kind=="sell" and not drawer.buttons.is_empty():
		drawer.select_entry(0)

## [param field] 目标字段，[param value] 独立身份；仅更新报价及展示，不提交。
func pick(field: String,value: Variant) -> void:
	if locked: return
	if action=="order":
		args[field]=value
		if field=="target":
			OrderShelf.present(self)
			Focus.wrap.call_deferred(self)
		else:
			var offer: Dictionary=Facts.order_sample(state,int(value),str(args.target)) # 权威投影的待上架商品。
			_show(offer.record,false,"sample-%s-%s"%[value,args.target],"货位 %02d　%s"%[int(value)+1,RiftCardText.display_name_for(state.build,offer.record)])
			terms.text=Global.localization.revision_text("ui.rift.ui.production.rift_shop_trade.pick", "上架后购买　☀ %d\n订购费仅用于替换本货位。")%offer.price
			OrderShelf.lean(self,int(value))
			_quote()
		return
	args={field:value}
	var book: bool=field=="book" # 两种目标共享抽屉和独立结算按钮。
	action="sell_book" if book else "sell_card"
	var record: Dictionary=state.data.books[int(value)] if book else state.build.inventory.card(str(value)) # 对应当前实例。
	var name_text: String=RiftCardText.display_book_name(state,record) if book else RiftCardText.display_name_for(state.build,record) # 品质和册号均可见。
	_show(record,book,value,"%s　·　%s"%[name_text,"册 %02d"%(int(value)+1) if book else "#"+str(value)])
	terms.text="" if book else Facts.loss(state,str(value),record)
	terms.scroll_to_line(0)
	_quote()

## [param record] 真实记录，[param book] 是否书籍，[param identity] 独立身份，[param label] 台签。保持同一件实物的姿态。
func _show(record: Dictionary,book: bool,identity: Variant,label: String) -> void:
	var data: Dictionary=RiftPhysicalDescriptor.from_record(state,record,book,identity) # 全量详情与模型同源。
	var changed: bool=data.signature!=sample_id # 切换实物才重新入托。
	if changed: physical.remove_object("trade_main")
	var obj:=physical.set_object("trade_main",data,Vector2(1042,328),291) # 中央唯一可抓持物。
	if changed: Counter.Exhibit.arrive(physical,obj,drawer.source_for(args,slot_buttons),123)
	physical.inspect("trade_main",Rect2(830,125,422,385))
	if changed: physical.director.focus(physical.point(Vector2(1042,328)),"trade")
	sample_id=data.signature
	title.text=label
	RiftAssemblyHover.change(title,data.hover)
	flip.show()
	flip.position.x=1060 if action=="order" else (914 if book else 994)
	open.position.x=1028
	if Global.mobile.enabled:
		flip.position.x=1020 if action=="order" else (868 if book else 980)
		open.position.x=1005
	open.visible=book

## 更新独立订购费或回收价，余额不足时仍显示确定售价。
func _quote() -> void:
	var plan: Dictionary=RiftShopTransactions.quote(state,action,args) # 最终结算由同一权威接口验证。
	confirm_button.show()
	Focus.wrap.call_deferred(self)
	confirm_button.disabled=plan.is_empty()
	confirm_button.text=Global.localization.revision_text("ui.rift.ui.production.rift_shop_trade._quote", "付订购费　☀ %d")%state.rules.commerce.order_fee if action=="order" else (Global.localization.revision_text("ui.rift.ui.production.rift_shop_trade._quote", "售出　☀ %d")%int(plan.delta) if not plan.is_empty() else Global.localization.revision_text("ui.rift.ui.production.rift_shop_trade._quote", "无法出售"))

## 在同一柜台重选已有品种，未提交的样张直接收回。
func _alternate() -> void:
	if not locked: OrderShelf.restart(self)

## [param key] 已被长按的实体，固定完整详情并消费释放。
func _held(key: String) -> void:
	if key=="trade_main" and not locked:
		var service:=RiftAssemblyHover.find_for(self) # 同一房间的原生详情层。
		if service!=null: service.pin(title)

## 冻结当前真实参数，等待成功或失败回执。
func confirm() -> void:
	if locked or confirm_button.disabled or physical.is_grabbing(): return
	locked=true
	drawer.locked=true
	confirm_button.disabled=true
	commit.call(action,args.duplicate())

## 关闭并删除抽屉专用模型；父房间负责恢复焦点和货架。
func close() -> void:
	if locked or not visible: return
	hide()
	physical.director.exit()
	if action=="order": OrderShelf.lean(self,-1)
	physical.stop_inspect()
	physical.remove_object("trade_main")
	drawer.clear_models()
	furniture.hide()
	furniture.queue_free()
	closed.emit()
	if is_instance_valid(previous) and previous.is_visible_in_tree(): previous.grab_focus()
	queue_free()

## [param event] 固定详情优先消费返回键，余下才退出抽屉。
func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()

## [param next] 离开模态抽屉的焦点回到本页，详情浮层除外。
func _guard_focus(next: Control) -> void:
	if not is_visible_in_tree() or not is_instance_valid(next) or is_ancestor_of(next): return
	var hover:=RiftAssemblyHover.find_for(self) # 允许固定详情里的操作入口。
	if hover==null or not hover.is_ancestor_of(next): cancel.grab_focus()
