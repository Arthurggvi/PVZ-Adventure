## 空主持台前的一排喜剧面具。倒彩从左传到右，五张同时笑开时计满八秒的破防。
extends Node2D

## 剧院的画笔与字体。
const Art := preload("res://scripts/adventure/carnival/scenery.gd")
## 闭目、偷笑、大笑和代币，四个象限各一格。
const PLATES_PATH := "res://assets/adventure/carnival/rush/catcalls.webp"
## 一轮喝倒彩包含五次互相独立的砸场。
const SEATS := 5
## 不受动作加减速影响，统一以战斗秒计算。
const LENGTH := 8.0
## 空出来的四席在两拍之内从内向外坐满。中间那张脸由签名段直接交给本场。
const ARRIVAL := [0.677,0.225,0.0,0.451,0.902]
## 跳过开场时五张已经就位，正常接镜头时才依次补齐。
var arriving := false
## 来自战斗的倒彩。五张面具升起后不能靠同一次受击二次计数。
var count := 0
## 破防倒计时，在独占镜头中与棋盘一同停表。
var left := 0.0
## 只用于走台和笑声，节目倒带不改变数值。
var clock := 0.0
## 最后一次换牌的实际秒数。
var snicker := 9.0
## 退牌期间还有一小段下坠余量。
var recess := 1.0
## 巨型话筒期间只点亮双倍受击标志，不改变面具数。
var exposed := false
## 实体舞台上的兔子戏需要把位置让给礼帽。
var magic := false
## 这一场观众席的票面，签名镜头也使用同一套表情。
var _plates := load(PLATES_PATH) as Texture2D

## 成功喝倒彩后翻过一张脸。返回值仅在首次进入五层时为真。
func heckle() -> bool:
	if left>0.0 or count>=SEATS:
		return false
	snicker = 0.0
	recess = 1.0
	count += 1
	if count==SEATS:
		left = LENGTH
		return true
	return false

## [param delta] 只在交战时消耗破防窗口。[param seconds] 控制面具开合和上台的时间。
## [param band] 仅为后排观众的入场敲四下木块。
## 只有正常用完八秒才返回真，调用方需在同格撤掉易伤。
func tick(delta: float, seconds: float, band: Node = null) -> bool:
	if arriving:
		for i: int in 4: # 每半拍落座一个。
			var beat := (i+1)*0.22556 # 跟随序曲的半拍，战斗倍速不改变开场节拍。
			if clock<beat and clock+seconds>=beat and band!=null:
				band.fx(&"bonbon",-13.7,0.98+i*0.159)
		arriving = count==0 and clock+seconds<0.905
	clock += seconds
	snicker += seconds
	recess = minf(1.0,recess+seconds*2.8)
	queue_redraw()
	if left<=0.0:
		return false
	left = maxf(0,left-delta)
	# 30 Hz 逐格扣除 240 次后若还差浮点尾数，本拍就收场，不额外赠送一帧易伤。
	if left<=0.000001:
		left = 0.0
		count = 0
		recess = 0.0
		return true
	return false

## 从 [param plates] 取图，给 [param target] 的 [param center] 放一张 [param cel] 号脸，边长为 [param size]，可选 [param tint]。
static func face(plates: Texture2D, target: CanvasItem, center: Vector2, cel: int, size: float, tint := Color.WHITE) -> void:
	var region := Rect2((cel%2)*627,floori(cel/2.0)*627,627,627) # 原图每格相同间距。
	target.draw_texture_rect_region(plates,Rect2(center-Vector2.ONE*size*0.5,Vector2.ONE*size),region,tint)

## [param index] 指定左右顺序，[param seat] 是准确落点，[param tone] 为同一帧的牌座底色。
func _fly_in(index: int, seat: Vector2, tone: Color) -> void:
	var remaining: float = ARRIVAL[index]-clock # 第一只在摄影机归位时已经快飞到了。
	if remaining>0.402:
		return
	var side := signf(float(index-2)) # 左右各送两张。
	var u := remaining/0.402 # 倒数到零时遮幅、角度与原席完全衔接。
	var p := seat+Vector2(side*691*u*(0.72+0.28*u),-121*sin(PI*u)-27*u) # 经过两块屏幕，始终高于棋盘边界。
	var spin := cos(TAU*u) # 接住时面向观众。
	var rot := (index-2)*0.079+side*(0.59*sin(PI*u)-1.16*u) # 颠起的角度。
	draw_set_transform(p,rot,Vector2(maxf(0.071,absf(spin)),1.0))
	face(_plates,self,Vector2.ZERO,3 if spin<0 else 0,33.0+79.0*u,tone.lerp(Color.WHITE,smoothstep(0.0,0.4,u)))
	draw_set_transform(Vector2.ZERO)

## 牌面当作实物插在台唇。开场、谢幕和转场时由外层导播暂时藏起。
func _draw() -> void:
	var roaring := left>0.0 # 五张面具轮流先笑后倒。
	var home := Vector2(800,316 if magic else 299) # 主持人离开后的小圆台。
	var line := Color("260e28") # 牌座的暗缝。
	var rise := 1.0-recess # 归零前面具掉回暗槽。
	var scale_up := 1.17 if roaring else 1.0 # 破防时让开口的假面够到主光。
	var span := 42.0*scale_up # 紧排为一组，不侵占银幕。
	Art.oval(self,home+Vector2(0,16),Vector2(span*2.68,10),Color("1f0925ba"))
	draw_line(home+Vector2(-span*2.39,11),home+Vector2(span*2.39,11),line,9,true)
	draw_line(home+Vector2(-span*2.39,10),home+Vector2(span*2.39,10),Color("a66342"),2.3,true)
	for index: int in SEATS: # 未亮的面具坐在台沿，已亮的面具会前仰后合。
		var number := index-2 # 中间面具左右各两位。
		var laughing := index<count # 新加入的先独唱，再跟全排一起笑。
		var pop := snicker if index==count-1 else 3.0 # 秒数相对这张牌的出场动作。
		var chorus := roaring or pop<1.27 # 其他演员缩回尺寸，分开侧台笑声和主打击。
		var lift := float(laughing) if rise<=0.0 else smoothstep(0,0.7,rise) # 归场。
		var step := smoothstep(0.0,0.19,pop) # 从牌缝顶出到笑开的上冲。
		var bounce := 1.0-smoothstep(0.17,0.43,pop) # 第一下弹簧的余量。
		var swing := 0.5+0.5*cos(27*clock-1.9*index) if chorus else 0.15 # 每只面具错开半个开口。
		var at := home+Vector2(span*number,absf(number)*-2.5+2.0) # 五张脸贴着圆台的弧前沿。
		at.y -= lift*step*(14.0+6.4*swing+26.0*bounce)
		var size := (33.0+13.0*lift+9.0*step*bounce)*scale_up # 让剪影也能区分亮面与暗面。
		var cel := (2 if swing>0.43 else 1) if laughing and step>0.36 else 0 # 前半程闭嘴，后半程长笑。
		var tone := Color("fff8ec") if laughing else Color("9c7585b5") # 空槽的颜色贴近台板。
		if arriving and clock<ARRIVAL[index]:
			_fly_in(index,at,tone)
			continue
		if laughing:
			Art.halo(self,at,size,Color(1.0,0.1,0.27,0.25+0.17*swing))
		draw_set_transform(at,number*0.079+lift*(swing-0.5)*0.26)
		face(_plates,self,Vector2.ZERO,cel,size,tone)
		draw_set_transform(Vector2.ZERO)
	if roaring or exposed:
		Art.print_at(self,home-Vector2(0,88),"×2",34,Art.IVORY,80,6)
	if roaring:
		var start := home-Vector2(79,59) # 面具上方的退场指示随真实易伤进度缩短。
		draw_line(start,start+Vector2(158,0),line,10,true)
		draw_line(start,start+Vector2(158.0*left/LENGTH,0),Color("ffdc66"),4.0,true)
