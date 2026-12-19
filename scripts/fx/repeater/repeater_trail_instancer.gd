## 直线尾迹使用固定网格和GPU曲线；发生折返等复杂轨迹时保留原始三角流。
extends Node2D

const Record=preload("res://scripts/fx/repeater/repeater_trail_record.gd")
const MeshBuilder=preload("res://scripts/fx/repeater/repeater_trail_mesh.gd")
const NORMAL: Shader=preload("res://shaders/repeater/repeater_trail_instanced.gdshader")
const GLOW: Shader=preload("res://shaders/repeater/repeater_trail_instanced_glow.gdshader")
const STRIDE: int=16
class Pair:
	var normal: MultiMeshInstance2D
	var glow: MultiMeshInstance2D
	var data:=PackedFloat32Array()
	var count: int=0

var _normal_mesh: ArrayMesh
var _glow_mesh: ArrayMesh
var _pairs: Dictionary[String,Pair]={}
var _materials: Dictionary[String,ShaderMaterial]={}

func _ready() -> void:
	var builder:=MeshBuilder.new()
	_normal_mesh=builder.build(false)
	_glow_mesh=builder.build(true)

func begin() -> void:
	for pair: Pair in _pairs.values():
		pair.count=0

func _style(record: Record) -> int:
	match record._kind:
		&"morning": return 1
		&"kaguya": return 2
		&"star_dark",&"star_light": return 3
		&"hell": return 4
	return 0

func _material(record: Record,glow: bool) -> ShaderMaterial:
	var key: String="%s/%d/%d" % [record._kind,record.color_index,int(glow)]
	if not _materials.has(key):
		var ink:=ShaderMaterial.new()
		ink.shader=GLOW if glow else NORMAL
		ink.set_shader_parameter("glow_layer",glow)
		ink.set_shader_parameter("style",_style(record))
		ink.set_shader_parameter("plain_halo",13.5 if record._kind==&"shock" else 19.0)
		ink.set_shader_parameter("middle_tint",record._palette[1])
		ink.set_shader_parameter("light_tint",record._palette[2])
		_materials[key]=ink
	return _materials[key]

func _instance(mesh: ArrayMesh,depth: int,material_value: ShaderMaterial) -> MultiMeshInstance2D:
	var node:=MultiMeshInstance2D.new()
	var data:=MultiMesh.new()
	data.transform_format=MultiMesh.TRANSFORM_2D
	data.use_colors=true
	data.use_custom_data=true
	data.mesh=mesh
	node.multimesh=data
	node.material=material_value
	node.z_index=depth
	add_child(node)
	return node

func _pair(record: Record) -> Pair:
	var key: String="%d/%s/%d" % [record.depth,record._kind,record.color_index]
	if not _pairs.has(key):
		var pair:=Pair.new()
		pair.normal=_instance(_normal_mesh,record.depth,_material(record,false))
		pair.glow=_instance(_glow_mesh,record.depth+(2 if record._ornate else 0),_material(record,true))
		_pairs[key]=pair
	return _pairs[key]

## 只有历史确实共线且未折返才采用参数化；尾迹长度始终来自真实历史。
func add(record: Record) -> bool:
	if record._kind==&"hades" or record._points.is_empty():
		return false
	var offset: Vector2=record.position-record._points[0]
	var length_: float=offset.length()
	var axis: Vector2=offset/length_ if length_>0.01 else Vector2.RIGHT
	var last: float=-INF
	for point: Vector2 in record._points:
		var d: Vector2=point-record._points[0]
		var along: float=d.dot(axis)
		if absf(d.cross(axis))>0.5 or along<last-0.1 or along>length_+0.1:
			return false
		last=along
	var pair: Pair=_pair(record)
	var i: int=pair.count
	if i>=pair.normal.multimesh.instance_count:
		var capacity: int=maxi(16,nearest_po2(i+1))
		pair.normal.multimesh.instance_count=capacity
		pair.glow.multimesh.instance_count=capacity
		pair.data.resize(capacity*STRIDE)
	var j: int=i*STRIDE
	pair.data[j]=axis.x
	pair.data[j+1]=-axis.y
	pair.data[j+2]=0
	pair.data[j+3]=record.position.x
	pair.data[j+4]=axis.y
	pair.data[j+5]=axis.x
	pair.data[j+6]=0
	pair.data[j+7]=record.position.y
	pair.data[j+8]=1
	pair.data[j+9]=1
	pair.data[j+10]=1
	pair.data[j+11]=record.alpha()
	pair.data[j+12]=record._age
	pair.data[j+13]=record._phase
	pair.data[j+14]=length_
	pair.data[j+15]=1.0 if record._retire_age<0.0 else -1.0
	pair.count+=1
	return true

func publish(quality: int) -> void:
	for ink: ShaderMaterial in _materials.values():
		ink.set_shader_parameter("quality",quality)
	for pair: Pair in _pairs.values():
		for node: MultiMeshInstance2D in [pair.normal,pair.glow]:
			if pair.count>0:
				node.multimesh.buffer=pair.data
			node.multimesh.visible_instance_count=pair.count
			node.visible=pair.count>0
