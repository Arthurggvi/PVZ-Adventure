## 驯兽表演。她亲自扮过兔子，偷走风头的却是帽子底下那位。被抓包会少一排演员，余下也失去加速。
extends "res://scripts/character/zombie_boss/carnival/turn.gd"

## 现场猜帽与固定摄像机读同一局魔术。
var cups := preload("res://scripts/character/zombie_boss/carnival/cups.gd").new()
## 实际参加驯兽的物种。每排都安排不同的能力，只有红场第三排会多一名大力士。
const ROSTER := [
	[53,52,55,58,53],
	[52,54,56,55,58],
	[53,56,55,52,54],
]
## 落鞭的准备、抖腕和落地都按这几个重拍取样。
const LASH := [12.0,14.0,16.0]
## 设定握柄末端的鞭梢路径。所有角度用弧度。
var snap := -5.0
## 剧院接纳的演员总数，空场不报观众彩声。
var arrived := 0
## 一次魔术只有一次领奖机会。
var cheated := false

## 首次点中的 [param where] 揭出答案。同一帧的第二个触点不能改签。
func tap(where: Vector2) -> bool:
	if not cups.pick(where,beat):
		return false
	cheated = cups.guess==0
	if cheated:
		caller.heckle()
		stage.mic.say(&"B13" if rng.randi_range(0,1)==0 else &"B29",8,true)
		stage.band.fx(&"ding",-8.9,1.26)
	else:
		stage.desk.cast.chorus(&"laugh",true)
		stage.band.fx(&"sag",-8.8,1.11)
	return true

## 召唤只发生在真实一次的落鞭上。切换阶段、被打断、过场和投影都无法重演旧指令。
func sample() -> void:
	if cue(0.0):
		handheld = true
		cups.deal(rng,red)
		stage.feeds.wide = true
		caller.seats.magic = true
		stage.mic.say(&"B12",2,true,[1.39,1.64])
		stage.band.fx(&"plush",-7.5,0.89)
		length = 18.0
	if cue(1.98):
		stage.band.fx(&"plush",-9.7,1.22)
	if cue(2.56):
		stage.band.fx(&"lid",-7.4,1.58)
	for i: int in cups.path.size()-1: # 帽子在高点飞过时的滑步与落地声。
		if cue(cups.MIX+cups.step*i+0.21):
			stage.band.fx(&"shellgame",-8.6,1.0+0.11*i)
	if cue(cups.ASK):
		stage.band.fx(&"latch",-8.5)
	if cue(cups.reveal+0.48):
		stage.band.fx(&"plush",-6.7,0.84)
		if not cheated:
			stage.mic.say(&"B31",9,false,[1.06,1.22])
	if beat>=cups.reveal+4.23:
		caller.seats.magic = false
	if beat<10.95:
		_impersonate()
	else:
		var count := 3 if red else 2 # 第三下只在摔跤之后加入。
		for rank: int in count: # 先扬鞭，鞭梢抽响的瞬间才出场。
			if cue(LASH[rank]-0.31):
				stage.band.fx(&"licorice",-6.9,0.98+0.08*rank)
			if cue(LASH[rank]) and (not cheated or rank<count-1):
				_parade(rank)
		_crack(count)

## [param rank] 指第几排演员。受邀者按各自真实出场时刻计时；诱骗成功时一整排都免去加速。
func _parade(rank: int) -> void:
	var cast: Array = ROSTER[rank].duplicate() # 固定配额，逐排随机站位。
	field.shuffle(cast)
	var high := host.encounter_summon_tier(&"tier4") # 后排和红场按首领的增援等阶进场。
	var rate := 1.0 if cheated else (1.67 if red else 1.45) # 同步加快移动、撕咬及蓄力。
	var width := game.board.extent.y # 从最右列外一步亮相。
	for row: int in game.board.extent.x: # 每排每行最多一名，演员离场后不补。
		var spot := rake.point(width+1.02+0.53*rank+0.171*(row%2),row+0.84) # 透视地面上的两级错位。
		var species: int = cast[row%cast.size()] # 不同排避免连续相同的节目。
		var tier := high if red or rank>0 else &"elite" # 普通第一排三阶，后排四阶。
		var actor: Zombie000Base = caller.troupe.invite(host,species,row,spot.x,tier,rate,8.0 if red else 6.5) # 真正入场的角色。
		if actor!=null:
			arrived += 1
	if arrived>0 and rank==0:
		stage.desk.cast.chorus(&"ovation",false)
	stage.band.fx(&"trapfloor",-9.4,1.18-0.14*rank)
	punch(host.global_position,0.54+rank*0.13)

## 拎起耳朵、蹬地、举爪，接着背手亮鞭。被猜中后先看一眼旁边的摄影机。
func _impersonate() -> void:
	var key: StringName = &"lapin1" # 一开始只给帽尖的小动作。
	var shift := 0.0 # 脚在地面的侧移。
	var hop := 0.0 # 空中的脚点。
	var flex := 0.0 # 落地与压缩。
	if cheated:
		key = &"bangbang4" if beat-cups.reveal<0.62 else &"ringmaster1"
	elif beat>=9.47:
		key = &"ringmaster2"
	elif beat>=7.43:
		key = &"ringmaster1"
	elif beat>=3.24:
		key = &"lapin4" if beat<4.91 or beat>6.01 else &"lapin1"
		shift = -12.0 if beat<4.91 else 7.0
		flex = 0.045*pow(maxf(0.0,cos(beat*TAU)),3.0)
	elif beat>=2.0:
		key = &"lapin3"
		hop = 51.0+54.0*sin(progress(2.0,3.24)*PI)
	elif beat>=0.98:
		key = &"lapin2"
		flex = 0.072*smoothstep(1.54,1.92,beat)
	rig.put(key,Vector2(shift,-hop),rig.HEIGHT,0.0,Vector2(1.0+flex,1.0-flex),0.3 if hop>0 else 1.0)

## [param count] 是本段挥鞭次数。挥完仍会砸一下空台，才发现最后一队没来。
func _crack(count: int) -> void:
	var rank := clampi(floori((beat-10.95)*0.5),0,count-1) # 每次重击之前先留一拍给扬手。
	snap = beat-LASH[rank]
	var key: StringName = &"ringmaster3" # 提腕。
	var shift := Vector2(10,0) # 先仰后冲。
	if snap>=2.09:
		key = &"topdog4" if cheated else &"ringmaster1"
	elif snap>=0.83:
		key = &"topdog2"
		shift.x = -12.0
	elif snap>=0.26:
		key = &"topdog1"
		shift.x = -21.0
	elif snap>=-0.14:
		key = &"ringmaster4"
		shift.x = -13.0
	elif snap>=-0.41:
		key = &"ringmaster2"
	rig.put(key,shift)

## 走位由实体小台给出，转播机 [param relay] 收鞭影和被兔子抢走的话筒。[param canvas] 共用同一套手部锚点。
func paint(canvas: Node2D, relay: bool) -> void:
	if not relay:
		cups.display(canvas,beat)
	if beat>=7.43 and rig.star.pose!=&"bangbang4":
		_leather(canvas)
	if relay and caller.stock.find(canvas)==1:
		cups.steal_shot(canvas,beat)

## 鞭梢在腕部骤停后继续传播到末端，落点的玫红色小结最后绷直。只在 [param canvas] 上画这一条轮廓。
func _leather(canvas: Node2D) -> void:
	var hand := rig.star.to_global(rig.star.palm) # 原画提供柄端，而非假设一个固定手腕长。
	var end := hand+Vector2(-72,112) # 静止时皮鞭自然下垂。
	var bend := Vector2(-62,20) # 拐弯的切向幅度。
	var lash := snap>=-1.0 and snap<1.11 # 扬鞭到余振。
	var crack := smoothstep(-0.49,0.05,snap)-smoothstep(0.44,1.01,snap) # 绷紧和回收。
	if lash:
		end = hand+Vector2(-112.0-232.0*crack,24.0-88.0*crack)
		bend = Vector2(-66,-99.0+157.0*crack)
	elif rig.star.pose==&"topdog2":
		end = hand+Vector2(45.0,65.0)
		bend = Vector2(50,11)
	var curve := PackedVector2Array() # 只按鞭长采样，无额外物理节点。
	for j: int in 33: # 靠末端的波峰比手腕慢一拍。
		var u := j/32.0 # 沿皮鞭弧线的相位。
		var wave := sin(9.4*u-snap*6.1)*51.0 if lash else 3.0*cos(beat*PI-3*u) # 落鞭时才掀起波浪。
		curve.append(hand.lerp(end,u)+(bend+Vector2(2,wave))*sin(PI*u))
	canvas.draw_polyline(curve,Art.INK,5.3,true)
	canvas.draw_polyline(curve,Color("cf4167"),2.1,true)
	Art.gleam(canvas,end,6+4*crack,Color("ffb46a"))
	if lash and absf(snap-0.09)<0.26:
		var flash := 1.0-absf(snap-0.09)/0.26 # 单次鞭响约四帧强光。
		Art.gleam(canvas,end,54*flash)
		Art.halo(canvas,end,86*flash,Color("ff9a39d1"))
