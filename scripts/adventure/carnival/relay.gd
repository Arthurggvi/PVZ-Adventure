## 两部吊挂银幕共用一个离屏画布，三条片门分别记录机关、脸部和持麦全身。
## 灯光、台上表演和战斗都有自己的时钟，切换镜头不会再启动一次演员或节目。
extends Node2D

## 指挥谱只依赖唱针，也可由各画层共享。
const Rhythm := preload("res://scripts/adventure/carnival/rhythm.gd")
## 现场摄像机和备用机都直接挂到屏柜玻璃上。
const Alley := preload("res://scripts/adventure/carnival/corridor.gd")

## 带侧板与地面倒影的空间屏。
const Cabinet := preload("res://scripts/adventure/carnival/cabinet.gd")
## 吊架、台口和出手原点。
const Plan := preload("res://scripts/adventure/carnival/stage_plan.gd")
## 战斗场地由同一台板资源决定。
const Deck := preload("res://scripts/adventure/carnival/deck.gd")
## 母带类型。
const Feed := preload("res://scripts/adventure/carnival/telecast.gd")
## 脸与实景各有一套独立发音片。
const Performer := preload("res://scripts/adventure/carnival/performer.gd")
## 画板和灯带。
const Art := preload("res://scripts/adventure/carnival/scenery.gd")
## 前三张是偷看、憋住、笑崩。索引 3 的咬牙照还用于压轴的贴脸镜头。
var _laugh: Array[Texture2D] = [
	load("res://assets/adventure/carnival/rush/peekaboo.webp") as Texture2D,
	load("res://assets/adventure/carnival/rush/dam.webp") as Texture2D,
	load("res://assets/adventure/carnival/rush/bites.webp") as Texture2D,
	load("res://assets/adventure/carnival/rush/seethe.webp") as Texture2D,
	load("res://assets/adventure/carnival/rush/genuine.webp") as Texture2D,
	load("res://assets/adventure/carnival/rush/cheese.webp") as Texture2D,
	load("res://assets/adventure/carnival/rush/grimace.webp") as Texture2D,
	load("res://assets/adventure/carnival/rush/jethro.webp") as Texture2D,
]
## 演员的眼、靴与指尖共享同一张摄影表。缺省直视观众，抬手才把视线给灯。
const EYELINE := {
	&"sly1":1, &"sly2":1, &"sink4":1, &"pocket2":1, &"toe2":1, &"heel2":1,
	&"disco2":2, &"accent3":3, &"disco4":3, &"accent4":4,
	&"popquiz2":5, &"dare3":6, &"dare4":7,
}
## 转播信号在投影着色器里的输入编号。
enum InputFilm { PROGRAMME, FACE, BODY, EYE, CEL, DEAD, SPREAD, REPLAY, COUPLE, CARDIO, BARS, TUNNEL, COVER, DUCK, SHY, BANNED, OBITUARY, HEEL }

## 玻璃幕下的抢答键，未投票时隐去。
var ballot := preload("res://scripts/adventure/carnival/ballot.gd").new()
## 在大屏闪过第一个侧目以前取一次指针位置，整拍内不随鼠标抖动。
var _glance := 0
## 上一次取样的整拍，负千为正在拍别的节目。
var _glance_beat := -1000
## 本帧的舞蹈特写已经在第一片门就位。
var _dance_camera := false
## 台上的主持人。只借她的姿态和当前原画的登记表。
var actor: Performer
## 两柜扭蛋用相同的钟、不同的装填方式，分别投影在节目和人脸机位上。
var drum := preload("res://scripts/adventure/carnival/drum.gd").new()
## 飞出柜台、撞在右侧镜头上的几颗。
var spray := preload("res://scripts/adventure/carnival/drum.gd").new()
## 电视台的播控。屏幕外框从不切走。
var station: Feed
## 两台转播灯共用一卷短带，机位永远不包含自身的投影。
var tape := preload("res://scripts/adventure/carnival/instant_replay.gd").new()
## 主持人进入棋盘后，压轴戏接管两道原有片门。回放也只复用这块画布。
var follow_floor: Callable
## 相机架分离，暂停时最后一次曝光保留。
var _view := SubViewport.new()
## 两个机箱共用同一规格模型和各自的变换。
var _fittings: Array[Cabinet] = []
## 垂直吊轨在横向跟镜时打开的铰角。
var fold := 0.0
## 各自的棱镜和耦合器。
var _prisms: Array[ShaderMaterial] = []
## 高分辨率人脸反应。
var _face := Performer.new()
## 一下逼到镜头前的整张手绘颜艺。与普通脸共用第一台人像机，后排有机会把它录下来。
var _pounce := Performer.new()
## 带镜头畸变的特写装入人像通道。沿用片门画布，不增加实时视口。
var closeup := preload("res://scripts/adventure/carnival/shutter.gd").new()
## 零为常规播出，一为咬牙，二为张嘴崩溃。
var outrage := 0
## 现场剪入一张横宽银幕的原画。每格按当下动作重新登记。
var insert := false
## 在丑角剧场的左右眼上各系一条缎带，零到一表示系紧。
var tie := 0.0
## 顺风的相对强度。两侧吊架前后错开，预报冰雹时必须为零。
var draft := 0.0
## 跳舞、投掷、戴眼罩等动作特写。
var _body := Performer.new()
## 五人歌舞线使用全身摄影机的横幅，每场免去额外的三维视口。
var _line := preload("res://scripts/adventure/carnival/chorus_line.gd").new()
## 两个不同的光学底纹。
var _grounds: Array[ShaderMaterial] = []
## 无节目时的交叉剪辑在脚步上变镜。
var beat := 0.0
## 四拍舞句内部的实际拍，选卡景不使用这套大屏机位。
var dance_time := 0.0
## 全台共享的乐句和当拍分频。只读当前演出，不累加第二只节拍器。
var music: Rhythm
## 额外的导演命令，只对当前镜头生效。
var take: StringName
## 听诊时的拍相和停跳进度。只给深夜场两面监护仪读取。
var monitor := Vector2.ZERO
## 只有真胜利才在右柜换上后台机。渲染一次带玻璃破口的动态景深。
var passage: Alley
## 走廊的破洞半径、摄像机跟拍进度。
var escape := Vector2.ZERO
## 当前镜头内进度。
var u := 0.0
## 从脸的哪一边开始进攻。程序抽签不受相机随机数影响。
var foil := false
## 追光用的目光落点，单位是舞台像素。
var target := Vector2(800,620)
## 通电时的上一次投影，用来避免重复切底片。
var _last := [-1,-1]
## 和导播实际播出的眼神同步，节目占用一侧时不启动台唇。
var _watching: Array[bool] = [false,false]
## 落靴后启动的阻尼振动，实际秒数。
var _spring := 0.0
## 剩余的全屏凝视时长。
var stare := 0.0
## 让观众看清台词停顿，偶尔只能听见机器还在转。
var blackout := false
## 预览失焦、选角时或熄灯后不穿插舞台的随机切镜。
var on_set := false
## 假递麦和旋身的表情特写。
var _lastlaugh := load("res://assets/adventure/carnival/rush/lastlaugh.webp") as Texture2D
## 对掌和换脚的眼神特写。
var _eyeline := load("res://assets/adventure/carnival/rush/eyeline.webp") as Texture2D
## 突进时的笑脸。
var _howler := load("res://assets/adventure/carnival/rush/howler.webp") as Texture2D

## 建立 [param feed] 和 [param star] 的两个独立拍摄角度，独享画布随战斗释放。
## [param mount_point] 是本场单独的空间舞台。将片源放在它的子视口，先曝光表情和嘴形，再画玻璃与倒影。
func mount(feed: Feed, star: Performer, mount_point: Node) -> void:
	station = feed
	actor = star
	_view.name = &"ThreeGates"
	_view.size = Vector2i(1080,1320)
	_view.disable_3d = true
	_view.gui_disable_input = true
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	mount_point.add_child(_view)
	_view.canvas_transform = Transform2D(0,Vector2(2,2),0,Vector2.ZERO)
	for i: int in 3: # 不能让演员的头发越过片门，污染相邻画面。
		var port := Control.new() # 形状固定，所有摄影机只在自己的格子里取景。
		port.position = Vector2(0,i*220)
		port.size = Vector2(540,220)
		port.clip_contents = true
		port.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_view.add_child(port)
		if i==0:
			port.add_child(feed)
			drum.install(false)
			port.add_child(drum)
			continue
		var bg := ColorRect.new() # 脸部和身体可以来自不同底色。
		var gel := Art.gel(bg,preload("res://scripts/adventure/carnival/on_air.gdshader"),Rect2(Vector2.ZERO,port.size)) # 印刷底版。
		gel.set_shader_parameter(&"pole",Vector2(0.5,0.42))
		_grounds.append(gel)
		port.add_child(bg)
		port.add_child(_face if i==1 else _body)
		if i==1:
			_pounce.centered = true
			_pounce.material = null
			_pounce.hide()
			port.add_child(_pounce)
			closeup.position = Vector2.ZERO
			closeup.size = port.size
			port.add_child(closeup)
		else:
			_line.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			_line.hide()
			port.add_child(_line)
			spray.install(true)
			port.add_child(spray)
	for side: int in [-1,1]: # 同样的玻璃向消失点反折。
		var frame := Cabinet.new() # 同一副黑漆面板后面是有真实厚度的机箱。
		var lens := ShaderMaterial.new() # 台下设备没有第二份视口纹理。
		lens.shader = preload("res://scripts/adventure/carnival/splay.gdshader")
		lens.set_shader_parameter(&"flank",float(side))
		lens.set_shader_parameter(&"reel",_view.get_texture())
		lens.set_shader_parameter(&"retina",load("res://assets/adventure/carnival/rush/ogler.webp") as Texture2D)
		lens.set_shader_parameter(&"cel",_laugh[0])
		lens.set_shader_parameter(&"valentine",load("res://assets/adventure/carnival/rush/valentine.webp") as Texture2D)
		lens.set_shader_parameter(&"negative",load("res://assets/adventure/carnival/rush/negative.webp") as Texture2D)
		frame.hang(mount_point,side,lens)
		_fittings.append(frame)
		_prisms.append(lens)
	add_child(ballot)

## 带入 [param game] 正在使用的战斗画布和 [param deck] 的实际棋盘，左右屏收到同一卷底片。
func ringside(game: MainGameManager, deck: Deck) -> void:
	_view.get_parent().add_child(tape)
	tape.load_film(game,deck,_view)
	for lens: ShaderMaterial in _prisms: # 只在装上投影机时接线，换台仅传入新的帧号。
		lens.set_shader_parameter(&"tape",tape.stock.get_texture())

## 只有赢下本局才需要这台机器。先曝光空镜，避免撞到屏幕的第一格为黑。
func backstage() -> void:
	if is_instance_valid(passage):
		return
	passage = Alley.new()
	_view.get_parent().add_child(passage)
	_prisms[1].set_shader_parameter(&"backstage",passage.get_texture())

## 完整停机，尤其不能把上一句打断时的换台指令留给下一幕。
func reset() -> void:
	if is_instance_valid(passage):
		_prisms[1].set_shader_parameter(&"backstage",null)
		passage.queue_free()
		passage = null
	ballot.close()
	tape.reset()
	_line.clear()
	_glance_beat = -1000
	_dance_camera = false
	closeup.clear()
	outrage = 0
	insert = false
	tie = 0.0
	draft = 0.0
	take = &""
	stare = 0.0
	beat = 0.0
	blackout = false
	_spring = 0.0
	u = 0.0

## 摄影师拍到一张扁幅反应。按 [param sheet] 上的 [param tile] 取景，横竖各 [param layout] 格。
## [param tilt] 随镜头给出轻微倾斜，四边各留三像素防串格。
func expose_insert(sheet: Texture2D, tile: int, layout := Vector2i(2,2), tilt := 0.008) -> void:
	insert = true
	_plate(sheet,tile,layout,tilt)

## 把 [param sheet] 按 [param layout] 划格，显示第 [param tile] 格。镜头倾角 [param tilt] 用弧度。
## 备用眼神和节目共用这一片门。眼神不占用插播信号，抢切时方便直接交还。
func _plate(sheet: Texture2D, tile: int, layout: Vector2i, tilt: float) -> void:
	_pounce.material = null
	_pounce.texture = sheet
	var cell := sheet.get_size()/Vector2(layout) # 从左上算起，行优先。
	_pounce.region_enabled = true
	_pounce.region_rect = Rect2(Vector2(tile%layout.x,floorf(float(tile)/layout.x))*cell,cell).grow(-3.0)
	_pounce.scale = Vector2.ONE*maxf(553.0/(cell.x-6),231.0/(cell.y-6))
	_pounce.position = Vector2(270,110)
	_pounce.rotation = tilt

## 为刚放入的特写登记实际唇心。[param spot] 是整张画上的像素位置和口线遮盖半径，
## [param span] 是印刷嘴片宽度，[param tilt] 为嘴角角度，[param mood] 和 [param vowel] 取自台上表情与口型。
func voice_insert(spot: Vector4, span: float, tilt: float, mood: int, vowel: int) -> void:
	_pounce.insert(spot,span,tilt)
	_pounce.speak(vowel,mood)

## [param force] 是脚步或故障导致的机械冲量，叠加时保持上限。
func jolt(force: float) -> void:
	_spring = maxf(_spring,clampf(force,0,1.6))

## 无词舞句按整次手势切表情，同一只手落到眼前才换指形。眼神的停顿长于身体的过渡画。
## [param t] 从每句起跳的预备拍算起，返回对应特写号，负数表示仍用常备近景。
func _mug(t: float) -> int:
	match music.shot:
		&"hop":
			if t<0.9:
				return -1
			if t<1.71:
				return 0
			if t<2.35:
				return 1
			return 2 if t<2.84 else 3
		&"pivot":
			if t<0.86:
				return 4
			if t<1.83:
				return 5
			if t<2.31:
				return 6
			if t<2.62:
				return 7
			return 10 if t<3.61 else 1
		&"feint",&"gotcha":
			if t<0.66:
				return 2
			if t<1.41:
				return 3
			if t<2.05:
				return 8
			var early := music.shot==&"gotcha" # 观众靠过来，先看一眼再抢回银麦。
			if t<(2.5 if early else 2.69):
				return 9
			if early:
				return 10 if t<3.84 else 1
			return 10 if t<3.2 else 11
	return -1

## 近景跟着脚步，保留眼皮一两格的停顿。只在每八拍的第六拍瞄一眼玩家。
## [param mark] 是以靴跟中点为原点的唇线，用来把换重心的位移留在玻璃里。
func _look(mark: Vector2) -> void:
	var tile := _mug(dance_time) # 蹦跳时的手势和眼神来自同一套画。
	if tile>=0:
		_plate(_lastlaugh,tile,Vector2i(2,6),0.0)
		_pounce.position += Vector2(-12.0+mark.x*0.18,-4.0)
		return
	var count := floori(beat) # 选卡时也可用同一时钟。
	if count!=_glance_beat:
		_glance_beat = count
		_glance = 0
		if count%8==5 and music.shot not in [&"answer",&"point",&"shoes"]:
			_glance = 2 if target.x<665 else (3 if target.x>935 else 0)
	var eye: int = EYELINE.get(actor.pose,_glance) # 侧目的原画不能盖过眨眼和递话筒。
	_plate(_eyeline,eye,Vector2i(2,4),0.0)
	_pounce.position += Vector2(-15.0+mark.x*0.43,clampf((mark.y+463.0)*0.23,-3.5,3.5))

## 第二片门只拍台上实际的同一格。脚跟和瞳孔各有景别，强拍不必靠放大整个人来读清。
## [param mark] 沿用全身原画的坐标，镜头的走位也从这一拍的换重心取得。
func _dance_shot(mark: Vector2) -> void:
	match music.shot:
		&"hop", &"pivot", &"feint", &"gotcha":
			# 转身时让出燕尾和两只袖子。抢银麦才突然切近，目线锁在玻璃的上半幅。
			var t := dance_time # 所有位移沿用本句的小数拍。
			var shift := actor.position-Plan.MARK # 与台上的真实起落同步，保留两次起跳的高度差。
			var zoom := 0.0 # 起跳时看胸像，递麦、揭穿骗局时各有一次近切。
			var center := Vector2(270.0,105.0) # 近镜里既留手掌也留眼神。
			if music.shot==&"pivot":
				zoom = smoothstep(2.84,3.06,t)*(1.0-smoothstep(3.64,3.94,t))
				center.x = 259.0
			elif music.shot in [&"feint",&"gotcha"]:
				zoom = smoothstep(1.61,1.97,t)*(1.0-smoothstep(2.45,2.78,t))
				center = Vector2(308.0,119.0)
				if music.shot==&"gotcha" and t>=3.31:
					zoom = smoothstep(3.31,3.58,t)
					center = Vector2(252.0,122.0)
			var wide := Vector2(270.0,347.0)+shift*0.66 # 把发梢、帽尖和手留在 540×220 的横画幅里。
			_body.scale = Vector2.ONE*_body.unit*(0.542+0.507*zoom)
			_body.position = wide.lerp(center-mark*_body.scale,zoom)
		&"shoes":
			var t := fposmod(beat,2.0) # 一次提膝、前踢、点跟。
			var toward := smoothstep(0.63,1.0,t)*(1.0-smoothstep(1.46,1.73,t)) # 靴底冲向片门的两次推进。
			var side := 1.0 if fposmod(beat,4.0)<2.0 else -1.0 # 两只靴子不作镜像。
			var lift := smoothstep(0.42,0.94,t)*(1.0-smoothstep(1.45,1.62,t)) # 落靴前先压低镜头，不能切掉鞋跟。
			_body.scale = Vector2.ONE*_body.unit*(0.76+0.11*toward)
			_body.position = Vector2(270.0+94.0*side*toward,189.0+124.0*lift)
		&"point":
			# 先留足手臂的对角线，最后一指到观众面前才推上来。
			var t := fposmod(beat,4.0) # 最后一拍同时眨眼。
			var reach := smoothstep(2.85,3.01,t)*(1.0-smoothstep(3.45,3.86,t)) # 点向镜头时切一档焦段。
			var down := smoothstep(1.65,2.0,t)-smoothstep(2.5,2.85,t) # 向下指时给袖子下面的指尖留白。
			_body.scale = Vector2.ONE*_body.unit*(0.565+0.562*reach)
			_body.position = Vector2(251,381.0-37.0*down).lerp(Vector2(270,115)-(mark+Vector2(20,25))*_body.scale,reach)
		&"answer":
			var hand := actor.pose in [&"dare2",&"dare3",&"dare4"] # 麦头在画面左侧，话筒和眼神应同时读得到。
			_body.scale = Vector2.ONE*_body.unit*(1.1 if hand else 0.92)
			_body.position = Vector2(321 if hand else 284,114)-mark*_body.scale
		_:
			# 普通舞步不追唇心，保留肩线和抬膝的真实高度差。
			_body.scale = Vector2.ONE*_body.unit*0.719
			_body.position = Vector2(270,411)

## [param dt] 为演出增量，[param expression] 是眼神，[param mouth] 是共用口部曝光。
## [param shift] 是左屏导轨伸出距离，[param shake] 是被拍击后的衰减量，[param flash] 是台上的爆点。
func project(dt: float, expression: int, mouth: int, shift: float, shake: float, flash: float) -> void:
	_spring = move_toward(_spring,0.0,dt*3.91)
	stare = maxf(0.0,stare-dt)
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	var clock := station.clock # 唯一曝光秒表。
	var tick := floori(clock*24.0) # 极端姿势保持一格或两格。
	var blink := Feed.blink(clock) # 眨眼在实景与特写间同步。
	var jump := clampf((Plan.MARK.y-actor.position.y)/62.0,0,1) # 脚跟高度引起的摇臂偏移。
	var hit := minf(1.0,_spring+flash*2.3+music.thump*0.38+music.bloom*0.85) # 舞台电网响应。
	var mode := station.channel # 选择片源不改变节目。
	ballot.advance(dt)
	drum.advance(dt,mode,station.count)
	spray.advance(dt,mode,station.count)
	var early := mode in [&"live",&"late"] and not on_set # 片头、谢幕有独立的导播。
	var accent := station.accent # 独立表情插帧。
	var arms := expression>=24 or expression in [15,16] # 道具特写以原画形状为先。
	var live_face := 1 if expression==0 and blink else expression # 同一时刻闭眼。
	_dance_camera = early and music.dancing and take.is_empty() and outrage==0 and not insert and mouth==0 and not actor.pose.is_empty() and Performer.Drawings.POSES[actor.pose][0] in [Performer.DANCE_SHEET,Performer.REVUE_SHEET]
	_pounce.visible = outrage>0 or insert or _dance_camera
	if not _dance_camera:
		_glance_beat = -1000
	if outrage>0:
		_pounce.material = null
		_pounce.region_enabled = false
		var clench := outrage==1 # 闭口原画的下颌和眼睛比喊叫那张挤得更近。
		_pounce.texture = _laugh[3] if clench else _howler
		_pounce.scale = Vector2.ONE*(0.34 if clench else 0.331)
		_pounce.position = Vector2(270,47 if clench else 67)
		_pounce.rotation = -0.029 if clench else 0.016
	_face.portrait(live_face,accent)
	_face.speak(mouth,expression)
	var special := _face.face>=18 and _face.face<24 # 夸张瞬间用完整表情，不涂掉原画的嘴。
	var size := (0.845 if arms else 0.91) if not special else 0.792 # 原画能在玻璃里留下合适的两侧留白。
	var camera_zoom := clampf(station.zoom,1.0,1.32) # 更近的镜头独立冲出银幕。
	_face.scale = Vector2.ONE*size*camera_zoom
	_face.position = Vector2(257,110-17*(camera_zoom-1.0))
	if live_face in [8,9,11,12,16,24,26,27,29] and not special:
		_face.position.y -= 18
	if accent and live_face in [6,10,28]:
		_face.position.y += [1.0,-6.0,-4.0,2.0][floori(tick*0.5)%4]
	if not actor.pose.is_empty():
		_body.body(actor.pose,610)
		_body.speak(mouth,expression,accent)
		var cel: Array = Performer.Drawings.POSES[actor.pose] # 摄影师以唇心构图，抬手起跳时让道具进入画幅。
		var lips: Vector4 = cel[4] # 局部坐标。
		var center := Vector2(lips.x,lips.y) if lips.z>0 or cel[0]>=9 else Vector2(_body.region_rect.size.x*0.5,_body.region_rect.size.y*0.187) # 背身看领口。
		_body.rotation = actor.rotation
		_body.scale = Vector2.ONE*_body.unit*(1.03 if arms else (0.928 if early and music.dancing else 1.25))
		if _dance_camera:
			_look(_body.offset+center)
			_dance_shot(_body.offset+center)
		else:
			_body.position = Vector2(272,112-jump*21 if early and music.dancing else 129-jump*17)-((_body.offset+center)*_body.scale).rotated(_body.rotation)
		if take==&"mascot":
			_body.scale = Vector2.ONE*_body.unit*0.572
			_body.position = Vector2(269,68-13*jump)-((_body.offset+center)*_body.scale).rotated(_body.rotation)
	var parade := early and take.is_empty() and not arms and music.dancing and music.shot==&"steps" # 群舞只在小鼓与对答段登场。
	_line.project(actor,clock,beat,foil,parade or take==&"parade",music)
	_body.visible = actor.visible and not _line.visible
	var ruby := station.late or mode in [&"knife",&"luck",&"award",&"win"] # 墨色与亮色成对换灯。
	var wake := mode in [&"wreath",&"wake"] # 追悼会的两屏一同停色。
	for i: int in 2: # 端口零是左侧。
		var pink := ruby or music.filter not in [&"jade",&"moon"] # 两台投影属于同一幅面，固定主色。
		var dye := Color("fb043c") if pink else Color("04c6cb") # 背光滤片。
		if station.late and music.filter in [&"ruby",&"moon"]:
			dye = Color("9234fd")
		if station.late and music.filter==&"jade":
			dye = Color("74d838")
		var ground := _grounds[i] # 直播的底纹，不能压进角色线条。
		ground.set_shader_parameter(&"base_color",Color("120a1d") if wake else (Color("37031b") if pink else Color("02152a")))
		ground.set_shader_parameter(&"ray_color",Color("6a7790") if wake else dye)
		ground.set_shader_parameter(&"late",float(pink))
		ground.set_shader_parameter(&"mode",3 if wake else 0)
		ground.set_shader_parameter(&"clock",music.beat if music.live else clock*2.0)
		ground.set_shader_parameter(&"pressure",music.thump*0.55+music.bloom*0.45)
		var side := i*2-1 # 水平朝向。
		var left := i==0 # 机械拍打只在左侧发生。
		var mount_point := Plan.HINGE+Vector2(side*Plan.SPAN,0) # 静态吊点。
		var frame := _fittings[i] # 机身和地面镜像同动。
		var impulse := sin(22.0*_spring)*_spring*(0.56 if early else 1.0) # 悬吊组件的阻尼回弹。
		var moving := mode not in [&"forecast",&"knife",&"blank",&"solo"] and not blackout and not ballot.visible # 预警期和投票期锁定屏幕。
		if left:
			mount_point.x += shift
			mount_point += Vector2(sin(clock*115)*14.0,cos(clock*81)*11.0)*shake
		frame.position = mount_point+Vector2(side*impulse*4,5.6*impulse-7*jump if early else 0) if moving else mount_point
		frame.rotation = side*(impulse*0.026 if moving else 0.0)+shake*(0.14 if left else -0.051)*sin(clock*102.0)
		frame.scale = Vector2.ONE
		if draft>0.0 and mode==&"forecast" and station.forecast==&"wind":
			var swing := draft*(0.79+0.21*cos(clock*12.1+side*1.29)) # 两个旋转点在箱壳上方，因此下沿先向左抬起。
			frame.position += Vector2(-48*swing,-29*swing)
			frame.rotation += (0.066+side*0.049)*swing
			frame.scale.x *= 1.0-0.061*swing
			frame.scale.y *= 1.0-0.065*swing
		var mat := _prisms[i] # 物理银幕材质。
		mat.set_shader_parameter(&"clock",clock)
		mat.set_shader_parameter(&"volts",station.glitch)
		var lost := ballot.visible and ballot.choice==-side # 未中选的机位。
		var bright := 1.0 # 小段暗场穿插在常态直播，机关画面和字幕不参与。
		if early and music.dancing and take.is_empty():
			bright = 0.87+0.092*music.thump+0.119*music.bloom-0.52*music.hush
			if music.caesura:
				bright = 0.19
		bright *= 1.0-0.99*smoothstep(0.0,0.29,music.lift)
		mat.set_shader_parameter(&"flood",0.33 if mode==&"blank" else (0.285 if lost else bright))
		frame.place(fold,hit,dye)
		frame.raise_lid(music)
		mat.set_shader_parameter(&"gaze",((target-mount_point)/Vector2(730,565)).clamp(Vector2(-1.0,-0.83),Vector2(1.0,1.0)))
		mat.set_shader_parameter(&"knot",tie)
		mat.set_shader_parameter(&"lid",1.0 if blink and not on_set else 0.0)
		_cut(i,expression,early,arms)
	if follow_floor.is_valid():
		follow_floor.call(dt)

## 只有导演点名的吞咬、双屏挤脸、过场镜头和主曲的整段落拍能牵动台口。
## 单纯瞥人、等观众回答、回放卷暂时没画面，都只用眼睛。
func calls_for_grin() -> bool:
	if not (_watching[0] and _watching[1]):
		return false
	if on_set or take in [&"bite",&"teeth",&"wilt",&"clench",&"quiver"]:
		return true
	return take.is_empty() and music.dancing and music.shot==&"hunt"

## [param i] 指左、右银幕，[param expression] 和 [param arms] 决定能否切去动作或眼部。
## [param early] 表示开放舞台可以跟舞点切机，不包含剧情、结算和节目机关。
func _cut(i: int, expression: int, early: bool, arms: bool) -> void:
	var left := i==0 # 机关和嘉宾名牌各占一边。
	var primary := left!=foil # 直播反打会交换机位。
	var mode := station.channel # 重要机关永远优先。
	var f := InputFilm.FACE if primary else InputFilm.BODY # 一台跟脸，一台看手。
	var roll := 0.0 # 左右机位的地平线倾斜。
	var zoom := 1.0 # 只给拥有取景余量的机位推镜。
	var pan := Vector2.ZERO # 角色和眼睛不对称，故可独立横移。
	var art := 0 # 选用的撞镜原画。
	var lock := false # 预警、结果、剪辑不能抢走相应的画面。
	if mode==&"blank" or blackout:
		f = InputFilm.DEAD
		lock = true
	elif ballot.visible:
		f = InputFilm.CEL
		art = 3+i
		lock = true
	elif mode==&"knockoff":
		f = InputFilm.PROGRAMME if left else InputFilm.BODY
		lock = true
	elif mode==&"solo":
		f = InputFilm.FACE if left else InputFilm.DEAD
		zoom = 1.12
		lock = true
	elif mode==&"bars":
		f = InputFilm.PROGRAMME
		lock = true
	elif mode==&"knife" and expression==15 and take!=&"hunt":
		f = InputFilm.FACE if left else InputFilm.BODY
		lock = true
	elif mode==&"open" and not station.guest_card.is_empty():
		f = InputFilm.FACE if left else InputFilm.PROGRAMME
		lock = true
	elif mode==&"rose" and left and tape.transmitting():
		f = InputFilm.COUPLE
		lock = true
	elif take==&"witness":
		f = InputFilm.REPLAY if left and tape.transmitting() else InputFilm.EYE
		lock = true
	elif take==&"honor" and tape.transmitting():
		f = InputFilm.PROGRAMME if left else InputFilm.REPLAY
		lock = true
	elif mode in [&"award",&"corpse",&"laureate",&"nominees"]:
		f = InputFilm.PROGRAMME if left else InputFilm.FACE
		lock = left
	elif mode in [&"wreath",&"slot",&"forecast",&"count",&"hopper",&"chute",&"history",&"bulletin",&"wire",&"ledger",&"phone"]:
		f = InputFilm.PROGRAMME if left else InputFilm.FACE
		lock = left
	elif take in [&"mistaken",&"paired"]:
		f = InputFilm.REPLAY if take==&"mistaken" and left and tape.ready_to_air() else InputFilm.OBITUARY
		lock = true
	elif take==&"outtake" and tape.ready_to_air():
		f = InputFilm.REPLAY if left else InputFilm.BODY
		lock = true
	elif take in [&"review",&"echo",&"boomerang"] and tape.ready_to_air():
		if left or take==&"echo":
			f = InputFilm.REPLAY
		else:
			f = InputFilm.EYE if take==&"boomerang" else InputFilm.FACE
			zoom = 1.23
		lock = true
	elif mode==&"news" and not station._bulletin.is_empty() and station.age<0.94:
		f = InputFilm.PROGRAMME if left else InputFilm.FACE
		lock = left
	elif early and not arms:
		if stare>0:
			f = InputFilm.EYE
		elif music.dancing:
			match music.shot:
				&"hunt": f = InputFilm.EYE
				&"watch": f = InputFilm.EYE if primary else InputFilm.BODY
				&"hop",&"feint",&"gotcha",&"answer": f = InputFilm.BODY if left else InputFilm.FACE
				&"pivot": f = InputFilm.FACE if left else InputFilm.BODY
				&"point": f = InputFilm.BODY if not left else InputFilm.FACE
				&"shoes": f = InputFilm.BODY if left else InputFilm.FACE
				&"aside": f = InputFilm.FACE if primary else InputFilm.EYE
				&"wide":
					f = InputFilm.SPREAD
					art = [0,1,1,2][posmod(music.step,4)]
		# 群舞与普通直播使用同样的片门，由摄像机内的换景机关接管全身。
	if not lock and not take.is_empty():
		match take:
			&"shut": f = InputFilm.DEAD
			&"pulse": f = InputFilm.CARDIO
			&"bars": f = InputFilm.BARS
			&"taboo",&"toy",&"blush":
				f = InputFilm.BODY if left else InputFilm.COVER
				if not left:
					art = 7
					if take!=&"taboo":
						f = InputFilm.SHY if take==&"blush" else InputFilm.DUCK
			&"banned":
				f = InputFilm.BANNED if left or u>0.5 else InputFilm.BODY
			&"bolt": f = InputFilm.DEAD if left else InputFilm.TUNNEL
			&"portrait":
				# 右屏看脸，左屏保留动作。节目占着左屏时沿用锁定的道具画面。
				f = InputFilm.BODY if left else InputFilm.FACE
			&"clench",&"quiver":
				f = InputFilm.FACE
				zoom = 1.024 if not left else 1.12
			&"hunt",&"bite": f = InputFilm.EYE
			&"parade": f = InputFilm.BODY
			&"stunt":
				f = InputFilm.FACE if left and insert else InputFilm.BODY
				zoom = (1.024 if insert else 1.31) if left else 1.04
				pan = Vector2(0.0 if left else 0.035,0.0)
			&"mascot":
				f = InputFilm.FACE if left else InputFilm.BODY
				zoom = 1.014 if left else 1.0
			&"recoil":
				f = InputFilm.FACE if primary else InputFilm.BODY
				zoom = 1.35 if primary else 1.22
			&"mock": f = InputFilm.CEL if primary else InputFilm.FACE
			&"double":
				f = InputFilm.SPREAD
				art = 0 if u<0.47 else (1 if u<0.61 else 2)
			&"teeth",&"wilt":
				# 每片玻璃截原画的一只眼，笑意垮掉时不换构图。
				f = InputFilm.SPREAD
				art = 5 if take==&"teeth" else 6
				pan = Vector2(0.204 if left else -0.204,0.074)
			&"scream":
				f = InputFilm.CEL if left else InputFilm.EYE
				art = 1 if u<0.22 else 2
			&"jab":
				f = InputFilm.BODY if left else InputFilm.FACE
				zoom = 1.0 if left else 1.22
			&"peep":
				f = InputFilm.EYE if primary else InputFilm.FACE
			&"aside":
				# 留给小声吐槽的正反打，不让同一张脸在两台电视上重复推近。
				f = InputFilm.BODY if left else InputFilm.FACE
				zoom = 1.0 if left else 1.06
	if f==InputFilm.BODY and take==&"mascot":
		roll = 0.058 if left else -0.061
	elif f==InputFilm.BODY and _line.visible:
		roll = -0.012 if left else 0.012
	elif f==InputFilm.BODY and _dance_camera:
		var emphatic := music.shot in [&"point",&"shoes"] # 动作大时给指尖和靴底留活动范围。
		roll = (-0.034 if left else 0.034) if emphatic else 0.0
		zoom = 1.02 if emphatic else 1.0
	elif f==InputFilm.BODY and take in [&"aside",&"portrait",&"jab"]:
		roll = -0.034 if left else 0.034
	elif f==InputFilm.BODY:
		roll = -0.145 if left else 0.141
		zoom = maxf(zoom,1.14)
	elif f==InputFilm.FACE and _dance_camera:
		zoom = 1.007+music.thump*0.013
		pan.y = 0.039 if music.shot in [&"hop",&"pivot",&"feint",&"gotcha"] else 0.049
	elif f==InputFilm.FACE:
		zoom = maxf(zoom,1.02 if arms or insert or closeup.visible else 1.08)
		roll = (0.061 if left else -0.059) if zoom>1.06 else 0.0
	elif f==InputFilm.CEL:
		zoom = 1.05
		roll = -0.07 if primary else 0.09
		pan = Vector2(0,0.029)
	elif f==InputFilm.SPREAD:
		zoom = 1.27 if art>=5 else 1.02
	_watching[i] = f==InputFilm.EYE or (f==InputFilm.SPREAD and art>=5) or (f==InputFilm.FACE and take in [&"clench",&"quiver"])
	var lens := _prisms[i] # 透视和玻璃亮度由台上材质合成。
	if f in [InputFilm.REPLAY,InputFilm.COUPLE]:
		tape.project(i,lens)
	if f==InputFilm.TUNNEL:
		lens.set_shader_parameter(&"breach",escape)
	if f==InputFilm.CARDIO:
		lens.set_shader_parameter(&"monitor",monitor)
	lens.set_shader_parameter(&"source",f)
	lens.set_shader_parameter(&"swing",roll)
	lens.set_shader_parameter(&"push",zoom)
	lens.set_shader_parameter(&"framing",pan)
	if art!=_last[i]:
		lens.set_shader_parameter(&"cel",_laugh[art])
		_last[i] = art
