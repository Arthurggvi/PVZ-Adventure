## 单批次轮胎水雾：从实际模型的轮胎 UV 元数据提取轮轴及接地点。
extends Node3D

var _sources: Array[Dictionary] = []
var _batch: MultiMeshInstance3D
var _mesh: MultiMesh
var _material: ShaderMaterial

## 解析车辆的实际网格，避免再维护一套轮轴硬编码。
func setup(vehicles: Array[MeshInstance3D], material: ShaderMaterial, layer_mask: int) -> void:
	_material = material
	for vehicle: MeshInstance3D in vehicles:
		if not is_instance_valid(vehicle):
			continue
		var wheels: Dictionary = {}
		for surface: int in range(vehicle.mesh.get_surface_count()):
			var arrays: Array = vehicle.mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
			if vertices.size() != uv.size():
				continue
			for i: int in range(vertices.size()):
				if uv[i].x >= -900.0:
					continue
				var v: Vector3 = vertices[i]
				var key := Vector2i(roundi((uv[i].x+1000.0)*100.0),1 if v.z>=0.0 else -1)
				var span: Vector2 = wheels.get(key,Vector2(v.z,v.z))
				wheels[key] = Vector2(minf(span.x,v.z),maxf(span.y,v.z))
		for key: Vector2i in wheels:
			var span: Vector2 = wheels[key]
			_sources.append({"vehicle":vehicle,"point":Vector3(float(key.x)/100.0,0.0,(span.x+span.y)*.5),"side":float(key.y)})
	var strip := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	# 沿实际运动反向扩张，水雾从轮胎接地点升起并贴地消散。
	arrays[Mesh.ARRAY_VERTEX]=PackedVector3Array([Vector3(0,.04,-.20),Vector3(1,.43,-.5),Vector3(1,.43,.5),Vector3(0,.04,.20)])
	arrays[Mesh.ARRAY_TEX_UV]=PackedVector2Array([Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,1)])
	arrays[Mesh.ARRAY_INDEX]=PackedInt32Array([0,1,2,0,2,3])
	strip.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	_mesh=MultiMesh.new()
	_mesh.transform_format=MultiMesh.TRANSFORM_3D
	_mesh.use_custom_data=true
	_mesh.mesh=strip
	_mesh.instance_count=_sources.size()
	_batch=MultiMeshInstance3D.new()
	_batch.name="TireWaterWakeBatch"
	_batch.multimesh=_mesh
	_batch.material_override=_material
	_batch.layers=layer_mask
	_batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_batch)
	visible=false

## [param speed] 与路面、车轮使用同一物理速度；[param wetness] 是水膜蓄积量。
func advance(speed: float, rain: float, wetness: float, clock: float, reduced: bool) -> void:
	if _mesh==null:
		return
	visible=rain>.012 and not reduced and speed>15.0
	if not visible:
		return
	_material.set_shader_parameter("rain_amount",rain)
	_material.set_shader_parameter("wetness",wetness)
	_material.set_shader_parameter("weather_clock",clock)
	var ratio:=clampf(speed/420.0,.04,1.3)
	var count:=0
	for i: int in range(_sources.size()):
		var entry: Dictionary=_sources[i]
		var vehicle: MeshInstance3D=entry["vehicle"]
		if not is_instance_valid(vehicle) or not vehicle.visible:
			continue
		var point: Vector3=vehicle.global_transform*(entry["point"] as Vector3)
		if absf(point.x)>34.0:
			continue
		var size:=Vector3(lerpf(.65,3.8,ratio),lerpf(.35,1.25,ratio),lerpf(.38,1.42,ratio))
		var offset:=Vector3(.22,0.0,float(entry["side"])*.30)
		_mesh.set_instance_transform(count,Transform3D(Basis.IDENTITY.scaled(size),point+offset))
		_mesh.set_instance_custom_data(count,Color(ratio,fposmod(float(i)*.618,1.0),0.0,1.0))
		count+=1
	_mesh.visible_instance_count=count
