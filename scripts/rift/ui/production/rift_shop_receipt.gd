## 真实回收回执后的物理动作，先卸下弹药再将主体送入收购口。
extends RefCounted

## [param trade] 正在展示的抽屉，[param before] 交易前状态，[param action] 指令，[param args] 权威身份，[param done] 动作结束收起抽屉。
static func collect(trade: Control,before: RiftRunState,action: String,args: Dictionary,done: Callable) -> void:
	var world: RiftPhysicalStage=trade.physical # 模型均在同一摄像机下。
	var obj: RiftPhysicalObject=world.get_object("trade_main") # 保留刚才握住的姿态。
	if obj==null:
		done.call()
		return
	trade.drawer.take(args)
	preload("res://scripts/rift/ui/production/rift_shop_exhibit.gd").stop(obj)
	world.stop_inspect()
	world.wake(1.2)
	var delay:=0.0 # 返还弹药先于收卡。
	if action=="sell_card":
		var uid: String=args.target # 确认被收购的实际卡实例。
		var card: Dictionary=before.build.inventory.card(uid) # 从交易前库存读取原装配。
		if card.kind=="base":
			delay=_unload(world,obj,before,uid)
	var motion:=trade.create_tween() # 脱离房间后无需完成余下动作。
	if delay>0: motion.tween_interval(delay)
	motion.tween_property(obj,"position",world.point(Vector2(1105,397)),.13).set_trans(Tween.TRANS_SINE)
	motion.parallel().tween_property(obj,"rotation:z",-.18,.13)
	motion.tween_property(obj,"position",world.point(Vector2(1308,267)),.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	motion.parallel().tween_property(obj,"scale",obj.scale*.16,.28)
	motion.parallel().tween_property(obj,"rotation:x",-1.24,.28)
	motion.tween_callback(world.remove_object.bind("trade_main"))
	motion.tween_callback(_coins.bind(trade))
	motion.tween_interval(.23)
	motion.tween_callback(done)

## [param world] 舞台，[param obj] 实体基座，[param state] 回收前仓库，[param uid] 基座身份。返回收卡前等待秒数。
static func _unload(world: RiftPhysicalStage,obj: RiftPhysicalObject,state: RiftRunState,uid: String) -> float:
	var mounts: Array=state.build.sockets(uid) # 保留实际空槽和插片方位。
	var count: int=0 # 收卡前最后一枚插片必须落回抽屉。
	for i: int in mounts.size(): # 单独卸下每个实际装备。
		var ammo: String=mounts[i] # 空字符串是未装备的槽。
		if ammo.is_empty(): continue
		var start: Vector2=world.screen(obj.to_global(obj.anchor("socket",i))) # 插片共用卡坯的真实嵌位，从当前转向发出。
		var key: String="trade_return_%d"%i # 只存在于本笔回收动画。
		var data: Dictionary=RiftPhysicalDescriptor.from_record(state,state.build.inventory.card(ammo),false,ammo) # 真正返还的弹药身份。
		var piece: RiftPhysicalObject=world.set_object(key,data,start,49) # 实体插片抬起，在回程放大为弹药卡。
		var flight:=piece.create_tween() # 每枚插片绑定自身寿命。
		flight.tween_interval(count*.045)
		flight.tween_property(piece,"position",world.point(start+Vector2(-62,-65)),.12).set_trans(Tween.TRANS_SINE)
		flight.tween_property(piece,"position",world.point(Vector2(544-count*34,548)),.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		flight.parallel().tween_property(piece,"rotation:z",-.3-count*.04,.22)
		flight.tween_callback(world.remove_object.bind(key))
		count+=1
	if count>0:
		var bare: Dictionary=obj.data.duplicate() # 收卡前移去原印画的弹药插片。
		var empty_slots: Array=[] # 保留空嵌位，只移除已退还插片。
		empty_slots.resize(mounts.size())
		bare["sockets"]=empty_slots
		bare["socket_facts"]=[]
		bare["signature"]=str(bare.signature)+"-empty"
		obj.configure(bare)
	return .34+.045*maxi(0,count-1) if count else 0.0

## [param trade] 中转的收款盘宿主。硬币从盘内飞入实际余额位置。
static func _coins(trade: Control) -> void:
	var coins:=preload("res://scripts/rift/ui/production/rift_shop_coins.gd").new() # 尾声独立于抽屉寿命。
	trade.get_parent().add_child(coins)
	coins.play()
