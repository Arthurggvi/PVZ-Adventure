## 深层公路车辆以站点分组批量实例化；路面和车辆共用离线中心线。
## 只更新视野可及的站点，不为每辆远景车辆创建节点或实时光源。
extends RefCounted

## 生成的道路与站点布局，单位为米。
const Layout := preload("res://scripts/adventure/midnight_city/vertical_city_layout.gd")
## 沿双向道路生成闭合车道的现有权威实现。
const Metro := preload("res://scripts/adventure/midnight_city/city_metro_traffic.gd")
## 按站点和周期副本组织的交通实例批次。
var _groups: Array[Dictionary]=[]
## 每条道路的车道采样和累积距离仅构建一次。
var _routes: Dictionary={}

## [param points] 为中心线数据；[param lane] 为车道横向偏移。
## 返回闭合车道及其累计路程，以便按距离插值。
func _make_route(points: Array,lane: float) -> Dictionary:
	var path:=PackedVector3Array()
	for p: Array in points:
		path.append(Vector3(float(p[0]),float(p[1])+.035,float(p[2])))
	var loop:=Metro.loop_lanes(path,lane)
	var lengths:=PackedFloat32Array([0.0])
	var total:=0.0
	for i: int in range(1,loop.size()):
		total+=loop[i-1].distance_to(loop[i])
		lengths.append(total)
	return {"points":loop,"lengths":lengths,"total":total}

## [param entry] 为预计算车道，[param d] 为行驶距离；返回实际世界坐标。
func _sample(entry: Dictionary,d: float) -> Vector3:
	var lengths: PackedFloat32Array=entry["lengths"]
	var points: PackedVector3Array=entry["points"]
	var distance:=fposmod(d,float(entry["total"]))
	var lo:=0
	var hi:=lengths.size()-1
	while hi-lo>1:
		var mid: int=(lo+hi)>>1
		if lengths[mid]<=distance:
			lo=mid
		else:
			hi=mid
	return points[lo].lerp(points[hi],clampf((distance-lengths[lo])/maxf(.001,lengths[hi]-lengths[lo]),0.0,1.0))

## [param part] 为现有城市周期副本；[param mesh] 和 [param material] 共享。
## 每个站点仅创建一个 MultiMeshInstance3D，不新增视口。
func build(part: Node3D,mesh: Mesh,material: ShaderMaterial) -> void:
	for site: float in Layout.SITES:
		var cars: Array[Dictionary]=[]
		var bounds:=AABB(Vector3(site,-83.0,-442.0),Vector3.ZERO)
		for road: Dictionary in Layout.LOWER:
			if float(road["site"])!=site:
				continue
			var key:=str(site)+String(road["name"])
			if not _routes.has(key):
				_routes[key]=_make_route(road["points"],float(road["lane"]))
			var entry: Dictionary=_routes[key]
			for p: Vector3 in entry["points"]:
				bounds=bounds.expand(p)
			for i: int in range(int(road["cars"])):
				cars.append({"route":entry,"phase":float(entry["total"])*(float(i)+.31)/float(road["cars"]),"rate":float(road["speed"])})
		if cars.is_empty():
			continue
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=mesh
		mm.instance_count=cars.size()
		mm.custom_aabb=bounds.grow(5.0)
		var node:=MultiMeshInstance3D.new()
		node.name="VerticalTraffic_"+str(int(site))
		node.multimesh=mm
		node.material_override=material
		node.layers=2
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.set_meta("life_path_bounds",bounds.grow(5.0))
		part.add_child(node)
		_groups.append({"node":node,"part":part,"site":site,"cars":cars})
	advance(0.0)

## [param route] 为全局周期旅行距离；更新可见站点的批量车辆姿态。
func advance(route: float) -> void:
	for group: Dictionary in _groups:
		var node: MultiMeshInstance3D=group["node"]
		var part: Node3D=group["part"]
		var visible_now:=absf(part.position.x+float(group["site"]))<700.0
		node.visible=visible_now
		if not visible_now:
			continue
		var cars: Array=group["cars"]
		for i: int in range(cars.size()):
			var car: Dictionary=cars[i]
			var entry: Dictionary=car["route"]
			var d:=route*float(car["rate"])+float(car["phase"])
			var p:=_sample(entry,d)
			var tangent:=_sample(entry,d+.35)-_sample(entry,d-.35)
			var yaw:=atan2(tangent.z,-tangent.x)
			var pitch:=-atan2(tangent.y,Vector2(tangent.x,tangent.z).length())
			var basis:=Basis(Vector3.UP,yaw)*Basis(Vector3.BACK,pitch)
			node.multimesh.set_instance_transform(i,Transform3D(basis,p))

## 当前物理道路数及实例批次，用于现有场景诊断。
func diagnostics() -> Dictionary:
	return {"sites":Layout.SITES.size(),"lower_roads":Layout.LOWER.size(),"batches":_groups.size()}
