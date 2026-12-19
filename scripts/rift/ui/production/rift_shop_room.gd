## 实体商品柜台。事务由仓库签收，三维动作只承接已落盘的结果。
extends RiftRoomView
class_name RiftShopRoom
## 真实货位及中央检视托。
const Counter=preload("res://scripts/rift/ui/production/rift_shop_counter.gd")
## 回收和订购工作面。
const Trade=preload("res://scripts/rift/ui/production/rift_shop_trade.gd")
## 前沿营业木牌。
const Sign=preload("res://scripts/rift/ui/production/rift_shop_sign.gd")
## 回收的插片、收入口与入盘硬币。
const Receipt=preload("res://scripts/rift/ui/production/rift_shop_receipt.gd")
## 宿主在安装房间之前注入的共享模型舞台。
var physical: RiftPhysicalStage
## 同一 1440×810 设计画布上的原生操作。
var stage: Control
## 固定货位与中央价签。
var counter: Counter
## 本房营业入口。
var toolbar: HBoxContainer
## 尚可刷新时显示实际费用。
var renew: Button
## 深层订购入口。
var order: Button
## 当前独占柜台的抽屉。
var trade: Trade
## 等待持久化回执的动作名。
var pending: String=""
## 已提交的独立目标。
var targets: Dictionary={}
## 补货换代期间不允许在旧货位下单。
var sweeping: bool=false
## 旧抛物尾帧不能切走玩家已选的新货。
var toss_serial: int=0
## 进入房间时安装一组实物及对应原生热区。
func render_room() -> void:
	body.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stage=Control.new()
	stage.custom_minimum_size=Vector2(1440,810)
	stage.mouse_filter=Control.MOUSE_FILTER_IGNORE
	body.add_child(stage)
	counter=Counter.new()
	await counter.setup(stage,state,_buy,physical,stagger_entry)
	physical.held.connect(_held)
	physical.tapped.connect(_inspect)
	toolbar=HBoxContainer.new()
	toolbar.position=Vector2(72,663) if Global.mobile.enabled else Vector2(82,674)
	toolbar.add_theme_constant_override("separation",12)
	stage.add_child(toolbar)
	renew=_sign("refresh","刷新",_refresh)
	_sign("sell","出售",_open_trade.bind("sell"))
	order=_sign("order","订购",_open_trade.bind("order"))
	_update_actions()
## [param key] 图案，[param caption] 标签，[param intent] 操作。保留按钮身份以支持键盘导航。
func _sign(key: String,caption: String,intent: Callable) -> Button:
	var sign:=Sign.new() # 独立可聚焦的柜台木牌。
	toolbar.add_child(sign)
	sign.setup(key,caption,intent)
	return sign

## 仓库回执期间拦截离场。
func is_busy() -> bool:
	return not pending.is_empty()

## 回收或订购独占营业区和宿主导航。
func can_navigate() -> bool:
	return not is_busy() and not sweeping and not (is_instance_valid(trade) and trade.visible)

## 更新营业木牌的真实价格及剩余动作。
func _update_actions() -> void:
	var policy: RiftCommerceProfile=state.rules.commerce # 当前房间费用配置。
	var ledger: Dictionary=state.data.commerce # 已提交的货架记录。
	var generation: int=int(ledger.refresh) # 下一次刷新的费率。
	var allowed: bool=generation<policy.refresh_limit(int(state.data.floor)) and not counter.goods.is_empty() # 已售槽位不再次填充。
	renew.text=Global.localization.revision_text("ui.rift.ui.production.rift_shop_room._update_actions", "刷新　☀ %d")%policy.refresh_prices[generation] if allowed else Global.localization.revision_text("ui.rift.ui.production.rift_shop_room._update_actions", "刷新")
	renew.disabled=sweeping or not allowed or RiftShopTransactions.quote(state,"refresh").is_empty()
	order.visible=int(state.data.floor)>=policy.late_floor and ledger.order.is_empty()
	order.disabled=state.build.base_ids().is_empty() or not counter.offers.values().any(func(offer: Dictionary): return str(offer.slot_kind).begins_with("base"))

## [param key] 被短按的实体，[param _point] 原生画布位置；检视不触发购买。
func _inspect(key: String,_point: Vector2) -> void:
	if key=="shop_main" and can_navigate() and not sweeping:
		physical.director.enter(physical.get_object(key),"inspect")

## [param key] 触发长按的中央实物。没有连带购买或更换选择。
func _held(key: String) -> void:
	if key!="shop_main" or not counter.goods.has(counter.selected) or not can_navigate(): return
	var service:=RiftAssemblyHover.find_for(self) # 复用房间已有的固定详情。
	if service!=null:
		var offer: Dictionary=counter.offers[counter.selected] # 详情绑定到灯下价签。
		RiftAssemblyHover.change(counter.nameplate,offer.display.hover)
		service.pin(counter.nameplate)

## [param index] 当前真实货位，[param quantity] 当前购买份数；只从固定报价提交。
func _buy(index: int,quantity: int) -> void:
	if physical.is_grabbing() or not can_navigate() or sweeping or not counter.goods.has(index): return
	var args: Dictionary={"slot":index,"quantity":quantity} # 权威仓库独立验证单价、数量与总价。
	if RiftShopTransactions.quote(state,"buy",args).is_empty(): return
	counter.blocked[index]=true
	counter.buy.disabled=true
	counter.quantity.set_locked(true)
	_send("buy",args)

## 向仓库提交一次补货意图。
func _refresh() -> void:
	if not physical.is_grabbing() and can_navigate() and not sweeping and not RiftShopTransactions.quote(state,"refresh").is_empty(): _send("refresh",{})

## [param kind] 营业模式；与已存在的回收、订购或补货互斥。
func _open_trade(kind: String) -> void:
	if physical.is_grabbing() or not can_navigate() or sweeping: return
	if physical.director.after_match(_open_trade.bind(kind)): return
	trade=Trade.new()
	stage.add_child(trade)
	trade.closed.connect(_resume)
	trade.setup(state,kind,_send,counter)
	toolbar.hide()

## 收回抽屉后恢复本次选择及实际价格。
func _resume() -> void:
	counter.set_mode("")
	toolbar.show()
	_update_actions()

## [param action] 事务名，[param args] 冻结目标，追踪到实际仓库的回执。
func _send(action: String,args: Dictionary) -> void:
	if is_busy(): return
	pending=action
	targets=args.duplicate()
	submit(action,args)

## [param source] 仓库快照，[param accepted] 落盘结果，[param message] 失败原因。保存失败不播放成交。
func receive_state(source: RiftRunState,accepted: bool,message: String="") -> void:
	var action: String=pending # 只消费当前等待的事务。
	var args: Dictionary=targets # 真实身份与当前鼠标位置无关。
	var before: RiftRunState=state # 成交时原物姿态和插片尚在。
	pending=""
	targets={}
	state=source
	counter.state=source
	counter.blocked.clear()
	if is_instance_valid(trade) and trade.visible:
		if accepted and action in ["sell_card","sell_book"]:
			Counter.Exhibit.prepare_sale(physical,Receipt.collect.bind(trade,before,action,args,_end_sale.bind(trade)))
		elif accepted or int(before.data.revision)!=int(source.data.revision):
			trade.locked=false
			trade.close()
		else:
			trade.locked=false
			trade.drawer.locked=false
			if trade.confirm_button.visible: trade._quote()
	if accepted:
		match action:
			"buy": _taken(int(args.slot))
			"refresh": _sweep()
			"order":
				var slot: int=int(args.slot) # 只替换此次付订购费的货位。
				counter.remove_slot(slot)
				counter.place(slot,state.rules.commerce.slots(int(state.data.floor)).size())
				counter.select(slot)
	elif before.data.commerce!=source.data.commerce: counter.stock()
	elif not sweeping and not counter.suspended: counter.select(counter.selected)
	_update_actions()
	counter.buy.tooltip_text=message if not accepted else ""

## [param entry] 已收款的原抽屉。其余回调不能误关后来打开的抽屉。
func _end_sale(entry: Trade) -> void:
	if is_instance_valid(entry) and entry==trade:
		entry.locked=false
		entry.close()

## [param index] 被仓库确认出售给玩家的单件商品。抛物同步分离而可立即换选。
func _taken(index: int) -> void:
	var restore: bool=counter.buy.has_focus() # 键盘用户的焦点在成交后返回仍在架的实物。
	toss_serial+=1
	Counter.Exhibit.stop(physical.get_object("shop_main"))
	physical.purchase("shop_main",_next_exhibit.bind(toss_serial,restore))
	counter.remove_slot(index)
	counter.select(-1)

## [param serial] 抛物代次，[param restore] 原买钮是否持有焦点；已主动换品时不抢回。
func _next_exhibit(serial: int,restore: bool) -> void:
	if serial!=toss_serial or counter.selected>=0 or sweeping or not can_navigate(): return
	counter.select(counter.first_slot())
	if restore and get_viewport().gui_get_focus_owner()==null:
		var next: Control=counter.goods.get(counter.selected,toolbar.get_child(1)) # 售罄时可去回收库存。
		next.grab_focus()

## 正式补货落盘后锁住原热区，先匹配退镜再让桌上的全部旧货离场。
func _sweep() -> void:
	sweeping=true
	counter.buy.disabled=true
	stage.mouse_behavior_recursive=Control.MOUSE_BEHAVIOR_DISABLED
	stage.focus_behavior_recursive=Control.FOCUS_BEHAVIOR_DISABLED
	var readout:=RiftAssemblyHover.find_for(stage) # 让已打开的详情随本次货物退出。
	if readout!=null: readout.dismiss()
	physical.stop_inspect()
	physical.director.exit(_restock)

## 清台并递回真实新货，最后一件落稳到灯下时恢复营业。
func _restock() -> void:
	await counter.restock()
	if not is_inside_tree(): return
	stage.mouse_behavior_recursive=Control.MOUSE_BEHAVIOR_INHERITED
	stage.focus_behavior_recursive=Control.FOCUS_BEHAVIOR_INHERITED
	sweeping=false
	_update_actions()
