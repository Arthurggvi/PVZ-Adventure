## 八档节目。台词队列决定演出时序，只有落地、揭帽、开帘等入拍动作能改变战斗。
## 低优先级节目可随时撤销，不使用独立协程和延迟创建的计时器。
extends RefCounted

## 节目台本使用导播的可撤销队列，不能让飞刀或落杯回调跨进下一幕。
const Cues := preload("res://scripts/adventure/carnival/cues.gd")
## 向表演调度请求追拍、起哄与反应动作。
const Blocking := preload("res://scripts/adventure/carnival/blocking.gd")
## 乐队短句和拟音入口，停奏时仍能独立触发鼓点、啸叫或咳嗽。
const Orchestra := preload("res://scripts/adventure/carnival/orchestra.gd")
## 节目占用的实物，包括提词口的场务、移动机箱和换场灯。
const Theatre := preload("res://scripts/adventure/carnival/theatre.gd")
## 显像管里的转播节目、滚轮和故障测试卡共用一个频道。
const Telecast := preload("res://scripts/adventure/carnival/telecast.gd")
## 锁定格址后，预警、道具飞行和落地反馈共用机关的位置记录。
const Machinery := preload("res://scripts/adventure/carnival/machinery.gd")
## 把真正的演员与奖项名单交给战斗层，只根据当次结算决定台词。
const Contestants := preload("res://scripts/adventure/carnival/contestants.gd")
## 追悼会读已确认的战场死亡记录，抽签和正式报幕使用同一时间窗。
const FloorReporter := preload("res://scripts/adventure/carnival/floor_reporter.gd")

## 每轮无放回地抽取有条件播出的节目，条件不满足时保留余签。
const SHOWS: Array[StringName] = [&"slot",&"knife",&"magic",&"memorial",&"weather",&"fault",&"rehearsal",&"award"]
## 每位演员使用自己的肖像，飞人从上方进场，其余走侧幕。
const HEADLINERS := [52,53,54,55,56,57,58]
## 场务和表演共用的台本。
var cues: Cues
## 导演场记提供动作、观众控制。
var cast: Blocking
## 音乐及道具声。
var band: Orchestra
## 剧院具有实体站位、幕布和追光。
var house: Theatre
## 电视机各频道。
var screen: Telecast
## 格子上方的舞台机关。
var rig: Machinery
## 真实演员及受击凭据。
var field: Contestants
## 场边实况提供讣告候选。
var reporter: FloorReporter
## 每局独立的节目随机源。
var rng: RandomNumberGenerator
## 这一轮尚可抽取的演出。
var _bag: Array[StringName] = []
## 防止相邻两轮连播同一节目。
var _last: StringName
## 本局已经报过幕的节目。返场保留实物准备和所有危险预警，跳过重复的介绍。
var _announced: Dictionary[StringName,bool] = {}
## 母亲只在一场演出中打来一次电话，重抽同一支时改接后台线路。
var _called := false
## 轮轴每次拨片的最短间隔。
var _pawl := 0.0
## 本轮烟幕中真正换好角色的帽子数量。第一顶揭开前归零。
var _changed := 0
## 允许晚场换词的现场起哄计数。
var heckles := 0
## 只在她把送话器递给观众的几拍接纳应答。换幕即失效。
var waiting := false
## 首位伸手的包厢，零表示两侧都没应答。
var support := 0

## 从同场 [param director] 取引用，不保留导播节点本身。
func setup(director: Node) -> void:
	cues = director.cues
	cast = director.cast
	band = director.band
	house = director.house
	screen = house.screen
	rig = director.rig
	field = director.field
	reporter = director.reporter
	rng = director.rng

## [param name] 只在具有合法观众时触发。早场有原生第一波准备期，重型演员留到布阵以后。
func eligible(name: StringName) -> bool:
	match name:
		&"magic": return field.magicians().size()>=3
		&"memorial": return reporter.obituary()>0
		&"award": return not field.plants().is_empty()
		&"slot": return house.late or reporter.clock>=32.0
		&"rehearsal": return house.late or reporter.clock>=86.0
		&"knife": return house.late or reporter.clock>=28.0
		&"weather",&"fault": return true
	return false

## 公平洗牌后抽出一张可演的节目单。若只剩无效项，另洗一轮，不强行制造目标。
func draw() -> StringName:
	for pass_index: int in 2: # 最多重洗一次。
		if _bag.is_empty() or pass_index==1:
			_bag = SHOWS.duplicate()
			field.shuffle(_bag)
		for name: StringName in _bag: # 未抽中的签保留给下一次。
			if name!=_last and eligible(name):
				_bag.erase(name)
				_last = name
				return name
	return &""

## 按已抽到的 [param name] 编排开场。后续结果在各档节目自己的关键拍内决定。
func start(name: StringName) -> void:
	field.late = house.late
	cast.echo = &""
	var encore := _announced.has(name) # 早场和深夜场共用一份节目单。
	_announced[name] = true
	match name:
		&"slot":
			if not encore:
				cues.say(&"S01",[["deck",2,"pick"],["point",3],["accuse",5,"snicker"]],&"luck")
				cues.hold(0.96,&"shock",8,&"toothbrush",&"history",&"",cast.chorus.bind(&"laugh",true))
				cues.say(&"S05" if reporter.can_swear() else &"S06",[["squint",8],["snap",10]],&"history")
				cues.hold(0.33,&"salute",4,&"walk_back")
			cues.then(_spin.bind(true))
		&"knife":
			cues.say(&"K01",[["host",0,"guest"],["hair",1],["cloth",5,"blind"]],&"knife")
			cues.hold(0.87,&"listen",15,&"hiss",&"",&"",_boo)
			cues.say(&"K02" if reporter.can_swear() else &"K07",[["tie",15],["listen",29,"scold"],["listen",15]])
			cues.then(_knives)
		&"magic":
			cues.say(&"M01",[["gulp1",3],["script",0,"glance"],["magic",3],["gulp2",8]],&"magic")
			cues.then(_drop_hats)
		&"memorial":
			_memorial(reporter.obituary())
		&"weather":
			house.key_color = Color("68e2e0")
			if encore:
				cues.hold(1.26,&"meteors2",4,&"",&"bulletin",&"",band.fx.bind(&"ding",-8.0))
			else:
				cues.say(&"T01",[["meteors1",4],["meteors2",4]],&"bulletin",band.fx.bind(&"ding"))
			cues.then(_weather)
		&"fault":
			_fault()
		&"rehearsal":
			if not encore:
				cues.say(&"P01",[["host",3,"guest"],["allowance1",2],["allowance2",11]],&"summon")
			cues.hold(0.44,&"allowance3",1,&"kiss")
			cues.hold(0.78,&"allowance4",3,&"toss",&"hopper")
			cues.say(&"P02",[["jack1",0]],&"hopper",_drumroll)
			cues.say(&"P03",[["jack1",11],["jack2",3],["jack3",6]],&"count")
			cues.hold(0.816,&"jack4",3,&"vend",&"chute",&"",_drawer)
			cues.then(_reveal)
		&"award":
			house.key_color = Color("ffe587")
			if encore:
				cues.hold(1.35,&"envelope1",0,&"",&"award",&"",band.fx.bind(&"flutter",-8.2))
			else:
				cues.say(&"AW01",[["salute",1],["envelope1",0]],&"award")
			cues.then(_nominate)

## [param dt] 为演出秒。只给转动中的棘爪配音，逐轮停下后不再补播。
func advance(dt: float) -> void:
	if screen.channel!=&"slot" or screen.stopped>=3:
		return
	_pawl -= dt
	if _pawl<=0:
		band.fx(&"ratchet",-10,1.28-screen.stopped*0.14)
		_pawl = 0.105+0.026*screen.stopped

## 按 [param part] 的真实倒数录音切点同步巨幕、脚灯和节拍。
func count(part: int) -> void:
	screen.count = 3-part
	screen.age = 0
	house.flash = 0.17
	band.fx(&"boot",-1.0,1.08-0.105*part)

## 现场真的起哄才允许下一幕拿观众开涮。
func _boo() -> void:
	heckles += 1
	cast.chorus(&"boo")

## 允许 [param can_draw_self] 时为 82／12／6；拍机后仅在前两类间保持原相对权重。
func _spin(can_draw_self: bool) -> void:
	var ticket := rng.randi_range(0,99 if can_draw_self else 93) # 一次决定三轮结果。
	var pool := HEADLINERS.duplicate() # 未中奖时保证三个图案各不相同。
	field.shuffle(pool)
	var species: int = pool[0] if ticket<82 else 0 # 三个零是主持人自己的头像。
	screen.reels = pool.slice(0,3) if ticket>=82 and ticket<94 else [species,species,species]
	screen.brake(0)
	_pawl = 0
	screen.tune(&"slot")
	house.key_color = Color("ff9d57")
	band.fx(&"swish")
	cues.hold(screen.STOPS[0],&"point",3)
	cues.hold(screen.STOPS[1]-screen.STOPS[0],&"left",0,&"",&"",&"",_stop_reel.bind(1))
	cues.hold(screen.STOPS[2]-screen.STOPS[1],&"left",2,&"",&"",&"",_stop_reel.bind(2))
	cues.hold(0.94,&"shock",7,&"",&"",&"",_stop_reel.bind(3))
	cues.then(_payout)

## [param n] 为实际停住的轮数。每次停轮都敲亮灯带。
func _stop_reel(n: int) -> void:
	screen.brake(n)
	band.fx(&"ding",-3.4,0.78+0.128*n)
	house.flash = 0.11 if n<3 else 0.24

## 公布已经显示在实体滚轮上的结果，禁止二次抽取演员。
func _payout() -> void:
	var winner: int = screen.reels[0] # 三个相同时才有演员入场。
	if winner!=screen.reels[1]:
		cues.say(&"S03",[["salute",8],["accuse",9,"strain"],["buckle",6,"howl"]],&"luck",cast.chorus.bind(&"ovation"))
	elif winner==0:
		cues.say(&"S04",[["shock",8],["lift",9,"slap"]],&"slot",cast.chorus.bind(&"laugh",true))
		cues.then(_spin.bind(false))
	else:
		var limited := winner in [54,56,57] # 飞人、重型演员错开通道，留出抢救空间。
		_parade(winner,(3 if house.late else 2) if limited else (5 if house.late else 3),false)
		cues.say(&"S02",[["welcome",3],["point",2],["accuse",6]],&"luck",cast.chorus.bind(&"ovation"))
		cues.hold(0.52,&"roar",6,&"raffle")

## 从侧幕请入 [param number] 名 [param species] 的演员，只有 [param relatives] 为真才追踪送葬队伍。
func _parade(species: int, number: int, relatives: bool) -> void:
	var lanes: Array = range(field.game.board.extent.x) # 各通道先走一人，第二排从后面追上。
	var places: Array[Vector2i] = [] # 同一批回调共用的实际入场位置，节目中断时随台本一起释放。
	field.shuffle(lanes)
	if relatives:
		field.begin_procession(number)
	for i: int in number: # 侧幕后以二拍间隔接人，不在同一渲染帧装配整支队伍。
		cues.hold(1.0/24.0,&"",-1,&"",&"",&"",_admit.bind(species,lanes[i%lanes.size()],i,relatives,places))
	cues.then(_confetti.bind(places))

## [param species]、[param lane]、[param index]、[param relatives] 在排队时已决定。成功后才登记到 [param places]。
func _admit(species: int, lane: int, index: int, relatives: bool, places: Array[Vector2i]) -> void:
	if not field.admit(species,lane,index,relatives):
		return
	var addr := Vector2i(lane,field.game.board.extent.y) # 在舞台口侧翼留出一格喷铜屑。
	if not places.has(addr):
		places.append(addr)

## 队伍即将穿过侧幕后，按实际有人的 [param places] 一齐打出礼花。
func _confetti(places: Array[Vector2i]) -> void:
	if not places.is_empty():
		rig.mark(&"arrival",places)
		rig.hit()
		band.fx(&"poof")
		house.flash = 0.2

## 抛掷前抽取区域。起手时先亮落点，再给甩手与飞行各自独立的时间。
func _knives() -> void:
	var lead := 1.94 if house.late else 2.42 # 深夜缩短收腕的时间，出手后的飞行速度不变。
	rig.mark(&"knife",field.scatter(8 if house.late else 6),lead)
	house.key_color = Color("ff7f89")
	band.fx(&"lens")
	cues.hold(lead-0.17,&"windup",15,&"no_peeking")
	cues.hold(0.17,&"windup",15,&"cast")
	cues.hold(0.64,&"throw",15,&"",&"",&"",_release.bind(&"blade",0.64))
	cues.then(_knife_result)

## [param sound] 和 [param flight] 决定这一拍的物理飞行及声效，固定落点已经锁定。
func _release(sound: StringName, flight: float) -> void:
	rig.release(flight,screen.hail_source() if rig.kind==&"ice" else Vector2.ZERO)
	band.fx(sound)

## 无差别结算六至八把刀，少量受击与纯落空分开处理。
func _knife_result() -> void:
	rig.hit()
	band.fx(&"bang",-5.3,1.36)
	var damage := 45000 if house.late else 30000 # 双方同伤。保留原生护盾、免伤和致死回执。
	var tally := field.strike(damage,damage) # 只取本次机关的真实损失。
	if field.game._round_end_claimed:
		return # 最后一位演员倒地可能已经把导播权交给谢幕。
	house.flash = 0.15
	cues.hold(0.51,&"throw",15,&"curtain_call")
	if tally.y>=2 and tally.z>=2:
		cues.say(&"K05",[["shock",7],["left",8]])
	elif tally.y>=2:
		cues.say(&"K03",[["tie",15],["listen",15],["hair",2,"taunt"]],&"knife",cast.chorus.bind(&"ovation"))
	elif tally.z>=2:
		cues.say(&"K04",[["shock",7],["squint",8],["bow",1]],&"knife",cast.chorus.bind(&"laugh",true))
	elif tally.x==0:
		cues.hold(1.13,&"shock",8,&"",&"",&"",cast.chorus.bind(&"clap"))
		cues.say(&"K06",[["shock",8],["accuse",2],["salute",4]])
	else:
		cues.say(&"IN13",[["magic",5]],&"knife",band.fx.bind(&"ding"))
		cues.hold(0.84,&"salute",14)

## 报幕到落帽之间也有战斗。没有三位合法演员时不对空气施术。
func _drop_hats() -> void:
	var options := field.magicians() # 在落帽前最后一次选人。
	if options.size()<3:
		_abort_trick()
		return
	field.shuffle(options)
	options.resize(rng.randi_range(3,mini(options.size(),6)))
	house.key_color = Color("85e9ff")
	rig.cover(options)
	cues.hold(0.54,&"magic",3,&"",&"",&"",band.fx.bind(&"swish"))
	cues.hold(1.43,&"gulp1",2,&"swallow")
	cues.then(_recast)

## 烟雾弹同帧开花。60／20／15／5 四组统一结果，部分演员已死时不让他们复活。
func _recast() -> void:
	var draw_value := rng.randi_range(0,99) # 抽签只发生一次。
	var branch := 0 if draw_value<60 else (1 if draw_value<80 else (2 if draw_value<95 else 3)) # 同一批遵守相同方向。
	rig.hit()
	band.fx(&"poof")
	house.flash = 0.18
	_changed = 0
	field.begin_trick()
	for ref: WeakRef in rig.covered: # 同一场烟幕遮住揭帽过程，每个短拍只装配一个演员。
		cues.hold(0.018 if branch!=3 else 0.0,&"muffle4",3,&"under_hat",&"",&"",_change.bind(ref,branch))
	cues.then(_reveal_hats.bind(branch))

## 在 [param ref] 对应的帽内按统一的 [param branch] 换人。回合收尾会撤销尚未揭开的帽子。
func _change(ref: WeakRef, branch: int) -> void:
	if field.transform_actor(ref,branch):
		_changed += 1

## 只为实际完成的魔术宣读 [param branch]。手势延续到烟雾散去，最后一位离场可能直接触发结算。
func _reveal_hats(branch: int) -> void:
	if field.game._round_end_claimed:
		return
	if _changed==0:
		_abort_trick()
		return
	cues.hold(maxf(0.08,0.78-rig.landed),&"muffle4",8,&"hatch")
	match branch:
		0: cues.say(&"M02",[["carrot1",2],["carrot3",3],["bunny1",8]],&"magic",cast.chorus.bind(&"ovation"))
		1: cues.say(&"M03",[["bunny1",8],["bunny3",9],["carrot1",2]],&"magic")
		2: cues.say(&"M04",[["bunny1",8],["bunny3",10],["carrot1",4],["carrot3",3]],&"magic",cast.chorus.bind(&"laugh",true))
		3: cues.say(&"M05",[["carrot3",3],["bunny1",8],["carrot1",4],["bunny1",4]],&"magic",cast.chorus.bind(&"clap"))
	cues.hold(1.02,&"carrot4",1,&"rabbit_bow")

## 临场无人可演就直接串场，不将观众的击杀算作凭空消失。
func _abort_trick() -> void:
	cues.hold(0.82,&"script",8,&"",&"",&"",cast.chorus.bind(&"clap"))
	cues.say(&"I08",[["salute",14,"guest"]])

## [param species] 来自刚刚锁定的真实讣告，不让播到一半时的新击杀更换遗像。
func _memorial(species: int) -> void:
	house.key_color = Color("d1e9ff")
	house.light = 0.60
	screen.obituary = species
	cast.chorus(&"wreath")
	cues.hold(0.71,&"tearful1",16,&"solemn",&"wreath")
	cues.say(&"E01",[["tearful1",16],["tearful2",11]],&"wreath")
	cues.say(&"RE07",[["tearful3",11]],&"wreath")
	cues.hold(2.06,&"bouquet1",16,&"caught",&"wreath")
	cues.say(&"E02",[["tearful2",16],["tearful4",27]],&"wreath")
	if not house.late:
		cues.say(&"E08",[["tearful4",4],["tip",0],["peep",27]],&"wake")
	cues.say(&"E03",[["welcome",6,"guest"]],&"wreath")
	cues.then(_procession.bind(species))

## 正常／加长／本人登场，最后一种不注册家属团聚。入场沿用 [param species] 的同物种名单。
func _procession(species: int) -> void:
	var result := rng.randi_range(0,99) # 原设定 80／15／5。
	var large: bool = species==54 or Contestants.POWER[species]>=7 # 飞人和重型演员单独限制人数。
	var size := (3 if house.late else 2) if large else (5 if house.late else 4) # 普通队列的规模。
	house.light = 1.0
	if result<80:
		_parade(species,size,true)
		cues.say(&"E04",[["tearful1",16],["bouquet4",3]],&"wake")
	elif result<95:
		_parade(species,size+(2 if large else 4),true)
		cues.say(&"E05",[["tearful4",4],["shock",7]],&"wake")
	else:
		_parade(species,1,false)
		cues.hold(1.02,&"tearful4",8,&"gone",&"wreath",&"",_make_room)
		cues.say(&"E06",[["shock",7],["bouquet4",9],["tearful3",11]],&"wake")

## 不跨节目积压团聚台词，家属已经由战斗回调逐一确认。
func reunion() -> void:
	field.reunited = false
	cues.say(&"E07",[["tearful1",16]],&"wake",cast.chorus.bind(&"ovation"))

## 气象台一经切画面，图例与战斗分支不可再更改。
func _weather() -> void:
	var draw_value := rng.randi_range(0,99) # 预报和实际发生的天气共享一次抽签。
	screen.forecast = &"fog" if draw_value<35 else (&"ice" if draw_value<65 else (&"wind" if draw_value<90 else &"sun"))
	screen.tune(&"forecast")
	band.fx(&"lens")
	match screen.forecast:
		&"fog":
			rig.mark(&"fog",[],11.2 if house.late else 8.7)
			cues.say(&"T02",[["meteors2",4],["meteors1",4],["meteors3",2]],&"forecast",band.fx.bind(&"wind",-8.0,0.76))
			cues.then(_back_to_studio)
		&"ice":
			cues.say(&"T03",[["meteors2",4],["meteors1",4],["meteors3",2],["meteors3",6]])
			cues.then(_hail)
		&"wind":
			rig.mark(&"wind",[])
			field.breeze(11.2 if house.late else 8.8)
			cues.say(&"T04",[["meteors2",4],["meteors1",4],["beaufort1",4]],&"forecast",band.fx.bind(&"wind"))
			cues.hold(2.27,&"beaufort2",9,&"turbine")
			cues.say(&"T07",[["beaufort4",4],["beaufort4",4]],&"weather")
		&"sun":
			rig.mark(&"sun",[])
			cues.say(&"T05",[["meteors1",4],["meteors2",4],["meteors3",3],["meteors1",4]],&"forecast",band.fx.bind(&"ding"))

## 两行雹带只由街区决定。深夜多盖一列，不追踪临时搬走的植物。
func _hail() -> void:
	var width := 4 if house.late else 3 # 两场分开计算可用起点。
	var extent := field.game.board.extent # 舞台原生行列。
	var corner := Vector2i(rng.randi_range(0,extent.x-2),rng.randi_range(0,extent.y-width)) # 一次确定街区左上角。
	var area: Array[Vector2i] = [] # 原生行列坐标。
	for r: int in 2: # 局部降雹的两行。
		for c: int in width: # 每行都使用同一带宽。
			area.append(corner+Vector2i(r,c))
	rig.mark(&"ice",area,2.22)
	cues.hold(2.22,&"meteors4",2,&"serve",&"",&"",band.fx.bind(&"wind"))
	cues.hold(0.63,&"flurry1",3,&"drops",&"",&"",_release.bind(&"hail",0.63))
	cues.then(_frost)

## 小于标准植物满血的一场冰雹可以击倒已受伤的双方。
func _frost() -> void:
	rig.hit()
	field.strike(900 if house.late else 450,1800 if house.late else 900)
	if field.game._round_end_claimed:
		return
	band.fx(&"bang",-7.2,1.45)
	house.flash = 0.13
	cues.hold(1.84,&"flurry3",7,&"cube")
	cues.say(&"T08",[["flurry4",4],["flurry4",4]],&"weather")

## 回到气象台让大屏和舞台同时露出营业笑容。
func _back_to_studio() -> void:
	cues.say(&"T06",[["welcome",5,"guest"]],&"weather")

## 电话先响，接通才开始说话。只有播出事故使用测试卡，音乐和表演时钟始终照走。
func _fault() -> void:
	var issue := rng.randi_range(0,99) # 45／35／20 三档后台事故。
	if issue>=80 and _called:
		issue = issue%2*45
	_make_room()
	waiting = false
	support = 0
	if issue<80:
		screen.glitch = 0.39
		house.light = 0.72
		house.key_color = Color("97cef5")
		band.fx(&"zap",-9.2)
		cues.hold(0.81,&"left",8,&"fault_card",&"bars",&"",band.fx.bind(&"test",-14.0))
	if issue<45:
		cues.say(&"X01",[["bloop1",14]],&"wire")
		cues.hold(0.69,&"back",14,&"checking")
		cues.say(&"X02",[["bloop1",4],["bloop2",13]])
		cues.hold(1.19,&"bloop4",7,&"feedback",&"bars",&"",_feedback)
		cues.say(&"X03",[["live_mic",8]],&"wire")
		cues.hold(0.69,&"back",14,&"checking")
		cues.say(&"X04",[["welcome",5,"guest"]],&"news",_live)
	elif issue<80:
		cues.say(&"X05",[["company1",9],["company2",4]],&"wire")
		cues.hold(0.92,&"company2",4,&"clause",&"ledger",&"",_proof)
		cues.say(&"X06",[["company2",8]])
		cues.hold(2.18,&"company3",8,&"audit")
		cues.say(&"X07",[["company3",4]])
		cues.hold(2.03,&"salute",5,&"launch",&"news",&"",_live)
	else:
		_called = true
		cues.hold(1.48,&"caller",7,&"ring",&"phone",&"",_telephone)
		cues.say(&"X08",[["homecall1",17]])
		cues.hold(0.46,&"homecall1",17,&"hear")
		cues.say(&"X09",[["homecall2",9]])
		cues.hold(0.69,&"dear2",14,&"hear")
		cues.say(&"X10",[["homecall2",9],["homecall2",9],["homecall1",17],["dear1",17]])
		cues.say(&"X12",[["homecall3",9]],&"phone",_ask)
		cues.hold(1.14,&"homecall4",8,&"beg")
		cues.then(_ask_again)

## 这场里全剧院唯一的听众是她妈妈，举牌找人帮忙。
func _ask() -> void:
	waiting = true
	house.screen.help = 1
	cast.chorus(&"silence")
	band.fx(&"swish",-7.0,0.97)

## [param side] 是真实包厢的第一下掌声。没有奖励、冷却或额外的战斗效果。
func applaud(side: int) -> void:
	if not waiting or support!=0 or side==0:
		return
	support = side
	waiting = false
	house.screen.help = 2
	house.stalls.snapshot(side)
	house.relay.jolt(1.34)
	band.fx(&"clap",-7.0)
	cast.chorus(&"ovation")

## 第一轮没等到掌声，还能放下听筒央求一次。
func _ask_again() -> void:
	if support==0:
		cues.say(&"X13",[["dear1",11]])
		cues.hold(1.07,&"homecall4",8,&"beg")
	cues.then(_reply)

## 播放分支之后，先把对妈妈的最后一句留在暗处，再让画面故意早回来半拍。
func _reply() -> void:
	waiting = false
	house.screen.help = 0
	if support!=0:
		cues.say(&"X16",[["homecall3",3],["homecall1",1],["dear2",2]])
	else:
		cues.say(&"X14",[["homecall1",8],["dear2",2]])
		cues.hold(1.19,&"homecall4",8,&"lonely",&"",&"",cast.chorus.bind(&"cough"))
		cues.say(&"X15",[["dear1",4]])
	cues.hold(0.78,&"dear2",17,&"hear")
	cues.say(&"X17",[["dear3",1],["dear3",1]])
	cues.hold(1.03,&"dear4",7,&"back_in",&"news",&"",_caught_on_air)
	cues.say(&"X11",[["dear4",7]])
	cues.hold(0.42,&"accuse",9,&"sulk")

## 收掉上一声掌声或滚鼓。观众安静下来时唱片只略退一小节。
func _make_room() -> void:
	band.take_breath()
	cast.chorus(&"silence")

## 在「写了啊」之前让场务先亮出盖章的条款，他留在原位等候发落。
func _proof() -> void:
	house.staff.show_cel(house.staff.Cel.FINE_PRINT,6.0)
	band.fx(&"swish",-11.0,1.22)

## 托着红色座机的场务先入镜，母亲的声音留在电话对侧。
func _telephone() -> void:
	house.staff.show_cel(house.staff.Cel.PHONE,7.0)
	band.fx(&"phone",-6.0)

## 中文「傻」字起音即掐断，不补读任何后缀。
func _feedback() -> void:
	house.staff.show_cel(house.staff.Cel.LIVE,3.0)
	screen.glitch = 0.72
	band.fx(&"cut",-7.4)
	band.fx(&"openwire",-6.4)

## 挂电话时给她留半秒以为没人听见。观众要等她自己反应过来。
func _caught_on_air() -> void:
	house.light = 1.0
	house.screen.glitch = 0.13
	band.sting(&"")
	heckles += 1
	cast.chorus(&"silence")

## 热麦和合同穿帮时，台下抢在主持人前面笑出声。
func _live() -> void:
	house.light = 1
	screen.glitch = 0.27
	band.sting(&"")
	band.fx(&"click")
	heckles += 1
	cast.chorus(&"laugh")

## 实际法阵的中心就是即将召唤的演员站位。
func _drumroll() -> void:
	band.sting(&"roll")
	house.light = 0.619
	house.key_color = Color("ff5eab")
	rig.mark(&"portal",[field.curtain_call()])

## 金星从玻璃窗的实际投影位置滚出。第一次出货只投道具，开盖时才生成人物。
func _drawer() -> void:
	rig.release(0.816,Theatre.Plan.monitor(-1,Vector2(0.5,0.5)))
	band.fx(&"chute",-6.5)

## 55／35／10，法阵里只登场真实演员。若工厂拒绝本次出生，使用确实空场的反应。
func _reveal() -> void:
	var draw_value := rng.randi_range(0,99) # 一次确定体型。
	var guest: Zombie000Base # 只在真实成功召唤时进入对应台本。
	var giant := draw_value<55 # 重头戏请本团大力士，反高潮请他手里的小鬼。
	if draw_value<90:
		guest = field.summon(56 if giant else 25,rig.cells[0].x,rig.focus.x,
			&"tier4" if house.late else &"elite")
	rig.measure(guest,giant)
	band.fx(&"unsnap",-4.1)
	house.light = 1.0
	house.flash = 0.24
	band.fx(&"poof",-2.6 if giant else -7.0)
	if not is_instance_valid(guest):
		_make_room()
		cues.hold(1.26,&"jack4",8,&"nobody",&"summon")
		# 空箱留两种走向。深夜场说完「身后」直接散场，不接退票的笑话。
		if house.late:
			cues.hold(0.79,&"left",17,&"listen")
			cues.say(&"P10",[["listen",4],["whisper",2]])
			cues.hold(1.02,&"whisper",2,&"listen")
		else:
			cues.say(&"P08",[["salute",14]])
			cues.hold(0.76,&"left",9,&"boo",&"",&"",_boo)
			cues.say(&"P09",[["lift",10,"stomp"]])
			cues.hold(0.57,&"stamp",9)
	elif giant:
		var tape := house.relay.tape # 只拍这一颗金星开出来的真实演员。
		tape.reset()
		tape.pin(rig.focus-Vector2(0,97),1.06)
		band.sting(&"")
		cues.say(&"P04",[["welcome",3,"guest"],["accuse",4,"taunt"]],&"summon",cast.chorus.bind(&"ovation"))
		cues.then(_receipt.bind(weakref(guest)))
	else:
		_make_room()
		cues.hold(0.74,&"jack4",3,&"little",&"summon")
		cues.hold(1.08,&"shock",8,&"measure",&"",&"",cast.chorus.bind(&"cough"))
		cues.say(&"P05",[["shock",8]])
		cues.hold(0.51,&"left",7,&"side_eye")
		cues.say(&"P06",[["listen",4],["accuse",9]],&"summon")
		cues.hold(1.23,&"stamp",14,&"bootleg")
		cues.say(&"P12",[["point",9],["left",8]])
		cues.hold(0.48,&"cover",14)
		cues.say(&"P07" if reporter.can_swear() else &"P13",[["cover",14],["aside",14]],&"summon")
		cues.hold(1.05,&"salute",5,&"",&"",&"",cast.chorus.bind(&"clap"))

## [param invoice] 只认扭蛋里这一位演员。若她还没说完，他已经倒了，就赶着找吊牌。
func _receipt(invoice: WeakRef) -> void:
	var actor := invoice.get_ref() as Zombie000Base # 不为加演延长演员寿命。
	if actor==null or actor.is_death or actor.retiring_from_battle:
		_make_room()
		cues.say(&"P11",[["shock",7],["point",9]],&"summon",cast.chorus.bind(&"laugh",true))

## 报奖正式开始时才封存获奖区原株。报幕期间植物已全部离场就不凭空给空地颁奖。
func _nominate() -> void:
	var group := field.plants() # 提名和胶片对着同一拨人。
	var addresses := field.nominate(group) # 不移动的连续四格。
	if addresses.is_empty():
		cues.say(&"AW07",[["salute",14]])
		return
	rig.mark(&"cup",addresses)
	var tape := house.relay.tape # 颁奖只用这台摄影机的一张底片，叠种拍进同一个相框。
	tape.nominate(rig)
	screen.plate = tape.stock.get_texture()
	screen.nominees.clear()
	for i: int in [0,2,1,3]: # 左到右逐个出场。
		for plant: Plant000Base in group: # 每个有人的格子抽出一张相片。
			if plant.plant_cell.row_col==addresses[i]:
				screen.nominees.append(tape.souvenir(rig.rake.foot(addresses[i])-Vector2(0,33)))
				break
	cues.say(&"AW02",[["envelope2",0],["envelope4",5]],&"laureate")
	cues.say(&"AW03",[["honours1",7],["honours2",11]])
	cues.say(&"AW10",[["honours3",10]])
	cues.hold(0.91,&"honours4",8,&"award_drop",&"nominees",&"",_release.bind(&"swish",0.91))
	cues.then(_award)

## 由撤离原因先判断集体拒奖，其余仅依据本次爆炸的真实死亡数。音乐与观众席独立结算。
func _award() -> void:
	var refused := field.refused() # 落杯前最后一刻，伤害结算后会释放本届获奖名单。
	house.relay.tape.pin(rig.focus-Vector2(0,14),0.66)
	rig.hit()
	band.fx(&"bang",-1)
	house.flash = 0.22
	var tally := field.strike(24000 if house.late else 12000,0) # 只砸获奖的四格，保留原生爆炸防护。
	if field.game._round_end_claimed:
		return
	cues.hold(0.968,&"honours4",8,&"dust")
	if refused:
		cues.say(&"AW06",[["condolences1",7],["condolences2",14],["please2",8]],&"award")
	elif tally.y>=2:
		rig.crowned = true
		cues.say(&"AW04",[["condolences2",11]],&"laureate")
		cues.say(&"AW08",[["condolences3",2],["condolences3",1]],&"summon")
		cues.hold(3.05,&"condolences3",15,&"obituary")
		cues.say(&"AW09",[["condolences3",7],["tearful2",13],["condolences4",28]])
	elif tally.y==1:
		# 只砸中一位也确实死了人，不能再问死者怎么还活着。
		cues.say(&"AW11",[["condolences1",4],["condolences2",2]],&"award")
	else:
		# 提名后被别人吃掉、失效或移走都不算幸存。回看实际落杯范围，免得对空地喊话。
		var survivor := false # 至少一株符合提名规则的植物仍留在镜头里。
		for plant: Plant000Base in field.plants(): # 杯子刚落下，阵亡者可能还没走完退场动画。
			if plant.plant_cell.row_col in rig.cells:
				survivor = true
				break
		if not survivor:
			cues.say(&"AW07",[["salute",14]])
			return
		cues.say(&"AW05",[["condolences1",8],["condolences2",14]],&"award",cast.chorus.bind(&"clap"))
