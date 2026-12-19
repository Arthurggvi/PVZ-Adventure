## 分段厚片只在建立时细分，推进、卷曲、切口和印刷前沿均在同一局部材料坐标中计算。
extends MeshInstance3D
class_name RiftMaterialDeform

## 真实片长与宽度，单位与世界坐标相同。
var extent:=Vector2.ONE
## 每一张材料独占参数，收箔不会推动相邻纸张。
var sheet_material:=ShaderMaterial.new()

## [param parent] 工作面，[param title] 实体名，[param size_xy] 展平尺寸，[param thick] 厚度，[param tint] 本色，[param metallic] 金属度，[param image] 实际来源印刷版。
func build(parent:Node3D,title:String,size_xy:Vector2,thick:float,tint:Color,metallic:float=0.0,image:Texture2D=null)->void:
	name=title
	extent=size_xy
	var slab:=BoxMesh.new() # 所有厚度侧壁和印刷面都随进料转弯。
	slab.size=Vector3(size_xy.x,size_xy.y,thick)
	slab.subdivide_width=40
	slab.subdivide_height=3
	mesh=slab
	sheet_material.shader=preload("res://scripts/rift/ui/commerce/rift_material_transition.gdshader")
	sheet_material.set_shader_parameter("stock",tint)
	sheet_material.set_shader_parameter("length_x",extent.x)
	sheet_material.set_shader_parameter("width_y",extent.y)
	sheet_material.set_shader_parameter("metal",metallic)
	sheet_material.set_shader_parameter("rough",lerpf(.85,.27,metallic))
	if image!=null: ink(image)
	material_override=sheet_material
	custom_aabb=AABB(Vector3(-extent.x,-extent.y,-extent.x),Vector3(extent.x*2,extent.y*2,extent.x*2))
	parent.add_child(self)

## [param image] 实际书页、供料卡或已付费候选图版；不在逐帧中制版。
func ink(image:Texture2D)->void:
	sheet_material.set_shader_parameter("design",image)
	sheet_material.set_shader_parameter("printed",true)

## [param from_x] 开始弯折的局部横坐标，[param rad] 半径，[param angle] 带方向的弧度，[param lift] 自由角弹起高度。
func bend(from_x:float,rad:float,angle:float,lift:float=0.)->void:
	sheet_material.set_shader_parameter("fold_x",from_x)
	sheet_material.set_shader_parameter("radius",maxf(.005,rad))
	sheet_material.set_shader_parameter("bend_angle",angle)
	sheet_material.set_shader_parameter("corner",lift)

## [param low] 已离开材料左端的比例，[param high] 右端可见上限，切口也作用于厚壁。
func crop(low:float,high:float)->void:
	sheet_material.set_shader_parameter("cut_lo",low)
	sheet_material.set_shader_parameter("cut_hi",high)

## [param progress] 从左至右的印刷接触线，[param wet] 刚离开印筒的湿润度。
func print_to(progress:float,wet:float=0.)->void:
	sheet_material.set_shader_parameter("ink_front",progress)
	sheet_material.set_shader_parameter("wetness",wet)
