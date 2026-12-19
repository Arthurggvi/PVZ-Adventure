## 一个实际地块的局部胶体材质；邻接、投影与真实战斗年龄由地表服务传入。
extends Node2D

const RESIN: Shader = preload("res://shaders/adventure/sapfling_resin.gdshader")
## 每格仅一个四边形及一份局部参数。
var _quad: ColorRect
var _material: ShaderMaterial
var _last_size: Vector2=Vector2.ZERO
var _last_transform: Transform2D=Transform2D.IDENTITY
## 连接的真实邻格与上次平面填充区域。
var _neighbors: Array[PlantCell]=[]
var _last_padding: Vector4=Vector4.ZERO

func _ready()->void:
	z_as_relative=false
	_material=ShaderMaterial.new()
	_material.shader=RESIN
	_quad=ColorRect.new()
	_quad.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_quad.material=_material
	add_child(_quad)

## [param joins] 为当前真实相邻树脂的左、右、上、下连接。
func configure(joins:Vector4,thick:float,solvent:float,mechanical:float,derived:bool,neighbors:Array[PlantCell])->void:
	_neighbors=neighbors
	_material.set_shader_parameter(&"joins",joins)
	_material.set_shader_parameter(&"thick",thick)
	_material.set_shader_parameter(&"solvent",solvent)
	_material.set_shader_parameter(&"mechanical",mechanical)
	_material.set_shader_parameter(&"derived",1.0 if derived else 0.0)

## 跟随真实地块变换；不以固定屏幕尺寸推导地图。
func sync_cell(cell:PlantCell,age:float,remaining:float,clock:float)->void:
	var transform_:Transform2D=cell.get_global_transform() # Actual tile projection, not assumed spacing.
	var size_:Vector2=cell.size
	var inv:Transform2D=transform_.affine_inverse()
	var padding:=Vector4.ZERO # Half actual inter-cell gap on each connected side.
	for index:int in range(_neighbors.size()):
		var neighbor:PlantCell=_neighbors[index]
		if not is_instance_valid(neighbor):
			continue
		var other:Transform2D=neighbor.get_global_transform()
		var boundary:Vector2
		match index:
			0:
				boundary=inv*(other*Vector2(neighbor.size.x,neighbor.size.y*0.5))
				padding.x=maxf(0.0,-boundary.x*0.5)+0.55
			1:
				boundary=inv*(other*Vector2(0.0,neighbor.size.y*0.5))
				padding.y=maxf(0.0,(boundary.x-size_.x)*0.5)+0.55
			2:
				boundary=inv*(other*Vector2(neighbor.size.x*0.5,neighbor.size.y))
				padding.z=maxf(0.0,-boundary.y*0.5)+0.55
			3:
				boundary=inv*(other*Vector2(neighbor.size.x*0.5,0.0))
				padding.w=maxf(0.0,(boundary.y-size_.y)*0.5)+0.55
	if transform_!=_last_transform or size_!=_last_size or padding!=_last_padding:
		global_transform=transform_
		_last_transform=transform_
		_last_size=size_
		_last_padding=padding
		_quad.size=size_+Vector2(padding.x+padding.y,padding.z+padding.w)
		_quad.position=Vector2(-padding.x,size_.y*0.18-padding.z)
		_material.set_shader_parameter(&"origin",_quad.global_position)
		_material.set_shader_parameter(&"extent",_quad.get_global_rect().size)
	z_index=cell.combat_lane*50+8
	_material.set_shader_parameter(&"clock",clock)
	_material.set_shader_parameter(&"age",age)
	_material.set_shader_parameter(&"opacity",smoothstep(0.0,0.85,remaining))
