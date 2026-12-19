## 依据已保存的返还书号和解绑弹药 UID 提示入库；不改变货格、选项、焦点或操作锁。
extends Control
class_name RiftForgeReturnNotice

## 所属匣面，翻页或换夹后重新定位提示。
var drawer:RiftForgeDrawer
## 本次有真实收据的入库件。
var _received:Array[Dictionary]=[]
## 收据显示真实物件图形和件数。全名保留在提示与可访问说明内。
var _ticket:=HBoxContainer.new()
## 短促的显示与退场，不延长已完成工序。
var _hold:Tween

## [param action] 已付命令，[param facts] 该笔冻结的材料及输出，[param state] 最新库存。返回已实际入库的身份。
static func receipt(action:String,facts:Dictionary,state:RiftRunState)->Array[Dictionary]:
	var rows:Array[Dictionary]=[] # 仅包含已入库的书目与现已空闲的弹药。
	if action=="extract":
		var book:Dictionary=facts.get("output",{}) # 抽取回执中的真实新增书号。
		var index:int=int(book.get("identity",-1)) # 使用实际书目索引，不以标题匹配同名书。
		if not book.is_empty() and RiftCommerceInventory.book_index(state,index):
			rows.append({"book":true,"value":index,"title":book.title})
	elif action=="fusion":
		for entry:Dictionary in facts.get("returns",[]): # 已签收的副卡所带实装弹药，空槽不会有此行。
			var item:Dictionary=entry.data # 冻结其品名与独立 UID，之后再读实际解绑状态。
			var uid:String=str(item.get("identity","")) # 不按品名猜测装配来源。
			if not state.build.inventory.has_card(uid,"projectile"): continue
			if state.build.base_ids().any(func(base:String)->bool: return uid in state.build.sockets(base)): continue
			rows.append({"book":false,"value":uid,"title":item.title})
	return rows

## [param owner_drawer] 真实分页抽屉；提示位置与已存在货格相同，鼠标和手指可以穿过。
func build(owner_drawer:RiftForgeDrawer)->void:
	drawer=owner_drawer
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	drawer.add_child(self)
	size=Vector2(276,592)
	add_child(_ticket)
	_ticket.position=Vector2(3,548)
	_ticket.size=Vector2(270,37)
	_ticket.alignment=BoxContainer.ALIGNMENT_CENTER
	_ticket.mouse_filter=Control.MOUSE_FILTER_PASS
	_ticket.add_theme_constant_override("separation",7)
	hide()

## [param received] 来自此笔工序的真实返还身份。空清单不触发、不抢先切换材料匣。
func flash(received:Array[Dictionary])->void:
	if received.is_empty() or not drawer.visible: return
	if _hold: _hold.kill()
	_received=received
	var names:=PackedStringArray() # 当前页以精确身份加亮，完整名称在匣口按需读取。
	for item:Dictionary in received: names.append(str(item.title))
	RiftUiStyle.clear(_ticket)
	var first: Dictionary=received[0] # 同一工序返还的全是书或全是弹药。
	var inventory: RiftBuildState=drawer.model.state.build # 返还物已通过仓库真实提交。
	var art: String="book" if bool(first.book) else RiftUiArt.card_key(inventory,inventory.inventory.card(str(first.value))) # 与背包同一书封或弹药。
	RiftUiArt.picture(_ticket,art,Vector2(25,25))
	RiftAssemblyTheme.number(_ticket,"×%d"%received.size(),19,RiftAssemblyTheme.GOLD)
	RiftForgeSkin.label(_ticket,Global.localization.revision_text("ui.rift.ui.production.rift_forge_return_notice.flash", "入包"),16,RiftAssemblyTheme.GOLD)
	_ticket.tooltip_text="、".join(names)
	_ticket.accessibility_name=Global.localization.revision_text("ui.rift.ui.production.rift_forge_return_notice.flash", "入包 ")+_ticket.tooltip_text
	modulate.a=1.0
	show()
	queue_redraw()
	_hold=create_tween()
	_hold.tween_interval(.85)
	_hold.tween_property(self,"modulate:a",0.0,.25)
	_hold.tween_callback(hide)

## 在本页匹配到的真实条目上标记两只铜角；同名但 UID 不同的格不受影响。
func _draw()->void:
	if not drawer.model: return
	var field:String=drawer.model.field # 词条槽并非背包书，不按相同整数序号误标。
	if field=="affix": return
	for i:int in drawer.rows.size(): # 只读取本页在架的真实候选。
		var at:int=drawer.page*drawer.PER+i # 与当前页的可见行一一对应。
		if at>=drawer.entries.size(): break
		for item:Dictionary in _received: # 个别弹药或书的入库身份可以独立命中。
			if bool(item.book)!=(field in ["book","donor_book"]) or item.value!=drawer.entries[at].value: continue
			var rect:Rect2=drawer.rows[i].get_rect().grow(-2) # 上左、下右两个标记不遮住实体和名称。
			var ink:=Color("f1c66c") # 只在这笔回执的短时窗口出现。
			draw_polyline(PackedVector2Array([rect.position+Vector2(0,13),rect.position,rect.position+Vector2(17,0)]),ink,2.5,true)
			draw_polyline(PackedVector2Array([rect.end-Vector2(17,0),rect.end,rect.end-Vector2(0,13)]),ink,2.5,true)
			break
