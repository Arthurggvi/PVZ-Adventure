## 包厢即兴。观众把一颗番茄扔进正在直播的节目，第二次被话筒原路抽回来。
## 从投出到糊镜头，都在上层的舞台布景里。手里拿着卡片、铲子、技能时不会接手输入。
extends "res://scripts/adventure/carnival/cut_sheet.gd"

## 借用表演队列，入幕、结算、抢拍时和其他节目一起收回。
const Cues := preload("res://scripts/adventure/carnival/cues.gd")
## 台口和包厢共用同一颗果实。
var _prop := load("res://assets/adventure/carnival/rush/splat.webp") as Texture2D
## 挨砸的四张超近反应，在横幅里单独画出飞沫、脸上的蒂和舔手指。
var _flavour := load("res://assets/adventure/carnival/rush/flavor.webp") as Texture2D
## 纸花与火星。
const Art := preload("res://scripts/adventure/carnival/scenery.gd")
## 每局只有两次，已经见过的回合不会被切幕刷新。
var rounds := 0
## 用于抢答「还有吗」的现场标记。
var listening := false
## 从哪一桌抛出，左侧为负。
var _side := -1
## 她说完话后接哪一边的第二球，零为没有人应答。
var _answer := 0
## 真实表演表，本类不持有树外异步任务。
var _queue: Cues
## 裁切层下的画笔，不接收任何输入。
var _paint := Node2D.new()
## 画面里的当前轨道，只在有道具时重画。
var _track: StringName
## 飞行在本段无声表演中的归一化进度。
var _phase := 0.0

## 把轮班用的 [param footage] 和演员所在的台口连接起来。位置在电影切口的前面、第一路之前。
func mount(footage: Cues) -> void:
	_queue = footage
	var glass := Control.new() # 番茄再大也不能糊到战斗上。
	glass.name = &"LensHood"
	glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glass.size = Vector2(1600,371)
	glass.clip_contents = true
	stage.add_child(glass)
	glass.add_child(_paint)
	_paint.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_paint.draw.connect(_draw)
	_paint.hide()

## 不清空已经尝过的番茄，避免她突然忘记了这个梗。
func stop() -> void:
	listening = false
	_answer = 0
	_track = &""
	_paint.hide()

## [param side] 由玩家点按的包厢决定，返回这一击是否被观众接手。
func request(side: int) -> bool:
	if side==0 or rounds>=2 or _answer!=0:
		return false
	if listening:
		_answer = side
		listening = false
		pit.fx(&"hand",-4.3)
		stage.stalls.snapshot(side)
	elif rounds==0:
		_side = side
		rounds = 1
		_queue.hold(0.61,&"pelt1",6,&"lob")
		_queue.hold(1.06,&"pelt3",8,&"squash")
		_queue.say(&"J01",[["savor1",8]])
		_queue.hold(0.54,&"savor2",4,&"sniff_it")
		_queue.hold(0.59,&"savor3",1,&"taste")
		_queue.say(&"J02",[["savor2",4],["savor2",0]])
		_queue.hold(0.94,&"slug1",2,&"again")
		_queue.then(_check)
	else:
		_counter(side)
	return true

## 在「还有吗」已经接到下一颗，则在同一个节目内继续。
func _check() -> void:
	listening = false
	if _answer!=0:
		_counter(_answer)

## [param side] 是第二次抛球的起点，仍然看刚才那一局的机位。
func _counter(side: int) -> void:
	_side = side
	_answer = 0
	rounds = 2
	_queue.hold(0.47,&"slug2",2,&"second")
	_queue.say(&"J03",[["accuse",2],["accuse",2]])
	_queue.hold(0.24,&"slug3",3,&"swing")
	_queue.hold(0.51,&"slug4",3,&"bat")
	_queue.hold(1.26,&"stroke3",8,&"ketchup")
	_queue.say(&"J04",[["accuse",2]])
	_queue.hold(0.32,&"stroke4",5)

## [param words] 和 [param move] 一起决定是有词停顿还是无词撞击，播放只读原来的语音光标。
func sample(words: Prompter, move: StringName) -> void:
	stage.relay.take = &"stunt"
	stage.height = 0.0
	if words.key==&"J01" or move in [&"sniff_it",&"taste"]:
		stage.lamps.cue = &"dead"
	elif words.key in [&"J03_01",&"J03_02"] or move in [&"swing",&"bat",&"ketchup"]:
		stage.lamps.cue = &"crime"
	elif words.key in [&"J02_01",&"J02_02"]:
		stage.lamps.cue = &"sugar"
	_track = move
	_phase = u
	match move:
		&"lob":
			if hit(0.0):
				pit.fx(&"sling",-4)
				stage.stalls.snapshot(_side)
			if hit(0.51):
				stage.relay.tape.betray()
			if u>0.51:
				stage.cut(&"pelt2",7)
		&"squash":
			_stuck()
		&"sniff_it":
			if hit(0):
				pit.fx(&"blink",-7.1,0.71)
			replay(&"outtake",0.14+u*0.79,1.06)
		&"taste":
			if hit(0.15):
				pit.fx(&"popper",-12,0.69)
		&"second":
			if hit(0):
				pit.fx(&"sling",-4.0)
			if u>0.73:
				stage.cut(&"slug3",3)
		&"swing":
			if hit(0):
				pit.fx(&"swish",-4.8,1.35)
		&"bat":
			_home_run()
		&"ketchup":
			if hit(0):
				strike(1.51,&"squash",-2.7,0.79)
				stage.flash = 0.23
				cast.chorus(&"laugh")
			if hit(0.32):
				catch_you(1.75,_side)
				pit.fx(&"dribble",-8.1,0.91)
			if u>0.57:
				stage.cut(&"stroke4",1)
				stage.relay.take = &"hunt"
		_:
			_aside(words.key)
	match stage.posture:
		&"pelt2": stage.relay.expose_insert(_flavour,0)
		&"pelt3",&"pelt4":
			stage.relay.expose_insert(_flavour,1 if u<0.84 else 2)
		&"savor1":
			if u<0.36:
				stage.relay.expose_insert(_flavour,2)
		&"savor3": stage.relay.expose_insert(_flavour,3)
		&"slug1":
			stage.relay.take = &"hunt"
	var active := _track in [&"lob",&"squash",&"second",&"poise",&"swing",&"bat",&"ketchup"] # 光是咀嚼、转头时，不画飞行物。
	_paint.visible = active
	if active:
		_paint.queue_redraw()

## 第一回合的砸脸、仰倒和一动不动。让观众等到她重新看镜头才笑。
func _stuck() -> void:
	if hit(0.0):
		stage.flash = 0.22
		strike(1.53,&"squash",-2.9)
		cast.chorus(&"silence")
	if tick<3 or tick>=11:
		stage.cut(&"pelt3",8)
		stage.height = 0
	else:
		stage.cut(&"pelt4",8)
		stage.height = [9.0,20.0,27.0,28.0,26.0,22.0,14.0,6.0][tick-3]
	if hit(0.44):
		pit.fx(&"stamp",-8.5)
		stage.stalls.snapshot(0)
	if hit(0.68):
		pit.fx(&"dribble",-6.3)

## 球反飞的头两格是定格碰撞。短柄银麦克风从前方越过，身子跟过去转一整圈。
func _home_run() -> void:
	stage.height = 0.0
	if hit(0.0):
		strike(1.59,&"thwack",-3.8)
		stage.flash = 0.33
	if hit(0.21):
		pit.fx(&"through",-5.4,1.13)
	if tick>=9:
		stage.cut(&"stroke3",8)
	elif tick>=6:
		stage.cut(&"stroke2",1)
		stage.height = 14 if tick==7 else 7
	elif tick>=3:
		stage.cut(&"stroke1",3)

## [param key] 是第一声质问、意外的夸奖和第二回合故意叫观众张口的三处停顿。
func _aside(key: StringName) -> void:
	match key:
		&"J01":
			if hit(0.0):
				stage.relay.tape.pin(Vector2.ZERO,0.19)
			if hit(0.382):
				pit.fx(&"rewind",-10.3,1.47)
			if u>0.38:
				replay(&"outtake",1.0-smoothstep(0.38,0.89,u),1.02)
			if hit(0.46):
				catch_you(1.41,_side)
			if hit(0.75):
				cast.chorus(&"laugh",true)
		&"J02_01":
			replay(&"outtake",0.026+0.52*u,1.1+0.16*u)
			if u>0.25:
				stage.cut(&"savor4",3)
			if hit(0.24):
				strike(0.85,&"catchlight",-5)
		&"J02_02":
			if hit(0):
				listening = true
				cast.chorus(&"silence")
			replay(&"outtake",0.54+0.44*u,1.21-0.15*u)
			if u>0.69:
				stage.cut(&"slug1",2)
		&"J03_01",&"J03_02":
			_track = &"poise"
			_phase = (0.0 if key==&"J03_01" else 0.5)+u*0.5
			stage.relay.take = &"hunt"
			if hit(0) and key==&"J03_01":
				pit.fx(&"click",-5.6,0.73)
				cast.chorus(&"silence")
			if key==&"J03_02" and u<0.88:
				if hit(0.0):
					strike(0.87,&"snap_zoom",-8.4,0.75)
				slice(&"peek",Vector2(0.5,0.739),Vector3(1.31+u*0.25,0.065,0.44),1.31,-1.0)
		&"J04":
			if u<0.66:
				slice(&"smile",Vector2(0.5,0.458),Vector3(1.08,-0.062,0.74))
			else:
				stage.relay.take = &"peep"

## 画一颗在 [param where] 的番茄。[param span] 是果实尺寸，[param spin] 是抛物造成的旋转。
## [param smashed] 为镜面上的第二张原画，[param fade] 控制拖影。
func _fruit(where: Vector2, span: Vector2, spin: float, smashed := false, fade := 1.0) -> void:
	var cell := _prop.get_size()/Vector2(2,1) # 右边只放撞碎的果实。
	var box := Rect2(cell.x if smashed else 0.0,0.0,cell.x,cell.y) # 保留籽和所有液滴。
	_paint.draw_set_transform(where,spin)
	_paint.draw_texture_rect_region(_prop,Rect2(-span*0.5,span),box,Color(1,1,1,fade))
	_paint.draw_set_transform(Vector2.ZERO)

## [param t] 为一段匀加速的抛物线的归一时间，镜头中从指定侧厢到 [param end] 的实际距离决定初速度。
func _arc(t: float, end: Vector2) -> Vector2:
	var launch := Vector2(800+_side*729,235) # 从包厢栏杆边离手。
	return launch.lerp(end,t)-Vector2(0,300.0*t*(1.0-t))

## 飞行时间和舞台拟音读取同一进度。击回来时按焦距投影，让果实真正穿过摄影机前方。
func _draw() -> void:
	var t := clampf(_phase,0.0,1.0) # 只有这批新动作画在台前。
	var hit_at := Vector2(814,184) # 猛挥一拍里实际握住的银麦克风栅格。
	var stop := Vector2(800+_side*194,171) # 在半空悬停的一刻。
	match _track:
		&"lob",&"second":
			var end := Vector2(805,163) if _track==&"lob" else stop # 首次毫无防备，二次偷停一拍。
			for ghost: int in [3,2,1,0]: # 隔着白色火花留下上一格的三个红色叠影。
				var f := maxf(0,t-0.037*ghost) # 每个残影也贴在原来的轨迹上。
				_fruit(_arc(f,end),Vector2.ONE*(38.0+f*7),-_side*5*f,false,1.0 if ghost==0 else 0.31/ghost)
		&"squash":
			if t<0.32:
				Art.gleam(_paint,Vector2(804,167),121*(1.0-t/0.32),Color(1,0.92,0.4,0.64))
			if t>0.72:
				var a := smoothstep(0.72,1,t) # 她果然把整颗吃脸上了，等它自己跌下去。
				_fruit(Vector2(804,165+223*a),Vector2(55,61),-0.24*a,true,1.0-a)
		&"poise":
			_fruit(stop+Vector2(0,-7*sin(t*PI)),Vector2.ONE*44,-_side*(5.0+1.04*t))
		&"swing":
			_fruit(stop.lerp(hit_at,t*t),Vector2.ONE*46,-_side*(6.04+1.12*t))
		&"bat":
			var f := clampf((t-0.131)/0.87,0,1) # 与话筒接触的瞬间，两个曝光格没有移动。
			var zoom := 1.0/(1.0-0.956*f) # 透视除法仅在镜头里的这一段使用。
			var mark := hit_at.lerp(Vector2(795,208),sqrt(f)) # 观众视平位置恰好在舞台中央。
			if f<0.42:
				Art.gleam(_paint,hit_at,88.0*(1.0-f/0.42),Color("ffe86a"))
			_fruit(mark,Vector2(57.0,39.0).lerp(Vector2(66,66),smoothstep(0,0.21,f))*zoom,3.5*f)
		&"ketchup":
			var soak := smoothstep(0.0,0.077,t) # 成像玻璃上的平面浆液。
			var slip := smoothstep(0.49,0.93,t) # 短停后整团向片门下面滑。
			var width := 1510+234*soak # 红汁沾满画扇，绝不改动视口。
			_fruit(Vector2(800,245+842*slip),Vector2(width,683-96*soak+204*slip),0.031-0.051*t,true)
			for i: int in 15: # 飞离主块的独立小滴，不遮植物的头部。
				var r := sin(i*12.71) # 确定性大小，暂停不抖动。
				var seed := Vector2(175+89*i,125.0+103*r+(0.26+0.15*r)*1065.0*t*t) # 液滴逐渐超出玻璃。
				Art.oval(_paint,seed,Vector2(8+4*r,10+7*r),Color("dc3708"))
				_paint.draw_circle(seed-Vector2(2,4),3.1,Color("ffcf6f"))
