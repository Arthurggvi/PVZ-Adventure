## 原画的连续形变：一次构造低密度网格，GPU只改变顶点，绝不拆出/生成美术纹理。
extends Node2D

const X_SEGMENTS: int = 18
const Y_SEGMENTS: int = 24
const DEFORM = preload("res://scripts/adventure/skills/lilizi_chair_drift_pose.gdshader")
var _mesh: MeshInstance2D
var _material: ShaderMaterial
var _height: float
var _width: float

## [param portrait] 已有透明立绘；[param height] 是战场世界像素高度。
func _init(portrait: Texture2D, height: float) -> void:
	_height = height
	_width = height * float(portrait.get_width()) / maxf(1.0, float(portrait.get_height()))
	_mesh = MeshInstance2D.new()
	_mesh.name = "NativePortraitRig"
	_mesh.texture = portrait
	_mesh.mesh = _build_mesh()
	_mesh.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_material = ShaderMaterial.new()
	_material.shader = DEFORM
	_material.set_shader_parameter(&"extent", Vector2(_width, _height))
	_mesh.material = _material
	add_child(_mesh)

## 网格原点固定在椅子底座中心，而不是画面包围盒中心。保留透明边缘及原画纹理。
func _build_mesh() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	for row: int in range(Y_SEGMENTS + 1):
		for column: int in range(X_SEGMENTS + 1):
			var point := Vector2(float(column) / X_SEGMENTS, float(row) / Y_SEGMENTS)
			uv.append(point)
			vertices.append(Vector3((point.x - 0.37) * _width, (point.y - 0.985) * _height, 0.0))
	for row: int in range(Y_SEGMENTS):
		for column: int in range(X_SEGMENTS):
			var a: int = row * (X_SEGMENTS + 1) + column
			var b: int = a + X_SEGMENTS + 1
			indices.append_array(PackedInt32Array([a,a+1,b,a+1,b+1,b]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

## [param lean] 上半身沿惯性偏移；[param compression] 椅柱下沉；[param yaw] 横向透视；
## [param recoil] 碰撞的衰减回弹；[param roll] 整体绕轮基倾斜；[param lift] 离地高度。
func present(ground: Vector2, lean: float, compression: float, yaw: float, recoil: float, roll: float, lift: float, wheel_phase: float, steering: float = 0.0) -> void:
	global_position = ground - Vector2(0.0, lift)
	rotation = roll
	scale = Vector2(yaw, 1.0)
	_material.set_shader_parameter(&"lean", lean)
	_material.set_shader_parameter(&"compression", compression)
	_material.set_shader_parameter(&"recoil", recoil)
	_material.set_shader_parameter(&"wheel_phase", wheel_phase)
	_material.set_shader_parameter(&"steering", steering)
