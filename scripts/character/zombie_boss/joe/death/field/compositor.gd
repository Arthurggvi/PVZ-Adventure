## The background is the existing 2D battlefield mapped onto the same
## real perspective plane as the 3D meshes. Then a single optical pass.
extends CanvasLayer
const Optics=preload("optics.gdshader")
var rect:ColorRect
var mat:ShaderMaterial
var spatial:Node
var copy:BackBufferCopy
var bars:Array[ColorRect]=[]

func bind(render:Node)->void:
	spatial=render;layer=30
	copy=BackBufferCopy.new();copy.copy_mode=BackBufferCopy.COPY_MODE_DISABLED;add_child(copy)
	rect=ColorRect.new();rect.mouse_filter=Control.MOUSE_FILTER_IGNORE;rect.hide()
	mat=ShaderMaterial.new();mat.shader=Optics;rect.material=mat;add_child(rect)
	mat.set_shader_parameter("volume_field",spatial.texture())
	mat.set_shader_parameter("platform_tex",spatial.platform())
	if is_instance_valid(spatial.relief):mat.set_shader_parameter("relief_mask",spatial.relief.texture())
	for i:int in range(2):
		var bar:=ColorRect.new();bar.color=Color(.006,.007,.011);bar.mouse_filter=Control.MOUSE_FILTER_IGNORE
		add_child(bar);bars.append(bar);bar.hide()

func sample(q:Dictionary)->void:
	rect.size=get_viewport().get_visible_rect().size
	var p:Dictionary=spatial.projection
	if p.is_empty():return
	for key:String in p:mat.set_shader_parameter(key,p[key])
	mat.set_shader_parameter("field_active",spatial.active)
	mat.set_shader_parameter("relief_active",is_instance_valid(spatial.relief) and spatial.relief.active)
	for key:String in ["column","critical","hush","age","pinch","compression","fissure","launch_age","jet","strike_ink"]:mat.set_shader_parameter(key,q[key])
	mat.set_shader_parameter("clock",q.t)
	mat.set_shader_parameter("scope",1. if q.final else .38)
	var cine:float=smoothstep(.05,.7,float(q.t))*(1.-smoothstep(float(q.main)+5.4,float(q.main)+7.1,float(q.t))) if q.final else 0.
	# 静态黑边独立绘制；无需发光场时不读屏、不执行全屏着色器。
	mat.set_shader_parameter("cinema",0.)
	var height:float=rect.size.y*.043*cine
	for i:int in range(2):
		bars[i].visible=height>.01
		bars[i].size=Vector2(rect.size.x,height)
		bars[i].position=Vector2(0.,0. if i==0 else rect.size.y-height)
	var use_optics:bool=spatial.active or float(q.hush)>.001 or (float(q.age)>=0. and float(q.age)<1.6)
	rect.visible=use_optics
	copy.copy_mode=BackBufferCopy.COPY_MODE_VIEWPORT if use_optics else BackBufferCopy.COPY_MODE_DISABLED

## Drop the ViewportTexture references before their producers leave the tree.
func retire_fields()->void:
	if mat!=null:
		mat.set_shader_parameter("field_active",false)
		mat.set_shader_parameter("volume_field",null)

func retire_relief()->void:
	if mat!=null:
		mat.set_shader_parameter("relief_active",false)
		mat.set_shader_parameter("relief_mask",null)
