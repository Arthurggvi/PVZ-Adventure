## 台下的实物机。身体、足下接触面和手里的东西跟随同一个战场节点。
extends Node2D

## 舞台椭圆与反光共用画具。
const Art := preload("res://scripts/adventure/carnival/scenery.gd")
## 她站在最右列旁的小台口，与上台的 202 像素保持透视连续。
const HEIGHT := 216.0
## 破相后不再弹膝卖乖。第一小节左右蹬地；第二小节先低下去，再昂头笑到下一拍。
const SPITE := [
	&"rancor3",&"rancor3",&"rancor3",&"rancor2",&"rancor2",&"rancor1",
	&"rancor1",&"rancor1",&"rancor1",&"spleen1",&"spleen1",&"spleen2",
	&"spleen3",&"spleen3",&"spleen3",&"spleen3",&"spleen2",&"spleen2",
	&"spleen1",&"spleen1",&"clench4",&"clench4",&"clench4",&"spleen4",
	&"clench1",&"clench1",&"clench1",&"spleen4",&"spleen4",&"clench2",
	&"clench2",&"clench2",&"clench2",&"spleen1",&"spleen1",&"clench3",
	&"rancor4",&"rancor4",&"rancor4",&"rancor4",&"clench3",&"clench3",
	&"spleen1",&"spleen1",&"spleen1",&"rancor1",&"rancor2",&"rancor2",
]
## 真正登台时再装原画机。图鉴读取生命后直接回收的场景不会留下孤儿节点。
@onready var star := preload("res://scripts/character/zombie_boss/carnival/principal.gd").new()
## 附着在地面的跟灯中心，演员腾空时保留。
var foot := Vector2.ZERO
## 0 表示扑镜、全黑或完全离地，1 表示踩实地板。
var weight := 1.0
## 半血后改用红色地脚和硬边阴影。
var angry := false
## 从乐池取出的灯光包络。
var light := 0.0

## 入场前先装片，单体预览不依赖战场管理器。
func _ready() -> void:
	add_child(star)
	stand(0.0)

## 等待下一节时随 [param beat] 踏拍。台下第一幕也按白袜、黑袜换重心，鞋底固定在本行。
func stand(beat: float) -> void:
	if angry:
		var stamp: StringName = SPITE[floori(fposmod(beat,8.0)*6.0)] # 每两小节咬住一次反拍。
		var cel: Array = star.Marks.PEGS[stamp] # 由两个鞋跟的实距把不同原画套准到同一站距。
		var support: Vector4 = cel[6] # 片中两只鞋中心的横坐标。
		var ratio: float = 110.0*cel[3]/(HEIGHT*(support.z-support.x)) # 两靴跨距，维持肩宽。
		put(stamp,Vector2.ZERO,HEIGHT,0.0,Vector2(clampf(ratio,0.92,1.102),1.0))
		return
	put(star.groove(beat,posmod(floori(beat/8.0),3)==0))

## 把 [param key] 按相对原生脚点的 [param offset] 放下。[param size] 是等身高，[param turn] 为弧度。
## [param shape] 只用于落地和失衡的关键姿势，[param touch] 是着地权重。
func put(key: StringName, offset := Vector2.ZERO, size := HEIGHT, turn := 0.0, shape := Vector2.ONE, touch := 1.0) -> void:
	star.expose(key,offset,size,turn,shape)
	star.light(0.31+0.61*light)
	foot = Vector2(offset.x,0)
	weight = touch
	queue_redraw()

## [param key] 对应全身动作，[param feet] 为战场世界坐标，[param size] 为完整身高，[param turn] 是弧度。
## [param shape] 保留落地冲击帧，[param touch] 只在真正触地时恢复。
func travel(key: StringName, feet: Vector2, size: float, turn := 0.0, shape := Vector2.ONE, touch := 0.0) -> void:
	put(key,to_local(feet),size,turn,shape,touch)

## 由当格的脚底宽度推断靴下阴影，跃空与特写时不允许悬浮的影子跟着上天。
func _draw() -> void:
	if weight<=0.0 or not star.visible:
		return
	var glow := Color("ff1539") if angry else Color("ffcf9c") # 跟灯落在木板上。
	var ink := Color(0.08,0.004,0.067,0.4*weight) # 两种地毯上的接触色。
	for ring: int in 5: # 压低轮廓，五层同心光圈叠出切光片挡住的窄椭圆。
		glow.a = weight*(0.034+0.034*light)
		Art.oval(self,foot,Vector2(100-7*ring,24-2*ring),glow)
	Art.oval(self,foot+Vector2(1,1),Vector2(57,8),ink)
	if weight<0.7:
		return
	var soles := star.soles*star.scale.x # 左右鞋跟独立落地。
	if soles.y>0.0:
		Art.oval(self,foot+Vector2(soles.x,0),Vector2(soles.y+2,3.1),ink)
	if soles.w>0.0:
		Art.oval(self,foot+Vector2(soles.z,0),Vector2(soles.w+2,3.1),ink)
