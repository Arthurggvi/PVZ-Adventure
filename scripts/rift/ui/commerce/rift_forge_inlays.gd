## 将已装词条表现为可取放的珐琅嵌片；同一镶片既可在砧侧选取，也可在槽位匣对照。
extends RefCounted
class_name RiftForgeInlays

## 共用的机座与局部材质。
var rig: RiftForgeRig
## 按按钮位置保留分格的展示实例。
var pieces: Dictionary={}

## [param id] 工具位或抽屉格，[param at] 设计像素位置，[param data] 品质与印花，[param large] 砧侧夹具比匣内样片略大。
func put(id: String,at: Vector2,data: Dictionary,large: bool=false) -> void:
	var signature: String=str(data.get("signature","empty")) # 分格内容未变时原件复用。
	if pieces.has(id) and str(pieces[id].get_meta("signature"))==signature:
		pieces[id].position=rig.stage.point(at,.32)
		return
	drop(id)
	var m:=rig.m # 机床本身的铜框和衬皮。
	var chip:=m.joint(rig,rig.stage.point(at,.32)) # 槽位展示所用的浅角度。
	chip.set_meta("signature",signature)
	pieces[id]=chip
	chip.rotation=Vector3(-.15,-.13,-.055)
	chip.scale=Vector3.ONE*(1.20 if large else .73)
	m.block(chip,Vector3.ZERO,Vector3(.77,.38,.098),m.IRON)
	m.block(chip,Vector3(0,0,.057),Vector3(.69,.29,.056),m.BRASS)
	m.block(chip,Vector3(0,0,.093),Vector3(.58,.20,.022),data.get("tint",m.LEATHER))
	if not data.is_empty():
		m.block(chip,Vector3(0,0,.108),Vector3(.14,.14,.025),m.GOLD).rotation.z=PI*.25
	for x: float in [-.297,.297]: m.bolt(chip,Vector3(x,0,.086),.023) # 保持打孔和紧定件可见。
	rig.stage.set_layer(chip,rig.stage.SHELF)
	rig.stage.request_layout_update()

## [param id] 收起这个分格的镶片或夹座。
func drop(id: String) -> void:
	if pieces.has(id):
		pieces[id].hide()
		pieces[id].queue_free()
	pieces.erase(id)
