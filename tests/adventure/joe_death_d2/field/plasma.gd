## Two world-depth passes of the analytic plasma; no extra viewport or frame texture.
extends Node2D
const PlasmaShader=preload("plasma.gdshader")
var rect:ColorRect
var mat:ShaderMaterial
func bind(board:Sprite2D,rear:bool)->void:
	rect=ColorRect.new();rect.position=Vector2(-400.,-1000.);rect.size=Vector2(2200.,2600.)
	rect.mouse_filter=Control.MOUSE_FILTER_IGNORE
	mat=ShaderMaterial.new();mat.shader=PlasmaShader
	mat.set_shader_parameter("rear",rear)
	mat.set_shader_parameter("density_atlas",ImageTexture.create_from_image(Image.load_from_file(ProjectSettings.globalize_path("res://tests/adventure/joe_death_d2/field/density_atlas.png"))))
	mat.set_shader_parameter("platform_tex",board.get("platform_texture"))
	rect.material=mat;add_child(rect)
func sample(q:Dictionary,core:Vector2,origin:Vector2)->void:
	visible=float(q.column)>.002 or (float(q.age)>=0. and float(q.age)<4.05)
	if not visible:return
	mat.set_shader_parameter("core",core);mat.set_shader_parameter("origin",origin)
	mat.set_shader_parameter("clock",q.t);mat.set_shader_parameter("age",q.age)
	mat.set_shader_parameter("column",q.column);mat.set_shader_parameter("load_amount",q.load)
	mat.set_shader_parameter("residual",q.residual);mat.set_shader_parameter("hush",q.hush)
	mat.set_shader_parameter("scope",1.0 if q.final else .64)
