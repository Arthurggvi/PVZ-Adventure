## 空场串词。战况只选择已经发生的事件编号，动作和开麦时长由同一套演出队列负责。
extends RefCounted

## 串词沿用主节目的表演队列，导播切镜时也能中止未落地的玫瑰。
const Cues := preload("res://scripts/adventure/carnival/cues.gd")
## 接收刚发生的掌声或嘘声，决定哪一句回嘴有现场依据。
const Blocking := preload("res://scripts/adventure/carnival/blocking.gd")
## 从在场实例中选择送花对象，并排除已经退场的威胁。
const Contestants := preload("res://scripts/adventure/carnival/contestants.gd")

## 战况解说每段的身体、表情和短动作。重要的句尾给大屏一次独立切镜。
const COMMENTS := {
	&"R01":[["script",4],["point",3,"snicker"]],
	&"R02":[["roar",6,"howl"],["point",5,"snicker"]],
	&"R03":[["left",7,"pivot"],["left",8,"lost"]],
	&"R04":[["shock",7,"strain"]],
	&"R05":[["point",3,"guest"],["host",0],["accuse",4,"closer"]],
	&"R06":[["shock",7,"guest"],["host",4],["point",5,"snicker"]],
	&"R07":[["shock",7],["listen",2],["accuse",2,"closer"]],
	&"R08":[["point",3],["host",2,"closer"],["accuse",2,"closest"],["roar",6,"howl"]],
	&"R09":[["veil",16],["host",4],["welcome",3,"guest"]],
	&"R10":[["shock",7],["script",9,"angry"]],
	&"R11":[["cover",4,"hide"],["left",0,"pivot"],["point",2,"snicker"]],
	&"R12":[["shock",7],["veil",16,"taunt"]],
	&"R13":[["script",4],["left",8],["point",4]],
	&"R14":[["salute",1],["point",3,"snicker"]],
	&"R15":[["accuse",2,"closer"]],
	&"R16":[["rose",5],["left",4],["host",2,"snicker"]],
	&"R17":[["shock",7],["point",10,"angry"]],
	&"R18":[["left",8,"pivot"],["accuse",3,"closer"]],
	&"R19":[["shock",8],["shock",7],["left",4]],
	&"R20":[["host",8],["accuse",9,"angry"],["cover",14,"hide"]],
	&"R21":[["veil",16],["left",8],["host",4]],
	&"R22":[["point",8],["accuse",9],["script",4]],
	&"R23":[["shock",7],["cover",14,"hide"]],
	&"R24":[["accuse",9,"angry"]],
	&"R25":[["left",8],["script",4],["point",9]],
	&"R26":[["cover",4],["left",4],["snigger",2]],
	&"R27":[["salute",0,"taunt"]],
	&"R28":[["welcome",3],["point",2,"snicker"]],
	&"R29":[["point",9,"angry"]],
	&"R30":[["salute",2,"guest"],["point",3,"snicker"]],
	&"R31":[["accuse",9],["left",8],["snap",10]],
	&"R32":[["shock",8],["left",0,"glance"],["salute",5]],
	&"R33":[["welcome",3,"guest"],["left",8,"lost"],["point",4],["accuse",3,"snicker"]],
	&"R34":[["point",2,"guest"],["shock",3],["welcome",3],["host",4]],
	&"R35":[["shock",7,"strain"],["left",8,"lost"],["host",4,"snicker"]],
	&"R36":[["point",3,"howl"],["left",8,"glance"],["salute",2,"guest"]],
	&"R37":[["shock",7],["left",8],["accuse",9]],
	&"R38":[["left",4,"glance"],["point",4],["host",8]],
	&"R39":[["roar",6,"howl"],["point",5],["cover",14],["buckle",6,"choke"]],
	&"R40":[["welcome",3,"guest"],["veil",8,"lost"],["accuse",9,"strain"]],
	&"B01":[["accuse",3,"howl"]],
	&"B02":[["lift",9,"stomp"]],
	&"B03":[["cover",14,"angry"]],
	&"B04":[["shock",7],["lift",9,"stomp"]],
}
## 独立笑声、插话、拟声及哼唱的身体和脸部原画。可单独试演或随战况句接续，绝不从相似录音变调代替。
const PICKUPS := {
	&"LA01":["snigger",2], &"LA02":["hair",2], &"LA03":["snigger",2,"snicker"],
	&"LA04":["point",5], &"LA05":["welcome",3,"guest"], &"LA06":["roar",6,"howl"],
	&"LA07":["peep",2,"closer"], &"LA08":["roar",6,"choke"], &"LA09":["live_mic",14],
	&"LA10":["snigger",6,"resent"],
	&"IN01":["left",8], &"IN02":["script",2,"glance"], &"IN03":["hair",3],
	&"IN04":["point",5], &"IN05":["oops",7], &"IN06":["fire",9,"angry"],
	&"IN07":["broadway",3], &"IN08":["shock",8], &"IN09":["deck",14],
	&"IN10":["gather",16], &"IN11":["aside",4], &"IN12":["lift",9],
	&"IN13":["magic",5], &"IN14":["collar",14],
	&"RE01":["shock",7], &"RE02":["oops",7,"strain"], &"RE03":["snap",10,"stomp"],
	&"RE04":["lift",10,"stomp"], &"RE05":["fire",9], &"RE06":["oops",7],
	&"RE07":["wipe",11], &"RE08":["veil",16,"sob"], &"RE09":["gather",13],
	&"RE10":["collar",14,"pivot"], &"RE11":["cover",12,"retch"],
	&"ST01":["deck",0,"pick"], &"ST02":["magic",3,"pass"],
	&"ST03":["hum",1,"humming"], &"ST04":["hum",1,"humming"],
	&"ST05":["whistle",26], &"ST06":["kiss",25],
}
## 不重复的短互动，不为未确定最终形态制造虚构战况。
const CHAT: Array[StringName] = [&"I01",&"I02",&"I03",&"I04",&"I05",&"I06",&"I07",&"I08",&"I15",&"I16",&"rose",&"music"]
## 本场背景的台本。
var cues: Cues
## 观众和动作。
var cast: Blocking
## 真实落花地点和本关独立随机数。
var field: Contestants
## 余下的串场卡片。
var _stack: Array[StringName] = []
## 玫瑰按未用过的句子轮换。
var _roses: Array = []
## 只在这次问话期间认一次抬眼，触屏抬手或把鼠标移回棋盘都不会把答案抹掉。
var _looked_up := false
## 两次索要观众关注的互动之间穿插别的话，也覆盖一轮牌刚抽完的边界。
var _asked_last := false

## 取得本场 [param director] 对应的轻量演出对象。
func setup(director: Node) -> void:
	cues = director.cues
	cast = director.cast
	field = director.field

## [param code] 由真实战况提供。一条对应多段时，观众只在主句或笑声上回应一次。
## [param figure] 是采样时确认的那个数字，标题和采访只用一次。
func respond(code: StringName, figure := 0.0) -> void:
	cast.stage.screen.news(code,figure)
	var crowd := Callable() # 不给每条调侃都垫上掌声。
	if code in [&"R02",&"R32"]:
		crowd = cast.chorus.bind(&"ovation")
	elif code in [&"R19",&"R24"]:
		crowd = cast.chorus.bind(&"laugh")
	elif code in [&"R03",&"R04",&"R28",&"R31",&"R07",&"R09",&"R11",&"R20",&"R33",&"R35",&"R38",&"R39",&"R40"]:
		crowd = cast.chorus.bind(&"silence")
	cues.say(code,COMMENTS[code],&"news",crowd)

## 闲聊只填当前有足够时间的空场，不抢先于节目和真实战况。
func idle() -> void:
	if _stack.is_empty():
		_stack = CHAT.duplicate()
		field.shuffle(_stack)
		# 一局通常只有几次完整冷场，把第一轮的投票压进前两个串场位，仍然让抽签决定次序。
		var first := _stack.find(&"I03") # 沿用已洗好的位置，不消耗战斗随机数。
		if first>=2:
			_stack[first] = _stack[first%2]
			_stack[first%2] = &"I03"
	var reply := &"" # 只有确实被笑或收到掌声才有对应的回嘴机会。
	if cast.echo==&"jeered":
		reply = &"I06"
	elif cast.echo in [&"clap",&"ovation"]:
		reply = &"I07"
	var item := &"" # 不硬塞与现场无关的观众对白，不让两张无效签卡住整副牌。
	for candidate: StringName in _stack: # 对讲机回话与可独立表演的串词同池。
		if _asked_last and candidate in [&"I03",&"I16"]:
			# 先留作候补，若其余卡都需要尚未发生的掌声或嘘声，仍能用这张收尾。
			if item.is_empty():
				item = candidate
			continue
		if candidate in [&"I06",&"I07"] and candidate!=reply:
			continue
		if candidate==&"I08" and cast.echo not in [&"clap",&"ovation"]:
			continue
		if candidate==&"I04" and not field.game.zombie_manager.all_zombies_1d.is_empty():
			var stable := true # 演员已到左端时不能若无其事地要求坐着说话。
			for actor: Zombie000Base in field.game.zombie_manager.all_zombies_1d: # 仅在抽到这句时检查。
				if Contestants.valid(actor) and not actor.is_hypno and actor.global_position.x<600.0:
					stable = false
					break
			if not stable:
				continue
		item = candidate
		break
	if item.is_empty():
		_stack.clear()
		idle()
		return
	_stack.erase(item)
	_asked_last = item in [&"I03",&"I16"]
	cast.echo = &""
	match item:
		&"I01": cues.say(item,[["deck",0,"lost"]])
		&"I02":
			cues.say(item,[["aside",4,"guest"]])
			cues.hold(1.261,&"squint",8,&"contraband")
		&"I03": survey()
		&"I04": cues.say(item,[["sitdown1",1],["sitdown3",7]])
		&"I05":
			cues.say(item,[["sweets1",10],["sweets3",8]],&"",cast.chorus.bind(&"silence"))
			cues.hold(0.905,&"sweets4",11,&"silence",&"",&"",cast.chorus.bind(&"cough"))
		&"I06": cues.say(item,[["lift",9,"stomp"]],&"",cast.chorus.bind(&"laugh"))
		&"I07": cues.say(item,[["salute",5],["point",2,"snicker"]],&"",cast.chorus.bind(&"ovation"))
		&"I08": cues.say(item,[["host",5,"guest"]],&"",cast.chorus.bind(&"clap"))
		&"I15":
			cues.say(item,[["point",4],["left",8],["accuse",4]],&"live")
			cues.hold(0.82,&"hair",5,&"mirror")
		&"I16":
			_looked_up = false
			cues.say(item,[["listen",2]],&"live")
			cues.hold(0.82,&"listen",4,&"watch")
			cues.then(_glance)
		&"music":
			cues.say(&"ST04" if cast.stage.late else &"ST03",[["hum",1,"humming"]])
			cues.say(&"ST05",[["whistle",26]])
		&"rose": rose()

## [param point] 是舞台坐标。只旁听圆台和双屏一带，绕开卡槽和棋盘。
func notice_look(point: Vector2) -> void:
	if Rect2(125,91,1350,218).has_point(point):
		_looked_up = true

## 移到双屏上就趁机拍一张，没抬头也不追问。
func _glance() -> void:
	notice_look(cast.stage.get_local_mouse_position())
	if _looked_up:
		cues.hold(0.84,&"snigger",5,&"snap_guest")

## 真正抛向一株植物的玫瑰。先选定落点，无伤害、无资源变更。
func rose() -> void:
	var plants := field.plants() # 随机挑选此时真实存在的植株。
	if plants.is_empty():
		cues.say(&"I01",[["script",0,"lost"]])
		return
	var target := plants[field.rng.randi_range(0,plants.size()-1)] # 新人只挑一次。
	var location := target.plant_cell.row_col # 观众能在花落地前铲走原株，玫瑰仍丢向当初的格子。
	cast.stage.relay.tape.court(field.rig,field.rig.rake.foot(location)-Vector2(0,34))
	if _roses.is_empty():
		_roses = [&"RO01",&"RO02",&"RO03"]
		field.shuffle(_roses)
	var number: StringName = _roses.pop_back() # 唯一的玫瑰话术。
	if number==&"RO02":
		cues.say(number,[["trousseau1",24],["trousseau2",5]],&"rose")
	else:
		cues.say(number,[["trousseau1",24]],&"rose")
	cues.say(&"ST06",[["trousseau3",25]])
	cues.hold(0.41,&"trousseau4",9,&"windup")
	cues.hold(0.87,&"homerun1",10,&"fastball",&"",&"",_toss.bind(location))
	cues.then(_wedding.bind(weakref(target),location))

## 花落下才认人。[param groom] 的原株死亡、离场、移植，或者 [param location] 被换种都不补拍婚纱照。
func _wedding(groom: WeakRef, location: Vector2i) -> void:
	field.rig.hit()
	cast.band.fx(&"nectar",-4.0)
	var partner := groom.get_ref() as Plant000Base # 只取当前合法的原株。
	var gone := not Contestants.valid(partner) or not partner in field.game.board.cell_at(location).living_plants(true) # 叠种也核对身份。
	cues.hold(0.474,&"homerun3",7,&"vacant" if gone else &"bonk")
	if gone:
		cues.say(&"RO04",[["homerun3",7],["left",8],["hair",5]])
	else:
		cues.say(&"LA02",[["homerun4",2]])
		cues.hold(0.411,&"homerun4",2,&"society")

## 按实体弧线抛向 [param location]，沿用机关飞行时钟。
func _toss(location: Vector2i) -> void:
	field.rig.mark(&"rose",[location])
	field.rig.release(0.87)
	cast.band.fx(&"flyball",-6.0)

## 现场调查是串场，完全不投也会开票。开闸从第二句开始，额外等一小段才收回按键。
func survey() -> void:
	cues.say(&"I03",[["welcome",3],["please1",3]],&"vote")
	cues.hold(2.27,&"please3",7,&"ballot")
	cues.then(_read_vote)

## 投左屏就换人，投右屏就留任。键盘关闭后即使还在处理该帧输入也不能补交。
func _read_vote() -> void:
	match cast.stage.relay.ballot.close():
		-1:
			cues.say(&"I09",[["please3",8],["carton1",2],["carton1",5]],&"live")
			cues.hold(0.656,&"left",8,&"recruit",&"knockoff")
			cues.say(&"I10",[["please3",7],["carton2",8],["carton2",8]])
			cues.say(&"I11",[["carton2",10],["carton3",9]])
			cues.hold(0.653,&"carton4",9,&"parcel")
		1:
			cues.say(&"I12",[["script",4]],&"live")
			cues.hold(0.56,&"salute",5,&"elected")
		_:
			cues.say(&"I14",[["script",4],["point",2],["snigger",4]],&"live")
