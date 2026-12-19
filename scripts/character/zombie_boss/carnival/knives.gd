## 拿手好戏。折扇上是七张牌，飞出去后才看清是舞台的红心飞刀。最后一把横过机位。
extends "res://scripts/character/zombie_boss/carnival/turn.gd"

## 每次落地的重拍。三连、三连、一次假停后的近景，单位四分音符。
const HITS := [6.0,6.5,7.0,8.0,8.5,9.0,10.5]
## 七星落点互不重叠。预警后一律不追踪。
var spots: Array[Vector2i] = []
## 随着亮牌一次确定的负面效果。
var suits: Array[int] = []
## 每把刀在腾空的那一格记下掌心。
var hands := PackedVector2Array()
## 红场缩短藏牌和飞行时间。
var cut := 0.0
## 从指尖到落格的拍数。
var flight := 0.81
## 使用本场道具，绘制时不再查找纹理或向脚本常量挂图。
var _scenery := Art.new()

## 第一段从军鼓的轮奏中取七处停顿。红场加强追着有植物的格子揭牌。
func _deal() -> void:
	handheld = true
	cut = 1.5 if red else 0.0
	length = 12.0-cut
	flight = 0.66 if red else 0.81
	var options := field.scatter(game.board.extent.x*game.board.extent.y) # 整盘不放回抽取。
	var occupied: Array[Vector2i] = [] # 先挑一部分有观众的座位，其余交给运气。
	for pos: Vector2i in options: # 多层栽种仍只占一个预警格。
		if not game.board.cell_at(pos).living_plants(true).is_empty():
			occupied.append(pos)
	var count := mini(options.size(),HITS.size()) # 在非标准小棋盘上也能收手。
	while spots.size()<count: # 空格与指定格共用去重表。
		var source := occupied if spots.size()<(6 if red else 4) and not occupied.is_empty() else options # 保留已洗好的顺序。
		var candidate: Vector2i = source.pop_front() # 连续投掷不因玩家铲走植物而改点。
		if spots.has(candidate):
			continue
		spots.append(candidate)
		hands.append(host.global_position-Vector2(42,130))
		suits.append(rng.randi_range(0,2))
	stage.feeds.wide = true
	stage.mic.say(&"B15" if red else &"B16",5,true,[0.89,1.37] if red else [0.97,2.33])
	stage.band.fx(&"paperwork",-10.5,1.34)

## 击中时格上守护、减伤和控制免疫均沿用正式规则。
func sample() -> void:
	if cue(0.0):
		_deal()
	var time := beat+cut # 与关键姿势共用的谱面。
	_perform(time)
	if cue(1.69-cut):
		stage.band.fx(&"eject",-10.2,1.04)
		stage.feeds.pop = 0.62
	if cue(3.73-cut):
		stage.band.fx(&"blink",-9.8,0.87)
	for i: int in spots.size(): # 同帧跨过多个拍点时，仍按出手顺序落下。
		var hit: float = HITS[i]-cut # 第 i 把的落地点。
		if cue(hit-flight):
			hands[i] = rig.star.to_global(rig.star.glove if i in [3,5] else rig.star.palm)
			stage.band.fx(&"blade",-11.7 if i<6 else -6.9,1.18+0.107*(i%3) if i<6 else 0.79)
			if i in [0,3,6]:
				stage.feeds.pop = 0.91
			if i==6:
				stage.mic.say(&"AC04" if red else &"AC01",6,false,[0.67 if red else 0.36])
		if cue(hit):
			strike([spots[i]],60000 if red else 45000,CombatHitScope.PlantImpact.DIRECT)
			caller.pins.nail(game.board.cell_at(spots[i]),suits[i],red)
			stage.band.fx(&"nail",-10.4 if i<6 else -6.8,0.94+0.069*i)
			punch(point(spots[i]),0.42 if i<6 else 0.88)

## [param t] 是藏牌前起算的绝对动作拍。前半段遮嘴和指眼的停格明显长于三连的切分。
func _perform(t: float) -> void:
	var key: StringName = &"seven1" # 背手亮相。
	var offset := 0.0 # 侧身让开飞行轨迹。
	if t>=11.57:
		key = &"seven1"
	elif t>=9.64:
		key = &"dealt4"
		offset = -21.0
	elif t>=8.87:
		key = &"dealt3"
		offset = -11.0
	elif t>=8.07:
		key = &"dealt2"
	elif t>=7.47:
		key = &"dealt1"
	elif t>=6.84:
		key = &"fanning4"
	elif t>=6.03:
		key = &"fanning3"
		offset = -22.0
	elif t>=5.12:
		key = &"fanning2"
		offset = -17.0
	elif t>=4.81:
		key = &"fanning1"
	elif t>=3.61:
		key = &"seven4"
	elif t>=2.41:
		key = &"seven3"
	elif t>=0.88:
		key = &"seven2"
	var p := 1.0+0.11*(1.0-smoothstep(0.0,0.49,t-9.64)) if t>=9.64 else 1.0 # 最后一格把双手送近镜头。
	rig.put(key,Vector2(offset,0),rig.HEIGHT*p)

## [param index] 的近大远小轨迹，出手的 [param u] 为 0，击中为 1。末把从镜头前绕下来。
func _arc(index: int, u: float) -> Vector2:
	var end := point(spots[index]) # 格中心和计时环中心相同。
	var arc := sin(PI*u) # 透视抛物线的抬高量。
	var p := hands[index].lerp(end,u) # 不追踪已经离开的受害者。
	if index==6:
		p.x = lerpf(p.x,800,0.74*arc)
	return p-Vector2(0,arc*(141.0 if index<6 else 77.0))

## [param canvas] 只在棋盘绘制实物。转播 [param relay] 只复现掠过摄影机的最后一把。
func paint(canvas: Node2D, relay: bool) -> void:
	for index: int in spots.size(): # 每把刀独立倒计时，命中后交给钉痕接手。
		var age: float = beat+cut-HITS[index] # 负数为落地前的拍数。
		var lead_in := 3.0 if red else 3.87 # 预警逐次点亮，末把不会提前剧透。
		if age>=0.0 or age< -lead_in or relay and index!=6:
			continue
		var p := point(spots[index]) # 叶片上方给落点留出一圈。
		var u := 1.0+age/flight # 归一化的飞行进度。
		if not relay:
			var danger := Color("ff364d") if u>=0 else Color("ffc265") # 从锁定变为出手。
			var fill := 1.0+age/lead_in # 到点时大圆收成一格内的小圆。
			var radius := 42-13*fill # 与台面最窄一格匹配。
			canvas.draw_circle(p,radius,Color("3b0d2066"))
			canvas.draw_arc(p,radius,-PI*0.5,1.5*PI,32,Art.INK,6.4,true)
			canvas.draw_arc(p,radius,-PI*0.5,TAU*fill-PI*0.5,32,danger,4.7,true)
			for side: int in [-1,1]: # 对向三角标出贯穿点。
				var tip := p+Vector2(8*side,0) # 不盖住植物眼睛。
				canvas.draw_colored_polygon(PackedVector2Array([tip,tip+Vector2(side*11,-7),tip+Vector2(side*11,7)]),danger)
		if u<0:
			continue
		var body := _arc(index,u) # 飞旋期间的当前中心。
		var shine := sin(PI*u) # 屏前掠过时占满配角机位。
		var size := 60.0+(182 if index==6 else 44)*shine # 七把只让一把进特写。
		if index==6 and red:
			size += 287.0*pow(shine,3.0) # 刀尖抢近镜划破片门，入格前收回原大小。
		if relay:
			body = rig.star.to_global(rig.star.eyes)+Vector2(128-310*u,53-31*shine)
			size = 72+94*shine
		else:
			var trail := _arc(index,maxf(0.0,u-0.21)) # 靠近真正的刀刃才保留短残光。
			canvas.draw_line(trail,body,Color("ff204688"),12.0,true)
			canvas.draw_line(trail,body,Art.IVORY,2.6,true)
		_scenery.prop(canvas,3,body,size,TAU*u+0.57)
