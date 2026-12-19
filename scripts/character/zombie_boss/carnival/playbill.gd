## 图鉴内的迷你专场。只展示本体和随身道具，共用实机原画，不创建战斗对象、节目表或音轨。
extends Node2D

## 剧院两种投影之间共用的演员。
const Host := preload("res://scripts/character/zombie_boss/carnival/ringside.gd")
## 原节目里的道具、台前金线与灯晕。
const Art := preload("res://scripts/adventure/carnival/scenery.gd")
## 抛上去的三只糖果使用真实支点。
const Cherries := preload("res://scripts/character/zombie_boss/carnival/juggle.gd")
## 十二次曝光重复一次。相同的原画表示在这一拍有意停住。
const DEMOS := {
	&"juggle": [&"flick2",&"flick1",&"juggler1",&"juggler3",&"juggler4",&"juggler2",&"juggler3",&"juggler1",&"juggler4",&"juggler2",&"chuck2",&"chuck4"],
	&"broadside": [&"orders1",&"orders2",&"orders3",&"cueball2",&"cueball3",&"cueball4",&"orders4",&"orders4",&"bangbang1",&"bangbang3",&"bangbang2",&"bangbang4"],
	&"menagerie": [&"lapin1",&"lapin2",&"lapin3",&"lapin4",&"ringmaster1",&"ringmaster2",&"ringmaster3",&"ringmaster4",&"topdog1",&"topdog2",&"topdog2",&"topdog4"],
	&"swing": [&"loft2",&"loft2",&"loft3",&"loft4",&"swallow1",&"swallow2",&"swallow3",&"swallow4",&"somersault1",&"somersault2",&"somersault3",&"somersault4"],
	&"knives": [&"seven1",&"seven2",&"seven3",&"seven4",&"seven4",&"fanning1",&"fanning2",&"fanning3",&"fanning4",&"dealt2",&"dealt3",&"dealt4"],
	&"ban": [&"hijack1",&"hijack2",&"hijack3",&"hijack4",&"heave1",&"heave2",&"heave3",&"heave4",&"scrap1",&"scrap2",&"scrap3",&"scrap4"],
	&"overtime": [&"clicker1",&"clicker2",&"clicker3",&"clicker4",&"fluster1",&"fluster2",&"fluster3",&"fluster4",&"mishap1",&"mishap2",&"mishap3",&"mishap4"],
	&"mic": [&"strangle1",&"strangle2",&"strangle3",&"strangle4",&"hoist2",&"hoist4",&"strikeout1",&"strikeout2",&"strikeout3",&"buttonhole1",&"buttonhole3",&"buttonhole4"]
}
## 机位正对前台。
const HOME := Vector2(195,263)
## 等原画装入再切片，关闭图鉴时随预览回收。
@onready var actor := Host.new()
## 需要压在袖子上的手持道具。
@onready var layer := Node2D.new()
## 空值为常态小跳或愤怒跺脚。
var item: StringName
## 相对真实时间，以原曲第一段的平均拍速模仿。
var beat := 0.0
## 每八拍为一轮，轮内第几格。
var frame := 0
## 使用本场道具，绘制时不再查找纹理或向脚本常量挂图。
var _scenery := Art.new()
## 节目单的示范动作与现场使用相同的道具。
var _sweets := load(Cherries.SWEETS_PATH) as Texture2D

## 预览页自带的 390 × 300 视口，无需创建另一份。
func _ready() -> void:
	add_child(actor)
	add_child(layer)
	layer.draw.connect(_props)
	actor.position = HOME

## [param phase] 切换常态和摔倒后发怒的台下形态。
func tune(phase: int) -> void:
	actor.angry = phase==2
	play_carnival(&"")

## [param code] 对应正式技能。打断与重播都从第一格开始。
func play_carnival(code: StringName) -> void:
	item = code if DEMOS.has(code) else &""
	beat = 0.0
	_process(0.0)

## [param delta] 是图鉴的展示秒，不依赖关卡和棋盘。
func _process(delta: float) -> void:
	beat = fposmod(beat+delta*2.205,8.0)
	frame = mini(11,floori(beat*1.5))
	actor.light = 0.39+0.33*cos(beat*TAU)
	if item.is_empty():
		actor.stand(beat)
	else:
		var n := beat*1.5 # 连续时间用于秋千和脚部受力。
		var swing := clampf((n-1.6)/6.68,0,1) # 跃起到撒手。
		var shift := Vector2.ZERO # 先把视线落在舞台中间。
		var turn := 0.0 # 抡动时沿身体重心转向。
		var weight := 1.0 # 靴底要接地。
		var size := 211.0 # 空间预留给手中道具。
		if item==&"swing":
			weight = 1.0-sin(PI*swing)
			shift = Vector2(69*sin(TAU*swing),-28*(1.0-weight))
			size = 173+32*weight
			turn = sin(TAU*swing)*0.18
		elif item==&"juggle":
			size = 186
		elif item==&"mic" and frame in [4,5,6,7,8]:
			size = 177
			shift.x = 39.0
		elif item==&"ban":
			size = 172
		elif item==&"broadside" and frame==9:
			shift.y = -31.0
			weight = 0.13
		actor.put(DEMOS[item][frame],shift,size,turn,Vector2.ONE,weight)
	actor.star.speak(0,9 if actor.angry else 5)
	queue_redraw()
	layer.queue_redraw()

## 专场使用小视口本身的画幅，幕口静止，台面追光。
func _draw() -> void:
	var wash := Color("e41434") if actor.angry else Color("ff965a") # 看哪半场就点哪一盏灯。
	var fabric := Color("780d2d") if actor.angry else Color("390f35") # 背幕。
	draw_rect(Rect2(0,0,390,300),Color("14091f"))
	for i: int in 13: # 连续的天鹅绒褶。
		draw_rect(Rect2(30*i,0,28,258),fabric.darkened(0.08))
		draw_rect(Rect2(30*i+3,0,8,258),fabric)
	for side: int in [-1,1]: # 侧幕送到角落。
		var end := Vector2(195+191*side,0) # 前景收束点。
		var profile := PackedVector2Array([end+Vector2(-145*side,0),end+Vector2(-32*side,113),end+Vector2(0,227),end]) # 侧沿。
		draw_colored_polygon(profile,Color("971339"))
		draw_polyline(profile,Art.GOLD,2,true)
	draw_rect(Rect2(0,248,390,52),Color("210f23"))
	draw_line(Vector2(0,249),Vector2(390,249),Color("ac6e55"),2)
	Art.halo(self,Vector2(195,153),243,Color(wash,0.65))
	var x := 195+45*sin(beat*PI*0.25) # 以八拍为一周缓移。
	draw_colored_polygon(PackedVector2Array([Vector2(x-13,-4),Vector2(x+13,-4),HOME+Vector2(142,0),HOME-Vector2(142,0)]),Color(1,0.84,0.62,0.12))
	Art.oval(self,HOME,Vector2(142,17),Color(1,0.74,0.44,0.47))
	for i: int in 13: # 口沿灯泡依次点亮。
		draw_circle(Vector2(15+30*i,290),3.6,Art.IVORY if i%2==floori(beat)%2 else Color("984d41"))

## 专场内使用小道具缩影，保留发力、落地与意外的对应关系。
func _props() -> void:
	var palm := to_local(actor.star.to_global(actor.star.palm)) # 真实原画握点。
	var glove := to_local(actor.star.to_global(actor.star.glove)) # 另一只手。
	if item==&"juggle" and frame>=1:
		for i: int in 3: # 轮流过顶。
			var at := fposmod(beat*0.53+i/3.0,1.0) # 一轮归一化进度。
			var p := Vector2(195+89*cos(TAU*at),153-121*absf(sin(TAU*at))) # 三球循环。
			Cherries.sweet(_sweets,layer,i,p,34,at*TAU+i,1.0)
	elif item==&"swing" and frame<8:
		for side: int in [-1,1]: # 只靠一只手吊住。
			var bar := palm+Vector2(side*44,0) # 秋千两端的铜套。
			layer.draw_line(bar,Vector2(194+side*68,-5),Art.INK,5,true)
			layer.draw_line(bar,Vector2(194+side*68,-5),Art.GOLD,2,true)
			layer.draw_line(palm,bar,Art.GOLD,4,true)
	elif item==&"mic" and frame in [4,5,6,7,8]:
		var grip := palm.lerp(glove,0.5) # 手心镀铬短柄。
		var tip: Vector2 = [Vector2(74,191),Vector2(98,64),Vector2(334,71),Vector2(73,52),Vector2(66,240)][frame-4] # 挥下时碰到台沿。
		layer.draw_line(grip,tip,Art.INK,10,true)
		layer.draw_line(grip,tip,Color("a97870"),4,true)
		_scenery.prop(layer,5,tip,105,(tip-grip).angle()+1.88)
	elif item==&"knives" and frame>=6:
		var dart := fposmod(beat*0.96,1.0) # 镜头横切。
		_scenery.prop(layer,3,palm.lerp(Vector2(-40,145),dart),82,TAU*dart)
	elif item==&"ban" and frame in [5,6,7,8]:
		var box := Rect2(87,5,216,83) # 摔倒的回放始终挂在她头上。
		layer.draw_rect(box,Art.INK)
		layer.draw_rect(box.grow(-3),Art.GOLD,false,3)
		var key: Array = actor.star.Marks.PEGS[&"pratfall3"] # 压轴戏同一帧。
		var size: Vector2 = key[1].size*(73.0/key[1].size.y) # 贴着屏幕内框。
		layer.draw_texture_rect_region(actor.star.reels[key[0]],Rect2(box.get_center()-size*0.5,size),key[1])
