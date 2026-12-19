## 上层实体箱庭。底景、折面银幕、转播、接地的人物、追光、可对开的绒幕与包厢分别遮挡。
extends Node2D

## 金属、灯泡和道具的统一画笔。
const Art := preload("res://scripts/adventure/carnival/scenery.gd")
## 后方拱门到圆台的实际站位。
const Plan := preload("res://scripts/adventure/carnival/stage_plan.gd")
## 双开的落地幕。
var _cloth := load("res://assets/adventure/carnival/house/curtain.webp") as Texture2D
## 两台摄影机共用眨眼的时刻。
const Telecast := preload("res://scripts/adventure/carnival/telecast.gd")
## 纵深摄影棚。实体舞台按当前镜头的视锥取景。
var room := preload("res://scripts/adventure/carnival/opera.gd").new()
## 开幕镜头靠前的一排包厢。按摄影机角度放大，实战始终撤掉。
var loge := preload("res://scripts/adventure/carnival/loge.gd").new()
## 一组由吊杆、台车和三部摄像机组成的折面屏。
var relay := preload("res://scripts/adventure/carnival/relay.gd").new()
## 眼神对准观众时，台口也露出笑。
var grin := preload("res://scripts/adventure/carnival/playbill.gd").new()
## 反映当拍体态和前后关系的投影基点。
var _foot := Plan.MARK
## 本拍的等身透视比。始终与眼睛、嘴片共享同一个父变换。
var _ratio := 1.0
## 孔雀扇上的六位旁观者，藏在夜场帷幔与电视机之间。
var eyes := preload("res://scripts/adventure/carnival/iris.gd").new()
## 上下两层的木质舞台。
var deck := preload("res://scripts/adventure/carnival/deck.gd").new()
## 转播台，面积限定在灯框以内。
var screen := Telecast.new()
## 全身机位落脚在升降台。
var player := preload("res://scripts/adventure/carnival/performer.gd").new()
## 导播可用的一道活动布景，严格藏在卡槽、预警与第一路单位后。
var strip := preload("res://scripts/adventure/carnival/shutter.gd").new(true)
## 舞台常态原画的闭眼片，挂在人物局部坐标上。
var _lids := Sprite2D.new()
## 只在有人喊后台时从右方提词口升起。
var staff := preload("res://scripts/adventure/carnival/stagehand.gd").new()
## 包厢在战斗层之前，靠近侧幕时僵尸会从幕后走出来。
var stalls := preload("res://scripts/adventure/carnival/auditorium.gd").new()
## 机械台车和穿场物只在圆台所在的上层演出。
var trucks := preload("res://scripts/adventure/carnival/wings.gd").new()
## 跟随实景人物落地的阴影和台下的会场灯。
var _rig := Node2D.new()
## 绒幕布料与运动。
var _curtain := ColorRect.new()
## 常规顶光。压轴场的活动灯架接管时保留灯位和控制信号。
var beams := ColorRect.new()
## 台口追光。
var _lights: ShaderMaterial
## 棋盘压暗只发生在开场转景。
var _haze: ShaderMaterial
## 实灯、倒影和包厢的调光板。
var lamps := preload("res://scripts/adventure/carnival/lamps.gd").new()
## 全场时间。
var clock := 0.0
## 演员、幕间、羽扇和两路反光都读这一份分频和小节。
var music := preload("res://scripts/adventure/carnival/rhythm.gd").new()
## 中央主轴。只有拍打机箱和下场等明确的动作才离开。
var x := Plan.MARK.x
## 本拍脚下的台阶、圆台或侧台地平线。离地高度另算。
var tread := Plan.MARK.y
## 靴底离开台面的高度。
var height := 0.0
## 主持人的实景站姿。
var posture: StringName = &"host"
## 同时给大屏换的表情。
var expression := 0
## 独立音节的嘴片。
var mouth := 0
## 普通、深夜两幕的色彩主题。
var late := false
## 开度为零时完全合拢。
var aperture := 1.0
## 舞台上空灯光的混合亮度。
var light := 1.0
## 主光颜色，节目结束后复位。
var key_color := Color("ffd68d")
## 一次短促拍照闪光的残余量。
var flash := 0.0
## 主持人下一拍的起始时间。
var _pose_age := 0.0
## 信号台受拍打的衰减时长。
var _shake := 0.0
## 电视机的短轨行程，零为直播台位，一为抽奖位。
var _truck := 0.0
## 剩余观众反应时间。
var _reaction := 0.0
## 演出期间控制下方画幅暗度。
var dim := 0.0
## 舞台偏移用于跺脚的震动，棋盘本身不动。
var impact := 0.0
## 发给摄像机和舞台的单次曝光。
var _last_step := -1
## 掌声灯上的灯带，表演完才复位。
var _bulbs := 0.0
## 选角册在前景悬挂，丑小狸让开它的顶部。
var _standby := false

## 使用 [param game] 的正式棋盘和前景层安装剧院；不复制战斗节点。
func build(game: MainGameManager) -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	deck.rake = game.game_para.board_definition
	relay.music = music
	lamps.music = music
	stalls.music = music
	eyes.music = music
	add_child(room)
	room.feathers(eyes)
	add_child(deck)
	var pool := ColorRect.new() # 仅作用于木板，不染植物、僵尸、卡片。
	_haze = Art.gel(pool,preload("res://scripts/adventure/carnival/deck_light.gdshader"),Rect2(0,379,1600,490))
	add_child(pool)
	add_child(deck.footlights)
	add_child(relay)
	relay.mount(screen,player,room.box)
	relay.ringside(game,deck)
	_rig.draw.connect(_mechanics)
	add_child(_rig)
	add_child(grin)
	add_child(staff)
	_lights = Art.gel(beams,preload("res://scripts/adventure/carnival/stage_light.gdshader"), Rect2(0,-208,1600,610))
	add_child(beams)
	lamps.patch(_lights,_haze,stalls)
	add_child(trucks)
	add_child(player)
	add_child(strip)
	_lids.texture = preload("res://assets/adventure/carnival/cast/lids.svg")
	_lids.scale = Vector2(0.5,0.5)
	_lids.hide()
	player.add_child(_lids)
	var fold := Art.gel(_curtain,preload("res://scripts/adventure/carnival/curtain.gdshader"),Rect2(0,-108,1600,483)) # 台口帷幕。
	fold.set_shader_parameter(&"velvet",_cloth)
	var proscenium := game.get_node(^"CanvasLayerFG") as CanvasLayer # 与棋盘同机位的台口前景。
	# 金穗要盖住离场未尽的第一排演员，避免续场暂停时头顶穿过闭幕。近处的侧幕仍压在大幕之前。
	proscenium.add_child(_curtain)
	stalls.texture_filter = texture_filter
	proscenium.add_child(stalls)
	loge.texture_filter = texture_filter
	loge.hide()
	proscenium.add_child(loge)
	change_set(false)
	advance(0)

## 换布景 [param after_hours]。普通演出不能借贴图颜色改变真正战斗阶段。
func change_set(after_hours: bool) -> void:
	late = after_hours
	eyes.visible = late
	stalls.late = late
	deck.late = late
	screen.late = late
	screen.tune(&"late" if late else &"live")
	_lights.set_shader_parameter(&"late",float(late))
	_haze.set_shader_parameter(&"late",float(late))
	deck.queue_redraw()
	room.change(late)
	queue_redraw()

## 根据 [param pose] 选择表演原画，[param face] 配合近景；不改变在台上的位置。
func cut(pose: StringName, face: int) -> void:
	if posture == pose and expression == face:
		return
	if posture != pose:
		_pose_age = 0.0
	posture = pose
	expression = face
	_last_step = -1

## [param show] 为真时转入选角景，开场前在闭幕下恢复正式台位。
func casting(show: bool) -> void:
	_standby = show
	x = Plan.MARK.x
	tread = Plan.MARK.y
	_last_step = -1
	if show:
		screen.tune(&"open")

## 用 [param cue] 点亮掌声灯、冷场或倒彩，保持 [param seconds] 秒。
func react(cue: StringName, seconds: float) -> void:
	stalls.chorus = cue
	stalls.age = 0.0
	_reaction = seconds
	_bulbs = seconds

## 玻璃和镜框一起受力，不摇整块种植板。
func slap() -> void:
	screen.glitch = 0.62
	relay.jolt(1.4)
	_shake = 0.47
	flash = 0.25

## 对局被打断时立刻脱开抽奖机棘爪，按原位开始叙事摄影；正常节目收场允许滑回。
func park() -> void:
	stalls.recall()
	relay.reset()
	grin.close()
	_shake = 0.0
	_truck = 0.0
	flash = 0.0
	impact = 0.0
	_last_step = -1

## 由同一 [param dt] 驱动表演；暂停时不会发生时钟自由漂移。
func advance(dt: float) -> void:
	clock += dt
	if late:
		eyes.expose(clock,aperture)
	staff.advance(dt)
	_pose_age += dt
	_reaction = maxf(0.0,_reaction-dt)
	_bulbs = maxf(0.0,_bulbs-dt)
	if _reaction <= 0 and stalls.chorus != &"":
		stalls.chorus = &""
	stalls.blind = relay.tie
	var step := floori(clock*24) # 足底位移和光束比姿态原画多一倍采样。
	if step != _last_step:
		_last_step = step
		stalls.clock = clock
		stalls.age += dt
		stalls.queue_redraw()
		_rig.queue_redraw()
		_expose_body()
	elif _reaction > 0:
		stalls.age += dt
	screen.expose(dt,clock,expression,mouth)
	_lids.visible = posture==&"host" and expression==0 and Telecast.blink(clock)
	if _lids.visible:
		_lids.position = player.offset+Vector2(150,99)
	player.speak(mouth,expression,screen.accent)
	_shake = maxf(0.0,_shake-dt)
	_truck = move_toward(_truck,float(screen.channel==&"slot"),dt*1.84)
	var shift := Plan.RUNOUT*smoothstep(0.0,1.0,_truck) # 机箱从两翼装置层探到台前。
	relay.project(dt,expression,mouth,shift,_shake,flash)
	var glare := relay.calls_for_grin() # 只有下颌确实接到指令时才连动瞳孔追光。
	grin.advance(dt,clock,glare,late,mouth,relay.take in [&"wilt",&"quiver"])
	screen.glitch = maxf(0.0,screen.glitch-dt*1.55)
	flash = maxf(0,flash-dt*1.95)
	impact = maxf(0,impact-dt*3.75)
	_lights.set_shader_parameter(&"clock",clock)
	_lights.set_shader_parameter(&"focus",_foot)
	_lights.set_shader_parameter(&"entrance",1.0-smoothstep(222,Plan.MARK.y,tread))
	_lights.set_shader_parameter(&"chorus",minf(_bulbs*2.0,1.0))
	var stroke := maxf(relay._spring,impact) # 踏步时的切光冲量。
	var leap := minf(1.0,height/69.0) # 光束张开程度。
	player.light((0.42+0.17*stroke+0.12*leap+0.2*music.thump+0.39*music.bloom)*light)
	_lights.set_shader_parameter(&"kick",stroke)
	_lights.set_shader_parameter(&"leap",leap)
	_lights.set_shader_parameter(&"iris",float(glare))
	_lights.set_shader_parameter(&"lip",grin._travel)
	_lights.set_shader_parameter(&"cold",float(screen.channel in [&"wreath",&"wake",&"bars"]))
	_lights.set_shader_parameter(&"hopper",float(screen.channel in [&"hopper",&"count",&"chute"]))
	var boards := Vector4(light,stroke,leap,minf(_bulbs*2.0,1.0)) # 沿同一台口投在上下层。
	lamps.focus(screen,glare,boards,music.aim)
	room.expose(music,lamps.tint)
	_lights.set_shader_parameter(&"sources",room.projector)
	_lights.set_shader_parameter(&"blackout",float(not player.visible and not relay.follow_floor.is_valid()))
	var glass := Vector4.ZERO # 有意关掉剧场电源后，只有回屏的电视继续发光。
	if screen.channel==&"solo" or relay.take==&"bolt":
		var side := -1 if screen.channel==&"solo" else 1 # 回屏来自左柜，逃跑进的是右柜。
		var center := relay.transform*(Plan.HINGE+Vector2(side*Plan.SPAN,0)) # 对准同一块实际玻璃。
		glass = Vector4(center.x,center.y,-side*Plan.GLASS.x,Plan.GLASS.y)
	_lights.set_shader_parameter(&"tube",glass)
	_lights.set_shader_parameter(&"power",light)
	_lights.set_shader_parameter(&"accent",key_color)
	_lights.set_shader_parameter(&"flash",flash)
	_haze.set_shader_parameter(&"dim",dim)
	_curtain.visible = aperture<0.999
	if _curtain.visible:
		_curtain.material.set_shader_parameter(&"aperture",aperture)
		_curtain.material.set_shader_parameter(&"clock",clock)

## 间隔曝光只在换姿头几格做挤压和回弹，长停帧的重心固定在鞋底。跑、跳有自己的原画序列。
func _expose_body() -> void:
	player.body(posture,Plan.STATURE)
	_foot = room.actor(Vector2(x,tread))
	_ratio = Plan.depth(tread)
	if _standby:
		_ratio *= 0.847 # 选角册上缘保留原生全高，开场切幕以后再恢复圆台比例。
	var pose_frame := floori(_pose_age*24) # 持续 1、2、3 格的手描姿势。
	var weight := Vector2.ONE # 表演重音允许极少数抽帧变形。
	var tilt := 0.0 # 只有起势反冲、笑场和砸地使用转角。
	match posture:
		&"roar",&"cackle",&"buckle":
			var k := floori(_pose_age*12)%7 # 挺胸、停两拍、落气。
			tilt = [-0.038,-0.062,-0.062,-0.043,0.02,0.035,0.0][k]
			weight.y = [1.0,1.04,1.04,1.015,0.973,0.982,0.994][k]
		&"snap",&"stamp",&"indignant":
			if pose_frame<3:
				weight = Vector2(1.14,0.86)
			elif pose_frame<5:
				weight = Vector2(0.94,1.06)
			else:
				tilt = 0.013 if pose_frame%4<2 else -0.013
		&"swingto1",&"swingto2",&"cadence3",&"swish2",&"bouquet2",&"bouquet4",&"shock",&"rise",&"accuse",&"point",&"throw",&"slap",&"oops",&"fire",&"live_mic",&"send",&"terms",&"caller",&"warn",&"vouch":
			if pose_frame<2:
				weight = Vector2(0.93,1.08)
			elif pose_frame<4:
				weight = Vector2(1.042,0.968)
		&"land",&"crouch",&"swish3",&"swish4":
			if pose_frame<3:
				weight = Vector2(1.13,0.85)
		&"flurry4",&"beaufort2",&"veil",&"wipe",&"heave",&"placate",&"tearful2",&"tearful3",&"bouquet1":
			tilt = -0.015 if pose_frame%7<2 else 0.0
		&"host",&"script",&"hair",&"welcome":
			if mouth==1 and expression in [3,5,6]:
				weight.y = 1.022
	# 站定说话时由原画和嘴片承担重音，交棒后再回到按拍换膝的全身动作。
	var surface := Color(1.131,1.084,1.108,1.0).lerp(Color("c99bcb"),clampf(1.0-light,0,1)*0.55) # 灯熄时保留面部线条。
	player.modulate = Color("aa80a7").lerp(surface,0.31+0.69*smoothstep(198,309,tread))
	player.rotation = tilt
	player.scale = weight*player.unit*_ratio
	player.position = _foot+Vector2(0,sin(clock*91)*impact*5-height)

## [param view] 是本帧摄影机中心和横向视野。镜头退回战斗后立即锁定机关与棋盘的空间关系。
func track(view: Vector3) -> void:
	if not relay.on_set:
		room.orbit = music.crane
		relay.fold = music.doors
		if music.lift>0.0:
			var sweep := sin((music.jazz-1.75)*PI*0.5) # 盖子往外开时按两小节的问答换肩。
			room.orbit = Vector3(0.076*sweep,-0.023,0.062)*music.lift
	room.look(view,tread)

## 宽银幕边缘的深漆底色。
func _draw() -> void:
	draw_rect(Rect2(-100,-280,1800,1250),Color("0d0715"))

## 透视幕框的地脚和伸缩轨。抽中自己后，丑小狸的手掌把过载点敲亮。
func _trackage() -> void:
	if _truck>0.0:
		var origin := Plan.HINGE+Vector2(-Plan.SPAN,128) # 轨道伸出时显露一道齿痕。
		_rig.draw_line(origin-Vector2(180,0),origin+Vector2(210+Plan.RUNOUT,0),Color("b86d44b0"),2,true)
	if _shake>0.28:
		var point := relay.transform*(Plan.monitor(-1,Vector2(1,0.25))+Vector2(Plan.RUNOUT,0)) # 手套拍到的铜棱。
		var radius := 18.0+43.0*(_shake-0.28)/0.19 # 两三格敲击的残光。
		Art.gleam(_rig,point,radius,Color("fbbe56"))
		Art.gleam(_rig,point,radius*0.64,Art.IVORY)

## 演员脚下的接触阴影和机箱活动件。在幕布和演员之间。
func _mechanics() -> void:
	_trackage()
	if player.visible and posture==&"cadence2" and music.jazz>=4.08 and music.jazz<5.04:
		_toss((music.jazz-4.08)/0.96)
	if player.visible:
		var sx := clampf(1.0-height/101.0,0.33,1.0) # 腾空时，阴影更轻更小。
		var area := Vector2(54,6.9)*_ratio*sx # 前后透视与人物同步。
		Art.oval(_rig,_foot+Vector2(3,1),area,Color(0.09,0.012,0.065,0.33*sx))
		if height<5.0:
			for n: int in [0,2]: # 离地鞋位的半宽为零，双脚并拢时也只画一个落点。
				var radius := player.soles[n+1]*player.scale.x # 重心压低时鞋底横向变形也要匹配。
				if radius>0.0:
					var base := _foot+Vector2(player.soles[n]*player.scale.x,0) # 鞋底最深处与影子相切。
					Art.oval(_rig,base+Vector2(1.7,0.7),Vector2(radius+5,3.6*_ratio),Color("23061885"))
					Art.oval(_rig,base,Vector2(radius,2.6*_ratio),Color("100412bd"))

## 指挥棒在一拍内旋转两圈落回右手。[param u] 为抛到接的进度，零和一对应原画握点。
func _toss(u: float) -> void:
	var start := Vector2(752,141) # 掌心张开。
	var end := Vector2(769,155) # 追上棒柄。
	var center := start.lerp(end,u)-Vector2(0,101.0*4.0*u*(1.0-u)) # 落点略低的近似重力弧。
	var spin := TAU*2.0*u-1.45+u*1.16 # 抛起是竖的，捞回是横的。
	for echo: int in 3: # 两缕短的破风虚线，最后画本体。
		var dir := Vector2.from_angle(spin-(2-echo)*0.248) # 水银色棍身。
		var tip := center+dir*28.0 # 漆银的头。
		var grip := center-dir*29.0 # 黑柄。
		if echo<2:
			_rig.draw_line(center-dir*19.0,tip,Color(1.0,0.772,0.61,0.127+0.13*echo),1.37,true)
			continue
		_rig.draw_line(grip,tip,Color("280c17"),4.27,true)
		_rig.draw_line(grip+dir*8,tip,Color("fff2da"),2.39,true)
		_rig.draw_circle(grip,2.5,Color("ff1049"),true,-1,true)
		if u>0.42 and u<0.63:
			Art.gleam(_rig,tip,9.0,Color("ffecaf"))
