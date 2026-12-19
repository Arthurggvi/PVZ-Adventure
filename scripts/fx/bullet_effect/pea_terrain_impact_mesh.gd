## 雪地撞地共用的不可变几何，源尺寸与碎片数由样本传入。
extends RefCounted

## 一张原溅射和十张原尺寸碎片；UV整数部分是片号，零为溅射。
static func build(splat: Rect2, fragment_size: Vector2, amount: int, lifetime: float) -> ArrayMesh:
	var vertices := PackedVector2Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for index: int in range(amount+1):
		var rect: Rect2 = splat if index == 0 else Rect2(-fragment_size*0.5,fragment_size)
		var base: int = vertices.size()
		vertices.append_array(PackedVector2Array([rect.position,Vector2(rect.end.x,rect.position.y),rect.end,Vector2(rect.position.x,rect.end.y)]))
		uvs.append_array(PackedVector2Array([Vector2(0,index+0.1),Vector2(1,index+0.1),Vector2(1,index+0.9),Vector2(0,index+0.9)]))
		indices.append_array(PackedInt32Array([base,base+1,base+2,base,base+2,base+3]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var reach: float = 80.0*lifetime+50.0*lifetime*lifetime+fragment_size.length()
	result.custom_aabb = AABB(Vector3(-reach,-reach,-1),Vector3(reach*2,reach*2,2))
	return result
