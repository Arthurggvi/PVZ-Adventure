## 每个实际深度和颜色共享原生星弹纹理及星点材质；实例数据传递年龄和错相。
extends Node2D

const Flight = preload("res://scripts/adventure/abandoned_school/phase_star_flight.gd")
const MeshSource = preload("res://scripts/adventure/abandoned_school/phase_pea_art.gd")
const SHADER: Shader = preload("res://shaders/repeater/repeater_star_batch.gdshader")
const STRIDE: int=16
class Batch:
	var node: MultiMeshInstance2D
	var data := PackedFloat32Array()
	var count: int=0

var _body_mesh: ArrayMesh
var _shadow_mesh: ArrayMesh
var _body_texture: Texture2D
var _shadow_texture: Texture2D
var _body_pose: Transform2D
var _shadow_pose: Transform2D
var _body: Dictionary[Vector3i,Batch]={}
var _shadow: Dictionary[int,Batch]={}
var _ghost: Dictionary[int,Batch]={}
var _materials: Dictionary[Vector2i,ShaderMaterial]={}
var _exposure: ShaderMaterial
var _pending: Array=[]
var _dirty: bool=false
var _fade: float=0.0
var _frozen: bool=true

func configure(body: Sprite2D,shadow: Sprite2D) -> void:
	_body_mesh=MeshSource._sprite_mesh(body)
	_shadow_mesh=MeshSource._sprite_mesh(shadow)
	_body_texture=body.texture
	_shadow_texture=shadow.texture
	_body_pose=body.transform
	_shadow_pose=shadow.transform

func _ready() -> void:
	set_process(_dirty)

func set_exposure_material(material_value: ShaderMaterial) -> void:
	_exposure=material_value
	for batch: Batch in _ghost.values():
		batch.node.material=material_value

func _make(mesh: Mesh,texture: Texture2D,z: int,ink: Material=null) -> Batch:
	var result:=Batch.new()
	var node:=MultiMeshInstance2D.new()
	var mesh_data:=MultiMesh.new()
	mesh_data.transform_format=MultiMesh.TRANSFORM_2D
	mesh_data.use_colors=true
	mesh_data.use_custom_data=true
	mesh_data.mesh=mesh
	node.multimesh=mesh_data
	node.texture=texture
	node.material=ink
	node.z_index=z
	add_child(node)
	result.node=node
	return result

func _body_batch(flight: Flight) -> Batch:
	var key:=Vector3i(flight.lane,flight.payload.generation,posmod(flight.payload.color_index,5))
	if not _body.has(key):
		var color_key:=Vector2i(key.y,key.z)
		if not _materials.has(color_key):
			var ink: ShaderMaterial=RepeaterVisualPalette.make_material(flight.payload.kind(),key.z)
			ink.shader=SHADER
			var colors: PackedColorArray=RepeaterVisualPalette.colors(flight.payload.kind(),key.z)
			ink.set_shader_parameter("shadow_color",colors[0])
			ink.set_shader_parameter("body_color",colors[1])
			ink.set_shader_parameter("light_color",colors[2])
			_materials[color_key]=ink
		_body[key]=_make(_body_mesh,_body_texture,flight.depth(),_materials[color_key])
	return _body[key]

func _shadow_batch(lane: int) -> Batch:
	if not _shadow.has(lane):
		_shadow[lane]=_make(_shadow_mesh,_shadow_texture,lane*50+44)
	return _shadow[lane]

func _ghost_batch(lane: int) -> Batch:
	if not _ghost.has(lane):
		_ghost[lane]=_make(_body_mesh,_body_texture,lane*50+44,_exposure)
	return _ghost[lane]

func _write(batch: Batch,pose: Transform2D,tint: Color,age: float,phase_value: float) -> void:
	var i: int=batch.count
	var mesh: MultiMesh=batch.node.multimesh
	if i>=mesh.instance_count:
		var capacity: int=maxi(16,nearest_po2(i+1))
		mesh.instance_count=capacity
		batch.data.resize(capacity*STRIDE)
	var j: int=i*STRIDE
	batch.data[j]=pose.x.x
	batch.data[j+1]=pose.y.x
	batch.data[j+2]=0
	batch.data[j+3]=pose.origin.x
	batch.data[j+4]=pose.x.y
	batch.data[j+5]=pose.y.y
	batch.data[j+6]=0
	batch.data[j+7]=pose.origin.y
	batch.data[j+8]=tint.r
	batch.data[j+9]=tint.g
	batch.data[j+10]=tint.b
	batch.data[j+11]=tint.a
	batch.data[j+12]=age
	batch.data[j+13]=phase_value
	batch.data[j+14]=0
	batch.data[j+15]=0
	batch.count+=1

func _publish(batches: Dictionary) -> void:
	for batch: Batch in batches.values():
		if batch.count>0:
			batch.node.multimesh.buffer=batch.data
		batch.node.multimesh.visible_instance_count=batch.count
		batch.node.visible=batch.count>0

func request(flights: Array) -> void:
	_pending=flights
	_dirty=true
	set_process(true)

func _process(_delta: float) -> void:
	if _dirty:
		_dirty=false
		_draw_flights(_pending,false)
	_pending=[]
	set_process(false)

func _draw_flights(flights: Array,ghosts: bool) -> void:
	for batch: Batch in _body.values():
		batch.count=0
	for batch: Batch in _shadow.values():
		batch.count=0
	if ghosts:
		for batch: Batch in _ghost.values():
			batch.count=0
	for flight: Flight in flights:
		if not flight.active:
			continue
		var pose:=Transform2D(flight.rotation(),flight.position)
		_write(_body_batch(flight),pose*_body_pose,Color.WHITE,flight.age,float(flight.identity%97))
		_write(_shadow_batch(flight.lane),Transform2D(0.0,flight.position)*_shadow_pose,Color.WHITE,0,0)
		if ghosts:
			var batch: Batch=_ghost_batch(flight.lane)
			for i: int in range(flight.history.size()):
				if batch.count>=384:
					break
				_write(batch,Transform2D(flight.rotation(),flight.history[i])*_body_pose,Color(1,1,1,0.11+0.42*float(i+1)/flight.history.size()),0,0)
	_publish(_body)
	_publish(_shadow)
	if ghosts:
		_publish(_ghost)

func set_frozen(value: bool,flights: Array) -> void:
	if _frozen==value:
		return
	_frozen=value
	if value:
		_pending=[]
		_dirty=false
		set_process(false)
		_draw_flights(flights,true)
		for batch: Batch in _ghost.values():
			batch.node.self_modulate.a=1.0
	else:
		_fade=0.2

func advance_fade(delta: float) -> void:
	if _frozen or _fade<=0.0:
		return
	_fade=maxf(0,_fade-delta)
	for batch: Batch in _ghost.values():
		batch.node.self_modulate.a=_fade/0.2
		if _fade==0:
			batch.node.hide()

func clear() -> void:
	_pending=[]
	_dirty=false
	set_process(false)
	for batches: Dictionary in [_body,_shadow,_ghost]:
		for batch: Batch in batches.values():
			batch.count=0
			batch.node.hide()
			batch.node.multimesh.visible_instance_count=0
