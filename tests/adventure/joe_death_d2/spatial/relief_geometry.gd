## Reconstruct the four decks from original alpha. The deep well is a
## separate relief surface; underside strips are derived from actual art edges.
extends RefCounted
const BOUNDS:=Vector2(1500.,750.)
const START:=Vector2(-200.,0.)
var projector:RefCounted
var platform_image:Image
var edge_points:Array[PackedVector2Array]=[]

func bind(p:RefCounted,texture:Texture2D)->void:
	projector=p;platform_image=texture.get_image()
	if platform_image.is_compressed():platform_image.decompress()
	var w:int=platform_image.get_width();var h:int=platform_image.get_height()
	for row:int in range(4):
		var bottom:float=[.315,.478,.645,.819][row]
		var top:float=[.15,.31,.48,.65][row]
		var pts:=PackedVector2Array()
		for i:int in range(43):
			var u:float=lerpf(.139,.861,float(i)/42.)
			var x:int=clampi(roundi(u*float(w-1)),0,w-1)
			var y0:int=roundi(bottom*h)
			var min_y:int=roundi(top*h)
			while y0>min_y and platform_image.get_pixel(x,clampi(y0,0,h-1)).a<.76:y0-=1
			pts.append(Vector2(u,float(y0)/h))
		edge_points.append(pts)
	print("D2_RELIEF_DECKS alpha_edges=",edge_points.size())

func _world(uv:Vector2)->Vector2:return START+uv*BOUNDS
func _vertex(uv:Vector2,layer:int)->Vector2:
	var p:Vector2=_world(uv)
	if layer==0:
		var depth:float=-445.-112.*smoothstep(.25,1.,uv.y)
		return projector.point(p,depth)
	return projector.point(p,projector.deck_depth(p.y))

func surface(layer:int)->ArrayMesh:
	var vertices:=PackedVector2Array();var uv:=PackedVector2Array();var index:=PackedInt32Array()
	# The source is not a bitmap of a whole battle: just the corresponding
	# native art layer. Platform alpha preserves all real holes and supports.
	var nx:int=18 if layer==0 else 30
	var ny:int=16 if layer==0 else 46
	var from:=Vector2(-.12,-.14) if layer==0 else Vector2.ZERO
	var to:=Vector2(1.12,1.14) if layer==0 else Vector2.ONE
	for y:int in range(ny+1):
		for x:int in range(nx+1):
			var p:=Vector2(lerpf(from.x,to.x,float(x)/nx),lerpf(from.y,to.y,float(y)/ny))
			uv.append(p);vertices.append(_vertex(p,layer))
			if x>0 and y>0:
				var k:int=y*(nx+1)+x
				index.append_array(PackedInt32Array([k-nx-2,k-nx-1,k-1,k-1,k-nx-1,k]))
	return _mesh(vertices,uv,index)

func underside()->ArrayMesh:
	var vertices:=PackedVector2Array();var uv:=PackedVector2Array();var idx:=PackedInt32Array()
	for line:PackedVector2Array in edge_points:
		var base:int=vertices.size()
		for i:int in range(line.size()):
			var src:Vector2=line[i]
			var p:Vector2=_world(src)
			var z:float=projector.deck_depth(p.y)
			# Thickness is depth separation. At the neutral view the underside
			# is edge-on; the original deck surface retains its painted texture.
			vertices.append(projector.point(p,z))
			vertices.append(projector.point(p+Vector2(0.,3.),z-38.))
			uv.append(src-Vector2(0.,.006))
			uv.append(src-Vector2(0.,.013))
			if i>0:
				var k:int=base+i*2
				idx.append_array(PackedInt32Array([k-2,k-1,k,k,k-1,k+1]))
	return _mesh(vertices,uv,idx)
func _mesh(v:PackedVector2Array,u:PackedVector2Array,i:PackedInt32Array)->ArrayMesh:
	var a:Array=[];a.resize(Mesh.ARRAY_MAX);a[Mesh.ARRAY_VERTEX]=v;a[Mesh.ARRAY_TEX_UV]=u;a[Mesh.ARRAY_INDEX]=i
	var m:=ArrayMesh.new();m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a);return m
