## 主爆当帧记录实际参战者。死亡敌人从原位置抛飞，仍参战的植物和友军只借用绘制变换。
extends Node2D

## 复用项目已有的无脚本姿态快照，按当帧装备和原图层捕捉普通僵尸。
const Pose = preload("res://scripts/adventure/garden_airship/garden_airship_death_pose.gd")
## 特大型尸潮仍保留绝大部分原生死亡动画，近景代理有固定上限。
const MAX_CAST := 14
## 只引用本次真实命中的演员，记录冲击传播的距离及初始速度。
var actors: Array[Dictionary] = []
## 生命周期止于最后一次回弹，仍存活演员随后由原渲染节点接管。
var spent := false

## [param game] 为原战场，[param origin] 为约翰脚下爆点。
## [param terminal] 成立才能用无脚本姿态接住正在被正常清场的敌人。
func burst(game: MainGameManager, origin: Vector2, terminal: bool) -> void:
	_clear_actors()
	var count := 0 # 已接住的纯视觉死亡快照。
	var planted := {} # 跨格或多层种植不重复施加同一冲击。
	for cell: PlantCell in game.board.cells(): # 列表仅在内爆触发时扫描。
		for plant: Plant000Base in cell.living_plants():
			if not planted.has(plant.get_instance_id()):
				planted[plant.get_instance_id()] = true
				_add(plant, origin, false)
	for zombie: Zombie000Base in game.zombie_manager.all_zombies_1d: # 登记名单尚未被正常清场回调修改。
		if not is_instance_valid(zombie) or zombie.is_death:
			continue
		var toss := terminal and game.zombie_manager.is_game_running() and not zombie.is_hypno and count<MAX_CAST
		if _add(zombie, origin, toss):
			count += 1

## [param actor] 保留真实脚点与装备，[param point] 是爆心，[param eject] 只用于确认即将死亡的敌人。
## 返回是否成功捕获可抛飞的纯视觉身体，失败时由原角色正常绘制。
func _add(actor: Character000Base, point: Vector2, eject: bool) -> bool:
	if not is_instance_valid(actor.body) or not actor.body.is_visible_in_tree():return false
	var foot := actor.global_position # 传播时间来自实际桥面距离。
	var radius := (foot-point)*Vector2(1.,1.4) # 行间纵深大于二维图上的像素间距。
	var side := signf(radius.x) if absf(radius.x)>15. else (1. if radius.y>0. else -1.)
	var fraction := clampf(radius.length()/1100.,0.,1.) # 远侧角色稍晚起飞。
	var near := clampf(foot.y/720.,0.,1.) # 越靠前，越容易掠过观看者。
	var record := {"id":actor.get_instance_id(),"delay":fraction*.49,"side":side,"near":near,"range":fraction} # 弹道只存轻量标记。
	if eject:
		var drawing := Pose.capture(actor.body, get_parent() as CanvasItem) # 沿用原帧图集和材质。
		if is_instance_valid(drawing):
			add_child(drawing)
			drawing.global_transform=actor.body.global_transform
			record["drawing"]=drawing
			record["start"]=drawing.transform
			actor.body.hide()
			if is_instance_valid(actor.shadow):actor.shadow.hide()
	actors.append(record)
	return record.has("drawing")

## [param chest] 是随真实胸架移动的引力点，[param power] 是声轨的潮汐强度，[param solo] 决定影响多远。
## 远处先倾斜，近处再抬根。只写渲染服务器，种植格、敌人脚点和爆后击飞的起点一直有效。
func draw_toward(chest: Vector2, power: float, solo: bool) -> void:
	for record: Dictionary in actors: # 收束时使用这次落膝后已经在场的演员。
		var actor := instance_from_id(record.id) as Node2D # 原生死亡或移除可能早于导演下一帧。
		if not is_instance_valid(actor):continue
		var parent := actor.get_parent() as CanvasItem # 正常使用实体在父容器下的画布坐标。
		if parent==null:continue
		var offset := chest-actor.global_position # 斜向胸口，而非只按左右平移整排精灵。
		var reach := 1.-smoothstep(110.,960. if solo else 360.,offset.length())
		var load := power*reach*(1. if solo else .55) # 双首领同场时只拖动近旁的绘制姿态。
		var base := actor.global_transform # 原动画仍可更新，不保存过期姿势。
		var sway := base.rotated_local(signf(offset.x)*.155*load)
		sway.origin=base.origin+offset.normalized()*23.*load+Vector2.UP*8.*load
		RenderingServer.canvas_item_set_transform(actor.get_canvas_item(),parent.get_global_transform().affine_inverse()*sway)

## [param age] 是爆炸后的秒数。位置、转角和近大远小随个体实际所站的桥分层，友方随后回弹。
func advance(age: float) -> void:
	if spent:return
	for record: Dictionary in actors: # 只迭代本次被触及的演员。
		var a := maxf(0.,age-float(record.delay)) # 波头抵达时间。
		var side: float=record.side # 水平外抛方向。
		var near: float=record.near # 深度。
		if record.has("drawing"):
			var drawing: Node2D=record.drawing # 纯视觉快照由此节点持有。
			var initial: Transform2D=record.start # 原身体世界姿态位于同一个世界画布。
			var distance := (435.+305.*near)*(1.-exp(-a*2.05)) # 爆发后先猛烈加速再克服风阻。
			var offset := Vector2(side*distance,-(325.+225.*near)*a+255.*a*a)
			var twist := initial.rotated_local(side*(1.35+near)*a) # 各张图按其原生翻转和大小转动。
			twist=twist.scaled_local(Vector2.ONE*(1.+near*.68*smoothstep(0.,.65,a)))
			twist.origin=initial.origin+offset
			drawing.transform=twist
			drawing.modulate.a=1.-smoothstep(1.04,1.67,a)
		else:
			var actor := instance_from_id(record.id) as Node2D # 续战中会有自然死亡或外部移除。
			if not is_instance_valid(actor) or not is_instance_valid(actor.get_parent()):continue
			var pulse := sin(clampf(a/.69,0.,1.)*PI)*(1.-smoothstep(.52,.69,a))
			var rebound := sin(clampf((a-.51)/.64,0.,1.)*PI)*(1.-smoothstep(.88,1.15,a))
			var base := actor.global_transform # 始终读取玩法当前坐标，绘制偏移从未写进格位或碰撞体。
			var power := 1.-float(record.range)*.39
			var world := base.rotated_local(side*(.39*pulse-.092*rebound)*power)
			world.origin=base.origin+Vector2(side*(87.*pulse-16.*rebound),-49.*pulse)*power
			var parent := actor.get_parent() as CanvasItem # 转回渲染树父坐标，以兼容镜头、行容器和缩放。
			if parent!=null:RenderingServer.canvas_item_set_transform(actor.get_canvas_item(),parent.get_global_transform().affine_inverse()*world)
	if age>=2.22:release()

## 中断、切场和自然结束均归还实际渲染变换，只回收本导演拍下的绘制快照。
func release() -> void:
	if spent:return
	spent=true
	_clear_actors()

## 归还蓄力中的姿态，或在结束时回收飞片；重拍需要重新采样仍在场的演员和原生装备。
func _clear_actors() -> void:
	for record: Dictionary in actors: # 已死亡的真实实例不保留引用。
		if record.has("drawing"):
			var drawing: Node2D=record.drawing
			if is_instance_valid(drawing):drawing.hide();drawing.queue_free()
		else:
			var actor := instance_from_id(record.id) as Node2D
			if is_instance_valid(actor):RenderingServer.canvas_item_set_transform(actor.get_canvas_item(),actor.transform)
	actors.clear()
