## 固定货架与灯下检视托。每个热区绑定原货位，三维实物由房间舞台统一持有。
extends RefCounted

## 货架透明热区与价签。
const Ticket=preload("res://scripts/rift/ui/production/rift_shop_ticket.gd")
## 已付款订单的正面蜡印。
const Seal=preload("res://scripts/rift/ui/production/rift_shop_order_seal.gd")
## 商品由原货位送入检视托。
const Exhibit=preload("res://scripts/rift/ui/production/rift_shop_exhibit.gd")
## 同一透视里的货位、木托与纸牌落点。
const Shelf=preload("res://scripts/rift/ui/production/rift_shop_shelf.gd")
## 原购买区内的数量步进器。
const Quantity=preload("res://scripts/rift/ui/production/rift_shop_quantity.gd")
## 只加载本代真实货物的材质，沿用工程的限量资源加载门面。
const ResourceBatch:=preload("res://scripts/ui/transitions/resource_load_batch.gd")
## 货架轻抬与真正离架分别管理，切换时继承当下位姿。
const LEAN:=&"shop_shelf_lean"
## 打开书封时也可在此范围继续转动。
const REGION:=Rect2(805,165,468,395)
## 统一原生文字画布。
var stage: Control
## 房间三维舞台。
var physical: RiftPhysicalStage
## 实体支座与各货位在柜台上的真实承面。
var _shelf: Shelf
## 冻结货位数，进店后仅随整间房退出。
var _count: int
## 活着的真实货位按钮。
var goods: Dictionary={}
## 展品名称与固定付款入口。
var nameplate: Label
## 原生购买按钮。
var buy: Button
## 当前货位购买数量，仅属于本次选择。
var quantity: Quantity
## 显式翻面入口，键盘亦可激活。
var flip: Button
## 书封开合入口，纸卡隐藏。
var open: Button
## 当前货位，售罄时为负数。
var selected: int=-1
## 已提交快照。
var state: RiftRunState
## 购买意图入口。
var purchase: Callable
## 已提交未回执货位。
var blocked: Dictionary={}
## 已编译的真实货品及实物描述。
var offers: Dictionary={}
## 模态抽屉打开时暂停正常货架操作。
var suspended: bool=false
## 本代货品装配前保留的贴图，进店或补货完成后即释放多余引用。
var _stock_batch: ResourceBatch

## [param parent] 设计画布，[param source] 快照，[param intent] 购买入口，[param world] 实物舞台，[param stagger] 初次按实际货位分帧装配。
func setup(parent: Control,source: RiftRunState,intent: Callable,world: RiftPhysicalStage,stagger: bool=false) -> void:
	stage=parent
	state=source
	purchase=intent
	physical=world
	stage.tree_exiting.connect(_cancel_stock_load)
	_count=state.rules.commerce.slots(int(state.data.floor)).size()
	_shelf=Shelf.new()
	physical.world.add_child(_shelf)
	_shelf.build(physical,_count)
	nameplate=caption(stage,"",29,Rect2(772,583,540,42))
	nameplate.add_theme_font_override("font",RiftRouteConfig.font())
	quantity=Quantity.new()
	stage.add_child(quantity)
	quantity.setup()
	quantity.count_changed.connect(_update_purchase)
	buy=button(stage,"购买",Rect2(948,631,220,54),func(): purchase.call(selected,quantity.value),true)
	flip=button(stage,"翻面",Rect2(826,702,102,40),physical.flip)
	open=button(stage,"开合书封",Rect2(941,702,147,40),physical.open_book)
	if Global.mobile.enabled:
		nameplate.position.y = 558
		nameplate.size.y = 54
		nameplate.add_theme_font_size_override("font_size",Global.mobile.font_size(29,31,36))
		quantity.position=Vector2(675,618)
		quantity.scale=Vector2.ONE*1.30
		buy.position=Vector2(930,618)
		buy.size=Vector2(260,70)
		flip.position.y=700
		flip.size=Vector2(148,66)
		open.position.y=700
		open.size=Vector2(186,66)
	await stock(stagger,stagger)

## [param parent] 宿主，[param value] 内容，[param px] 字号，[param bounds] 设计坐标。返回描边文字。
static func caption(parent: Control,value: String,px: int,bounds: Rect2) -> Label:
	var label:=RiftUiStyle.label(parent,value,px,Color("#fff0cb")) # 暗木纹上保留暖白文字。
	label.add_theme_constant_override("outline_size",5)
	label.add_theme_color_override("font_outline_color",Color("#36271f"))
	label.autowrap_mode=TextServer.AUTOWRAP_OFF
	label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	label.position=bounds.position
	label.size=bounds.size
	return label

## [param parent] 宿主，[param text] 文字，[param bounds] 位置，[param intent] 操作，[param primary] 是否为主报价。
static func button(parent: Control,text: String,bounds: Rect2,intent: Callable,primary: bool=false) -> Button:
	var node:=RiftUiStyle.button(parent,text,intent) # 木色底铜边，主报价使用更大的字号。
	node.custom_minimum_size=Vector2.ZERO
	node.position=bounds.position
	node.add_theme_font_size_override("font_size",Global.mobile.font_size(24,26,30) if primary else Global.mobile.font_size(19,23,27))
	RiftCommercePlate.attach(node,primary)
	node.size=bounds.size
	return node

## 重新投影货架，售出的位置保持空缺。[param stagger] 分开准备贴图和装配模型，[param prime_view] 入场时先分帧绘制桌子、纸卡和书版。
func stock(stagger: bool=false,prime_view: bool=false) -> void:
	var preserve: int=selected # 同货位补货时保留选择。
	var tree: SceneTree=stage.get_tree() # 从切场请求到换料结束期间此循环只接收当前舞台。
	var incoming: Array[Dictionary]=[] # 保留实际冻结商品和已解析印版，期间无需重抽。
	if stagger:
		incoming=await _ready_stock()
		if incoming.size()!=_count or not is_instance_valid(stage) or not stage.is_inside_tree(): return
	for key: Variant in goods.keys(): # 各自释放三维物与热区。
		remove_slot(int(key))
	var lettering: SystemFont # 保留实际铭牌字库，先让系统字形与纸坯装配分帧。
	if prime_view:
		lettering=RiftPhysicalInk.lettering_font()
		lettering.get_string_size("商店",HORIZONTAL_ALIGNMENT_LEFT,-1,RiftPhysicalInk.LETTERING_PIXELS)
		await _render_stock_frame(tree)
	var warmed: Dictionary={} # 纸卡与翻书材质首次提交分别执行，后续真实货位沿用。
	var prints: Dictionary={} # 同批相同款目共用原版，放到纸坯后交由实际模型持有。
	for index: int in _count: # 货架序号与报价槽一致。
		if stagger:
			await tree.process_frame
			if not is_instance_valid(stage) or not stage.is_inside_tree(): return
		var offer: Dictionary=incoming[index] if stagger else _describe(index) # 每个真实货位只读取一次。
		if offer.is_empty(): continue
		var print: Texture2D # 词条书使用独立印版，卡面从本代准备工作接手。
		if stagger:
			print=await _prepared_print(offer,prints,tree)
			if not is_instance_valid(stage) or not stage.is_inside_tree(): return
		_place(index,_count,offer,print)
		if prime_view and goods.has(index):
			var kind: String=offers[index].kind # 两种实体的材质都先在选关桌的遮挡下提交。
			if not warmed.has(kind):
				warmed[kind]=true
				await _render_stock_frame(tree)
	if stagger:
		await tree.process_frame
		if not is_instance_valid(stage) or not stage.is_inside_tree(): return
	select(preserve if goods.has(preserve) else first_slot(),false,false)
	_stock_batch=null

## 已写入存档的补货。先把在架和灯下的原件一起扫过前沿，同时准备这一代实际货物。
func restock() -> void:
	var tree: SceneTree=stage.get_tree() # 整段动作用同一房间的场景树，可在退出时立即舍弃。
	var preserve: int=selected # 若该货位仍在售，灯下保留玩家刚刚看的位置。
	var outgoing: Array[Dictionary]=[] # 只收集当前真实在手或在架的物件。
	for slot: int in goods: # 已售空格和未上架的商品完全没有旧件替身。
		var obj: RiftPhysicalObject=physical.get_object("shop_main" if slot==selected else _slot_key(slot)) # 验货中的实物也一起离桌。
		if obj==null: continue
		_stop_lean(obj)
		Exhibit.stop(obj)
		outgoing.append({"index":slot,"obj":obj,"ticket":goods[slot]})
	var clear: Tween=Exhibit.spill(physical,outgoing) # 清台从此刻的姿态开始，同步背景准备。
	var quote: Array[Control]=[nameplate,buy,quantity,flip,open] # 验货报价随着旧货淡出，避免价格抢前景。
	var dismiss:=stage.create_tween().set_parallel(true).set_ignore_time_scale(true) # 只影响原报价区及数量选择器。
	for button: Control in quote: dismiss.tween_property(button,"modulate:a",0.0,.15) # 保持原坐标及原生输入。
	var incoming: Array[Dictionary]=await _ready_stock() # 旧物下落时，已有批次后台加载下一代真实贴图。
	if incoming.size()!=_count or not is_instance_valid(stage) or not stage.is_inside_tree(): return
	var prints: Dictionary={} # 同款商品共用完成的纸面，旧代并不重新合版。
	var ready: Array[Texture2D]=[] # 每个位置只暂存自己的新纸面，直到真实部件接手。
	for offer: Dictionary in incoming: # 只在售的真实纸卡需要后台像素作业。
		ready.append(await _prepared_print(offer,prints,tree))
		if not is_instance_valid(stage) or not stage.is_inside_tree(): return
	if clear!=null and clear.is_running(): await clear.finished
	if not is_instance_valid(stage) or not stage.is_inside_tree(): return
	await RenderingServer.frame_post_draw
	if not is_instance_valid(stage) or not stage.is_inside_tree(): return
	# 保留真正清空的一帧。屏外装配时沿用这张台面，开始递货才重新唤醒相机。
	physical.defer_initial_layout(true)
	for old: int in goods.keys(): remove_slot(old) # 原件已离画，不再渲染旧代模型。
	var arrivals: Array[Dictionary]=[] # 实体先摆在左侧画幅外，再共用一个入场轨。
	for index: int in incoming.size(): # 逐帧构建在售货位，避免与下落或落座相抢。
		if incoming[index].is_empty(): continue
		await tree.process_frame
		if not is_instance_valid(stage) or not stage.is_inside_tree(): return
		var obj: RiftPhysicalObject=_place(index,_count,incoming[index],ready[index],true) # 本件上桌后也是购买用的实际模型。
		arrivals.append({"index":index,"obj":obj,"ticket":goods[index],"rest":_shelf.pose(index,obj.is_book)})
	_stock_batch=null
	physical.defer_initial_layout(false)
	var delivery: Tween=Exhibit.deal(physical,arrivals) # 成批滑入，价格跟着各自止条的接触时刻揭出。
	if delivery!=null: await delivery.finished
	if not is_instance_valid(stage) or not stage.is_inside_tree(): return
	select(preserve if goods.has(preserve) else first_slot())
	var show_quote:=stage.create_tween().set_parallel(true).set_ignore_time_scale(true) # 报价在新货移到灯下时回到原来的位置。
	for button: Control in quote: show_quote.tween_property(button,"modulate:a",1.0,.18).set_delay(.14) # 控件继续使用实际的新价格。
	var main: RiftPhysicalObject=physical.get_object("shop_main") # 确实到托座后再交还购买键。
	var transfer: Tween=main.get_meta(Exhibit.MOVE) if main and main.has_meta(Exhibit.MOVE) else null # 没有实际货物时仅淡入界面。
	if transfer!=null and transfer.is_running(): await transfer.finished
	if show_quote.is_running(): await show_quote.finished

## [param offer] 本代在售商品，[param prints] 本次暂存的重复印面，[param tree] 实际场景树。空格与书保持各自原有版式。
func _prepared_print(offer: Dictionary,prints: Dictionary,tree: SceneTree) -> Texture2D:
	if offer.is_empty() or offer.kind=="book": return null
	var key: String=RiftPhysicalInk.face_key(offer.display) # 同张原图和工艺仅合成及上传一次。
	if not prints.has(key):
		prints[key]=await physical.prepare_print_background(offer.display)
		await tree.process_frame
	return prints[key]

## 从权威代次准备真实商品，先让背版、遮罩和纸纹到位再组装印面。
func _ready_stock() -> Array[Dictionary]:
	var tree: SceneTree=stage.get_tree() # 离店过程中不会使用离树的舞台。
	var entries: Array[Dictionary]=[] # 保持货位对齐，已售槽保存空记录。
	var paths:=PackedStringArray() # 合并本代商品的真实材质资源。
	for index: int in _count: # 种类描述同正式摆货共用，避免重复掷选。
		await tree.process_frame
		if not is_instance_valid(stage) or not stage.is_inside_tree(): return []
		var offer: Dictionary=_describe(index) # 收齐数据后再替换旧货的画面。
		entries.append(offer)
		if not offer.is_empty():
			paths.append_array(RiftPhysicalInk.display_resources(offer.display))
	_stock_batch=ResourceBatch.new()
	if _stock_batch.start(paths,1800)==OK:
		while _stock_batch.poll()==ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await tree.process_frame
			if _stock_batch==null: return []
	return entries

## [param tree] 正式场景树。小画幅编译与模型装配各占一帧，随后交还布局分辨率。
func _render_stock_frame(tree: SceneTree) -> void:
	await tree.process_frame
	if not is_instance_valid(physical) or not physical.is_inside_tree(): return
	var target: SubViewport=physical.viewport # 仍是同一台布局相机，保持宽高比不变。
	var full: Vector2i=target.size # 完整画面只在柜台准备接管时提交。
	target.size=Vector2i(320,180)
	target.render_target_update_mode=SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	if is_instance_valid(target): target.size=full

## 关闭房间时解除资源批次的交付资格。
func _cancel_stock_load() -> void:
	if _stock_batch!=null:
		_stock_batch.abandon()
		_stock_batch=null

## [param index] 货位，[param count] 总位数。返回原生热区，订购直接复用此坐标。
static func bounds(index: int,count: int) -> Rect2:
	return Shelf.bounds(index,count)

## [param index] 权威货位。收集该格展示数据，不建模型或操作入口。
func _describe(index: int) -> Dictionary:
	var offer: Dictionary=RiftShopStock.item(state,index) # 不推进随机的真实货物。
	if offer.is_empty() or offer.sold: return {}
	var data: Dictionary=RiftPhysicalDescriptor.from_record(state,offer.record,offer.kind=="book","s%d-%d"%[index,int(state.data.commerce.refresh)]) # 独立于库存 UID。
	offer["display"]=data
	return offer

## [param index] 订购的固定货位，[param count] 本层货位数。只更新由真实订单替换的一件商品。
func place(index: int,count: int) -> void:
	var offer: Dictionary=_describe(index) # 读取已提交的实际订单。
	if not offer.is_empty(): _place(index,count,offer,null)

## [param index] 固定货位，[param count] 本层货位数，[param offer] 已解析的商品，[param print] 已合成的卡正面，[param delivery] 是否从柜台边侧入画。
## 返回此货位的实际实体。
func _place(index: int,count: int,offer: Dictionary,print: Texture2D,delivery: bool=false) -> RiftPhysicalObject:
	var data: Dictionary=offer.display # 图画与价格均由同一已保存商品确定。
	offers[index]=offer
	var rect: Rect2=bounds(index,count) # 热区、模型和台签保持对齐。
	var obj:=physical.set_object(_slot_key(index),data,rect.get_center(),rect.size.y-38,print) # 每个商品只建这一次。
	var pose: Transform3D=_shelf.pose(index,obj.is_book) # 回到同一物理止条，或在画幅外等递货。
	obj.transform=Exhibit.delivery_origin(physical,pose,index) if delivery else pose
	obj.set_meta(RiftPhysicalLight.SHOP_SURFACE,_shelf.surface(index))
	Seal.mark(state,index,obj)
	var item:=Ticket.new() # 聚焦或悬停只浏览，真正点按才锁定。
	stage.add_child(item)
	item.position=rect.position
	item.size=rect.size
	item.setup(data.hover,"☀ %d"%offer.price,data.tint,true)
	if delivery: item.modulate.a=0.0
	item.pressed.connect(select.bind(index,true))
	goods[index]=item
	item.attention_changed.connect(_point.bind(index))
	return obj

## 返回首个在架位置或售罄标记。
func first_slot() -> int:
	return -1 if goods.is_empty() else int(goods.keys()[0])

## [param index] 灯下真实货位，[param inspect_close] 明确选物才推近，[param animate] 货架与验货台是否有可见搬运。
func select(index: int,inspect_close: bool=false,animate: bool=true) -> void:
	if suspended or (not blocked.is_empty() and not blocked.has(index)): return
	if index>=0 and physical.director.after_match(select.bind(index,inspect_close,animate)): return
	var obj: RiftPhysicalObject=physical.get_object("shop_main") # 灯下是原先真正离开货架的商品。
	var changed: bool=index!=selected or obj==null # 重复报价保留正在检视的实体与朝向。
	if index>=0 and changed and physical.director.is_close:
		physical.director.exit(select.bind(index,inspect_close,animate))
		return
	if goods.has(selected): goods[selected].set_selected(false)
	if changed and obj!=null:
		_return_previous(animate)
	selected=index
	if changed:
		obj=physical.transfer_object(_slot_key(index),"shop_main") if goods.has(index) else null
	var valid: bool=obj!=null and goods.has(index) # 没有货物便收起价签和手势区。
	buy.visible=valid
	quantity.visible=valid
	flip.visible=valid
	nameplate.visible=valid
	open.visible=valid and offers[index].kind=="book"
	if not valid:
		physical.stop_inspect()
		return
	_stop_lean(obj)
	var offer: Dictionary=offers[index] # 价格和描述共享真实货架记录。
	goods[index].set_selected(true)
	nameplate.text=offer.display.title
	quantity.configure(RiftShopTransactions.max_quantity(state,offer),changed,blocked.has(index))
	_update_purchase()
	if Global.mobile.enabled:
		flip.position.x=827 if open.visible else 968
		open.position.x=988
	else:
		flip.position.x=929 if open.visible else 991
		open.position.x=1042
	if not changed:
		if inspect_close and not _in_travel(obj): _inspect_exhibit(obj,true)
		return
	var basis: Basis=Basis.from_euler(Vector3(-.125,-.27 if obj.is_book else .19,-.055)).scaled(Vector3.ONE*.925) # 近景仍保留一侧实体厚度。
	var board: Transform3D=physical.closeup.site.shop_surface() # 从画中的黄铜圈取得实际脚窝，而非另摆一只浮台。
	var target := Transform3D(basis,board.origin+basis.y*RiftPhysicalLight.PAPER_HALF_HEIGHT) # 卡脚和此承面精确对接。
	obj.set_meta(RiftPhysicalLight.SHOP_SURFACE,board)
	if animate:
		flip.disabled=true
		open.disabled=true
		Exhibit.travel(physical,obj,target,.34,Vector3(0,.31,.20),_inspect_exhibit.bind(obj,inspect_close))
	else:
		Exhibit.stop(obj)
		obj.transform=target
		_inspect_exhibit(obj,inspect_close)
	obj.set_meta(RiftPhysicalPose.TRAY,target.origin)
	obj.set_meta(RiftPhysicalPose.SCALE,target.basis.get_scale())

## 数量变化只刷新按钮上的总价，不重新投影货架或操作三维实物。
func _update_purchase() -> void:
	if not offers.has(selected): return
	var offer: Dictionary=offers[selected] # 当前选中商品的冻结单价。
	buy.text=Global.localization.revision_text("ui.rift.ui.production.rift_shop_counter.select", "购买　☀ %d")%(int(offer.price)*quantity.value)
	buy.disabled=blocked.has(selected) or quantity.limit<quantity.value

## [param obj] 已到托上的实体，[param close_view] 玩家本次是否明确要求推近。
func _inspect_exhibit(obj: RiftPhysicalObject,close_view: bool) -> void:
	if physical.get_object("shop_main")!=obj:
		return
	flip.disabled=false
	open.disabled=false
	physical.inspect("shop_main",REGION)
	if close_view:
		physical.director.focus(obj.position,"inspect")
	physical.request_layout_update()

## [param animate] 是否把上一件沿当下姿态退回原货格；交易模态可直接使用已归架的画面。
func _return_previous(animate: bool) -> void:
	var obj: RiftPhysicalObject=physical.transfer_object("shop_main",_slot_key(selected)) # 已成交的物件由原购买尾声独占。
	if obj==null:
		return
	var rest: Transform3D=_shelf.pose(selected,obj.is_book) # 返回过程中同时恢复陈列位置和倚靠角。
	obj.set_meta(RiftPhysicalLight.SHOP_SURFACE,_shelf.surface(selected))
	if animate:
		var settle: Tween=Exhibit.travel(physical,obj,rest,.29,Vector3(0,-.13,.15)) # 与进托那件在高度上错开。
		if obj.is_book and obj.opening>0.0:
			settle.parallel().tween_method(obj.set_opening_silent,obj.opening,0.0,.25)
	else:
		Exhibit.stop(obj)
		obj.transform=rest
		obj.set_opening_silent(0.0)

## [param active] 鼠标或原生焦点正在检视，[param index] 柜台原货位。
func _point(active: bool,index: int) -> void:
	if suspended or (Global.config_service!=null and Global.config_service.optional_rendering_disabled):
		return
	var obj: RiftPhysicalObject=physical.get_object(_slot_key(index)) # 已被送上验货托的空格只提亮价签。
	if obj==null or _in_travel(obj):
		return
	_stop_lean(obj)
	var rest: Transform3D=_shelf.pose(index,obj.is_book) # 离开时回到真实托座，命中区原位。
	if active:
		rest.origin+=Vector3(0,.051,.135)
		rest.basis=Basis(Vector3.UP,.083)*rest.basis
	var lean:=obj.create_tween().set_ignore_time_scale(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT) # 只唤醒当前挂架视口。
	obj.set_meta(LEAN,lean)
	lean.tween_property(obj,"transform",rest,.19)
	physical.request_layout_update(.23)

## [param obj] 当前实物；真正离架前中止悬停轨，保留实物当前坐标。
func _stop_lean(obj: RiftPhysicalObject) -> void:
	if obj.has_meta(LEAN):
		var lean: Tween=obj.get_meta(LEAN) # 已落稳的 Tween 也可安全回收。
		lean.kill()
		obj.remove_meta(LEAN)

## [param obj] 判断当前实体是否正在搬运，搬运优先于鼠标的轻抬。
func _in_travel(obj: RiftPhysicalObject) -> bool:
	return obj.has_meta(Exhibit.MOVE) and (obj.get_meta(Exhibit.MOVE) as Tween).is_running()

## [param index] 交易和订购共用的持久货位编号。
func _slot_key(index: int) -> String:
	return "shop_slot_%d"%index

## [param index] 被收走的单个货位，不移动其它商品。
func remove_slot(index: int) -> void:
	if not goods.has(index): return
	var item: Control=goods[index] # 立即断开命中，延迟释放节点。
	stage.remove_child(item)
	item.queue_free()
	goods.erase(index)
	offers.erase(index)
	if index==selected:
		physical.remove_object("shop_main")
		selected=-1
	physical.remove_object(_slot_key(index))

## [param mode] 为出售、订购或空；空值恢复灯下的原选品。
func set_mode(mode: String) -> void:
	suspended=not mode.is_empty()
	if suspended:
		_return_previous(false)
	_shelf.visible=mode!="sell"
	for index: Variant in goods: # 订购仍可看见真实在架实物。
		goods[index].visible=not suspended
		var obj: RiftPhysicalObject=physical.get_object(_slot_key(int(index))) # 抽屉接管前，旧物可能刚被付款尾声带走。
		if obj!=null:
			obj.visible=mode!="sell"
	if suspended:
		physical.director.exit()
		physical.stop_inspect()
		for node: Control in [buy,quantity,nameplate,flip,open]: node.hide() # 抽屉独占中心。
	else:
		select(selected if goods.has(selected) else first_slot(),false,false)
	physical.wake()
