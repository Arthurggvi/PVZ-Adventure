## 主持人的一段完整动作。谱子按四分音符写，危险格及原生伤害统一从同一个棋盘读取。
extends RefCounted

## 剧院公共画具、投影与字幕。
const Art := preload("res://scripts/adventure/carnival/scenery.gd")
## 场上存活检查及节目命中结算。
const Floor := preload("res://scripts/adventure/carnival/contestants.gd")
## 格线与地板的同一份透视。
const Rake := preload("res://scripts/adventure/carnival/rake.gd")
## 预警、抛物和落地需要共享的跟台手。
const Player := preload("res://scripts/character/zombie_boss/carnival/ringside.gd")
## 负责动作用时、切招与观众反应。
var caller: Node2D
## 负责过场、乐队与双机位。
var stage: Node
## 场上真实的首领。
var host: ZB000Base
## 正在交战的这一关。
var game: MainGameManager
## 原生刷怪与召唤。
var manager: ZombieManager
## 这一场的植物与来宾归属。
var field: Floor
## 台前格线。不把九列写死在攻击判定里。
var rake: Rake
## 舞台使用的同一条随机序列。
var rng: RandomNumberGenerator
## 当前格内的肢体投影。
var rig: Player
## 进入本段时锁定的阶段，半血插播会整体停掉旧动作。
var red := false
## 从出场起算的拍数。
var beat := 0.0
## 前一帧的拍数。第一帧可以触发零拍。
var last := -1.0
## 总时长，包括前摇与硬直。由各段的第一格填写。
var length := 16.0
## 是否需要两台摄影机一起拍摄手里的实物。
var handheld := false
## 此段允许短暂的双倍受击，不与喝倒彩乘算。
var exposed := false

## [param desk] 是这一场的调度。动作不创建定时器或后台协程，退场时即停止判定。
func bind(desk: Node2D) -> void:
	caller = desk
	stage = desk.stage
	host = stage.lead
	game = host.arena
	manager = game.zombie_manager
	field = stage.desk.field
	rake = stage.house.deck.rake
	rng = field.rng
	rig = stage.rig
	red = host.furious

## 用 [param distance] 个四分拍更新。允许单帧越过多个动作点。
func advance(distance: float) -> void:
	beat += distance
	sample()
	last = beat

## 先处理本拍跨过的判定，然后定格到这一帧的动作。
func sample() -> void:
	pass

## 本体在两次曝光之间受到 [param _loss] 点实际伤害。中断动作留到下一拍采样前处理。
func hurt(_loss: int) -> void:
	pass

## [param _point] 是玩家主动操作的位置，仅在特定节目和空手时消耗。
func tap(_point: Vector2) -> bool:
	return false

## [param _canvas] 是前景或一台摄像机。[param _relay] 为真时只画和演员一同上镜的实物。
func paint(_canvas: Node2D, _relay: bool) -> void:
	pass

## 切招、插播和死亡使用同一个收回入口。
func wrap() -> void:
	pass

## 从上一帧到这一帧是否跨越第 [param at] 拍。
func cue(at: float) -> bool:
	return last<at and beat>=at

## 返回 [param start] 到 [param end] 拍之间的位置，区间外钳制在首尾格。
func progress(start: float, end: float) -> float:
	return clampf((beat-start)/(end-start),0.0,1.0)

## 把 [param address] 换成台面格心。数组坐标第一维为行。
func point(address: Vector2i) -> Vector2:
	return rake.point(address.y+0.5,address.x+0.5)

## 取 [param origin] 起的 [param extent] 行列矩形，不处理越界点。
func tiles(origin: Vector2i, extent: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = [] # 预告和命中共享，不在出手以后重抽目标。
	for row: int in extent.x: # 从上至下。
		for column: int in extent.y: # 从左至右。
			var address := origin+Vector2i(row,column) # 保留合法空地，允许玩家移栽。
			if game.board.cell_at(address)!=null:
				result.append(address)
	return result

## 对 [param area] 中仍在原位的每一层按 [param damage] 和 [param impact] 结算。
## [param instant] 命中即判致命，保留原生免死和反伤，返回实际损失株数。
func strike(area: Array[Vector2i], damage: int, impact: CombatHitScope.PlantImpact, instant := false) -> int:
	var targets: Array[Plant000Base] = [] # 先快照再受击；地刺、花盆、外壳的死亡可能改写原列表。
	for address: Vector2i in area: # 一株占多格的大型植物每次只中一下。
		var cell := game.board.cell_at(address) # 不攻击格外的手持植物。
		if cell==null:
			continue
		for plant: Plant000Base in cell.living_plants(true): # 含叠层。
			if Floor.valid(plant) and not targets.has(plant):
				targets.append(plant)
	var scope := CombatHitScope.for_plant_attack(host,impact) # 反弹必须归到这一位演员。
	scope.hit_tags = CombatHitScope.HitTag.AREA
	if impact==CombatHitScope.PlantImpact.EXPLOSION:
		scope.hit_tags |= CombatHitScope.HitTag.EXPLOSION
	var casualties := 0 # 只统计本击实际击倒的演员。
	field.stage_hit = true
	for plant: Plant000Base in targets: # 后续目标有可能已被前面的连锁牵连。
		if game._round_end_claimed:
			break
		if not Floor.valid(plant):
			continue
		if instant:
			plant.be_hit_instantly(scope)
		else:
			plant.be_attacked_bullet(damage,BulletRegistry.AttackMode.Norm,true,false,0,-1,null,scope)
		if not Floor.valid(plant):
			casualties += 1
	field.stage_hit = false
	return casualties

## 让台唇、音响和追拍在 [param center] 的同一个落点吃到 [param force] 的冲击。
func punch(center: Vector2, force := 1.0) -> void:
	var house: Node2D = stage.house # 影响布景和银幕，玩家操作的坐标不会抖动。
	house.impact = maxf(house.impact,force)
	if stage.red_show!=null:
		stage.red_show.kick(stage,center,force)
	house.relay.jolt(force)
	house.stalls.buck(center,force)
	stage.feeds.pop = maxf(stage.feeds.pop,force*0.66)

## 在 [param canvas] 上标明从 [param origin] 起、大小为 [param extent] 的唯一外轮廓。
## [param ink] 与实物对应，[param filled] 是出手倒计时走过的比例；返回透视中心。
func border(canvas: Node2D, origin: Vector2i, extent: Vector2i, ink: Color, filled: float) -> Vector2:
	var p := rake.point(origin.y+extent.y*0.5,origin.x+extent.x*0.5) # 物件落点。
	var a := rake.point(origin.y,origin.x) # 左上角。
	var b := rake.point(origin.y+extent.y,origin.x) # 右上角。
	var c := rake.point(origin.y+extent.y,origin.x+extent.x) # 右下角。
	var d := rake.point(origin.y,origin.x+extent.x) # 左下角。
	var path := PackedVector2Array([a,b,c,d,a]) # 不在内部每格刷框，避免遮住阵型。
	canvas.draw_colored_polygon(path.slice(0,4),Color(ink,0.087+0.087*filled))
	canvas.draw_polyline(path,Color("260d22e6"),7.1,true)
	canvas.draw_polyline(path,ink,3.9,true)
	for edge: int in 4: # 每条边首尾的亮段在落地前接合。
		var head := path[edge] # 一条边的起点。
		var tail := path[edge+1] # 一条边的终点。
		var reach := 0.061+0.439*filled # 留一小截常亮，帮助辨认被遮挡的角。
		canvas.draw_line(head,head.lerp(tail,reach),Art.IVORY,2.6,true)
		canvas.draw_line(tail,tail.lerp(head,reach),Art.IVORY,2.6,true)
	return p
