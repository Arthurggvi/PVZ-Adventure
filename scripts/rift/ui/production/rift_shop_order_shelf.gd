## 订购台借用原货架的实物和位置；离开或重选时清除旧货的倾斜提示。
extends RefCounted

## 货架设计坐标与透明价签。
const Counter=preload("res://scripts/rift/ui/production/rift_shop_counter.gd")

## [param trade] 正在操作的订购抽屉；展开实际仍可替换的基座货位。
static func present(trade: Control) -> void:
	trade.drawer.hide()
	trade.drawer.clear_models()
	trade.furniture.drawer_visible=false
	trade.furniture.queue_redraw()
	trade.counter.set_mode("order")
	trade.heading.text=Global.localization.revision_text("ui.rift.ui.production.rift_shop_order_shelf.present", "订购 · 选择替换货位")
	trade.heading.position=Vector2(86,116)
	var count: int=trade.state.rules.commerce.slots(int(trade.state.data.floor)).size() # 各货位固定，已售货位不生成入口。
	for slot: Variant in trade.counter.goods: # 原货架上只给可下订单的基座挂选签。
		var offer: Dictionary=trade.counter.offers[slot] # 原物及货位类别。
		if not str(offer.slot_kind).begins_with("base"): continue
		var rect:=Counter.bounds(int(slot),count) # 与真实柜台完全相同的位置。
		var item:=Counter.Ticket.new() # 命中原货位，而非另一张货位清单。
		trade.add_child(item)
		item.position=rect.position
		item.size=rect.size
		item.setup(offer.display.hover,"替换 · %02d"%(int(slot)+1),offer.display.tint)
		item.pressed.connect(trade.pick.bind("slot",slot))
		trade.slot_buttons[slot]=item
	trade.alternate.show()
	trade.terms.text=Global.localization.revision_text("ui.rift.ui.production.rift_shop_order_shelf.present", "选择左侧货位，查看订购样品和售价。") if not trade.slot_buttons.is_empty() else Global.localization.revision_text("ui.rift.ui.production.rift_shop_order_shelf.present", "没有可以替换的基座货位。")
	trade.title.text=RiftCardText.display_name_for(trade.state.build,trade.state.build.inventory.card(str(trade.args.target)))
	if not trade.slot_buttons.is_empty(): trade.slot_buttons.values()[0].grab_focus()

## [param trade] 订购台，[param slot] 当前试样的目标槽位；负数恢复所有原物的休止角。
static func lean(trade: Control,slot: int) -> void:
	for key: Variant in trade.slot_buttons: # 恢复曾选中的位置，当前物件轻微向后倾。
		var obj: Node3D=trade.physical.get_object("shop_slot_%d"%key) # 真正对应的在架物。
		if not is_instance_valid(obj): continue
		if not obj.has_meta("order_rest"): obj.set_meta("order_rest",obj.rotation.x)
		var old: Tween=obj.get_meta("order_lean",null) if obj.has_meta("order_lean") else null # 快速切换时接续当前角度。
		if old!=null: old.kill()
		var pose:=obj.create_tween() # 保留自身原本陈列角度。
		obj.set_meta("order_lean",pose)
		pose.tween_property(obj,"rotation:x",float(obj.get_meta("order_rest"))-(.31 if int(key)==slot else 0.0),.19)
		trade.slot_buttons[key].set_selected(int(key)==slot)
	trade.physical.request_layout_update(.24)

## [param trade] 现有订购抽屉；移除货位热区，恢复品种选择。
static func restart(trade: Control) -> void:
	lean(trade,-1)
	for item: Control in trade.slot_buttons.values(): # 立即移除失效的货位热区。
		trade.remove_child(item)
		item.queue_free()
	trade.slot_buttons.clear()
	trade.physical.stop_inspect()
	trade.physical.remove_object("trade_main")
	trade.args.clear()
	trade.counter.set_mode("sell")
	trade.drawer.show()
	trade.drawer.render()
	trade.furniture.drawer_visible=true
	trade.furniture.queue_redraw()
	trade.heading.text=Global.localization.revision_text("ui.rift.ui.production.rift_shop_order_shelf.restart", "订购 · 选择已有品种")
	trade.heading.position=Vector2(90,146)
	trade.title.text=""
	trade.terms.text=""
	trade.confirm_button.hide()
	trade.flip.hide()
	trade.alternate.hide()
	trade.cancel.grab_focus()
