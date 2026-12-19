## Actual spatial surface builder. X/Y are furnace world coordinates
## (Y up); Z is depth. Every ring has thickness, normals and UVs.
extends RefCounted
var vertices:=PackedVector3Array()
var normals:=PackedVector3Array()
var colors:=PackedColorArray()
var uv:=PackedVector2Array()
var indices:=PackedInt32Array()

func clear()->void:
	vertices.clear();normals.clear();colors.clear();uv.clear();indices.clear()

func hashf(s:float)->float:return fposmod(sin(s*127.1+311.7)*43758.5453,1.)

## Cross sections are swept through 3D. Edges are material-space axial tears,
## not uniform 2D triangles, and do not reset between frames.
func tube(path:PackedVector3Array,radii:PackedFloat32Array,seed:float,heat:float,energy:float,kind:float,clock:float,rough:float=.16,sides:int=12)->void:
	if path.size()<2 or energy<.005:return
	var base:int=vertices.size()
	for i:int in range(path.size()):
		var t:float=float(i)/float(path.size()-1)
		var tangent:Vector3=(path[mini(i+1,path.size()-1)]-path[maxi(i-1,0)]).normalized()
		if tangent.length_squared()<.001:tangent=Vector3.UP
		var normal:Vector3=tangent.cross(Vector3.FORWARD).normalized()
		if normal.length_squared()<.001:normal=tangent.cross(Vector3.RIGHT).normalized()
		var binormal:Vector3=tangent.cross(normal).normalized()
		for j:int in range(sides+1):
			var u:float=float(j)/float(sides)
			var a:float=u*TAU
			var field:float=sin(a*3.+seed*1.7+t*4.8-clock*1.35)*.49+sin(a*7.-t*8.4+seed+clock*2.1)*.28
			var fibre:float=pow(absf(sin(a*5.+t*3.+seed)),4.)*.45
			var rr:float=maxf(.10,radii[i]*(1.+rough*(field+fibre)))
			var radial:Vector3=normal*cos(a)+binormal*sin(a)
			vertices.append(path[i]+radial*rr)
			normals.append(radial)
			uv.append(Vector2(u,t));colors.append(Color(heat,clampf(energy,0.,1.),kind,1.))
			if i>0 and j>0:
				var k:int=base+i*(sides+1)+j
				indices.append_array(PackedInt32Array([k-sides-2,k-1,k-sides-1,k-sides-1,k-1,k]))
func append_triangle(a:Vector3,b:Vector3,c:Vector3,heat:float,energy:float,kind:float)->void:
	var n:Vector3=(b-a).cross(c-a).normalized()
	var k:int=vertices.size()
	vertices.append_array(PackedVector3Array([a,b,c]))
	normals.append_array(PackedVector3Array([n,n,n]))
	colors.append_array(PackedColorArray([Color(heat,energy,kind,1.),Color(heat,energy,kind,1.),Color(heat,energy,kind,1.)]))
	uv.append_array(PackedVector2Array([Vector2.ZERO,Vector2.RIGHT,Vector2.DOWN]))
	indices.append_array(PackedInt32Array([k,k+1,k+2]))

func build()->ArrayMesh:
	var m:=ArrayMesh.new()
	if indices.is_empty():return m
	var a:Array=[];a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX]=vertices;a[Mesh.ARRAY_NORMAL]=normals
	a[Mesh.ARRAY_COLOR]=colors;a[Mesh.ARRAY_TEX_UV]=uv;a[Mesh.ARRAY_INDEX]=indices
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
	return m
