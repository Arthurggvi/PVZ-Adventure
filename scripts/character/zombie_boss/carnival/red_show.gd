## 丑小狸掀翻节目单以后。唱片带着摇臂、灯架和银幕跳舞，砸中实物时才有反冲。
## 本节点只接管剧院的布景和它的视口。下层棋盘、字幕和鼠标仍由原场景驱动。
extends Node2D

## 画幅、灯口和转台。
const Theatre := preload("res://scripts/adventure/carnival/theatre.gd")
## 一句八拍的机位。四个分量依次是水平角、仰角、推轨量、光轴滚转角。
## 第一脚踩实，第二脚侧踢后停住，第四拍抽回，后四拍反向多转半肩。
const KEYS := [
	Vector4(0.036,-0.068,-0.246,0.014),Vector4(-0.187,0.012,-0.102,0.073),
	Vector4(-0.258,0.093,0.148,0.107),Vector4(-0.062,0.023,0.216,-0.022),
	Vector4(0.131,-0.082,-0.182,-0.061),Vector4(0.282,-0.028,-0.076,-0.103),
	Vector4(0.228,0.092,0.167,-0.042),Vector4(-0.093,0.053,0.282,0.069)
]
## 中央升起的纱幕，真身和话筒共用一束投影。
var scrim := preload("res://scripts/character/zombie_boss/carnival/rear_screen.gd").new()
## 包厢里的签名照、观众和前排反光。
var gallery := preload("res://scripts/character/zombie_boss/carnival/chorus_line.gd").new()
## 她抓住并砸向玩家这一侧的电视机。
var frame := preload("res://scripts/character/zombie_boss/carnival/frame_grab.gd").new()
## 台板的冲击波中心、过去的实秒与实际力度。
var _ripple := Vector4(0,0,1,0)
## 只洗印上层剧场，收工时卸下。
var _print := ShaderMaterial.new()
## 摇头灯与舞台上方的雾。
var _lights: ShaderMaterial
## 忽略音乐循环边界的连续拍数，供撕屏后的倒计时使用。
var beat := 0.0
## 记录上个音频位置，读头回绕时折回四百拍。
var _last := 0.0
## 导播第一次抬头的拍数，负数表示屏幕还在。
var _break := -1.0
## 导播重播的拍数。负值保留拆屏后的假安静。
var replay := -1.0
## 她抡下去时摄影机向相反方向躲；以判定中心在舞台的左右侧取符号。
var _recoil := 0.0
## 有节奏的切换幅度，换段时按音乐自己收起。
var dance := 0.0
## 奶白、墨黑与朱砂的印刷画面强度。
var litho := 0.0
## 低音进入时的推动，留出弦乐尾音。
var attack := 0.0
## 强拍方向与双灯交叉的位置。
var swing := 0.0
## 银幕开合。越靠近一越向外掀起，给后幕让出完整的片门。
var spread := 0.0
## 停机时的留白；一表示只剩主演的追光。
var quiet := 0.0
## 麦克风砸落，单独和伴奏交错重音。
var slam := 0.0
## 麦克风表演内的拍位，负数为其他节目。
var hammer := -1.0
## 摄影机紧盯第三排的时间，以实际破防秒为轴。
var dispute := -1.0
## 观众举牌的时刻，取「把签名还我」后的最近整拍。
var _answer := -1.0
## 扇形展开从包厢向池座传过去的拍数。
var wave := -1.0

## [param stage] 是本次压轴。灯光在下层演员身后，观众只占两侧包厢和第一排。
func mount(stage: Node) -> void:
	var house: Theatre = stage.house # 器材随本次战斗一同卸下。
	house.add_child(self)
	house.move_child(self,house.beams.get_index())
	var fog := ColorRect.new() # 不拦截输入，演出光斑延伸至台口以下。
	_lights = Theatre.Art.gel(fog,preload("res://scripts/character/zombie_boss/carnival/footlights.gdshader"),Rect2(0,-64,1600,946))
	add_child(fog)
	_print.shader = preload("res://scripts/character/zombie_boss/carnival/woodcut.gdshader")
	house.room._output.material = _print
	house.beams.hide()
	house.room.box.add_child(scrim)
	house.stalls.add_child(gallery)
	var rake := house.deck.rake # 棋盘灯跟着真实斜台收分，不在画面里猜线。
	_lights.set_shader_parameter(&"parquet",Vector4(rake.grid_origin.x,rake.grid_origin.y,rake.pitch.x,rake.pitch.y))
	_lights.set_shader_parameter(&"grid",Vector3(rake.dimensions.y,rake.dimensions.x,rake.taper))
	add_child(frame)
	_last = stage.band.needle.beat

## [param house] 回到剧场正常机位。排队删除前先隐藏，保证本帧切谢幕时也干净。
func retire(house: Theatre) -> void:
	frame.release()
	house.room.roll = 0.0
	house.room.zoom = 1.0
	house.room.orbit = Vector3.ZERO
	house.room._output.material = null
	house.music.crane = Vector3.ZERO
	house.music.doors = 0.0
	house.relay.fold = 0.0
	house.beams.show()
	house.stalls.chant = Vector2.ZERO
	for piece: Node in [scrim,gallery,self]: # 不留仍在刷新的放映机。
		piece.hide()
		piece.queue_free()

## [param stage] 提供真正砸到台板的通知。[param center] 为击中位置，[param force] 为当次力度。
func kick(stage: Node, center: Vector2, force: float) -> void:
	var side := -1.0 if center.x>800.0 else 1.0 # 同一侧连击时躲向相同方向。
	_recoil = side*force
	var ban: bool = stage.acts.title==&"ban" and stage.acts.number.shattered # 断钩的反冲不会砸碎镜片。
	var last: bool = stage.acts.title==&"mic" and stage.acts.number.beat>=stage.acts.number.HITS[-1] # 末锤击穿片门。
	frame.hit(center,force,ban,last)
	if center.y>=365.0:
		_ripple = Vector4(center.x,center.y,0,force)
	if stage.acts.title==&"mic":
		slam = force

## [param stage] 的唱片决定段落，动作决定何时抢拍。[param dt] 与音乐同用实秒，暂停时冻结。
func conduct(stage: Node, dt: float) -> void:
	var house: Theatre = stage.house # 只有这里读取音乐表，灯和镜头不会各自漂移。
	var music := house.music # 声卡上的低音、高音、人声和瞬态。
	var pace: float = stage.band.needle.beat # 对齐原曲拍线。
	var step := pace-_last # 游戏倍速不会改变录音的时长。
	_last = pace
	if step< -200.0:
		step += 400.0
	beat += step if music.live and step>=0.0 and step<1.6 else dt*2.21
	_ripple.z = minf(1.0,_ripple.z+dt)
	_recoil *= exp(-11.5*dt)
	slam = maxf(0.0,slam-3.47*dt)
	var action: StringName = stage.acts.title # 被倒彩打断时当帧换镜。
	var t: float = stage.acts.number.beat if stage.acts.number!=null else -1.0 # 动作轴可被减速。
	hammer = t if action==&"mic" else -1.0
	dispute = t if action==&"quarrel" and stage.acts.number.recognized else -1.0
	_booth(stage,pace)
	var calm := smoothstep(22.86,23.58,hammer)*(1.0-smoothstep(29.8,32.0,hammer)) # 砸完先坐一下，麦克风自己开花。
	var stare := (1.0-smoothstep(5.7,6.41,t)) if action==&"quarrel" else 0.0 # 第三排和斥骂段先把舞台让给她。
	var rip := 0.0 # 屏幕挂钩离开的一瞬严格还原原机位。
	if action==&"ban":
		rip = smoothstep(5.3,8.24,t)*(1.0-smoothstep(10.21,11.86,t))
	var close_up := 1.0-smoothstep(2.24,4.54,beat) # 接住扔掉节目单时的静止目光。
	quiet = maxf(maxf(stare,calm),maxf(close_up,music.hush*0.87))
	var driving := maxf(0.0,1.0-quiet)*(1.0-rip) # 转场优先于曲风。
	var punch := (1.0-smoothstep(0.029,0.72,music.phase))*(0.32+0.68*music.meters.x) # 用实际节奏扣回近侧。
	var energetic := clampf(0.74*music.breadth+0.49*music.thump+music.bloom*0.41,0.0,1.0) # 一句强弱。
	var solo := smoothstep(3.2,6.13,hammer)*(1.0-smoothstep(22.8,23.54,hammer)) # 话筒从掌心抽出以后留一个整面大影。
	var cut := _paper(pace) # 间奏木刻的入点。
	litho = maxf(cut,solo*(0.65+0.35*smoothstep(13.0,21.0,hammer)))*(1.0-rip)*driving
	attack = clampf((0.66*punch+0.61*music.bloom+0.21*music.meters.w)*driving+maxf(slam,absf(_recoil)*0.73),0.0,1.0)
	dance = driving*maxf(0.42+0.46*energetic,solo)
	swing = sin(0.5*PI*(pace-0.36))*(1.0-0.79*quiet)
	var part := fposmod(pace,8.0) # 后两拍两翼张开预告下一句。
	var curtain := smoothstep(5.70,7.68,part)*(1.0-smoothstep(7.71,8.0,part)) # 抬肩再落。
	var reveal := smoothstep(-0.1,0.22,replay)*(1.0-smoothstep(5.68,6.84,replay)) # 第一次看清摔倒。
	spread = maxf(0.38*curtain+0.18*music.bloom,maxf(solo*0.95,reveal*0.8))*driving
	_move(house,pace,punch,rip,solo)
	frame.shoot(stage,self,dt)

## 从 [param stage] 读取屏幕实际破碎和演员被打断的状态。[param pace] 是这一遍唱片的拍位。
func _booth(stage: Node, pace: float) -> void:
	if _break<0.0 and stage.feeds.torn==1 and (stage.acts.title!=&"ban" or stage.acts.number.shattered):
		_break = beat
	if _break>=0.0:
		var now := beat-_break-2.0 # 一拍卷帘，一拍留白。没有砸过屏幕就不会触发。
		if now>=0.0 and replay<0.0:
			stage.band.fx(&"rewind",-12.7,1.27)
		if now>=3.0 and replay<3.0:
			stage.band.fx(&"clack",-12.9,1.38)
		replay = now
	if dispute<0.0:
		_answer = -1.0
		wave = -1.0
	elif dispute>=4.7 and _answer<0.0:
		_answer = beat+minf(fposmod(-pace,1.0),0.82)
	if _answer>=0.0:
		var age := beat-_answer # 后排听见翻面的纸声才跟上。
		if wave<0.0 and age>=0.0:
			stage.band.fx(&"folding",-9.3,1.23)
		wave = age

## [param p] 取自低音消失的两段和末尾回旋，返回印刷画面的混合量。
func _paper(p: float) -> float:
	if p>=159.5 and p<176.0:
		return smoothstep(159.5,160.0,p)*(1.0-smoothstep(175.61,176.0,p))
	if p>=191.8 and p<208.0:
		return smoothstep(191.8,192.0,p)*(1.0-smoothstep(207.89,208.0,p))
	return smoothstep(255.92,256.0,p)*(1.0-smoothstep(263.38,264.0,p))

## [param house] 只转上层的摄影机。[param p] 每两小节换手，[param punch] 推拉变焦。
## [param rip] 把机位锁回脱钩点，[param solo] 令抡锤时的镜头让出剪影。
func _move(house: Theatre, p: float, punch: float, rip: float, solo: float) -> void:
	var slot := floori(p) # 本拍落在哪一只脚。
	var index := posmod(slot,8) # 相邻八拍的首尾可以相接。
	var phase := fposmod(p,1.0) # 占一小部分越过起始位置，余下时间跟着肩膀收势。
	var land := 1.076*smoothstep(0.0,0.44 if index%2==0 else 0.66,phase)-0.076*smoothstep(0.59,0.976,phase) # 急踏、慢抬、停格。
	var pose: Vector4 = KEYS[(index+7)%8].lerp(KEYS[index],land) # 透视和横滚分开。
	var side := -1.0 if posmod(floori(p/8.0),2)==0 else 1.0 # 每句主副机位互换。
	if index==0:
		pose.x = lerpf(-KEYS[7].x,KEYS[0].x,land)
		pose.w = lerpf(-KEYS[7].w,KEYS[0].w,land)
	var weight := dance*(1.0-0.38*solo) # 画面有剪影时以更长的行程替代急摇。
	var crane := Vector3(pose.x*side,pose.y,pose.z)*weight # 平移、低机位和推轨量。
	crane += Vector3(0.102*_recoil,0.057*slam,-0.068*attack)*(1.0-rip)
	house.music.crane = crane
	house.room.roll = pose.w*weight*side+0.055*_recoil*(1.0-rip)
	house.room.zoom = 1.0+(0.036*punch+0.055*house.music.bloom)*weight+0.07*slam
	house.music.doors = -0.71*spread-0.089*dance*swing
	house.music.aim = Vector2(620.0-324.0*swing,980.0+324.0*swing)
	house.stalls.chant = Vector2(dance,minf(4.0,gallery.jeers))

## 本帧三维机位和两块返送片都已就位。[param stage] 的镜柜、放映机、幕面最后合一次片。
func expose(stage: Node) -> void:
	var house: Theatre = stage.house # 镜柜在转动时会带动地板上的倒影。
	var music := house.music # 灯架跟当前乐句运动。
	var pin := Vector2(-190,210) # 尚未拆屏时不漏出光路。
	var emit := smoothstep(-0.062,0.24,replay+0.01) if _break>=0.0 else 0.0 # 放映机起弧。
	if stage.operator.visible:
		stage.operator.dodge = slam
		stage.operator.throwing = emit
		var slide := smoothstep(0.38,2.47,stage.operator.live) # 机房移到侧台给摔倒的画面让位。
		var spot: Vector2 = stage.operator.position # 门沿略受轨道约束，不让兔子掉出边框。
		stage.operator.position = spot.lerp(Vector2(1317+24*slam,197+39*slam+17*swing),slide*0.84)
		stage.operator.scale *= 1.0-0.29*slide
		pin = stage.operator.transform*Vector2(-105,-2)
	for i: int in 2: # 真实撕下的柜子和临时上场的备用屏都不再受吊杆驱动。
		if i==stage.feeds.torn or stage.feeds.yank>0.0:
			continue
		var cabinet: RefCounted = house.relay._fittings[i] # 本拍常规位置由转播台重设。
		var side := i*2-1 # 左右舞台共用一条轨。
		var roll := 0.056*swing*dance+side*0.134*spread # 吊架先侧翻，空出后幕。
		cabinet.position += Vector2(side*spread*230,15*side*swing*dance-15*spread+7*attack)
		cabinet.rotation += roll
		cabinet.scale *= 1.0+0.086*attack-0.157*spread
		cabinet.place(house.relay.fold,attack,Color("ff3131"))
	var relay := Vector3.ZERO # 遥控器按坏后轮换三块色片，飞刀、冰雹和奖杯分别占一小节。
	if stage.acts.title==&"overtime":
		var remote: RefCounted = stage.acts.number # 随机排列的后半套开关也按实际节目走。
		var tick: float = remote.beat-remote.START-4.0*remote.slot # 着地前引到四分之三强度，最后一拍向两翼反射。
		if remote.slot>=0 and tick<4.0:
			var channel: StringName = remote.programme[remote.slot] # 失控时本次真实被按下的节目。
			var strength := smoothstep(0.07,0.53,tick)*(1.0-smoothstep(3.61,4.0,tick)) # 放行下一块色片。
			relay = Vector3(1 if channel==&"knife" else 0,1 if channel==&"ice" else 0,1 if channel==&"cup" else 0)*strength
	_lights.set_shader_parameter(&"carousel",relay)
	_print.set_shader_parameter(&"carousel",relay)
	_print.set_shader_parameter(&"press",Vector4(litho,attack,quiet,slam))
	_lights.set_shader_parameter(&"sources",house.room.projector)
	_lights.set_shader_parameter(&"ripple",_ripple)
	_lights.set_shader_parameter(&"light",Vector4(attack,quiet,litho,slam))
	_lights.set_shader_parameter(&"baton",Vector4(music.beat,swing,music.meters.y,dance))
	_lights.set_shader_parameter(&"booth",Vector4(pin.x,pin.y,emit,spread))
	scrim.project(stage,self)
	gallery.cue(stage,self)
