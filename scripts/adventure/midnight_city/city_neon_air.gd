## 霓虹城区的低空交通。航线由离线城区布局生成，所有模型共享现有光照材质。
extends RefCounted

const Layout := preload("res://scripts/adventure/midnight_city/neon_district_layout.gd")
## 周期副本中的实际飞行器，场景释放时随父节点一起销毁。
var _aircraft: Array[Dictionary]=[]

func _vec3(v: Array) -> Vector3:
	return Vector3(float(v[0]),float(v[1]),float(v[2]))

## [param part] 为已存在的城市周期副本。每条航线仅生成一个实际网格。
func build(part: Node3D,meshes: Dictionary,material: ShaderMaterial) -> void:
	for flight: Dictionary in Layout.AIR:
		var node:=MeshInstance3D.new()
		node.name=String(flight["mesh"])
		node.mesh=meshes[flight["mesh"]] as Mesh
		node.material_override=material
		node.layers=2
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.position=_vec3(flight["center"])
		# CPU 视锥保守边界允许混合投影和移动，不创建额外视口。
		node.extra_cull_margin=120.0
		part.add_child(node)
		_aircraft.append({"node":node,"part":part,"center":node.position,
			"radius":_vec3(flight["radius"]),"speed":float(flight["speed"]),"phase":float(flight["phase"])})

## [param seconds] 为独立城市时间。椭圆航线闭合，飞行器速度与转向连续。
func advance(seconds: float) -> void:
	for entry: Dictionary in _aircraft:
		var node: MeshInstance3D=entry["node"]
		var part: Node3D=entry["part"]
		var center: Vector3=entry["center"]
		var radius: Vector3=entry["radius"]
		var show_now:=absf(part.position.x+center.x)<430.0
		node.visible=show_now
		if not show_now:
			continue
		var t:=seconds*float(entry["speed"])+float(entry["phase"])
		node.position=center+Vector3(cos(t)*radius.x,sin(t*2.0)*radius.y,sin(t)*radius.z)
		var direction:=Vector3(-sin(t)*radius.x,2.0*cos(t*2.0)*radius.y,cos(t)*radius.z)
		var yaw:=atan2(direction.z,-direction.x)
		node.rotation=Vector3(0.0,yaw,clampf(-atan2(direction.y,Vector2(direction.x,direction.z).length()),-.12,.12))

func diagnostics() -> Dictionary:
	var active:=0
	for entry: Dictionary in _aircraft:
		if (entry["node"] as MeshInstance3D).visible:active+=1
	return {"paths":Layout.AIR.size(),"instances":_aircraft.size(),"active":active}
