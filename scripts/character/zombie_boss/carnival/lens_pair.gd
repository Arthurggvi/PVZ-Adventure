## 双机位同场直播。用可重复曝光的动作格、口型和透视记录翻车，内存中不截取战斗画面。
extends RefCounted

## 台上已经在播的三道片门。
const Relay := preload("res://scripts/adventure/carnival/relay.gd")
## 棋盘演员和摄影机使用同一份原画。
const Star := preload("res://scripts/character/zombie_boss/carnival/principal.gd")
## 本场原有的银幕和地面镜像。
var relay: Relay
## 正面追眼，反打追手。各自独立材质，不会篡改本体。
var lenses: Array[Star] = [Star.new(),Star.new()]
## 本体；台上主持人离开之后才开机。
var real: Star
## 后台保存的一次失误，24 格每秒，最多四秒。
var gag: Array[Array] = []
## 起点之后的拍摄时间。负数表示停止录入。
var record := -1.0
## 从负数切到零即开始一轮恶意重播。
var loop := -1.0
## -1 未拆屏，0 左或 1 右已拆。柜体缺席期间仍有可用的内部片源。
var torn := -1
## 她从左管里冲出的秒数，负数时尚未抬脚。
var heel := -1.0
## 退场时备用柜下坠的秒数。负数仍是空吊架，零点由舞监开闸。
var spare := -1.0
## 一拍落到卡座，下一拍给弹簧和显像管缓过来。
const FALL := 0.448
## 备用机恢复信号时故意续播摔倒。负数表示底片里没有那一格，只能播彩条。
var _seat := -1
## 尚未拔下时沿吊架拉扯的幅度，标量 0 到 1。
var yank := 0.0
## 拆卸方向。手和屏幕动作重合后才拔离吊架。
var side := 1
## 回放期间允许右机插入本人的暴怒反应。
var protest := false
## 由剧院指定的二阶段色。
var blood := false
## 特定动作需要中景容纳道具，例如多球抛接。
var wide := false
## 抛接的最高球顶。非零时中景上移，避免球顶出画。
var headroom := 0.0
## 导播的切向惯性，转身或移动时加入小幅跟拍延迟。
var _lag := Vector2.ZERO
## 实体眼心上一次的世界位置。
var _last := Vector2.INF
## 监视器近景刹那冲近，只在破防、重音或强拍触发。
var pop := 0.0
## 正在台下的表演道具。由当前动作按对应摄像机投影，空时只拍人。
var props: Callable
## 说话和同观众对峙时保留当前景别。撕屏和故障回放仍可接管信号。
var hold_shot := false
## 已经过的四拍小节。错过的换位不在句尾补切。
var _bar := -1
## 双屏对白期间维持原来的人脸方向。
var _swap := false
## 只剩一块屏幕时，是否改用被扯下那一侧的景别。
var _other_lens := false

## 接管 [param desk] 的两道片门，拍摄 [param artist]。无需额外视口。
func follow(desk: Relay, artist: Star) -> void:
	real = artist
	relay = desk
	relay._face.get_parent().add_child(lenses[0])
	relay._body.get_parent().add_child(lenses[1])
	relay.follow_floor = shoot

## 不把临时机位留给退场后的空屏。
func stop() -> void:
	relay.follow_floor = Callable()
	relay._face.show()
	for image: Star in lenses: # 独立唇片随本回合退场。
		image.hide()
		image.queue_free()
	props = Callable()

## 从一段新失误的前摇开始采样。
func roll() -> void:
	gag.clear()
	record = 0.0
	loop = -1.0

## 每个采样点只记动作、转角、体积、口型。高度通过脚底与眼睛还原，横向舞台移动只跟一小段。
func _capture() -> Array:
	return [real.pose,real.rotation,real.scale/real.unit,real.sound,real.mood,real.stressed,real.position]

## 只有右屏被砸过，才为替补机找回原来那次摔倒。以真正撞地的姿态为准，跳过半血片也能找得着。
func cue_spare() -> void:
	for frame: int in gag.size(): # 同一姿态有多格停顿，取第一格。
		if gag[frame][0]==&"pratfall1":
			_seat = frame
			return

## [param dt] 是一次实拍曝光的实秒。回放原速起，触地前慢下来，两块屏幕略错开一格。
func shoot(dt: float) -> void:
	relay._face.hide()
	relay._pounce.hide()
	relay._body.hide()
	relay._line.hide()
	if not is_instance_valid(real) or real.pose.is_empty():
		return
	var live := _capture() # 本体刚刚提交的口型和转角。
	if record>=0.0 and gag.size()<96:
		record += dt
		while gag.size()<mini(96,ceili(record*24.0)):
			gag.append(live)
	var gaze := real.to_global(real.eyes) # 世界眼心，忽略主相机剪辑。
	if _last.is_finite():
		_lag = (_lag+(_last-gaze)*0.31).limit_length(35.0)*exp(-9.0*dt)
	_last = gaze
	pop = move_toward(pop,0,dt*3.17)
	var down := relay.music.thump # 从实际鼓击读取，不用摇摆动画反推节拍。
	var bar := floori(relay.music.beat/4.0) # 换机只认新小节的第一格。
	if bar!=_bar:
		_bar = bar
		if not hold_shot:
			_other_lens = posmod(bar,2)==1
			if posmod(bar,2)==0:
				_swap = posmod(bar,4)==2
	for index: int in 2: # 装人像的片门在上，装手势的在下。
		var rerun := loop>=0.0 and not gag.is_empty() and not (index==0 and protest) # 吼叫先抢回一面。
		var take := live # 直播与重播共用镜头规格。
		var jumping := false # 摔到地面的两格跳切重演，第二次恰好停在观众笑声上。
		if index==torn and spare>=FALL and _seat>=0:
			# 刚插上电，缓存还在。一拍掉下来，下一拍停在她的表情上。
			rerun = true
			var delta := (spare-2.0*FALL)/FALL # 零点对齐重播里屁股着地的一格。
			var offset := floori(delta*(17.0 if delta<0.0 else 11.0)) # 加速坠落，稍稍放慢起身。
			take = gag[clampi(_seat+offset,0,gag.size()-1)]
		elif rerun:
			var length := float(gag.size()) # 实录格数，与显示帧率无关。
			var tick := fposmod(loop*25.0+index*1.5,length*1.36) # 最后约三分之一拍为倒带。
			jumping = tick>length
			var at := tick if not jumping else length-1.0-(tick-length)/0.36 # 手倒放收尾的失重感。
			take = gag[clampi(floori(at),0,gag.size()-1)]
		_frame(index,take,rerun,down)
		var flank := 1-index if _swap and torn<0 and not protest else index # 撕走的屏仍保留自己的片源。
		if torn>=0 and spare<0.0 and not rerun and not protest and flank!=torn and _other_lens:
			flank = torn
		var lens := relay._prisms[index] # 前景玻璃和倒影使用同一块材质。
		var letter := Relay.InputFilm.FACE if flank==0 else Relay.InputFilm.BODY # 片门编号。
		lens.set_shader_parameter(&"source",Relay.InputFilm.DEAD if relay.blackout else letter)
		lens.set_shader_parameter(&"push",1.055+0.038*down+0.132*pop if flank==0 else 1.035)
		lens.set_shader_parameter(&"swing",(-0.039 if index==0 else 0.047)*(0.73+pop))
		lens.set_shader_parameter(&"framing",Vector2.ZERO)
		lens.set_shader_parameter(&"volts",0.88 if jumping else relay.station.glitch)
		lens.set_shader_parameter(&"flood",(1.081+0.074*down+0.058*pop)*(1.08 if blood else 1.0))
		relay._watching[index] = false
		var cabinet := relay._fittings[index] # 保留原装吊架受鼓点影响的余震。
		if index==side and yank>0.0:
			cabinet.position += Vector2(-110.0*float(index*2-1)*yank,78.0*yank)
			cabinet.rotation += (0.249+sin(relay.station.clock*94.0)*0.026)*yank*float(index*2-1)
			cabinet.scale *= 1.0+0.17*yank
			cabinet.place(0.0,yank,Color("ff1025"))
		if index==torn and spare>=0.0:
			_hang_spare(cabinet,lens)
		else:
			cabinet.attached_to_rig(index!=torn)
		if index==0 and heel>=0.0 and heel<0.76:
			_spit(cabinet,lens)
		if blood or rerun:
			var dye := Color("fff4ca") if rerun else Color("ff0214") # 倒带打出米黄，红灯吃去其它杂色。
			relay._grounds[index].set_shader_parameter(&"ray_color",dye)
			relay._grounds[index].set_shader_parameter(&"base_color",Color("380003"))
	if loop>=0.0:
		loop += dt

## 左管把她吐回真实台面。以 [param cabinet] 反冲，落在 [param lens] 上的鞋印在玻璃上保留一拍多。
func _spit(cabinet: Relay.Cabinet, lens: ShaderMaterial) -> void:
	var shake := exp(-6.0*heel)*sin(19.6*heel) # 重心在第一下缩到玻璃里面，然后往外一弹。
	cabinet.scale *= 1.0-0.172*shake
	cabinet.rotation -= 0.155*shake
	cabinet.position += Vector2(-47.0,9.0)*shake
	cabinet.place(0.0,0.19+absf(shake),Color("ffa66b"))
	lens.set_shader_parameter(&"source",Relay.InputFilm.HEEL)
	lens.set_shader_parameter(&"breach",Vector2(0.91+0.108*shake,heel))
	lens.set_shader_parameter(&"volts",0.19*(1.0-smoothstep(0.0,0.12,heel)))
	lens.set_shader_parameter(&"flood",1.06)
	lens.set_shader_parameter(&"swing",0.0)
	lens.set_shader_parameter(&"push",1.0)

## 在 [param cabinet] 的吊点放下备用屏，实际转动机身与倒影。[param lens] 先出测试彩条，卡入时恢复信号。
func _hang_spare(cabinet: Relay.Cabinet, lens: ShaderMaterial) -> void:
	var drop := minf(1.0,spare/FALL) # 自由下落时位移按时间平方变化。
	var gap := 1.0-drop*drop # 到限位器还剩的距离比例。
	var contact := maxf(0.0,spare-FALL) # 卡入后的秒数。
	var kick := exp(-9.3*contact) # 两根吊索回弹后迅速绷紧。
	var tilt := sin(contact*29.0)*kick # 靠右的吊索先拉直，屏底绕中心摆回。
	cabinet.attached_to_rig(true)
	cabinet.position += Vector2(29.0*gap,-412.0*gap-29.0*absf(tilt))
	cabinet.rotation += -0.144*gap+0.139*tilt
	cabinet.place(0.0,0.34 if gap>0 else 0.3+0.97*kick,Color("ffab76"))
	lens.set_shader_parameter(&"source",Relay.InputFilm.BARS if gap>0.0 or _seat<0 else Relay.InputFilm.BODY)
	lens.set_shader_parameter(&"swing",0.0)
	lens.set_shader_parameter(&"push",1.0)
	lens.set_shader_parameter(&"volts",0.16 if gap>0.0 else kick*0.84)
	lens.set_shader_parameter(&"flood",0.71 if gap>0.0 else 1.19+0.29*kick)

## [param index] 是片门，[param take] 是这一格。[param rerun] 关闭追赶惯性，[param down] 给手势一点摇臂运动。
func _frame(index: int, take: Array, rerun: bool, down: float) -> void:
	var image := lenses[index] # 对眼神只跟九成，猫腰时帽子能进入画幅。
	var shape: Vector2 = take[2] # 本体的预备、压扁与伸展。
	var near := index==0 # 近机保留眼和下颌，不跟全身缩小。
	var size := 1090.0 if near else (maxf(210.0,328.0-headroom) if wide or rerun else 486.0) # 对应 540×220 的片门。
	var tilt: float = take[1] # 只在旋转动作中带动镜头。
	var key: StringName = take[0] # 机位对不同原画的头身关系留出空间。
	if key in [&"bounds4",&"outrun1",&"outrun2"]:
		size *= 0.79
	image.expose(key,Vector2.ZERO,size,tilt,shape)
	image.speak(take[3],take[4],take[5])
	image.light(0.38+0.37*down)
	var eye := image.eyes # 局部眼心下移少许，嘴和头饰分留上下余量。
	var local := eye if near else eye.lerp(Vector2(0,-0.34*size/image.unit),0.21) # 远机取到第二颗纽扣。
	var center := Vector2(270,89) if near else Vector2(267,134) # 头肩的水平偏置有限。
	if wide and not near and not rerun:
		center.y = 150+headroom*0.28
	if not rerun:
		center += _lag*(0.55 if near else 0.34)
	elif not near:
		var source: Vector2 = take[6] # 重播保留角色明显的上下坠落。
		center.y += 21.0+clampf(source.y*0.37,-54.0,0.0)
		if spare>=FALL:
			center.y -= 45.0*smoothstep(FALL,1.93*FALL,spare) # 把靴跟一起留进最后那格摔坐的画面。
	image.position = center-(local*image.scale).rotated(tilt)
	image.visible = not relay.blackout
	if props.is_valid():
		props.call(image,rerun)
