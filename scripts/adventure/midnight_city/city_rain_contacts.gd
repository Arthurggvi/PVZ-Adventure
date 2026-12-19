## 固定预算的真实甲板接触雨花。每个实例独立起落，使用当前车辆的变换和原有遮挡。
extends Node3D
const Deck := preload("res://scripts/adventure/midnight_city/city_deck_geometry.gd")
var _batches: Array[MultiMeshInstance3D]=[]
var _material: ShaderMaterial
var _bridge: MeshInstance3D

func setup(truck: MeshInstance3D,bridge: MeshInstance3D,material: ShaderMaterial,layers_mask: int) -> void:
	_material=material
	_bridge=bridge
	# 各面分层：湿泥土吸收水分，金属桥和控制舱边缘水花更亮。
	var rng:=RandomNumberGenerator.new()
	rng.seed=73211
	var soil: Array[Vector3]=[]
	for row: int in range(6):
		for column: int in range(12):
			var u: float=(float(column)+rng.randf_range(.15,.85))/12.0
			var v: float=(float(row)+rng.randf_range(.15,.85))/6.0
			var local:=Vector3(lerpf(-Deck.GRID_HALF.x,Deck.GRID_HALF.x,u),Deck.HEIGHT,lerpf(-Deck.GRID_HALF.y,Deck.GRID_HALF.y,v))
			soil.append(truck.global_transform*local)
	_build(soil,0.0,layers_mask,rng)
	# 前后窄金属甲板与桥铰链均由载具权威几何推导。
	var rim: Array[Vector3]=[]
	for i: int in range(16):
		var x:=lerpf(-9.2,9.2,(float(i/2)+.5)/8.0)
		var side: float=-1.0 if i%2==0 else 1.0
		rim.append(truck.global_transform*Vector3(x,Deck.HEIGHT,side*5.15))
	_build(rim,1.0,layers_mask,rng)
	var walkway: Array[Vector3]=[]
	for i: int in range(16):
		var x:=Deck.BOARDING_HINGE_X+rng.randf_range(.15,Deck.BOARDING_LENGTH-.15)
		var z:=rng.randf_range(-Deck.WALKWAY_HALF_WIDTH+.18,Deck.WALKWAY_HALF_WIDTH-.18)
		walkway.append(truck.global_transform*Vector3(x,Deck.HEIGHT,z))
	_build(walkway,1.0,layers_mask,rng)

func _build(points: Array[Vector3],metal: float,layers_mask: int,rng: RandomNumberGenerator) -> void:
	var quad:=QuadMesh.new()
	quad.size=Vector2(1.0,1.0)
	var mesh:=MultiMesh.new()
	mesh.transform_format=MultiMesh.TRANSFORM_3D
	mesh.use_custom_data=true
	mesh.mesh=quad
	mesh.instance_count=points.size()
	for i: int in range(points.size()):
		var scale:=Vector3(rng.randf_range(.28,.52),rng.randf_range(.20,.34),1.0)
		var basis:=Basis(Vector3.UP,rng.randf_range(-.40,.40)).scaled(scale)
		var origin:=points[i]+Vector3(0,scale.y*.51+.012,0)
		mesh.set_instance_transform(i,Transform3D(basis,origin))
		mesh.set_instance_custom_data(i,Color(rng.randf(),rng.randf(),metal,1.0))
	var batch:=MultiMeshInstance3D.new()
	batch.multimesh=mesh
	batch.material_override=_material
	batch.layers=layers_mask
	batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	batch.visible=false
	add_child(batch)
	_batches.append(batch)

func advance(rain: float,clock: float,reduced: bool) -> void:
	var active:=rain>.018 and not reduced
	if active:
		_material.set_shader_parameter("rain_amount",rain)
		_material.set_shader_parameter("weather_clock",clock)
	for i: int in range(_batches.size()):
		_batches[i].visible=active and (i!=2 or (is_instance_valid(_bridge) and _bridge.visible and _bridge.scale.x>.96))
