## 只在两块投票屏下方伸出的两只机械键。一台打票机只吃第一张票。
extends Node2D

## 镀金板上沿用舞台字形和暖白灯丝。
const Art := preload("res://scripts/adventure/carnival/scenery.gd")
## 灯箱结构和两块键盘的原点取自同一份台口尺寸。
const Plan := preload("res://scripts/adventure/carnival/stage_plan.gd")
## 左键换人，右键留她，无输入为零。
var choice := 0
## 键帽对准的方向。只有空手按下才能真正提交。
var hover := 0
## 倒计时用演出时间。暂停时红灯不会空转。
var elapsed := 0.0
## 在读题后才开始熄灭灯泡。
var closing := 0.0
## 票据存根上的接印时刻。无输入时不会画出盖章效果。
var _press := -1.0
## 当前鼠标或触摸走过的打票机。
var listening := false

## 幕后的按钮不会挡掉棋盘点击。
func _init() -> void:
	hide()

## 开闸，旧的票据和下压动画作废。
func begin() -> void:
	choice = 0
	hover = 0
	elapsed = 0.0
	closing = 0.0
	_press = -1.0
	listening = true
	show()
	queue_redraw()

## 熄灯即关闭接票。返回现场第一次明确按下的键，未选为零，保留到下一次开闸。
func close() -> int:
	listening = false
	hover = 0
	hide()
	return choice

## [param point] 是剧场坐标，按下整个发亮的屏都能作答，略过卡片和舞台道具。
func _side(point: Vector2) -> int:
	for side: int in [-1,1]: # 手指可以按在屏上，也可以按在突出屏面的下沿。
		var p := point-_pole(side) # 吊具局部坐标。
		var bound := Plan.GLASS.y*(1.0+side*Plan.RAKE*p.x/Plan.GLASS.x) # 纵深方向的屏高。
		if absf(p.x)<Plan.GLASS.x and p.y>=-bound+7 and p.y<bound-9:
			return side
		if absf(p.x)<145 and p.y>=72 and p.y<138:
			return side
	return 0

## [param point] 为最后抵达舞台的空闲点击。在左右画面外按下或者重复按下返回假，不吃事件。
func submit(point: Vector2) -> bool:
	if not listening or elapsed<0.147:
		return false
	var side := _side(point) # 从屏外按下的不能由移入补交。
	if side==0:
		return false
	choice = side
	_press = elapsed
	listening = false
	hover = 0
	queue_redraw()
	return true

## 允许读完问题并演完一次锁键，随后立刻开票。观众不按时才等满倒计时。
func stamped() -> bool:
	return visible and choice!=0 and elapsed-_press>=0.34

## 以 [param dt] 推进键盖回弹。鼠标悬停和点击走相同的投影。
func advance(dt: float) -> void:
	if not visible:
		return
	elapsed += dt
	hover = _side(get_local_mouse_position()) if listening else 0
	queue_redraw()

## [param side] 为负一或正一。投票时固定悬屏，坐标与实际玻璃的中心重合。
func _pole(side: int) -> Vector2:
	return Plan.HINGE+Vector2(side*Plan.SPAN,0)

## [param half] 给出两侧半宽，[param h] 是净半高，[param shave] 是斜切尺寸。返回封闭的八角键。
func _key(half: float, h: float, shave: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(-half+shave,-h),Vector2(half-shave,-h),Vector2(half,-h+shave),
		Vector2(half,h-shave),Vector2(half-shave,h),Vector2(-half+shave,h),
		Vector2(-half,h-shave),Vector2(-half,-h+shave),Vector2(-half+shave,-h)])

## 镶黄铜的电视抢答键。与悬屏共用导播，键盖下压后只留入选一侧的边灯。
func _draw() -> void:
	for side: int in [-1,1]: # 左手和右手相差两格出场。
		var up := elapsed-(0.064 if side>0 else 0.0) # 机械凸轮抬起。
		if up<0:
			continue
		var chosen := choice==side # 按下的一侧顶出印记。
		var dark := choice!=0 and not chosen # 被否决的一侧断电。
		var stroke := elapsed-_press if chosen else -1.0 # 向下压键之后克服弹簧。
		var push := 1.0-smoothstep(0.079,0.31,stroke) if chosen else 0.0 # 高度损失。
		var over := hover==side # 只在投票结束前出现。
		var hot := Color("ff305c") if side<0 else Color("22ddc5") # 两边互补的玻璃纸。
		var low := Color("880629") if side<0 else Color("035362") # 背光色。
		var p := _pole(side)+Vector2(0,93+9*push-4*int(over)) # 让观众看清嘴角，又不碰下方演员。
		var scale_in := smoothstep(0,0.112,up)*(1.0+0.083*sin(minf(PI,up*15.0))) # 一次短促弹出。
		var size := scale_in*(1.06 if over else (1.082 if chosen else 1.0)) # 倒角后的可见尺寸。
		var dim := Color("73586c") if dark else Color.WHITE # 不靠红绿单独传达结果。
		if size<0.01:
			continue
		if chosen or over:
			Art.halo(self,p,189,Color(hot,0.49))
		draw_set_transform(p+Vector2(0,11.0-8*push),0.024*side,Vector2.ONE*size)
		draw_colored_polygon(_key(145,39,21),Color("1a0718"))
		draw_set_transform(p,0.024*side,Vector2.ONE*size)
		draw_colored_polygon(_key(143,38,21),Color("311327"))
		draw_polyline(_key(142,37,20),Art.GOLD*dim,4.0,true)
		draw_colored_polygon(_key(136,31,17),(hot if chosen or over else low.lerp(hot,0.38))*dim)
		Art.print_at(self,Vector2(0,-2),"换人" if side<0 else "留她",47,Art.IVORY*dim,132,6)
		if not dark:
			var half := 104.0*(1.0 if chosen else 1.0-closing) # 锁定一整根灯丝，没选时逐渐烧短。
			draw_line(Vector2(-half,28),Vector2(half,28),hot.lerp(Art.IVORY,0.5),3.5,true)
		if over or chosen:
			draw_circle(Vector2(-92,0),6.2,Art.IVORY,true,-1,true)
			draw_circle(Vector2(92,0),6.2,Art.IVORY,true,-1,true)
		draw_set_transform(Vector2.ZERO)
		if chosen and stroke<0.42:
			var radius := 55.0+192.0*stroke # 键盖回弹后余光扩散。
			draw_arc(p,radius,0,TAU,60,Color(hot,1-smoothstep(0.041,0.42,stroke)),4.0,true)
