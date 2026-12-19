## 路灯花实际回执的绘制。复用现有丝缎柔光，所有轨迹由真实灯罩和目标坐标决定。
extends RefCounted

const Silk = preload("res://scripts/adventure/skills/tiramisu_silk_art.gd")
const GOLD := Color("ffda85")
const IVORY := Color("fff9d6")
const JADE := Color("b6ffd9")
const ICE := Color("b9eeff")
const VIOLET := Color("c7acff")
const EMBER := Color("ffad75")

## 一枚窄长刻面，沿实际飞行方向变化，外部柔光复用共享64px纹理。
## [param core] 为最亮的前锋色，技能回执默认沿用暖白。
static func shard(host: CanvasItem, point: Vector2, axis: Vector2, length: float, tint: Color, alpha: float, core: Color = IVORY) -> void:
	var forward: Vector2 = axis.normalized() * length
	var side: Vector2 = forward.orthogonal() * 0.24
	var tip: Vector2 = point + forward * 0.6
	var back: Vector2 = point - forward * 0.4
	host.draw_polygon(PackedVector2Array([tip, point+side, back, point-side]),
		PackedColorArray([Color(core,alpha),Color(tint,alpha),Color(tint.darkened(0.38),alpha*0.28),Color(tint,alpha*0.66)]))

## 曲线光流：前锋加速、拖尾缩短，各道光屑依次抵达，非全程拉一条静止光线。
static func stream(host: CanvasItem, origin: Vector2, target: Vector2, t: float, tint: Color, strength: float, count: int = 9) -> void:
	var lift: float = clampf(origin.distance_to(target)*0.28,14.0,55.0)
	for i: int in range(count):
		var q: float = clampf((t-float(i)*0.055)*1.48,0.0,1.0)
		var front: float = smoothstep(0.0,1.0,q)
		var curve: Vector2 = origin.lerp(target,front)+Vector2(0,-lift*sin(front*PI))
		var direction: Vector2 = target-origin+Vector2(0,-lift*PI*cos(front*PI))
		var fade: float = sin(q*PI)*strength
		if fade <= 0.015:
			continue
		Silk.mist(host,curve,Vector2(22.0,18.0)*strength,Color(tint,fade*0.37))
		shard(host,curve,direction,(8.0+14.0*sin(q*PI))*strength,tint,fade)

## 灯罩常态光核和不同步的小光屑；不会以光效代替原植株。
## [param core] 取发光玻璃的近白亮芯，让光晕和光屑保持同一色系。
static func lantern(host: CanvasItem, point: Vector2, tint: Color, t: float, alpha: float, pulse: float, ethereal: bool, core: Color) -> void:
	var breath: float=0.80+0.20*sin(t*2.9+point.x*0.021)
	Silk.mist(host,point,Vector2(72,65)*(1.0+pulse*0.30),Color(tint,alpha*(0.42+0.32*pulse)*breath))
	Silk.mist(host,point,Vector2(26,24),Color(core,alpha*(0.64+pulse*0.20)))
	for i: int in range(4 if not ethereal else 7):
		var phase: float=fposmod(t*(0.45+0.035*i)+float(i)*0.27+point.x*0.017,1.0)
		var mote: Vector2=point+Vector2(sin(float(i)*2.399+phase*4.2)*(12+phase*24),-phase*47)
		shard(host,mote,Vector2(0.18,-1),5.0+3.0*breath,tint,alpha*sin(phase*PI)*0.75,core)

## 一秒一跳的庇佑仅在实际恢复时发出叶光，不反复占满画面。
static func heal(host: CanvasItem, origin: Vector2, target: Vector2, t: float) -> void:
	stream(host,origin,target,t,JADE,0.82,5)
	var a: float=sin(clampf((t-0.28)*1.55,0.0,1.0)*PI)
	if a<=0.01:
		return
	Silk.mist(host,target,Vector2(65,74),Color(JADE,a*0.35))
	for i: int in range(3):
		var p: Vector2=target+Vector2(float(i-1)*(12+14*t),-9-28*t)
		Silk.petal(host,p,float(i-1)*0.75,Vector2(9,18),JADE,Color("347f64"),a*0.86)

## 净化采用包裹后升起的透光薄纱；光照中被屏蔽的冰、火实际由状态系统隐藏。
static func purify(host: CanvasItem, origin: Vector2, target: Vector2, t: float) -> void:
	var a: float=sin(t*PI)
	stream(host,origin,target,t,IVORY,0.80,5)
	Silk.mist(host,target,Vector2(88,112),Color(JADE,a*0.42))
	for side: float in [-1.0,1.0]:
		var foot: Vector2=target+Vector2(side*26,22)
		var top: Vector2=target+Vector2(side*8,-20-36*t)
		Silk.veil(host,foot,top,side*23.0,6.0,t*6.0,Color(IVORY,a*0.74),Color(JADE,a*0.55))

## 攻击光环保留原灼烧和冻结值外观，只追加实际跳点的定向小回执。
static func curse(host: CanvasItem, kind: StringName, origin: Vector2, target: Vector2, t: float) -> void:
	var tint: Color=ICE if kind==&"dispel" else (VIOLET if kind==&"contemplation" else EMBER)
	var a: float=sin(t*PI)
	stream(host,origin,target,t,tint,0.73,4)
	Silk.mist(host,target,Vector2(64,70),Color(tint,a*0.31))
	for i: int in range(4):
		var direction: Vector2=Vector2.from_angle(-2.65+float(i)*0.72)
		var p: Vector2=target+direction*(8.0+30.0*t)+Vector2(0,-11*t)
		shard(host,p,direction,9.0+8.0*(1-t),tint,a*0.90)

## 加护：撞击点的折面能量向灯罩收拢，形状沿真实冲击来向打开。
static func guard(host: CanvasItem, origin: Vector2, target: Vector2, t: float) -> void:
	var flash: float=pow(1.0-t,1.7)*smoothstep(0.0,0.09,t)
	var ray: Vector2=(target-origin).normalized()
	if ray.is_zero_approx():
		ray=Vector2.RIGHT
	var normal: Vector2=ray.orthogonal()
	Silk.mist(host,target,Vector2(127,108),Color(GOLD,flash*0.80))
	for i: int in range(5):
		var angle: float=(float(i)-2.0)*0.43
		var n: Vector2=ray.rotated(angle)
		var root: Vector2=target+n*(26.0+20.0*t)
		var v: Vector2=normal.rotated(angle)*(16.0+4.0*t)
		host.draw_polygon(PackedVector2Array([root-v,root+n*20.0,root+v,root-n*12.0]),
			PackedColorArray([Color(GOLD,flash*0.15),Color(IVORY,flash*0.85),Color(GOLD,flash*0.24),Color(GOLD,0.0)]))
	stream(host,target,origin,t,GOLD,1.25,10)
	Silk.mist(host,origin,Vector2(105,91),Color(GOLD,sin(t*PI)*0.68))

## 献祭者的灯芯迸裂为真实方向的金色碎芒，收束到被救植物。
static func sacrifice(host: CanvasItem, origin: Vector2, target: Vector2, t: float) -> void:
	var a: float=pow(1.0-t,1.25)
	Silk.mist(host,origin,Vector2(153,126)*(0.55+0.7*t),Color(GOLD,a*0.83))
	for i: int in range(12):
		var direction: Vector2=Vector2.from_angle(float(i)*2.399)
		var launch: Vector2=origin+direction*(10.0+48.0*t)
		var p: Vector2=launch.lerp(target,smoothstep(0.16,1.0,t))
		shard(host,p,direction.lerp((target-origin).normalized(),t),10.0+17.0*a,GOLD,a*0.93)
	stream(host,origin,target,t,IVORY,1.38,13)
	Silk.mist(host,target,Vector2(142,135),Color(IVORY,smoothstep(0.30,0.64,t)*(1.0-t)*1.05))

## 保护的玻璃状薄翼不是环形贴图；长时无敌只有细边与零星漂浮光屑。
static func ward(host: CanvasItem, target: Vector2, t: float, alpha: float) -> void:
	var breath: float=0.87+sin(t*3.5)*0.13
	Silk.mist(host,target,Vector2(90,115),Color(GOLD,alpha*0.27))
	for side: float in [-1.0,1.0]:
		var edge:=PackedVector2Array([target+Vector2(side*13,28),target+Vector2(side*32,12),
			target+Vector2(side*37,-19),target+Vector2(side*23,-44),target+Vector2(side*6,-49)])
		host.draw_polyline(edge,Color(GOLD,alpha*breath*0.68),3.6,true)
		host.draw_polyline(edge,Color(IVORY,alpha*breath*0.82),1.1,true)
		var f: float=fposmod(t*0.6+side*0.2,1.0)
		shard(host,target+Vector2(side*(30-12*f),23-70*f),Vector2.UP,10.0,GOLD,alpha*sin(f*PI))
