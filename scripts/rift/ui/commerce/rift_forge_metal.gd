## 工台局部的铸件、轴与紧固件工厂；倒角表面与侧边使用独立法线。
extends RefCounted
class_name RiftForgeMetal

## 发蓝铸铁、枪灰、黄铜、磨亮铜边、红铜、漆木、皮革与纸样。
const IRON:=Color("404547")
## 铸件转角及承压件的石墨灰。
const STEEL:=Color("82908d")
## 机加工后的古铜。
const BRASS:=Color("ad8855")
## 高频接触位置露出的亮铜。
const GOLD:=Color("ebc57a")
## 保温或导热构件使用红铜。
const COPPER:=Color("bd7151")
## 木柄及抽屉横木。
const WOOD:=Color("754635")
## 夹具的衬皮。
const LEATHER:=Color("574b3e")
## 纸样本色。
const PAPER:=Color("ead7a3")
## 房间内按材料色复用，不跨场景驻留。
var palette: Dictionary={}

## [param parent] 为机构，[param at] 为机构局部位置，返回可旋转的真实枢轴。
func joint(parent: Node3D,at: Vector3) -> Node3D:
	var node:=Node3D.new() # 独立连杆或转轴。
	parent.add_child(node)
	node.position=at
	return node

## [param shade] 选择铸铁、金属、木料或皮革的粗糙度与金属性。
func surface(shade: Color) -> Material:
	if not palette.has(shade):
		var polished:bool=shade in [GOLD,BRASS,COPPER,STEEL] # 抛光件、铸铁、木柄采用不同微表面。
		var mat:=ShaderMaterial.new() # 同种材料共享剖面纹理，局部坐标独立固定在每一零件。
		mat.shader=preload("res://scripts/rift/ui/commerce/forge/rift_tool_surface.gdshader")
		mat.set_shader_parameter("dye",shade)
		mat.set_shader_parameter("metallicity",.72 if polished else (.53 if shade==IRON else .035))
		mat.set_shader_parameter("roughness",.35 if polished else (.62 if shade==IRON else .81))
		mat.set_shader_parameter("finish",1 if polished else (2 if shade==WOOD else (3 if shade==LEATHER else 0)))
		palette[shade]=mat
	return palette[shade]

## [param parent] 接收几何，[param mesh] 网格，[param at] 中心，[param shade] 表面色。
func part(parent: Node3D,mesh: Mesh,at: Vector3,shade: Color) -> MeshInstance3D:
	var node:=MeshInstance3D.new() # 受光和投影的实体。
	node.mesh=mesh
	node.material_override=surface(shade)
	parent.add_child(node)
	node.position=at
	return node

## [param parent] 父件，[param at] 中心，[param extent] 整长，[param shade] 材质；切角铸件两面都保留倒角。
func block(parent: Node3D,at: Vector3,extent: Vector3,shade: Color) -> MeshInstance3D:
	var h:=extent*.5 # 半尺寸用于展开前后轮廓。
	var cut:=minf(minf(h.x,h.y)*.38,minf(.10,h.z*.64)) # 防止细件倒角吃光侧壁。
	var face:=PackedVector2Array([Vector2(-h.x+cut,-h.y),Vector2(h.x-cut,-h.y),Vector2(h.x,-h.y+cut),Vector2(h.x,h.y-cut),Vector2(h.x-cut,h.y),Vector2(-h.x+cut,h.y),Vector2(-h.x,h.y-cut),Vector2(-h.x,-h.y+cut)]) # 逆时针截面。
	var builder:=SurfaceTool.new() # 对每个铣面生成平法线。
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array[PackedVector3Array]=[] # 两侧坡口及中段外壁。
	for layer: int in 4: # 后端至前端的四排环线。
		var ring:=PackedVector3Array() # 当前圈的八个角点。
		for corner: Vector2 in face: # 保留切角完整外形。
			var inset: float=cut*.32 if layer in [0,3] else 0.0 # 端面退入一小道磨边。
			ring.append(Vector3(corner.x*(1-inset/h.x),corner.y*(1-inset/h.y),[-h.z,-h.z+cut*.45,h.z-cut*.45,h.z][layer]))
		rings.append(ring)
	for i: int in 8: # 封盖与侧壁焊为同一网格。
		var j: int=(i+1)%8 # 当前轮廓边的另一端。
		_tri(builder,Vector3(0,0,h.z),rings[3][i],rings[3][j])
		_tri(builder,Vector3(0,0,-h.z),rings[0][j],rings[0][i])
		for layer: int in 3: # 每两环之间填满完整四边形。
			_tri(builder,rings[layer][i],rings[layer][j],rings[layer+1][j])
			_tri(builder,rings[layer][i],rings[layer+1][j],rings[layer+1][i])
	return part(parent,builder.commit(),at,shade)

## [param builder] 网格写入器，[param a]、[param b]、[param c] 为外向逆时针三角形；Godot 的正面绕序为顺时针。
func _tri(builder: SurfaceTool,a: Vector3,b: Vector3,c: Vector3) -> void:
	var normal: Vector3=(b-a).cross(c-a).normalized() # 金属铣面的真实法向。
	for p: Vector3 in [a,c,b]: # 翻转提交顺序而保留外向照明。
		builder.set_normal(normal)
		builder.add_vertex(p)

## [param parent] 父件，[param a]、[param b] 两端，[param radius] 半径，[param shade] 材料，[param sides] 圆周分段。
func rod(parent: Node3D,a: Vector3,b: Vector3,radius: float,shade: Color,sides: int=20) -> MeshInstance3D:
	var cylinder:=CylinderMesh.new() # 有封盖的轴或六角螺头。
	cylinder.height=maxf(.001,a.distance_to(b))
	cylinder.top_radius=radius
	cylinder.bottom_radius=radius
	cylinder.radial_segments=sides
	cylinder.rings=1
	var node:=part(parent,cylinder,(a+b)*.5,shade) # 使默认 Y 轴与轴线重合。
	node.quaternion=Quaternion(Vector3.UP,(b-a).normalized())
	return node

## [param parent] 转轮轴，[param at] 圆心，[param radius] 半径，[param shade] 轮缘颜色。轮圈、辐条与轮毂共同绕 Z 转动。
func wheel(parent: Node3D,at: Vector3,radius: float,shade: Color) -> Node3D:
	var hub:=joint(parent,at) # 制动轮和偏心柄的共享轴心。
	var ring:=TorusMesh.new() # 空心轮缘留下可观察旋转的窗口。
	ring.inner_radius=radius*.73
	ring.outer_radius=radius
	ring.rings=32
	ring.ring_segments=8
	part(hub,ring,Vector3.ZERO,shade).rotation.x=PI*.5
	rod(hub,Vector3(0,0,-.08),Vector3(0,0,.09),radius*.22,GOLD)
	for i: int in 5: # 辐条随轴真实转动。
		var delta:=Vector3(cos(i*TAU/5),sin(i*TAU/5),0)*radius*.86 # 轮毂到轮缘。
		rod(hub,Vector3.ZERO,delta,radius*.075,shade,8)
	return hub

## [param parent] 面板，[param at] 中心，[param r] 螺头大小。开槽留下装配方向。
func bolt(parent: Node3D,at: Vector3,r: float=.055) -> void:
	rod(parent,at,at+Vector3.BACK*.044,r,BRASS,6)
	block(parent,at+Vector3.BACK*.047,Vector3(r*1.1,.012,.008),IRON).rotation.z=.5
