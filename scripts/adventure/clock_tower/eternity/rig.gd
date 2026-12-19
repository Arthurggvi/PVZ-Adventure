## 只随钟楼载入的贵金属构件。飞梭、羽轴和眼眶均在真实三维场景树中运动。
extends RefCounted

## 离线加工的金属件，所有同名件共用顶点。
const BANK: MeshLibrary = preload("res://assets/adventure/clock_tower/relics.res")
## 模具的局部 Z 是正面；变到战斗场景的向上方向。
const UP := Basis(Vector3.RIGHT,-PI*.5)
## 共用的受击、红热与釉色，实例之间不共享参数。
var surface := ShaderMaterial.new()
## 整具机械的根轴。
var root := Node3D.new()

## [param parent] 为当前楼层、校时台或图鉴的独立三维舞台。
func _init(parent: Node3D) -> void:
	surface.shader = preload("res://shaders/adventure/clock_tower/relic.gdshader")
	parent.add_child(root)

## 在 [param parent] 的 [param at] 处安装一个局部坐标为 [param frame] 的活动支点。
func axis(parent: Node3D,at: Vector3,frame: Basis = Basis.IDENTITY) -> Node3D:
	var node := Node3D.new() # 一个纯机械轴不承担独立绘制。
	node.transform = Transform3D(frame,at)
	parent.add_child(node)
	return node

## [param parent] 中的 [param key] 构件使用定位点 [param at]、方向 [param frame] 和尺寸 [param size]。
func put(parent: Node3D,key: String,at: Vector3 = Vector3.ZERO,frame: Basis = Basis.IDENTITY,size := 1.) -> MeshInstance3D:
	var node := MeshInstance3D.new() # 资源表由装配图中的名称定位。
	node.mesh = BANK.get_item_mesh(BANK.find_item_by_name(key))
	node.material_override = surface
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.transform = Transform3D(frame.scaled(Vector3.ONE*size),at)
	parent.add_child(node)
	return node

## 求出局部 Z 从 [param a] 指向 [param b] 的装配姿态。以 [param up] 保持铰链绕长轴的方位，[param radius] 缩放截面。
## 牵引索和八足的实例缓冲共用同一段轴向解。
static func shaft_frame(a: Vector3,b: Vector3,up: Vector3 = Vector3.UP,radius := 1.) -> Transform3D:
	var d := b-a # 原始骨轴长度为一。
	var z := d.normalized() # 指向远端的单位轴。
	var x := up.cross(z) # 当腿恰好竖直时使用横轴作备选。
	if x.length_squared()<.0001:
		x = Vector3.RIGHT.cross(z)
	x = x.normalized()
	return Transform3D(Basis(x*radius,z.cross(x)*radius,d),a)

## [param normal] 指向表面正面，[param north] 决定机体的十二点。
static func face(normal: Vector3,north: Vector3 = Vector3.UP) -> Basis:
	var z := normal.normalized() # 法线朝外。
	var x := north.cross(z).normalized() # 水平方向。
	return Basis(x,z.cross(x),z)
