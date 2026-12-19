## 钟楼两台镜头中只有校时台的长焦镜头承担交互。米制，Y 向上，Z 朝近景。
extends RefCounted

## 关卡使用的原生战斗画布。
const VIEW := Vector2(1422.0, 800.0)
## 近景拍摄的垂直焦距，单位逻辑像素。
const FOCAL := 2150.0
## 校时台摄影俯角，单位弧度。
const PITCH := 0.6841690668
## 近景镜头到对焦点的米数。
const DISTANCE := 50.5
## 战场中心相对于光轴的偏移，避开顶部的原生卡槽。
const CENTER := Vector3(-0.62, 0.0, 2.88)
## 七阶环面坐标从 -3 到 3。X 朝右，Y 朝前，与存档中的行列次序相反。
const SIDE := 7
## 七条桥上的逻辑种植点总数。星仪偏心时，原点也由同一套托盘驱动。
const COUNT := SIDE*SIDE
## 相邻托盘的中心距，近景横向略宽，纵向则由镜头压缩。
const STEP := Vector2(2.588,1.77)
## 托盘表面相对装配轴心的高度。
const FACE := .062
## 四次变换正好一分钟，八次还原。所有时间均按 60 BPM 秒拍计。
const PERIOD := 15.
## 接轨后开始纵移，最后一拍留给升降锁栓。
const OPEN := 8.
## 两次错切完成的时刻。
const CLOSE := 14.
## 两端闩靴着座的时刻。
const STRIKE := 14.36
## 双轴计时的分段指数。奇对称保证对径位置的时速互为倒数。
const EXPONENT := [1,1,0,0,0,-1,-1]

## 按模七乘三遍历全部非零余数，正对两端相差一个负号。首尾仍然相邻。
const HOURS := [2,6,4,5,1,3]
## 固定点和六条八步轨道的表冠。
const ROMAN := ["0","I","II","III","IV","V","VI"]

## 给 [param point] 求不随 A 改变的二次型余数。只有原点取零，其余六种余数各对应唯一的八步轨道。
static func invariant(point: Vector2i) -> int:
	return posmod(point.x*point.x-point.x*point.y-point.y*point.y,SIDE)

## 把 [param value] 化到关于零对称的七个剩余类。
static func residue(value: int) -> int:
	return posmod(value+3,SIDE)-3

## 对 [param point] 作阿诺德猫映射的第一次错切。整条列带沿前后轴移动。
static func first(point: Vector2i) -> Vector2i:
	return Vector2i(point.x,residue(point.x+point.y))

## 第二次错切使用更新后的纵坐标。[param point] 的闭式终点为 (2x+y, x+y) mod 7。
static func next(point: Vector2i) -> Vector2i:
	return Vector2i(residue(2*point.x+point.y),residue(point.x+point.y))

## 取原始托盘 [param id] 经 [param turns] 次变换后的精确位置。A⁴ = −I，A⁸ = I。
static func at(id: int, turns: int = 0) -> Vector2i:
	var point := Vector2i(id%SIDE-3,id/SIDE-3) # 以中央轴为原点。
	if posmod(turns,8)>=4:
		point = -point
	for step: int in range(posmod(turns,4)): # 至多三次整数运算，没有累计浮点误差。
		point = next(point)
	return point

## 在星仪的第 [param offset] 齿上读 [param point] 的地址。反向拨回同样齿数即可复原。
static func shift(point: Vector2i, offset: int) -> Vector2i:
	return Vector2i(residue(point.x+offset),point.y)

## [param point] 按初始行优先编号，用作托盘、占格和图集的稳定下标。
static func index(point: Vector2i) -> int:
	return (point.y+3)*SIDE+point.x+3

## [param point] 的绝对机座位置，单位米。
static func rest(point: Vector2i) -> Vector3:
	return CENTER + Vector3(float(point.x)*STEP.x,0.,float(point.y)*STEP.y)

## [param point] 上相互啮合的水平与垂直倍率相乘。[param inverse] 切换行轮的方向。
static func power(point: Vector2i, inverse: bool) -> int:
	return EXPONENT[point.x+3] + (-1 if inverse else 1)*EXPONENT[point.y+3]

## [param point] 是进给后的实际位置。[param inverse] 指定哪一对承砧落闩。
static func pressed(point: Vector2i, inverse: bool) -> bool:
	return point==anvil(-1,inverse) or point==anvil(1,inverse)

## [param side] 指定左右压齿。由 [param inverse] 决定压在上极还是下极。
static func anvil(side: int, inverse: bool) -> Vector2i:
	return next(Vector2i(3*side,side if inverse else 0))

## 按 [param angle] 俯角、[param orbit] 环绕角与 [param distance] 物距取得校时台镜头。
static func camera(angle: float = PITCH, orbit: float = 0., distance: float = DISTANCE) -> Transform3D:
	var frame := Basis(Vector3.UP, orbit) * Basis(Vector3.RIGHT, -angle) # 先俯视再绕世界竖轴。
	return Transform3D(frame, frame.z * distance)

## 战斗投影固定在同一标定机位。只留逆矩阵的值，观景镜头仍由 [method camera] 按参数独立求解。
static var _battle_view: Transform3D = camera().inverse()

## 把 [param point] 通过正式战斗镜头投射到画布。观景模式没有点击请求。
static func project(point: Vector3) -> Vector2:
	var q := _battle_view * point # 近端视空间。
	return VIEW*.5 + Vector2(q.x, -q.y) * FOCAL / maxf(-q.z, .01)
