## Dark plasma/particulate sheets advect around the true energy column.
## Projected tessellated surfaces with finite width, no brush-like arcs.
extends Node2D
const Shade=preload("dark_bands.gdshader")
var vertices:=PackedVector2Array()
var uv:=PackedVector2Array()
var colors:=PackedColorArray()
var indices:=PackedInt32Array()
var state:Dictionary={}
var centre:Vector2
var blast:Vector2
var rear:bool
var mat:ShaderMaterial
func bind(back:bool)->void:
	rear=back;mat=ShaderMaterial.new();mat.shader=Shade;material=mat
func sample(q:Dictionary,c:Vector2,o:Vector2)->void:
	state=q;centre=c;blast=o;mat.set_shader_parameter("clock",q.t);queue_redraw()
func project(p:Vector3,o:Vector2)->Vector2:
	var d:float=1./maxf(.53,1.+p.z/730.)
	return o+Vector2(p.x,p.y)*d
func _band(i:int,r:float,h:float,t:float,amp:float,origin:Vector2,after:bool)->void:
	var pts:=PackedVector3Array()
	var span:float=3.5+float(i%3)*.28
	for k:int in range(51):
		var u:float=float(k)/50.
		var phi:float=t*1.40+float(i)*2.03+u*span
		var z:float=sin(phi)*r*.72
		var y:float=(u-.5)*h+float(i-2)*61.+sin(phi*1.17)*r*.40
		if after:y*=.80
		var p:=Vector3(cos(phi)*r,y,z)
		if (z>0.)==rear:pts.append(p)
		else:
			_flush(pts,amp,i,origin);pts.clear()
	_flush(pts,amp,i,origin)
func _flush(p:PackedVector3Array,amp:float,i:int,o:Vector2)->void:
	if p.size()<3:return
	var base:int=vertices.size()
	for j:int in range(p.size()):
		var f:float=float(j)/float(p.size()-1)
		var a:Vector2=project(p[j],o)
		var tangent:Vector2=project(p[mini(j+1,p.size()-1)],o)-project(p[maxi(j-1,0)],o)
		var n:Vector2=tangent.normalized().orthogonal()
		var phase:float=float(state.t)*3.+f*15.+i*2.
		var width:float=(15.+i%3*8.)*amp*pow(maxf(.001,sin(PI*f)),.58)*(.70+.30*sin(phase))
		var depth:float=1./maxf(.53,1.+p[j].z/730.)
		for k:int in range(3):
			vertices.append(a+n*(float(k)-1.)*width*depth)
			uv.append(Vector2(f,float(k)*.5));colors.append(Color(1.,1.,1.,amp))
		if j==0:continue
		var k:int=base+(j-1)*3
		for z:int in range(2):indices.append_array(PackedInt32Array([k+z,k+z+3,k+z+1,k+z+1,k+z+3,k+z+4]))
func _draw()->void:
	vertices.clear();uv.clear();colors.clear();indices.clear()
	if state.is_empty():return
	var t:float=state.t;var a:float=state.age
	var level:float=state.column
	var sc:float=1. if state.final else .64
	if a<0. and level>.02:
		for i:int in range(4):
			_band(i,(105.+i*28.)*sc*level,620.*level*sc,t,level*(1.-float(state.hush)),centre,false)
	elif a>=.08 and a<1.25:
		var v:float=1.-exp(-a*3.6)
		var power:float=smoothstep(.08,.17,a)*(1.-smoothstep(.27,1.22,a))*.72
		for i:int in range(2):
			_band(i,(100.+v*325.+i*65.)*sc,270.*v*sc,t*.60,power,blast+Vector2(-v*215.,0.),true)
	if not indices.is_empty():RenderingServer.canvas_item_add_triangle_array(get_canvas_item(),indices,vertices,colors,uv)
