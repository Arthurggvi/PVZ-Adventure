## 固定拓扑，不为任何单弹重新创建网格。顶点角色由UV.y传给直线尾迹着色器。
extends RefCounted
var _v:=PackedVector3Array()
var _uv:=PackedVector2Array()
var _idx:=PackedInt32Array()

func build(glow: bool) -> ArrayMesh:
	_v.clear()
	_uv.clear()
	_idx.clear()
	if glow:
		_strip(0,20)
		_strip(1,20)
		_rect(2,-1,1,-1,1)
		_star(3)
		_star(4)
		_strip(5,17)
		for role: int in range(6,10):
			_star(role)
		for role: int in range(10,14):
			_rect(role,-1,1,0,1)
		_strip(14,2)
	else:
		for role: int in range(3):
			_strip(role,20)
		_strip(3,17)
	var arrays: Array=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=_v
	arrays[Mesh.ARRAY_TEX_UV]=_uv
	arrays[Mesh.ARRAY_INDEX]=_idx
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh.custom_aabb=AABB(Vector3(-260,-150,-1),Vector3(520,300,2))
	return mesh

func _point(x: float,y: float,role: int) -> void:
	_v.append(Vector3(x,y,0))
	_uv.append(Vector2(0,float(role)))

func _quad(i: int) -> void:
	_idx.append_array(PackedInt32Array([i,i+1,i+2,i+1,i+3,i+2]))

func _strip(role: int,points: int) -> void:
	var start: int=_v.size()
	for i: int in range(points):
		var unit: float=float(i)/(points-1)
		_point(unit,-1,role)
		_point(unit,1,role)
		if i>0:
			_quad(start+(i-1)*2)

func _rect(role: int,left: float,right: float,top: float,bottom: float) -> void:
	var i: int=_v.size()
	_point(left,top,role)
	_point(left,bottom,role)
	_point(right,top,role)
	_point(right,bottom,role)
	_quad(i)

func _star(role: int) -> void:
	var start: int=_v.size()
	_point(0,0,role)
	for i: int in range(8):
		var p: Vector2=Vector2.from_angle(float(i)*TAU/8)*(1.0 if i%2==0 else 0.14)
		_point(p.x,p.y,role)
	for i: int in range(8):
		_idx.append_array(PackedInt32Array([start,start+1+i,start+1+(i+1)%8]))
