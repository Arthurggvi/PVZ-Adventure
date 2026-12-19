## 材料柜为实木槽框、四只带底沿的绒衬凹格以及铆接的下缘拉手。
extends RefCounted
class_name RiftForgeCabinet

## 工作台与真材质工厂。
var m: RiftForgeMetal
## 当前柜体及随夹具留出空间的四格托。
var root: Node3D
## 四格整体下移时顶部夹具选择保留原位。
var tray: Node3D
## 局部木纤维与布纹着色器。
const GRAIN:=preload("res://scripts/rift/ui/commerce/rift_forge_cabinet.gdshader")

## [param parent] 机座，[param stage] 舞台，[param metal] 局部材质；实物直接插在带前挡边的凹格中。
func build(parent: Node3D,stage: RiftPhysicalStage,metal: RiftForgeMetal) -> void:
	m=metal
	root=m.joint(parent,stage.point(Vector2(1248,420),-.65))
	_board(root,Vector3.ZERO,Vector3(3.02,5.72,.25),Color("614631"))
	_board(root,Vector3(0,0,.142),Vector3(2.82,5.52,.09),Color("373326"))
	_board(root,Vector3(0,-.08,.193),Vector3(2.73,5.25,.038),Color("35302a"))
	tray=m.joint(root,Vector3.ZERO)
	for i: int in 4: # 四只可触及且有独立深度的库存格。
		var center: Vector3=root.to_local(stage.point(Vector2(1247,258+98*i),-.42)) # 对齐原生行的可见中心。
		_board(tray,center,Vector3(2.66,.91,.055),Color("251d18"))
		_board(tray,center+Vector3(0,-.009,.038),Vector3(2.52,.78,.022),Color("38463a"),true)
		_board(tray,center+Vector3(0,-.447,.075),Vector3(2.69,.105,.114),Color("6a4d35"))
		m.block(tray,center+Vector3(0,-.410,.136),Vector3(2.53,.014,.015),Color("a88a59"))
		for sx: int in [-1,1]: # 厚木侧壁把衬绒夹在凹格底部。
			_board(tray,center+Vector3(sx*1.31,0,.065),Vector3(.058,.82,.128),Color("514333"))
	for sx: int in [-1,1]: # 角铁、铜插销和下缘凸出的手柄座。
		m.block(root,Vector3(sx*1.43,0,.173),Vector3(.031,5.42,.035),Color("8b704a"))
		for sy: int in [-1,1]: # 固定柜体的四颗开槽螺钉。
			m.block(root,Vector3(sx*1.36,sy*2.70,.174),Vector3(.23,.19,.058),m.IRON)
			m.bolt(root,Vector3(sx*1.36,sy*2.70,.208),.052)
		m.rod(root,Vector3(sx*.30,-2.63,.17),Vector3(sx*.30,-2.63,.34),.054,m.BRASS)
	m.rod(root,Vector3(-.35,-2.63,.34),Vector3(.35,-2.63,.34),.047,m.BRASS)

## [param parent] 父件，[param at] 位置，[param size] 全尺寸，[param color] 染色，[param felt] 为真时使用密织布纹。
func _board(parent: Node3D,at: Vector3,size: Vector3,color: Color,felt: bool=false) -> void:
	var mesh:=m.block(parent,at,size,color) # 真实倒角端面反射室内光源。
	var material:=ShaderMaterial.new() # 板件尺寸用于在深色嵌槽周围产生软暗角。
	material.shader=GRAIN
	material.set_shader_parameter("dye",color)
	material.set_shader_parameter("fabric",felt)
	material.set_shader_parameter("extent",Vector2(size.x,size.y)*.5)
	mesh.material_override=material
