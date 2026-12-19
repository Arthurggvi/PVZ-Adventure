## 前景双层侧包厢和乐池。只有画像与灯影，无控件和碰撞，绝不接手铲子或卡片输入。
extends Node2D

## 指挥谱只依赖唱针，也可由各画层共享。
const Rhythm := preload("res://scripts/adventure/carnival/rhythm.gd")

## 剧院共同画笔。
const Art := preload("res://scripts/adventure/carnival/scenery.gd")
## 对装的包厢和帘翼。
var _wing := load("res://assets/adventure/carnival/house/wings.webp") as Texture2D
## 同四位客人的半转身与正对后方的笑容。
var _turn := load("res://assets/adventure/carnival/rush/onlookers.webp") as Texture2D
## 抛掷和台口使用同一张果实原画。
var _fruit := load("res://assets/adventure/carnival/rush/splat.webp") as Texture2D
## 电话里需要证明有观众时，亮出两边的拍手牌。
var _hands := load("res://assets/adventure/carnival/rush/applaud.webp") as Texture2D
## 有输入权且她还在等回应，才会竖牌。
var appeal := false
## 愿意把番茄传给观众的下层包厢，负数为左。零表示暂无空座。
var hint := 0
## 大银幕蒙眼时，包厢客人即刻跟上，同步阖幕时也能复位。
var blind := 0.0
## 鼠标靠近包厢才请客人起身，触屏可以直接选下层栏杆。
var cursor := 0
## 后排开始知道嘉宾在哪里的舞台时刻。
var _break := -2.0
## 转回去看节目的时刻。
var _last := -1.0
## 最先回头的半边。
var _who := 0
## 镁粉第一次照亮客厅。
var _strobe := -2.0
## 拿相机的那一侧。
var _glint := 0
## 全场时间，按动画曝光率播放观众原画。
var clock := 0.0
## 压轴的集体踏步和喝倒彩层数；未下台时均为零。
var chant := Vector2.ZERO
## 从台面传来的最近重击时刻。包厢有各自的距离和支点。
var _quake := -1.0
## 靠近击中侧的包厢先被抛离座垫。
var _right := false
## 只取同拍最大的一击，不叠加整列大炮。
var _amplitude := 0.0
## 笑场、起立、倒彩、冷场和正常状态切换。
var chorus := &""
## 全台共享的乐句和当拍分频。只读当前演出，不累加第二只节拍器。
var music: Rhythm
## 本段反应已经持续的秒数。
var age := 0.0
## 深夜照明改变观众的边光。
var late := false
## 座椅开始翻转的剧场时刻；下次节目开始前，全部换回真正的观众。
var _swapped := -32.0
## 深夜场观众看见防线伤亡的时刻，不与主持人的台词或声轨争抢。
var _uproar := -9.0
## 使用本场道具，绘制时不再查找纹理或向脚本常量挂图。
var _scenery := Art.new()

## 只在 [param plant] 被战斗摧毁时向两侧包厢报喜，主动收回、自毁和舞台默哀时保持原状。
func witness(plant: Plant000Base) -> void:
	if not late or chorus in [&"wreath",&"silence",&"cough"]:
		return
	if plant.death_reward_cause() in [Plant000Base.DeathRewardCause.NORMAL,Plant000Base.DeathRewardCause.FORCED_COMBAT]:
		_uproar = clock

## [param seconds] 是整场回头盯人的时长。[param side] 指出第一个回头的人在哪边，零表示同时看。
func stare(seconds: float, side := 0) -> void:
	_break = clock
	_last = clock+seconds
	_who = side

## [param side] 这一边有人抢着拍照。闪光只在包厢和铜边发生。
func snapshot(side: int) -> void:
	_strobe = clock
	_glint = side

## 过场或主动打断，立即收回伸过栏杆的手。两侧红绒布与遮挡无关。
func recall() -> void:
	_swapped = -32.0
	_last = -1.0
	blind = 0.0
	appeal = false
	_strobe = -2.0
	hint = 0
	cursor = 0

## [param point] 按台面虚拟坐标选下层包厢，给菜单、技能键和第一路留出安全距离。
static func box_at(point: Vector2) -> int:
	if point.y<209 or point.y>277 or point.x<12 or point.x>1588:
		return 0
	return -1 if point.x<122 else (1 if point.x>1478 else 0)

## 留人就换观众。全场一排排沉下去，接着升上清一色的纸板人。
func replace_rows() -> void:
	_swapped = clock

## 返回 [param seat] 这一席木偶打拍子的举杆进度。负值代表真人，不恒久接管包厢。
func _extras(seat: int) -> float:
	var shift := clock-_swapped-_lag(seat) # 每一排有少量电机延迟。
	if shift<0 or shift>=4.39:
		return -1.0
	return smoothstep(0.245,0.587,shift)*(1.0-smoothstep(4.05,4.39,shift))

## [param seat] 的纸板客在 [param pos] 周围晃动。[param extent] 是空位尺寸，[param k] 为升起进度。
func _stand(seat: int, pos: Vector2, extent: Vector2, k: float) -> void:
	if k<0.02:
		return
	var bounce := sin(floorf((clock-_swapped)*12.0)*1.54+seat*0.23) # 只用半个舞台曝光率。
	var size := minf(extent.y*(1.31+0.083*bounce),pos.y-808.0) if seat>=12 else extent.y*1.22 # 下边缘不碰第一排植物。
	_scenery.paper(self,pos+Vector2(0,10 if seat<12 else 4),size*k,bounce*0.17,1 if bounce>0.0 else 0)

## 从普通入座动作切成侧身、回头、露出笑脸，最后恢复。
## [param seat] 为席号，[param p] 在观众排的腰线上，[param extent] 是该观众的座宽和身高。
## [param tilt] 由观众反应独立给出。[param light] 是当前厅内的侧光，[param side] 分左右排。
func _patron(seat: int, p: Vector2, extent: Vector2, tilt: float, light: Color, side: int) -> void:
	var substitute := _extras(seat) # 无人摇的空座留几格黑。
	if substitute>=0.0:
		_stand(seat,p,extent,substitute)
		return
	var lag := (_lag(seat)*0.42 if _who==0 else _lag(seat)*0.53+float(side!=_who)*0.21) # 哄传到对侧需要多两三格。
	var arrive := clock-_break-lag # 头排先动，邻座余光瞥见才回头。
	var left := _last-clock+lag # 同一名观众的收回顺序。
	var column := seat%4 # 帽饰、领结、双筒镜的身份一直保留。
	var balcony := seat<12 # 侧面两排在幕布的正投影前。
	var ask := (side==hint or appeal) and seat%6==4 and balcony # 包厢领头那位暗示观众点一下。
	var bound := blind>_lag(seat)*0.9+0.04 # 从内排向远排一排一排扎紧。
	var turned := bound or (arrive>=0 and left>0 and _last>=0) # 特别镜头的短暂停留。
	if ask and cursor==side:
		light = Color(1.43,1.19,1.03)
		p.y -= 8
	if turned or ask:
		var near := minf(arrive,left) if turned else (1.0 if cursor==side else 0.0) # 弹身转向与归座。
		var front := near>0.094 or bound # 中间格是侧身。
		var lifted := 0.0 if bound else 1.0-smoothstep(0.092,0.21,near) # 先踩椅子，后坐回。
		var cell := _turn.get_size()/Vector2(4,2) # 本格道具不会采到隔壁帽子。
		var area := Rect2(Vector2(column,1 if front else 0)*cell+Vector2(2,2),cell-Vector2(4,4)) # 留下透明内衬。
		var grow := (1.07 if front else 0.99)*(1.0+0.06*lifted) # 回头时抵住镜头的半个身位。
		var size := extent*grow # 只在客席内挪动身子。
		var base := p-Vector2(0,8.0*lifted+1.5) # 几个头顶最高只能到木台下沿。
		if not balcony and base.x>196 and base.x<1404:
			base.y = maxf(base.y,819.0+size.y)
		draw_set_transform(base,0.51*tilt+0.044*side*lifted)
		draw_texture_rect_region(_turn,Rect2(-size.x*0.5,-size.y,size.x,size.y),area,light if front else Color("d99d91"))
		if bound:
			_sash(column,size)
		draw_set_transform(Vector2.ZERO)
	else:
		_scenery.guest(self,column if balcony else 4+column,p,extent,tilt,light,_pose(seat))
	if balcony:
		var dt := clock-_strobe-lag # 照相镁粉贴着观众左手边闪。
		if dt>=0 and dt<=0.17 and (_glint==side or _glint==0) and seat%2==0:
			var k := 1.0-smoothstep(0.018,0.16,dt) # 迅速闪亮并衰减。
			var bulb := p-Vector2(side*7,extent.y*0.6) # 闪光灯只占栏杆上的一个位置。
			Art.halo(self,bulb,89,Color(0.72,0.87,1,k))
			Art.gleam(self,bulb,k*36.0,Color.WHITE)

## 两座包厢中每人都有自己的诱发延迟，情绪不会同时起落。
func _draw() -> void:
	var tint := Color("e8b6ed") if late else Color.WHITE # 观众的两幕面光。
	var arch := Color("644a78") if late else Color("936276") # 离舞台两米的绒面和暗黄铜，给活人留面光。
	for side: int in [0,1]: # 正面包厢随柱廊镜像，画像本身不反字。
		var x := 69.0 if not side else 1531.0 # 侧厢中柱。
		draw_set_transform(Vector2(1600 if not side else 0,0),0,Vector2(-1 if not side else 1,1))
		draw_texture_rect(_wing,Rect2(1400,-28,280,870),false,arch)
		draw_set_transform(Vector2.ZERO)
		for row: int in 2: # 上座和下座各挤三名客人。
			var y := 129.0+row*132.0 # 栏杆后方的锚点。
			for i: int in [0,2,1]: # 中央观众前压，侧面观众错肩。
				var seat := side*6+row*3+i # 全厅席号。
				var head := _reaction(seat) # 纵向动作和侧摆。
				var p := Vector2(x+(i-1)*35,y+15+head.y) # 撕票和举手的肘尖也要收在两根廊柱以内。
				_patron(seat,p,Vector2(65 if i==1 else 56,72+6*(seat%3)),head.x,tint,side*2-1)
		# 复画栏杆，观众下半身确实藏在其后。
		draw_set_transform(Vector2(1600 if not side else 0,0),0,Vector2(-1 if not side else 1,1))
		for top: float in [352.0,686.0]: # 两层栏板取自同一座真包厢。
			var rect := Rect2(203,top,325,123) # 源图内可遮住人物胸部的栏板。
			draw_texture_rect_region(_wing,Rect2(Vector2(1400,-28)+rect.position*Vector2(280.0/724,870.0/2172),
				rect.size*Vector2(280.0/724,870.0/2172)),rect,arch)
		draw_set_transform(Vector2.ZERO)
		if appeal:
			var hover := cursor==side*2-1 # 摸到包厢时举高一点。
			var size := 68.0 if hover else 56.0 # 标记跟下层观众举起的双手同宽。
			var up := absf(sin(clock*5.71+side*0.71)) # 左右两排轮流求救。
			var at := Vector2(x,245.0-5*up-(6.0 if hover else 0.0)) # 完整包在两段栏杆内。
			Art.halo(self,at,51.0+up*19,Color("ffb130dd"))
			draw_texture_rect(_hands,Rect2(at-Vector2.ONE*size*0.5,Vector2.ONE*size),false)
			Art.gleam(self,at+Vector2(21.0*up,-15.0),13.0*up,Art.IVORY)
		elif hint==side*2-1:
			var hand := Vector2(x,227-7.0*absf(sin(clock*3.65))) # 观众从下包厢举起实物，亮点跟手。
			var width := 53.0 if cursor==hint else 39.0 # 等待时轻轻掂量，悬停递给玩家看。
			Art.halo(self,hand,44,Color(1.0,0.41,0.09,0.49))
			draw_texture_rect_region(_fruit,Rect2(hand-Vector2.ONE*(width*0.5),Vector2.ONE*width),Rect2(0,0,887,887))
			Art.gleam(self,hand+Vector2(-10,-7),maxf(0,8.0*sin(clock*4.91)),Color("fff5cb"))
		for i: int in 6: # 两侧过道向中央让出字幕、波数和卡栏区域。
			var id := 12+side*6+i # 乐池错开远近两排。
			var reach := 6.0+i*72.0 # 向画面中心伸展。
			var move := _reaction(id) # 由导播统一触发掌声或冷场。
			var pos := Vector2(1600.0-reach if side else reach,933+7*(i%3)+move.y) # 第一排只见礼帽与手臂。
			_patron(id,pos,Vector2(144-i*8,151-i*13),move.x,tint,side*2-1)
		for i: int in 3: # 前排遮挡后排下缘。
			var sway := _reaction(24+i+side*3) # 各自跟拍。
			var px := 37.0+i*94.0 # 观众席边缘。
			var seat := 24+i+side*3 # 最近的这排动起来稍慢一些。
			var p := Vector2(1600-px if side else px,966+sway.y) # 肩线。
			var extent := Vector2(168,138-i*7) # 和原座宽一致。
			var substitute := _extras(seat) # 替身只露出一张笑脸。
			if substitute<0:
				_scenery.guest(self,4+(i+1+side)%4,p,extent,sway.x,Color("a56883"),_pose(seat))
			else:
				_stand(seat,p,extent,substitute)

## 同一 [param seat] 按延迟独立换手和表情，零星鼓掌时只允许两席捧场。
func _pose(seat: int) -> int:
	var t := age-_lag(seat) # 一排小包厢不会整齐地同时换片。
	if chorus.is_empty():
		if late and clock-_uproar>_lag(seat) and clock-_uproar<_lag(seat)+1.26:
			return 1
		if music.live and music.breadth>0.6 and seat%3!=1 and fposmod(music.beat-_lag(seat)*0.58-1.0,2.0)<0.36:
			return 1
		return 0
	if t<0.0:
		return 0
	match chorus:
		&"boo": return 2
		&"laugh": return 1
		&"ovation": return 1 if seat%3!=0 or fmod(t,0.57)<0.42 else 0
		&"clap": return 1 if seat in [3,20] and fmod(t,0.63)<0.38 else 0
	return 0

## 前排到后排的涟漪；[param seat] 是固定席号，同步身体动作与换片。
func _lag(seat: int) -> float:
	return float(seat*7%13)*0.038

## 地板 [param point] 处传来 [param force] 级冲击。近侧先离座，另一侧迟三格接到震动。
func buck(point: Vector2, force: float) -> void:
	if clock-_quake<.21 and _amplitude>=force:
		return
	_right = point.x>800
	_quake = clock
	_amplitude = clampf(force,0,1)

## [param seat] 的座位只确定延迟和幅度。返回一对弧度、像素偏移量，视线保持朝向台口。
func _reaction(seat: int) -> Vector2:
	var lag := _lag(seat) # 从头排逐渐传到侧厢。
	var t := floorf((age-lag)*12.0)/12.0 # 观众也保持二拍曝光。
	var phase := floorf(clock*8.0)*0.125*(1.2+0.09*(seat%4))+seat # 平时的观察与换气。
	var quiet := Vector2(cos(phase)*0.038,sin(phase)*1.55) # 不抢舞台焦点。
	if music.live and chorus.is_empty():
		var tap := floorf((music.beat-0.57*lag)*8.0)/8.0 # 各桌在反拍落掌，远端比最近一桌慢四分之一拍。
		var arc := sin(fposmod(tap,1.0)*PI) # 身体离座的行程。
		var bob := arc*arc*(0.4 if posmod(floori(tap),2)==0 else 1.0) # 轻重交替。
		var lift := (4.1 if seat<12 else 8.0)*music.breadth # 前排在字幕安全区以外。
		quiet = 0.43*quiet+Vector2(sin(tap*PI)*0.079*music.breadth,-lift*(bob+music.bloom))
		if chant.x>0.0:
			var line := float(seat%6) # 由最靠近舞台的一位带头往两侧传。
			var part := tap-0.11*line # 愈往边上愈晚半步，下一句一起踩实。
			var spring := sin(PI*fposmod(part,1.0)) # 先收腿再弹起。
			var row := 0.53 if seat<12 else 1.0 # 侧厢不能越过栏杆。
			var thrust := chant.x*(0.53+0.25*chant.y) # 第四声倒彩全排站起来。
			quiet += Vector2(0.17*cos(PI*part),-14.0*spring*spring*row)*thrust
	if clock-_quake<.74 and chorus.is_empty():
		var right := seat>=27 if seat>=24 else seat%12>=6 # 两层包厢与乐池分别从左侧起算。
		var delay := (.13 if right!=_right else 0.0)+lag*.28 # 后排的椅垫跟着前排掀起。
		var flight := floorf((clock-_quake-delay)*24.0)/10 # 十个曝光位完成一次弹起。
		if flight>0.0 and flight<1.0:
			var arc := 4.0*flight*(1.0-flight)*_amplitude # 遮住纵向动作的栏杆仍在原位。
			quiet += Vector2((.23 if right else -.23)*arc,-arc*(14 if seat<12 else 29))
	if t < 0.0:
		return quiet
	var strength := 0.67 if seat<12 else 1.0 # 包厢站起来的幅度受栏杆约束。
	if late and chorus.is_empty():
		var jump := clock-_uproar-lag # 在台下受伤后一席接一席地笑。
		if jump>0 and jump<1.26:
			return Vector2(0.12*sin(jump*9+lag),-absf(sin(jump*7.48))*18.0*strength)
	match chorus:
		&"laugh":
			return Vector2(0.155*sin(t*11+lag),-absf(sin(t*8))*13.0*strength)
		&"boo":
			return Vector2(0.24*cos(t*6),-9.0*strength+4.5*sin(t*7))
		&"ovation":
			return Vector2(0.09*sin(t*8),-strength*(6+16*absf(sin(t*7.5))))
		&"clap",&"cough":
			if seat==3 or seat==20:
				return Vector2(0.18*sin(t*9),-8*maxf(0,sin(t*8)))
			return Vector2.ZERO
		&"silence":
			return Vector2.ZERO
		&"wreath":
			return Vector2(-0.13,8.0*strength)
	return quiet

## 用回头原画的四个眼位来缠红绸带。[param column] 选客人和眼高，[param span] 读前后景各自的倍率。
func _sash(column: int, span: Vector2) -> void:
	var offset: Vector2 = [Vector2(0.0,-0.56),Vector2(0.031,-0.51),Vector2(0.044,-0.635),Vector2(0.0,-0.616)][column] # 头饰和单片镜不同。
	var center := span*offset # 使用现有身体的倾角。
	var radius := Vector2(span.x*(0.2 if column==1 else 0.156),span.y*0.028) # 阔檐帽处保留金边。
	var bound := Color("f90246") # 红布压住眼睛和望远镜，下面还剩一口笑。
	draw_line(center-radius,center+radius,Color("180823"),span.y*0.138)
	draw_line(center-radius,center+radius,bound,span.y*0.103)
	draw_line(center-radius,center+radius,Color("ffa098"),span.y*0.021)
	draw_line(center+radius,center+Vector2(radius.x*1.42,radius.y*4.18),bound,span.y*0.034)
