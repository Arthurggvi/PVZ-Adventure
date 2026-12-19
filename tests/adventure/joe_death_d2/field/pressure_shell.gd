## 3D pressure front on expanding ellipsoidal shells. The angle, radius,
## thickness and velocity are continuous, with near/rear spatial separation.
extends Node2D
const SurfaceShader=preload("pressure_shell.gdshader")
var mat:ShaderMaterial
var q:Dictionary={}
var source:Vector2
var rear:bool
var points:=PackedVector2Array()
var uv:=PackedVector2Array()
var cols:=PackedColorArray()
var idx:=PackedInt32Array()
func bind(board:Sprite2D,back:bool)->void:
	rear=back;mat=ShaderMaterial.new();mat.shader=SurfaceShader
	mat.set_shader_parameter("rear",rear);mat.set_shader_parameter("platform_tex",board.get("platform_texture"));material=mat
func sample(s:Dictionary,o:Vector2)->void:
	q=s;source=o;mat.set_shader_parameter("clock",q.t);queue_redraw()
func project(p:Vector3)->Vector2:
	var d:float=1./maxf(.50,1.+p.z/1000.)
	return source+Vector2(p.x,p.y)*d
func _shell(age:float,seed:float,offset:float)->void:
	var a:float=age-offset
	if a<.055 or a>1.95:return
	var scale:float=1. if q.final else .64
	var radius:float=(72.+710.*(1.-exp(-a*3.25)))*scale
	var centre:=Vector3(-radius*.26-a*115.*scale,0.,0.)
	var energy:float=smoothstep(.055,.16,a)*exp(-a*.88)*(1.-smoothstep(1.2,1.95,a))
	if energy<.004:return
	var old_valid:bool=false;var previous:int=0
	var span:float=PI*1.18
	for j:int in range(99):
		var u:float=float(j)/98.
		var angle:float=PI*.42+u*span+seed*.31
		var shape:float=1.+.115*sin(angle*7.+a*2.+seed)+.043*sin(angle*19.-a*2.4)
		var phi:float=seed*.38+sin(angle*2.3+a*1.7)*.26
		var z:float=sin(phi)*radius*.43
		if (z>0.)!=rear:old_valid=false;continue
		var c:Vector3=centre+Vector3(cos(angle)*radius*shape,sin(angle)*radius*.66*shape,z)
		var outward:Vector2=Vector2(cos(angle),sin(angle)*.66).normalized()
		var width:float=(10.+radius*.044)*(.62+.38*sin(angle*11.+a*4.)*sin(angle*11.+a*4.))
		var power:float=energy*pow(maxf(.001,sin(PI*u)),.65)*(.56+.44*sin(angle*9.+seed)*sin(angle*9.+seed))
		var base:int=points.size()
		for k:int in range(5):
			var w:float=(float(k)*.5-1.)*width
			points.append(project(c+Vector3(outward.x*w,outward.y*w,0.)))
			uv.append(Vector2(u,float(k)*.25));cols.append(Color(power,fposmod(seed*.173,1.),0.,1.))
		if old_valid:
			for k:int in range(4):idx.append_array(PackedInt32Array([previous+k,base+k,previous+k+1,previous+k+1,base+k,base+k+1]))
		old_valid=true;previous=base
func _draw()->void:
	points.clear();uv.clear();cols.clear();idx.clear()
	if q.is_empty() or q.age<0. or q.age>2.3:return
	for j:int in range(3):_shell(q.age,1.2+j*2.2,j*.09)
	if not idx.is_empty():RenderingServer.canvas_item_add_triangle_array(get_canvas_item(),idx,points,cols,uv)
