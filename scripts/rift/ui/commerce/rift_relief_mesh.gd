## 小型五金雕模。平面路径生成有肩高的线脚、叶脊与铸件，各材质面合并在同一个网格中。
extends RefCounted
class_name RiftReliefMesh

## 当前雕模按材料序号存构面器，避免每片叶子单独绘制。
var surfaces:Dictionary={}

## [param slot] 材料序号，[param a] 首点，[param b] 次点，[param c] 末点；按外法向写入 Godot 的正面绕序。
func tri(slot:int,a:Vector3,b:Vector3,c:Vector3)->void:
	var normal:Vector3=(b-a).cross(c-a).normalized() # 外侧解析法线。
	if normal.is_zero_approx(): return
	if not surfaces.has(slot):
		var builder:=SurfaceTool.new() # 同种金属一次提交。
		builder.begin(Mesh.PRIMITIVE_TRIANGLES)
		surfaces[slot]=builder
	var surface:SurfaceTool=surfaces[slot] # 输出对应材料面。
	for p:Vector3 in [a,c,b]: # 正面采用顺时针向 GPU 提交。
		surface.set_normal(normal)
		surface.set_uv(Vector2(p.x,-p.y))
		surface.add_vertex(p)

## [param points] 外轮廓，[param floor_z] 锻件底面，[param height] 板厚，[param bevel] 上肩宽，[param slot] 基材，[param rim] 抛光肩材料。
func plate(points:PackedVector2Array,floor_z:float,height:float,bevel:float,slot:int,rim:int)->void:
	if Geometry2D.is_polygon_clockwise(points):
		points=points.duplicate()
		points.reverse()
	var top:=PackedVector2Array() # 内缩环使用相邻边偏移交点，保持斜肩宽度。
	for i:int in points.size(): # 每个拐点向实体内侧退让。
		var incoming:Vector2=(points[i]-points[posmod(i-1,points.size())]).normalized() # 入边。
		var outgoing:Vector2=(points[(i+1)%points.size()]-points[i]).normalized() # 出边。
		var mid:Vector2=(incoming+outgoing).normalized().orthogonal() # Godot orthogonal 为顺时针右法线。
		top.append(points[i]-mid*bevel/maxf(.25,absf(mid.dot(incoming.orthogonal()))))
	var indices:=Geometry2D.triangulate_polygon(top) # 面内可含凹角。
	for j:int in range(0,indices.size(),3): # 封闭顶面。
		tri(slot,xyz(top[indices[j]],floor_z+height),xyz(top[indices[j+1]],floor_z+height),xyz(top[indices[j+2]],floor_z+height))
	for i:int in points.size(): # 模肩与竖直侧壁分别受光。
		var j:int=(i+1)%points.size() # 相邻点环绕回首点。
		var a:=xyz(points[i],floor_z) # 当前铸脚。
		var b:=xyz(points[j],floor_z) # 相邻铸脚。
		var rise:=Vector3.BACK*maxf(0,height-minf(height*.72,bevel)) # 肩线在两侧壁之上。
		var c:=xyz(top[i],floor_z+height) # 当前抛光肩。
		var d:=xyz(top[j],floor_z+height) # 后续抛光肩。
		tri(slot,a,b,b+rise)
		tri(slot,a,b+rise,a+rise)
		tri(rim,a+rise,b+rise,d)
		tri(rim,a+rise,d,c)

## [param points] 有序中线，[param width] 脊宽，[param z] 底面高度，[param rise] 半圆肩高度，[param slot] 金属面，[param looped] 是否闭合。
func wire(points:PackedVector2Array,width:float,z:float,rise:float,slot:int,looped:bool=false)->void:
	var left:=PackedVector2Array() # 线脚两侧按角平分线接合。
	var right:=PackedVector2Array() # 对侧轮廓。
	var n:=points.size() # 闭合时首尾之间也需要一段。
	for i:int in n: # 端点只使用存在的一条边。
		var a:Vector2=points[posmod(i-1,n)] if looped or i>0 else points[i] # 前导取样。
		var b:Vector2=points[(i+1)%n] if looped or i<n-1 else points[i] # 后续取样。
		var tangent:Vector2=((points[i]-a).normalized()+(b-points[i]).normalized()).normalized() # 转角切线。
		var side:=tangent.orthogonal()*width*.5 # 中脊两侧宽度。
		left.append(points[i]-side)
		right.append(points[i]+side)
	for i:int in (n if looped else n-1): # 左、右两个连续折面。
		var j:int=(i+1)%n # 当前线段终点。
		var a:=xyz(points[i],z+rise) # 当前脊尖。
		var b:=xyz(points[j],z+rise) # 下一脊尖。
		tri(slot,a,b,xyz(left[j],z))
		tri(slot,a,xyz(left[j],z),xyz(left[i],z))
		tri(slot,xyz(right[i],z),xyz(right[j],z),b)
		tri(slot,xyz(right[i],z),b,a)

## [param base] 叶柄，[param tip] 叶尖，[param width] 半叶宽，[param z] 基面，[param rise] 叶脊高度，[param slot] 叶瓣基材。
func leaf(base:Vector2,tip:Vector2,width:float,z:float,rise:float,slot:int)->void:
	var side:Vector2=(tip-base).normalized().orthogonal()*width # 两片不同朝向的受光叶肉。
	var path:=PackedVector2Array() # 两边渐尖，留出自然的兰叶尖。
	for j:int in 11: # 整个叶脉不依赖颜色或法线贴图。
		var t:float=j*.1 # 从叶柄到叶尖的比例。
		path.append(base.lerp(tip,t)+side*(sin(PI*t)*.15))
	for j:int in 10: # 每个截面的两片楔形叶瓣。
		var a:Vector2=path[j] # 当前截面中轴。
		var b:Vector2=path[j+1] # 下一截面中轴。
		var wa:float=sin(PI*j*.1) # 当前叶肉宽度。
		var wb:float=sin(PI*(j+1)*.1) # 下一段叶肉宽度。
		var ma:=xyz(a,z+rise*wa) # 当前脉尖轨迹。
		var mb:=xyz(b,z+rise*wb) # 下一脉尖轨迹。
		tri(slot,ma,mb,xyz(b-side*wb,z))
		tri(slot,ma,xyz(b-side*wb,z),xyz(a-side*wa,z))
		tri(slot,xyz(a+side*wa,z),xyz(b+side*wb,z),mb)
		tri(slot,xyz(a+side*wa,z),mb,ma)

## [param parent] 挂点，[param mats] 对应各金属面的材质；返回可整体拆离的零件，空模不制造网格。
func mount(parent:Node3D,mats:Array)->MeshInstance3D:
	return _attach(parent,_bake(),mats)

## [param parent] 独立的装配挂点，[param key] 只由轮廓决定的模具标识，[param mats] 本件材质，[param form] 给空模填入几何。
## 相同模具只提交一次顶点，五金的节点、变换和材料覆盖仍归各自的实物。
static func mount_shared(parent:Node3D,key:String,mats:Array,form:Callable)->MeshInstance3D:
	var mesh:=RiftPhysicalMesh.shared([&"relief",key],_make.bind(form)) # 在货架和工具之间共用未安装的铸件。
	return _attach(parent,mesh,mats)

## [param form] 仅在模具不在场时执行的轮廓生成器。返回没有实体状态的网格。
static func _make(form:Callable)->ArrayMesh:
	var mold:=RiftReliefMesh.new() # 同形状的第一件才创建构面器。
	form.call(mold)
	return mold._bake()

## 记录实际出模的表面顺序，带空槽的不同档位也能精准映射材质。
func _bake()->ArrayMesh:
	if surfaces.is_empty(): return null
	var mesh:=ArrayMesh.new() # 材料面顺序与实际提交次序一致。
	var order:=PackedInt32Array() # 仅提交非空材料面。
	for slot:int in surfaces: # 上层复用整个零件或独立更换材料。
		surfaces[slot].commit(mesh)
		order.append(slot)
	mesh.set_meta(&"relief_slots",order)
	return mesh

## [param parent] 可独立移动的挂点，[param mesh] 已提交的无材质模具，[param mats] 本件对应到模具槽号的材料。
static func _attach(parent:Node3D,mesh:Mesh,mats:Array)->MeshInstance3D:
	if mesh==null: return null
	var overrides:Array=[] # 依提交次序绑定当前工件的材质。
	for slot:int in mesh.get_meta(&"relief_slots"): # 空材料面不占资源。
		overrides.append(mats[slot])
	return RiftPhysicalMesh.mount(parent,mesh,Vector3.ZERO,overrides)

## [param point] 面内点，[param z] 厚度方向坐标。
static func xyz(point:Vector2,z:float)->Vector3:
	return Vector3(point.x,point.y,z)
