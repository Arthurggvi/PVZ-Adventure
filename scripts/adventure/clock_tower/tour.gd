## 钟楼观景轨道。一条连续升程，八次机械换位。远景相机穿越建筑，近景相机随升降台同行。
extends RefCounted

## 校时台的机位及拍摄尺度。
const Deck := preload("res://scripts/adventure/clock_tower/deck.gd")
## 摄影机四元组分别为井筒的 X、Z、水平角、俯仰角，以及机台的距离、俯角、环绕角、构图上移量。
## 末向量为广角视场、横滚、台面横向对焦和机台横滚量。位置用米，角度均用度。
const KEYS := [
	[0., Vector4(0.,-59.,.0,24.), Vector4(29.,17.,0.,5.47), Vector4(32.,-15.,0.,-.2)],
	[4., Vector4(-4.,-19.,-1.,2.), Vector4(67.,14.,-17.,9.41), Vector4(45.,-3.,0.,-.8)],
	[7., Vector4(-6.,-2.,-7.,-6.), Vector4(72.,24.,-19.,5.7), Vector4(49.,.8,.31,.48)],
	[9.72, Vector4(-4.,1.,-6.,-9.), Vector4(48.,39.,-4.,.73), Vector4(51.,1.,-.63,.6)],
	[11.32, Vector4(.6,2.,-2.,-10.), Vector4(46.,38.,7.,.86), Vector4(47.,.9,-1.,.36)],
	[14., Vector4(4.,3.,3.,-11.), Vector4(55.,33.,12.,2.4), Vector4(44.,.4,-.4,.4)],
	[18., Vector4(7.,-3.,6.,-12.), Vector4(43.6,42.,4.,2.1), Vector4(40.,0.,-.63,0.)],
	[22., Vector4(10.,-4.,11.,-7.), Vector4(57.,34.,18.,3.6), Vector4(44.,-2.,.1,-.8)],
	[28., Vector4(18.,-11.,19.,-9.), Vector4(82.,23.,28.,6.9), Vector4(48.,-4.,1.,-1.6)],
	[33., Vector4(8.,-9.,5.,-16.), Vector4(92.,24.,23.,19.), Vector4(55.,-2.,1.,-.8)],
	[37., Vector4(.4,.3,-2.,-8.), Vector4(61.,38.,-7.,3.1), Vector4(46.,1.,1.64,.6)],
	[39.63, Vector4(-3.,-.3,-4.,-9.), Vector4(51.,44.,-18.,1.17), Vector4(42.,1.4,.81,.65)],
	[43., Vector4(-7.,-4.,-9.,-11.), Vector4(52.,34.,-24.,2.04), Vector4(51.,2.,1.,1.)],
	[48.5, Vector4(-12.,1.,-12.,2.), Vector4(75.,24.,-33.,6.3), Vector4(49.,1.,-.6,.3)],
	[51., Vector4(-11.,3.,-11.,-2.), Vector4(62.2,25.,-36.,3.91), Vector4(47.,1.4,-.33,.64)],
	[53.92, Vector4(-8.,5.,-9.,-4.), Vector4(41.8,20.8,-32.,1.38), Vector4(46.,.2,-.43,.33)],
	[56., Vector4(-4.,4.,-4.,-8.), Vector4(39.8,25.,-22.,.405), Vector4(45.,-.9,-.69,-.33)],
	[58.17, Vector4(1.,3.,2.,-11.), Vector4(44.7,39.,-9.,-.67), Vector4(45.,-1.4,-.66,-.58)],
	[60.46, Vector4(6.,3.,8.,-12.), Vector4(46.,51.,2.,-1.534), Vector4(47.,-1.5,-.55,-.48)],
	[62.84, Vector4(11.,4.,12.,-12.), Vector4(56.2,35.,2.4,2.818), Vector4(44.,-1.71,-.65,-.337)],
	[64.78, Vector4(14.37,-.3,18.9,-27.38), Vector4(55.3,30.6,0.,2.138), Vector4(35.,-.11,-.62,-.021)],
	[66.19, Vector4(14.3,-.76,20.,-21.1), Vector4(58.5,30.,7.5,2.919), Vector4(39.,-1.04,-.34,-.38)],
	[68.38, Vector4(15.,-8.,24.,-22.), Vector4(52.,26.,29.,2.46), Vector4(52.,-2.4,-.147,-.691)],
	[70.22, Vector4(13.,-4.,16.,-15.), Vector4(39.6,28.,32.,.63), Vector4(49.,-.9,-.58,.0)],
	[72.67, Vector4(11.,-2.,11.,-12.), Vector4(33.7,24.,24.,.647), Vector4(48.,-.5,.38,.09)],
	[74.9, Vector4(5.,.2,8.,-7.), Vector4(42.3,33.,12.,.168), Vector4(44.,.28,.52,.41)],
	[78., Vector4(.5,1.,1.,-5.), Vector4(47.,46.,1.,-.2), Vector4(41.,1.,-.9,.7)],
	[83., Vector4(-8.,-3.,-7.,-6.), Vector4(75.,27.,-17.,7.73), Vector4(47.,3.,-.3,1.5)],
	[87., Vector4(-10.,-6.,-12.,-9.), Vector4(93.,18.,-28.,13.), Vector4(48.,3.5,0.,1.3)],
	[93., Vector4(-12.,-10.,-13.,-11.), Vector4(65.,26.,-17.,6.), Vector4(48.,1.,.1,.4)],
	[98., Vector4(-5.,-7.,-6.,-3.), Vector4(52.,42.,-11.,2.), Vector4(41.,0.,1.18,0.)],
	[100.5, Vector4(-1.,-4.,-.9,.8), Vector4(47.,33.,-3.,1.09), Vector4(43.,-.6,-.67,-.18)],
	[103., Vector4(3.,-3.,3.,3.), Vector4(57.,24.,9.,3.1), Vector4(47.,-1.,.1,-.4)],
	[107.56, Vector4(0.,8.8,0.,.45), Vector4(83.,15.6,.0,9.56), Vector4(60.,.0,-.62,.0)],
	[112., Vector4(.0,9.,0.,-10.), Vector4(105.,14.,0.,11.63), Vector4(57.,.0,0.,0.)],
	[116., Vector4(-3.,-2.,-3.,-15.), Vector4(74.,26.,-7.,4.), Vector4(43.,1.,-.7,.57)],
	[118., Vector4(-2.,-5.,-2.,-19.), Vector4(56.,39.,-6.,1.7), Vector4(43.,1.,-2.,.4)],
	[120., Vector4(.0,-5.,0.,-24.), Vector4(53.,40.,0.,1.), Vector4(45.,0.,-.75,0.)],
]
## 头圈只在第零拍使用近距离的齿合特写。结尾保留下一圈的第一个导向点。
var opening: Array = KEYS.duplicate()
## 再次经过运输层沿原先的速度接上，一前一后各留一帧求边界切线。
var returning: Array = KEYS.duplicate()
## 玩家主动转动镜头后保持当前机位，直到复位。
var manual := false
## 手动镜头上的俯角和方位角，弧度。
var angles := Vector2(Deck.PITCH,0.)
## 手动模式的镜头距离。
var distance := Deck.DISTANCE
## 井筒观景和原生战斗互不写入对方的变换。
var shaft: Camera3D
## 随台移动的镜头。
var carriage: Camera3D

## 注册 [param far_view] 远景和 [param near_view] 近景。战斗场景不创建观景机位。
func _init(far_view: Camera3D, near_view: Camera3D) -> void:
	shaft = far_view
	carriage = near_view
	var length: float = KEYS[-1][0] # 一次机台归位周期，与原曲长度无关。
	var next := _offset(KEYS[1],length) # 下一圈第四秒的镜头。
	opening.append(next)
	returning[0] = _offset(KEYS[-1],-length)
	returning.push_front(_offset(KEYS[-2],-length))
	returning.append(next)

## 将 [param mark] 的时间戳平移 [param span] 秒，保持两台镜头的取景参数完全相同。
static func _offset(mark: Array, span: float) -> Array:
	return [mark[0]+span,mark[1],mark[2],mark[3]]

## 从 [param path] 的 [param i] 到下一点，按圈内 [param time] 秒数插值 [param channel] 通道。
func _track(path: Array, i: int, time: float, channel: int) -> Vector4:
	var before := maxi(0,i-1) # 只有第一圈的开场特写在起点静止。
	var t0: float = path[i][0] # 当前分段起点。
	var span: float = path[i+1][0]-t0 # 相邻帧间隔。
	var key: Vector4 = path[i][channel] # 终点的切线由下一圈的机位共同决定。
	return key.cubic_interpolate_in_time(path[i+1][channel],path[before][channel],path[i+2][channel],
		(time-t0)/span,span,path[before][0]-t0,path[i+2][0]-t0)

## 在累计 [param time] 秒对应的 [param height] 标高拍摄。返回附加光束的偏转角。
func travel(time: float, height: float) -> float:
	var length: float = KEYS[-1][0] # 首次起升和循环接入共用一组主体机位。
	var phase := fposmod(time,length) # 每次经过主钟后沿原方向继续提升。
	var path: Array = returning if time>=length else opening # 接圈时保留前一站的导向帧。
	var i := 0 # 根据实际取景时间定位，支持暂停时跳层。
	while i+3<path.size() and phase>=path[i+1][0]:
		i+=1
	var wide := _track(path,i,phase,1) # 井筒镜头。
	var near_view := _track(path,i,phase,2) # 升降台镜头。
	var glass := _track(path,i,phase,3) # 镜头光学参数。
	shaft.position = Vector3(wide.x,height,wide.y)
	shaft.rotation_degrees = Vector3(wide.w,wide.z,glass.y)
	shaft.fov = glass.x
	var pose := Deck.camera(deg_to_rad(near_view.y),deg_to_rad(near_view.z),near_view.x) # 长焦预设。
	pose.origin += Vector3(glass.z,near_view.w,0.)
	pose.basis = pose.basis*Basis(Vector3.BACK,deg_to_rad(glass.w))
	carriage.transform = pose
	if manual:
		carriage.transform = Deck.camera(angles.x,angles.y,distance)
	return deg_to_rad(wide.z)

## [param event] 的滚轮缩放和右键环绕只影响独立观景。
func orbit(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		manual = true
		angles.x = clampf(angles.x+event.relative.y*.004,.147,1.315)
		angles.y = clampf(angles.y-event.relative.x*.005,-1.395,1.395)
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			manual = true
			distance = clampf(distance*(.902 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.109),24.,112.)
