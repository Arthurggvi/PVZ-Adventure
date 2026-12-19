## 本次预览唯一的显式读屏与局部光学合成；HUD保持在它上方。
extends Node2D
const Optics=preload("../vfx/optics.gdshader") # 有限向外折射场。
var material_fx:ShaderMaterial # 本场唯一合成材质。
var surface:ColorRect # 只覆盖世界层的屏幕矩形。
var frozen:Vector2 # 主爆时冻结的破口世界位置。
var captured:bool=false # 防止爆后光学中心跟随残躯。
## [param layer]世界合成层级，位于身体和前方细芯之间。
func bind(layer:int)->void:
	z_index=layer
	var copy:=BackBufferCopy.new() # 精确一次屏幕快照。
	copy.copy_mode=BackBufferCopy.COPY_MODE_VIEWPORT;add_child(copy)
	surface=ColorRect.new();surface.mouse_filter=Control.MOUSE_FILTER_IGNORE;surface.color=Color.WHITE
	material_fx=ShaderMaterial.new();material_fx.shader=Optics;surface.material=material_fx;add_child(surface)
## [param time]/[param main_at]统一时钟；[param chest]世界破口；[param continuing]限制战斗版影响。
func sample(time:float,main_at:float,chest:Vector2,charge:float,continuing:bool)->void:
	if time<main_at:captured=false
	if time>=main_at and not captured:frozen=chest;captured=true
	var view:Viewport=get_viewport() # 当前主视口。
	var size:Vector2=view.get_visible_rect().size # 实际像素尺寸。
	var canvas:Transform2D=view.get_canvas_transform() # 当前镜头投影。
	global_transform=canvas.affine_inverse() # 将矩形固定到屏幕，不叠加世界相机。
	surface.position=Vector2.ZERO;surface.size=size
	var point:Vector2=frozen if captured else chest # 爆前跟随，爆后事件固定。
	material_fx.set_shader_parameter("subject",(canvas*point)/size)
	material_fx.set_shader_parameter("direction",(canvas.basis_xform(Vector2(-1.,-.16))).normalized())
	material_fx.set_shader_parameter("burst_age",time-main_at)
	material_fx.set_shader_parameter("clock",time)
	material_fx.set_shader_parameter("charge",charge)
	material_fx.set_shader_parameter("amount",.85 if continuing else 1.)
	material_fx.set_shader_parameter("local_only",1. if continuing else 0.)
