## 已付订购费的实物带有蜡印；印和商品绕同一轴旋转，普通库存从不加盖。
extends RefCounted

## [param state] 当前已保存柜台，[param slot] 待检查货位，[param obj] 同一件可在货架和灯下切换的原物。
static func mark(state: RiftRunState,slot: int,obj: RiftPhysicalObject) -> void:
	var order: Dictionary=state.data.commerce.order # 已确认的订单仅在该代货品上生效。
	if order.is_empty() or int(order.slot)!=slot or int(order.generation)!=int(state.data.commerce.refresh): return
	if obj.body.has_node("OrderWax"): return
	var stamp:=Node3D.new() # 独立挂在正面右上角，露出压印边。
	stamp.name="OrderWax"
	obj.body.add_child(stamp)
	stamp.position=Vector3(.75,.94,.061)
	var wax:=CylinderMesh.new() # 实体薄蜡印的圆柱轴朝向卡面法线。
	wax.top_radius=.194
	wax.bottom_radius=.204
	wax.height=.032
	wax.radial_segments=16
	var seal:=MeshInstance3D.new() # 赤褐色封蜡与黄铜纸边区分。
	seal.mesh=wax
	seal.material_override=RiftPhysicalInk.solid(Color("#86402e"),.12,.55)
	seal.rotation.x=PI*.5
	stamp.add_child(seal)
	RiftPhysicalInk.lettering(stamp,"订",Vector3(0,0,.019),.226,Color("#f5d59a"))
