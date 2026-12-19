## 从前拱坠落的铜块携带少量余烬，冲击时朝受力盘面的外侧抛出火星，石粉随后翻卷。
## 全部来自同一批三维粒子，深度和遮挡与落石本身一致。
extends MultiMeshInstance3D

## 每块落石保留两股掠过空气的火迹，余下的槽位直到撞击才启用。
const STREAMS := 3
## 每次撞击的浮灰、白热碎片和震起的粗砂总数。
const SHOWER := 39
## 只依赖这一招的时钟，关卡暂停或收回时不留下孤立的动画时间源。
var flame := ShaderMaterial.new()
## 所有飞行槽位之后，第一块可供冲击使用的槽。
var next := 0
## 已写入的最后一段热流。
var cooling := -.1

## 用 [param count] 块实体的上限分配，一块最多一次接触。无实体时不在场景上留下可见实例。
func _init(count: int) -> void:
	flame.shader = preload("res://shaders/adventure/clock_tower/spall.gdshader")
	material_override = flame
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = QuadMesh.new()
	multimesh.instance_count = count*(STREAMS+SHOWER)
	multimesh.visible_instance_count = 0
	multimesh.custom_aabb = AABB(Vector3(-31.,-13.,-27.),Vector3(62.,47.,54.))
	next = count*STREAMS
	for i: int in range(next): # 负时钟为飞行阶段，第四通道为零表示尚未接入视野。
		multimesh.set_instance_transform(i,Transform3D.IDENTITY)
		multimesh.set_instance_custom_data(i,Color(-1.,.0,.0,.0))
	hide()

## [param slot] 指定一块残骸，[param at] 是它的世界位置，[param velocity] 指向真实下落方向。
## [param power] 为滑过视野的强度，撞击或落空后以零撤销。
func streak(slot: int,at: Vector3,velocity: Vector3,power: float) -> void:
	var up := -velocity.normalized() # 尾焰恰好与速度反向。
	var x := up.cross(Vector3.BACK).normalized() # 速度接近铅垂，避开与上向量共线的截面。
	var pose := Transform3D(Basis(x,up,x.cross(up)),at) # 沿流线排布灼热的碎粒。
	for j: int in range(STREAMS): # 铁屑受剪切分成三股，方向随落块转向。
		var id := STREAMS*slot+j # 槽位不会被别的石块抢占。
		multimesh.set_instance_transform(id,pose)
		multimesh.set_instance_custom_data(id,Color(-1.,float(j),float(slot),power))
	if power>.0:
		visible = true

## 取 [param now] 的接触点 [param at] 和碰撞面 [param frame] 发射一次。
## [param force] 根据碎块体积变化。离开平面后的飞尘具有独立惯性，不会被机械托盘带走。
func burst(now: float,at: Vector3,frame: Basis,force: float) -> void:
	var origin := Transform3D(frame.orthonormalized(),at) # 波沿碰到的那片表镜铺开。
	for i: int in range(SHOWER): # 七股粉尘、两层受热的空气和三十点火星。
		multimesh.set_instance_transform(next,origin)
		multimesh.set_instance_custom_data(next,Color(now,float(i),float(next),force))
		next += 1
	cooling = now+.87
	visible = true

## [param now] 也在停表后延续，[param quiet] 时立即截断尚未落地的拖尾，不再产生新爆点。
func advance(now: float,quiet := false) -> void:
	if not visible:
		return
	flame.set_shader_parameter("clock",now)
	flame.set_shader_parameter("stopped",quiet)
	multimesh.visible_instance_count = next
	if now>cooling and quiet:
		hide()
