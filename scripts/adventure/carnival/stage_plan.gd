## 主持台的场记图，以 1600 × 900 舞台像素记下实物轴线。战场仍只向棋盘资源查询。
extends RefCounted

## 观众正对的台面中心。丑小狸从拱门走来，转场、受访、选角和返场都回到这里。
const MARK := Vector2(800,324)
## 不计跳跃、变形的等身高度。帽尖给最宽的原生卡栏让出净空。
const STATURE := 202.0
## 颁奖时两只摊开的手掌正中，以及屈膝后真正脱手的高度。
const HANDS := Vector2(800,126.5)
## 颁奖时金杯压弯膝盖的脱手点。落区和舞台用同一个坐标。
const BURDEN := Vector2(800,162.6)
## 被头顶的吊钩挡住一小角的奖杯。弹飞时才在透视中放大。
const PRIZE := 136.0
## 魔术原画扬起的帽口，相对于该片靴底，原画等身高度为 600。
const TOP_HAT := MARK+Vector2(-184,-389)*(STATURE/600.0)
## 全景机的焦距，用台口平面的一像素作空间单位。Z 轴朝镜头，Y 向上。
const FOCAL := 1024.0
## 正面机光心的地平线。用于把二维落点反投到实体台阶和悬屏。
const PRINCIPAL := Vector2(800.0,81.0)
## 全景时机身的空间坐标。台面中心是原点。
const EYE := Vector3(0.0,243.0,FOCAL)
## 两侧上层台板在圆台下十二单位。
const BOARDS := -12.0
## 楼梯顶、五级踏步与圆台后缘。每个落点定一块踏板的前后位置。
const STEPS := [203.0,215.0,230.0,245.0,260.0,277.0,297.0]
## 一对向内折的悬屏共用此中心高度，原点在主持人下方的台唇。
const HINGE := Vector2(800,204)
## 屏幕中心相对舞台中轴的半间距。
const SPAN := 404.0
## 玻璃表面从中心到四边的像素距离，背光和投影按同一开口计算。
const GLASS := Vector2(248,100)
## 两侧外沿靠近镜头，内沿退入纵深。这里是正面机位边缘的缩放差。
const RAKE := 0.151
## 抽奖节目时电机把左屏送近打手的位置。
const RUNOUT := 36.0
## 屏幕中部的透视比。内侧低于悬点，向外的高角更靠近观众。
const MAGNIFY := 1.035

## [param point] 从正面机反投至指定倍率 [param magnification] 的平面。
static func lift(point: Vector2, magnification: float) -> Vector3:
	var axis := (point-PRINCIPAL)/magnification # 在对应物距处的实际水平与垂直距离。
	return EYE+Vector3(axis.x,-axis.y,-FOCAL/magnification)

## [param y] 为离台口地平线的画面坐标，返回弧形踏板中心或主台靴跟处的世界坐标。
static func step_at(y: float) -> Vector3:
	var top := 0.0 # 高台首段在站位上方 48 单位，最后一级恰好落到镜面地板。
	if y<STEPS[-1]:
		var i := clampi(STEPS.bsearch(y),1,STEPS.size()-1) # 前后两级允许走台动画插入过渡。
		top = 48.0-10.0*(i-1+inverse_lerp(STEPS[i-1],STEPS[i],y))
	elif y<MARK.y:
		top = lerpf(BOARDS,0.0,inverse_lerp(STEPS[-1],MARK.y,y))
	var dist := FOCAL*(EYE.y-top)/maxf(1.0,y-PRINCIPAL.y) # 全景机下从镜头到踏步的轴向距离。
	return Vector3(0,top,FOCAL-dist)

## [param y] 是画面上的落靴位置。按舞台的真实踏步高度取等身比例。
static func depth(y: float) -> float:
	return clampf(FOCAL/(FOCAL-step_at(y).z),0.46,1.04)

## [param side] 左屏为负一、右屏为一。[param uv] 是玻璃开口的正面归一化坐标。
## 真实银幕与飞出的机关共享正面机的透视除法。抽奖拍机时没有投放。
static func monitor(side: int, uv: Vector2) -> Vector2:
	var plane := uv*2.0-Vector2.ONE # 不带透视的玻璃坐标。
	var k := side*RAKE # 外侧离观众更近，左右两边的透视斜率相反。
	var dx := (plane.x-k)/(1.0-k*plane.x) # 归一化台口投影。
	return HINGE+Vector2(side*SPAN+dx*GLASS.x, plane.y*GLASS.y*(1.0+dx*k)-dx*side*4.0)

## [param side] 决定屏幕侧别，[param uv] 是没有透视变形的画面。反投四角构成真正共面的梯形悬屏。
static func panel(side: int, uv: Vector2) -> Vector3:
	var point := monitor(side,uv) # 机关没有移机时的出生点。
	var reach := (side*(point.x-HINGE.x)-SPAN)/GLASS.x # 外端为正，内端为负。
	return lift(point,MAGNIFY*(1.0+RAKE*reach))
