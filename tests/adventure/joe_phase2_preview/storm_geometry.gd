## Procedural perspective projection of an electrical discharge in three
## spatial coordinates. One submission per depth pass; no frame atlas.
extends RefCounted
var vertices:=PackedVector2Array()
var uv:=PackedVector2Array()
var colors:=PackedColorArray()
var indices:=PackedInt32Array()
static func hashv(x:float)->float:return fposmod(sin(x*127.1+311.7)*43758.5453,1.)
static func project(origin:Vector2,p:Vector3)->Vector2:
	var s:float=1./maxf(.55,1.+p.z*.0025)
	return origin+Vector2(p.x+p.z*.29,-p.y-p.z*.46)*s
func clear()->void:
	vertices.clear();uv.clear();colors.clear();indices.clear()
## Generate a stable irregular conductive channel. Continuous subframe
## drift rather than a brand new random polyline on every render tick.
func channel(origin:Vector2,a:Vector3,b:Vector3,width:float,gain:float,seed:float,t:float,heat:float=0.,length:float=1.,reverse:bool=false)->void:
	if gain<.004 or length<.015:return
	var n:int=clampi(ceili(a.distance_to(b)/15.),9,30)
	var points:=PackedVector2Array()
	var depths:=PackedFloat32Array()
	var spans:=PackedFloat32Array()
	for i:int in range(n+1):
		var f:float=float(i)/float(n)
		var k:float=f*length
		if reverse:k=1.-k
		var p:Vector3=a.lerp(b,k)
		var amp:float=sin(PI*k)
		var q:float=(hashv(seed+float(i)*13.71)-.5)*2.
		var slow:float=sin(k*14.+t*9.+seed)*.60+sin(k*33.-t*15.+seed)*.25
		p.x+=(q*13.+slow*34.)*amp
		p.y+=(hashv(seed+float(i)*19.4)-.5)*22.*amp
		p.z+=sin(k*13.+seed+t*7.)*21.*amp
		points.append(project(origin,p));depths.append(p.z)
		spans.append((.70+.30*sin(k*19.+seed+t*8.)+.22*hashv(seed+i*21.))*width*(.70+.30*sin(PI*k)))
	var base:int=vertices.size()
	for i:int in range(n+1):
		var tangent:Vector2=points[mini(n,i+1)]-points[maxi(0,i-1)]
		var side:Vector2=tangent.normalized().orthogonal()
		if side.length_squared()<.01:side=Vector2.RIGHT
		var scale:float=1./maxf(.55,1.+depths[i]*.0025)
		var r:float=maxf(.8,spans[i]*scale)
		var f:float=float(i)/float(n)
		var alpha:float=gain*lerpf(.68,1.,sin(f*PI))
		var c:=Color(1.,heat,0.,minf(1.,alpha))
		vertices.append(points[i]+side*r);vertices.append(points[i]-side*r)
		uv.append(Vector2(f,0.));uv.append(Vector2(f,1.))
		colors.append(c);colors.append(c)
		if i>0:
			var j:int=base+(i-1)*2
			indices.append_array(PackedInt32Array([j,j+1,j+3,j,j+3,j+2]))
func flush(node:CanvasItem)->void:
	if not indices.is_empty():
		RenderingServer.canvas_item_add_triangle_array(node.get_canvas_item(),indices,vertices,colors,uv)

