## The background is the existing 2D battlefield mapped onto the same
## real perspective plane as the 3D meshes. Then a single optical pass.
extends CanvasLayer
const Optics=preload("optics.gdshader")
var rect:ColorRect
var mat:ShaderMaterial
var spatial:Node

func bind(render:Node)->void:
	spatial=render;layer=30
	var copy:=BackBufferCopy.new();copy.copy_mode=BackBufferCopy.COPY_MODE_VIEWPORT;add_child(copy)
	rect=ColorRect.new();rect.mouse_filter=Control.MOUSE_FILTER_IGNORE
	mat=ShaderMaterial.new();mat.shader=Optics;rect.material=mat;add_child(rect)
	var tex:Array[Texture2D]=spatial.textures()
	mat.set_shader_parameter("rear_field",tex[0]);mat.set_shader_parameter("front_field",tex[1])
	mat.set_shader_parameter("platform_tex",spatial.platform())
	mat.set_shader_parameter("relief_mask",spatial.relief.texture())

func sample(q:Dictionary)->void:
	rect.size=get_viewport().get_visible_rect().size
	var p:Dictionary=spatial.projection
	if p.is_empty():return
	for key:String in p:mat.set_shader_parameter(key,p[key])
	mat.set_shader_parameter("field_active",spatial.active)
	mat.set_shader_parameter("relief_active",spatial.relief.active)
	for key:String in ["column","critical","hush","age","pinch","compression","fissure","launch_age","jet"]:mat.set_shader_parameter(key,q[key])
	mat.set_shader_parameter("clock",q.t)
	mat.set_shader_parameter("scope",1. if q.final else .38)
	var cine:float=smoothstep(.05,.7,float(q.t))*(1.-smoothstep(float(q.main)+5.4,float(q.main)+7.1,float(q.t))) if q.final else 0.
	mat.set_shader_parameter("cinema",cine)
