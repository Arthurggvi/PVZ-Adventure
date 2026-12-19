## 两轴时区。不改变 Engine.time_scale，不逐种配置角色。所有倍率均通过角色已有的独立动作时钟传播。
extends RefCounted

## 离散位置的时速指数。
const Deck := preload("res://scripts/adventure/clock_tower/deck.gd")
## 机构当前的格点置换。
const Motion := preload("res://scripts/adventure/clock_tower/kinematics.gd")
## 这里只登记确实受本机芯调整的实例，死亡后不继续持有节点。
var applied: Dictionary[int,int] = {}
## 七条接驳线各自的中心和实际屏幕像素间距。
var lanes: Array[Vector2] = []
## 在跨区移动时以不超过二十分之一秒的间隔重新判断。
var next_tick := .0
## 已生效的置换和换相杆位置，落座或拨杆立即刷新。
var state := -1

## 建立真实投影下的七把标尺，敌人在踏板外按正常速度接近。
func _init() -> void:
	for row: int in range(7): # 每条水平通道的横向像素尺度不同。
		var center := Deck.rest(Vector2i(0,row-3))+Motion.BERTH # 中央托盘的脚点。
		var x := Deck.project(center).x # 像素横坐标。
		lanes.append(Vector2(x,Deck.project(center+Vector3.RIGHT*Deck.STEP.x).x-x))

## [param time] 为战斗时钟，[param motion] 给出齿比和落点。[param entities] 借用入场时登记的角色编号。
func advance(time: float, motion: Motion, entities: Dictionary[int,bool]) -> void:
	var selection := motion.docked*14+2*(3+motion.notch())+int(motion.inverse) # 开关与位置的组合。
	if selection==state and time<next_tick:
		return
	state = selection
	next_tick = time+.046
	for id: int in applied.keys(): # 清除不再登记的实例。
		if not entities.has(id):
			_revoke(id)
	for id: int in entities: # 玩家搬运、敌人移动和托盘重组都会重新定位。
		var actor := instance_from_id(id) as Character000Base # 弱标识在死亡时自动失效。
		if not is_instance_valid(actor) or actor.is_death or not actor.is_node_ready() or not actor.is_inside_tree() or actor.is_queued_for_deletion():
			applied.erase(id)
			continue
		var exponent := 0 # 未入自走机台的角色维持原生倍率。
		if actor is Plant000Base and is_instance_valid(actor.plant_cell):
			var cell: PlantCell = actor.plant_cell # 占多格时主脚点决定动作时速。
			exponent = Deck.power(Deck.shift(Deck.at(cell.row_col.x*7+cell.row_col.y,motion.docked),motion.notch()),motion.inverse)
		elif actor is Zombie000Base and actor.lane>=0 and actor.lane<7:
			var line := lanes[actor.lane] # 接驳线的中心和实际格距。
			var col := roundi((actor.global_position.x-line.x)/line.y) # 越过半格即切换时区。
			if absi(col)<=3:
				exponent = Deck.power(Vector2i(col,actor.lane-3),motion.inverse)
		if exponent<0 and not actor.can_receive_control_effects():
			exponent = 0
		var prior: int = applied.get(id,0) # 不向未变动的对象重复发送速度信号。
		if exponent==prior:
			continue
		if prior*exponent<=0 and prior!=0:
			_revoke(id)
		if exponent>0:
			actor.set_action_speedup(get_instance_id(),pow(2.,exponent))
		if exponent<0:
			actor.set_action_slowdown(get_instance_id(),pow(2.,exponent))
		if exponent!=0:
			applied[id] = exponent

## 仅撤回 [param id] 上属于这台机器的倍率。其它装备、强化、冰冻与控制效果不受影响。
func _revoke(id: int) -> void:
	var actor := instance_from_id(id) as Character000Base # 角色可能已离开战斗。
	if is_instance_valid(actor) and not actor.is_death and not actor.is_queued_for_deletion():
		if applied[id]>0:
			actor.set_action_speedup(get_instance_id(),1.)
		else:
			actor.set_action_slowdown(get_instance_id(),1.)
	applied.erase(id)

## 全局场景切出前解除仍然登记的行动来源。
func release() -> void:
	for id: int in applied.keys(): # 使用编号副本，允许逐一解除。
		_revoke(id)
