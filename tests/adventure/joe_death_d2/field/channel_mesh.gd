## Spatial conducting channels: a curved 3D centerline and transported cross sections.
## Each tube is projected once; cross-sectional density lives in the material.
extends RefCounted
var vertices:=PackedVector2Array()
var uv:=PackedVector2Array()
var color:=PackedColorArray()
var indices:=PackedInt32Array()

func clear()->void:
	vertices.clear();uv.clear();color.clear();indices.clear()

func project(p:Vector3)->Vector2:
	# XY world plane and independent depth, matching the furnace's existing
	# electrical projection. Z=0 preserves exact fixture and joint endpoints.
	var scale:float=1./maxf(.55,1.+p.z*.0017)
	return Vector2(p.x+p.z*.25,p.y-p.z*.38)*scale+Vector2(600.,330.)*(1.-scale)

func path_point(a:Vector3,b:Vector3,c:Vector3,d:Vector3,u:float,t:float,seed:float,amp:float)->Vector3:
	var p:Vector3=a.bezier_interpolate(b,c,d,u)
	var normal:Vector2=Vector2(d.x-a.x,d.y-a.y).normalized().orthogonal()
	var gate:float=pow(maxf(0.,sin(PI*u)),1.4)
	# Smoothly transported disturbance in the conductor, not new random points.
	var wav:float=(sin(u*19.-t*6.+seed)*.58+sin(u*41.-t*11.+seed*1.7)*.23)
	var n:float=gate*amp*wav
	p.x+=normal.x*n;p.y+=normal.y*n;p.z+=sin(u*13.-t*4.+seed)*amp*.60*gate
	return p

## [start]/[end] restrict the active current packet along its continuous parent path.
func tube(a:Vector3,b:Vector3,c:Vector3,d:Vector3,start:float,end:float,radius:float,power:float,t:float,seed:float,noise_amp:float,packet:bool=true)->void:
	if power<.003 or end-start<.012:return
	var count:int=clampi(ceili((a.distance_to(d)+b.distance_to(c))*(end-start)/18.),12,52)
	var p3:=PackedVector3Array();var p2:=PackedVector2Array()
	for i:int in range(count+1):
		var u:float=lerpf(start,end,float(i)/count)
		var p:Vector3=path_point(a,b,c,d,u,t,seed,noise_amp)
		p3.append(p);p2.append(project(p))
	var base:int=vertices.size()
	# Five transverse samples retain a continuous surface, including a soft boundary.
	var rings:Array[float]=[-1.,-.50,0.,.50,1.]
	for i:int in range(count+1):
		var f:float=float(i)/count
		var tang:Vector2=p2[mini(count,i+1)]-p2[maxi(0,i-1)]
		var side:Vector2=tang.normalized().orthogonal()
		if side.length_squared()<.01:side=Vector2.DOWN
		var depth:float=1./maxf(.55,1.+p3[i].z*.0017)
		var envelope:float=sin(PI*f) if packet else 1.
		var span:float=radius*depth*(.58+.42*envelope)*(.82+.18*sin(f*18.-t*9.+seed))
		var e:float=power*(.28+.72*envelope) if packet else power*(.78+.22*sin(PI*f))
		for j:int in range(rings.size()):
			vertices.append(p2[i]+side*rings[j]*span)
			uv.append(Vector2(lerpf(start,end,f),float(j)/4.))
			color.append(Color(clampf(e,0.,1.),fposmod(seed*.137,1.),0.,1.))
		if i==0:continue
		var k:int=base+(i-1)*5
		for j:int in range(4):
			indices.append_array(PackedInt32Array([k+j,k+j+5,k+j+1,k+j+1,k+j+5,k+j+6]))

func flush(node:CanvasItem)->void:
	if not indices.is_empty():RenderingServer.canvas_item_add_triangle_array(node.get_canvas_item(),indices,vertices,color,uv)
