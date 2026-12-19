## 原身体网格资源回归；仅显式 --bake 重新生成两套已审定拓扑。
extends Node
const OUT="res://scripts/character/zombie_boss/joe/death/body/"
func _ready()->void:
	for low:bool in [false,true]:
		var points:=PackedVector2Array();var uv:=PackedVector2Array();var indices:=PackedInt32Array()
		var w:int=41 if low else 61;var h:int=61 if low else 91
		for y:int in range(h):
			for x:int in range(w):
				var p:=Vector2(float(x)/(w-1),float(y)/(h-1))
				uv.append(p);points.append(p*Vector2(400.,600.))
				if x<w-1 and y<h-1:
					var i:int=y*w+x;indices.append_array(PackedInt32Array([i,i+1,i+w,i+1,i+w+1,i+w]))
		var a:Array=[];a.resize(Mesh.ARRAY_MAX);a[Mesh.ARRAY_VERTEX]=points;a[Mesh.ARRAY_TEX_UV]=uv;a[Mesh.ARRAY_INDEX]=indices
		var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
		var path:String=OUT+("death_mesh_low.res" if low else "death_mesh_full.res")
		if "--bake" in OS.get_cmdline_user_args():assert(ResourceSaver.save(mesh,path,ResourceSaver.FLAG_COMPRESS)==OK)
		var disk:ArrayMesh=ResourceLoader.load(path,"ArrayMesh",ResourceLoader.CACHE_MODE_IGNORE) as ArrayMesh
		assert(disk!=null)
		var x:Array=mesh.surface_get_arrays(0);var y:Array=disk.surface_get_arrays(0)
		for idx:int in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_INDEX]:assert(x[idx]==y[idx])
		print("JOE_MESH_EXACT ",path," vertices=",points.size()," indices=",indices.size())
	get_tree().quit(0)
