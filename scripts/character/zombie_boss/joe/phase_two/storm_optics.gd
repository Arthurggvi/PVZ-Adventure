## Screen-space optics only during the sweep. The original world and HUD
## remain separate. No new persistent target; use the existing backbuffer.
extends CanvasLayer
var grid:Node2D
var _rect:ColorRect
var _copy:BackBufferCopy
var _mat:ShaderMaterial
func bind(source:Node2D)->void:
	grid=source;layer=8
	_copy=BackBufferCopy.new();_copy.copy_mode=BackBufferCopy.COPY_MODE_DISABLED;add_child(_copy)
	_rect=ColorRect.new();_rect.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_mat=ShaderMaterial.new();_mat.shader=preload("res://scripts/character/zombie_boss/joe/phase_two/storm_optics.gdshader")
	_rect.material=_mat;add_child(_rect);_rect.hide()
func sample(t:float)->void:
	var enabled:bool=is_instance_valid(grid) and not grid.fronts.is_empty()
	_rect.visible=enabled
	_copy.copy_mode=BackBufferCopy.COPY_MODE_VIEWPORT if enabled else BackBufferCopy.COPY_MODE_DISABLED
	if not enabled:return
	var size:Vector2=get_viewport().get_visible_rect().size
	_rect.size=size
	var values:Array[Vector4]=[]
	values.resize(4);values.fill(Vector4.ZERO)
	var trans:Transform2D=get_viewport().get_canvas_transform()
	for r:Dictionary in grid.fronts:
		var p:Vector2=(trans*(Vector2(r.point)+Vector2(0.,-30.)))/size
		values[int(r.row)]=Vector4(p.x,p.y,r.power,clampf(r.hit,0.,1.))
	_mat.set_shader_parameter("strikes",values)
	_mat.set_shader_parameter("clock",t);_mat.set_shader_parameter("attack",1.)

