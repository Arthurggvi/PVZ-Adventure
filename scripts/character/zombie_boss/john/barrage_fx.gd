## 原生过载倾泻：保留批准预览的秒制时序、发射锚点与实体形变后的供能连接。
## 全部特效合并为一个加法几何批次，不分配视口、逐帧图集或贴图。
extends Node2D

## 已批准演出的秒制时间轴。
const Schedule:=preload("res://scripts/character/zombie_boss/john/barrage_schedule.gd")
## 合并绘制的光效三角网格。
const Geometry:=preload("res://scripts/character/zombie_boss/john/barrage_geometry.gd")
## 光弹与尾迹的解析运动。
const Projectiles:=preload("res://scripts/character/zombie_boss/john/barrage_projectiles.gd")
## 背部到手掌的供能通路。
const Charge:=preload("res://scripts/character/zombie_boss/john/barrage_charge.gd")
## 自击雷和触地泄流。
const Overload:=preload("res://scripts/character/zombie_boss/john/barrage_overload.gd")
## 动作驱动必须提供的实体形变锚点。
const KEYS:=["lhand","rhand","ltank","rtank","lshoulder","rshoulder","lshoulder_base","rshoulder_base","core","tube","lupper","rupper","lwrist","rwrist","ltoe","lheel","rtoe","rheel"]

## 本段使用的真实秒制时钟。
var clock:=0.
## 当前蓄力负荷及截止后的衰减。
var charge_power:=0.
## 近期自击雷的指数衰减总强度。
var hit_power:=0.
## 左右手各自的发射脉冲。
var muzzle_energy:=Vector2.ZERO
## 只在首发和首道自击雷出现的全屏短闪。
var flash:=0.
## 发射前的环境压暗。
var blackout:=0.
## 预览屏幕像素单位的解析相机位移。
var camera_impulse:=Vector2.ZERO
## 供环境受光的手掌中心。
var light_center:=Vector2.ZERO
## 供环境受光的角色局部半径。
var light_radius:=150.
## 供环境受光的瞬态强度。
var light_power:=0.
## 本帧至多12个光弹反光锚点。
var reflection_points:=PackedVector3Array()
## 供验收记录的实际可见弹量。
var active_projectiles:=0
## 本次采样跨过的自击雷次数。
var strikes_crossed:=0
## 当前动作独占的CPU事件表。
var _schedule:=Schedule.new()
## 复用CPU数组的合并绘制器。
var _geometry:=Geometry.new()
## 弹体历史轨迹与环境反光采样器。
var _projectiles:=Projectiles.new()
## 反应炉供能与卸压残留绘制器。
var _charge:=Charge.new()
## 本帧实体形变后的准确锚点。
var _points:Dictionary={}
## 用于检测一次性事件的上次采样时间。
var _last_clock:=-1.
## 确保落雷从画面外开始的高度。
var _sky_y:=-1180.

## 创建本节点独享的加法材质，让光效几何与战斗场景叠加。
func _ready()->void:
	var additive:=CanvasItemMaterial.new() # 无贴图的加法混合材质。
	additive.blend_mode=CanvasItemMaterial.BLEND_MODE_ADD
	material=additive

## 用 [param data] 的发射与自击雷事件表初始化动作，清空历史弹道并显示节点。
func configure(data:Dictionary)->void:
	_schedule.configure(data);_projectiles.reset();_last_clock=-1.;show()

## 兼容显式申请动作资源的驱动入口；[param data] 与 [method configure] 使用同一事件表结构。
func prepare(data:Dictionary)->void:
	configure(data)

## 按动作秒数 [param time] 更新本体光照、震屏和一次性事件计数，并请求重绘。
## [param anchors] 提供当前实体形变后的局部锚点；相邻采样时间应单调递增。
func sample(time:float,anchors:Dictionary)->void:
	clock=time;_points=anchors;strikes_crossed=0
	for row:Array in _schedule.strikes: # 当前自击雷事件，用于统计两次采样之间跨过的触发点。
		if _last_clock<float(row[0]) and time>=float(row[0]):strikes_crossed+=1
	_last_clock=time
	charge_power=Schedule.charge(time)*(1.-Schedule.phase(time,Schedule.STOP,Schedule.STOP+.6))
	hit_power=_schedule.hit(time)
	muzzle_energy=Vector2(_schedule.palm(time,0),_schedule.palm(time,1))
	camera_impulse=_schedule.camera(time)
	blackout=.64*Schedule.phase(time,9.25,9.86)*(1.-Schedule.phase(time,Schedule.FIRE,Schedule.FIRE+.23))
	flash=.35*exp(-pow((time-Schedule.FIRE-.015)/.032,2.))
	if not _schedule.strikes.is_empty():flash+=.19*exp(-pow((time-float(_schedule.strikes[0][0])-.018)/.026,2.))
	if anchors.has("lhand") and anchors.has("rhand"):
		light_center=(Vector2(anchors["lhand"])+Vector2(anchors["rhand"]))*.5
	light_radius=120.+100.*charge_power
	light_power=charge_power*charge_power*.55+minf(3.,muzzle_energy.x+muzzle_energy.y)*.23+hit_power*.5
	if is_inside_tree():_sky_y=(get_global_transform_with_canvas().affine_inverse()*Vector2(0.,-55.)).y
	queue_redraw()

## [param shot_index] 对应原始发射行；在 [param world_position] 登记战斗扫掠得到的首个接触点。
## [param impact_time] 为线段内插值后的动作秒数；命中光弹从本帧起停止飞行。
func record_impact(shot_index: int, impact_time: float, world_position: Vector2) -> void:
	_projectiles.record_impact(shot_index, impact_time, world_position, clock)

## 战斗扫掠后更新本帧的可见弹体和环境光源；纯预览直接按时钟采样。
func sample_projectiles() -> void:
	reflection_points = _projectiles.sample(_schedule, clock)
	active_projectiles = _projectiles.visible_count

## 释放本动作的事件和几何内容，清零可见输出并隐藏节点，供下一次动作复用。
func reset()->void:
	_schedule.reset();_geometry.reset();_projectiles.reset();_points={};reflection_points.clear()
	_last_clock=-1.;clock=0.;charge_power=0.;hit_power=0.;muzzle_energy=Vector2.ZERO
	flash=0.;blackout=0.;camera_impulse=Vector2.ZERO;light_power=0.;active_projectiles=0
	hide();queue_redraw()

## 返回事件表中的光弹数与自击雷数，分别存入 x、y，供验收记录。
func event_counts()->Vector2i:
	return Vector2i(_schedule.shots.size(),_schedule.strikes.size())

## 以本帧锚点合并供能、光弹、自击雷和残留几何；锚点不完整时不提交绘制。
func _draw()->void:
	_geometry.reset()
	for key:String in KEYS: # 当前必须存在的实体锚点名称。
		if not _points.has(key):return
	_charge.draw(_geometry,clock,_points,_schedule)
	reflection_points=_projectiles.draw(_geometry,_schedule,clock,global_transform.affine_inverse())
	Overload.draw(_geometry,clock,_points,_schedule,_sky_y)
	_charge.residual(_geometry,clock,_points)
	active_projectiles=_projectiles.visible_count
	_geometry.draw(self)
