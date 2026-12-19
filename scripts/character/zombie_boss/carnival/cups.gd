## 魔术台有三顶帽子。事先写好每一轮谁换到哪个位置，重绘、停格和点击只会读取这份唯一的走位表。
extends RefCounted

## 亮出被偷的话筒也是一幅独立的兔子原画。
var _rabbit := load("res://assets/adventure/carnival/rush/stooge.webp") as Texture2D
## 与剧院共享灯晕，帽沿同时是点击判定的地面。
const Art := preload("res://scripts/adventure/carnival/scenery.gd")
## 换帽起拍。
const MIX := 3.1
## 换帽结束，开始接受玩家的一次抢答。
const ASK := 7.44
## 第一次落鞭之前封盘。
const BELL := 11.83
## 帽底相对舞台中轴的位置。
const PLINTH := Vector2(800,262)
## 每个时间点保存三顶帽子所在的零基槽位，第一顶始终压着兔子。
var path: Array[PackedInt32Array] = []
## 换位段长度，按四分音符计。
var step := 0.0
## 选中的帽号。负数代表尚未作答或没有作答。
var guess := -1
## 答案亮相的拍数。
var reveal := BELL

## 从 [param rng] 中抽出独立走位。正常三个交叉，[param red] 时四个。绝不临时改变答案。
func deal(rng: RandomNumberGenerator, red: bool) -> void:
	var hat := rng.randi_range(0,2) # 开始时让观众先看清兔子的藏身处。
	path.append(PackedInt32Array([hat,(hat+1)%3,(hat+2)%3]))
	var count := 4 if red else 3 # 红场加一次假动作。
	var last := -1 # 上次两两交换时旁观的帽号。
	step = (ASK-MIX)/count
	for i: int in count: # 前后两次不允许原路换回。
		var aside := rng.randi_range(1,2) if i==0 else (last+rng.randi_range(1,2))%3 # 第一轮必换兔子。
		var pose := path[-1].duplicate() # 入场槽位同时是下一轮的起点。
		var lo := (aside+1)%3 # 对换的第一顶。
		var hi := (aside+2)%3 # 对换的第二顶。
		var slot := pose[lo] # 保存第一顶所在的槽。
		pose[lo] = pose[hi]
		pose[hi] = slot
		path.append(pose)
		last = aside

## 帽号 [param index] 在 [param time] 拍的中心位置。抛高的帽子从上方过去，另一顶贴地滑行。
func place(index: int, time: float) -> Vector2:
	var t := clampf((time-MIX)/step,0.0,path.size()-1.0) # 走位谱格数。
	var a := floori(t) # 左关键位。
	var before := path[a][index] # 起始槽。
	var after := path[mini(a+1,path.size()-1)][index] # 终点槽。
	var u := smoothstep(0.04,0.91,t-a) # 结尾扶稳帽檐再抛一次。
	var height := 0.0 # 每轮换位沿前后两条路径。
	if before!=after:
		height = (91.0 if (before<after)==(a%2==0) else -7.0)*sin(PI*u)
	return PLINTH+Vector2(101.0*(lerpf(before,after,u)-1.0),-52.0-height)

## [param time] 处的帽堆是否接受点击。重放中的兔子不会重复发奖。
func open(time: float) -> bool:
	return time>=ASK and time<BELL and guess<0

## [param point] 为还原到剧场的玩家按下点。[param time] 用于锁定抢答窗口。空隙不占用机会。
func pick(point: Vector2, time: float) -> bool:
	if open(time):
		for index: int in 3: # 只认最终停稳的帽底。
			if Rect2(place(index,time)-Vector2(48,54),Vector2(96,109)).has_point(point):
				guess = index
				reveal = time
				return true
	return false

## 在 [param canvas] 上画第 [param cel] 幅道具。以 [param at] 为中心，边长 [param size]，转角 [param angle]，可选 [param tint]。
func stamp(canvas: Node2D, cel: int, at: Vector2, size: float, angle := 0.0, tint := Color.WHITE) -> void:
	var source := Rect2((cel%2)*627,floori(cel*0.5)*627,627,627) # 四格各自保留透空边缘。
	canvas.draw_set_transform(at,angle)
	canvas.draw_texture_rect_region(_rabbit,Rect2(-size*0.5,-size*0.5,size,size),source,tint)
	canvas.draw_set_transform(Vector2.ZERO)

## 抢镜只占一台转播机。[param canvas] 由反打提供，[param time] 为本次动作拍数。
func steal_shot(canvas: Node2D, time: float) -> void:
	var u := time-reveal # 先让观众看见是从哪顶帽子下钻出来的。
	if u<0.41 or u>3.86:
		return
	var height := smoothstep(0.41,0.74,u)-smoothstep(3.45,3.86,u) # 抢走话筒后从镜头下沿钻出。
	var bounce := maxf(0.0,cos(u*TAU)) # 按拍摇头。
	var gate := canvas.get_parent().get_parent() as CanvasItem # 独立片窗保留自己在三机合片中的纵坐标。
	canvas.draw_set_transform_matrix(canvas.global_transform.affine_inverse()*gate.get_global_transform())
	var radius := 304.0+26.0*bounce # 转播视口有自己固定的横纵比。
	var center := Vector2(265,430-287*height+8*bounce) # 近景裁掉一点耳尖。
	var region := Rect2(627,627,627,627) # 露出藏好的麦克风。
	canvas.draw_texture_rect_region(_rabbit,Rect2(center-Vector2.ONE*radius*0.5,Vector2.ONE*radius),region)
	canvas.draw_set_transform(Vector2.ZERO)

## 在 [param canvas] 的空主持台上放实物，台前五张面具往下让座。[param time] 与场记同步。
func display(canvas: Node2D, time: float) -> void:
	if path.is_empty() or time>reveal+4.22:
		return
	var active := open(time) # 只在允许操作的两秒亮边。
	var age := time-reveal # 抢答即揭晓。无人作答自动开帽。
	var enter := smoothstep(0.0,0.66,time) # 从活门升起。
	var leave := smoothstep(3.77,4.22,age) # 让出空台。
	var size := 99.0*enter*(1.0-leave) # 三只小帽子让开银幕。
	var rise := 1.0-smoothstep(2.16,2.74,time)+smoothstep(0,0.49,age) # 真帽子开盖。
	var order := [0,1,2] # 靠台下的一顶遮住靠上的一顶。
	if time>MIX and time<ASK:
		order.sort_custom(func(a: int,b: int)->bool: return place(a,time).y<place(b,time).y)
	for index: int in order: # 前后分开，交叉时可凭运动追踪。
		var p := place(index,time) # 尚未揭帽时的中心。
		var win := index==0 # 揭晓前不渲染任何暗号。
		var lifting := rise if win else smoothstep(0,0.52,age)*float(index==guess) # 猜错也要掀开空帽。
		var near := Vector2(p.x,PLINTH.y-5) # 台面接触位。
		Art.oval(canvas,near,Vector2(41,7),Color("1c0825c6"))
		if win and rise>0.01:
			var shake := 0.087*sin(PI*time*2) # 兔子的抢拍动作。
			stamp(canvas,1 if age<0.0 else 2,near-Vector2(0,40),size*rise*0.94,shake)
		p.y -= 92*lifting
		if active:
			Art.halo(canvas,p,88,Color("ffc951a1"))
			stamp(canvas,0,p,111,0.0,Color(2.8,2.21,0.84))
		stamp(canvas,0,p,size,-0.21*lifting)
		if active:
			Art.gleam(canvas,p+Vector2(0,12),9.0+6.0*cos(time*TAU),Art.IVORY)
		if age>=0.0 and age<1.0 and index==guess and not win:
			for d: int in [-1,1]: # 空帽下面一记斜叉。
				canvas.draw_line(near+Vector2(-18*d,-14),near+Vector2(18*d,-50),Art.RED,7.0,true)
	if active:
		Art.print_at(canvas,Vector2(800,143),"点帽子",21,Art.IVORY,130,5)
