## 溪流的小型参数曲面构造器。每种几何只生成一次，组装花、鱼、枝叶时共用一套顶点格式。
extends RefCounted

## 物体局部空间顶点。
var points := PackedVector3Array()
## 顶点原色，alpha 留给叶片硬度或材质变体。
var paint := PackedColorArray()
## 叶脉、鳍和纸张的参数坐标。
var coords := PackedVector2Array()
## 部位编号与沿生长方向的权重。
var traits := PackedVector2Array()
## 合并曲面的三角形索引。
var ids := PackedInt32Array()

## [param p] 的局部位置、[param uv] 的连续参数、[param color] 的底色、[param kind] 的部位号与 [param weight] 的形变权重。
func add(p: Vector3, uv: Vector2, color: Color, kind: float, weight: float = 0.) -> void:
	points.append(p)
	coords.append(uv)
	paint.append(color)
	traits.append(Vector2(kind,weight))

## 缝合刚写入的 [param rows] 段纵向和 [param cols] 段横向曲面，不跨物体缝合。
func stitch(rows: int, cols: int) -> void:
	var stride := cols+1 # 含末端边界的每行顶点数。
	var first := points.size()-(rows+1)*stride # 新部件索引起点。
	for i: int in rows: # 沿主轴推进。
		for j: int in cols: # 采样横截面。
			var a := first+i*stride+j # 当前四边形的左上角。
			ids.append(a)
			ids.append(a+stride)
			ids.append(a+1)
			ids.append(a+stride)
			ids.append(a+stride+1)
			ids.append(a+1)

## 生成一次法线并上传静态三角形；之后的形变在顶点着色器完成。
func mesh() -> ArrayMesh:
	var arrays := [] # Godot 的表面数组槽。
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = paint
	arrays[Mesh.ARRAY_TEX_UV] = coords
	arrays[Mesh.ARRAY_TEX_UV2] = traits
	arrays[Mesh.ARRAY_INDEX] = ids
	var surface := SurfaceTool.new() # 在索引上传前平滑同一曲面内部的法线。
	surface.create_from_arrays(arrays,Mesh.PRIMITIVE_TRIANGLES)
	surface.generate_normals()
	return surface.commit()

## [param a] 至 [param b] 的圆台，半径从 [param r0] 变至 [param r1]，材质为 [param color] 与 [param kind]，横截面 [param count] 边。
func stem(a: Vector3, b: Vector3, r0: float, r1: float, color: Color, kind: float, count: int = 5) -> void:
	var axis := (b-a).normalized() # 枝梗中心线。
	var right := axis.cross(Vector3.FORWARD if absf(axis.y)>.87 else Vector3.UP).normalized() # 稳定的截面方向。
	var up := axis.cross(right) # 第二条截面方向。
	for i: int in 2: # 起止截面。
		for j: int in count+1: # 闭合圆周。
			var s := float(j)/count # 环向比例。
			var n := right*cos(TAU*s)+up*sin(TAU*s) # 指向外壁。
			add((a if i==0 else b)+n*(r0 if i==0 else r1),Vector2(s,i),color,kind,i)
	stitch(1,count)

## 在 [param pose] 下生成半径为 [param radii] 的椭球。[param color] 与 [param kind] 标识材料，[param rings] 和 [param segments] 控制精度。
func oval(pose: Transform3D, radii: Vector3, color: Color, kind: float, rings: int = 5, segments: int = 9) -> void:
	for i: int in rings+1: # 纬圈。
		var v := float(i)/rings # 纬向比例。
		var lat := (v-.5)*PI # 从底到顶的角度。
		for j: int in segments+1: # 同一条经度在接缝两侧复用轮廓。
			var u := float(j)/segments # 经向比例。
			var normal := Vector3(cos(lat)*cos(TAU*u),sin(lat),cos(lat)*sin(TAU*u)) # 单位球面。
			add(pose*(normal*radii),Vector2(u,v),color,kind,v)
	stitch(rings,segments)

## 在 [param pose] 的 X 轴上长一片 [param span] 长、[param width] 宽的弯叶或花瓣。
## [param arch] 控制纵向弧度，[param curl] 控制侧缘上卷，[param color] 为叶面色，[param kind] 为材料，
## [param pointed] 为真时收尖，花瓣则前端更宽。[param cuts] 是分段数。
func blade(pose: Transform3D, span: float, width: float, arch: float, curl: float, color: Color, kind: float, pointed: bool = true, cuts: int = 9) -> void:
	var across := 7 if cuts>=12 else (4 if cuts>5 else 2) # 叶缘与主脉分别建点。
	for i: int in cuts+1: # 柄到尖。
		var u := float(i)/cuts # 叶长方向。
		var t := pow(maxf(.0001,sin(PI*u)),.65 if pointed else .53) # 叶片轮廓。
		t *= 1.36-.82*u if pointed else .47+.96*u
		for j: int in across+1: # 两侧轻微不对称。
			var v := float(j)*2./across-1. # 相对叶脉的有符号距离。
			var z := width*.5*t*v*(1.+.053*sin(7.*u+v)) # 叶宽。
			var y := sin(u*PI)*arch+t*curl*v*v+span*.035*sin(u*5.)*v*t # 中段拱起，末端有扭曲。
			add(pose*Vector3(u*span,y,z),Vector2(u,v),color,kind,u)
	stitch(cuts,across)

## 创建 [param count] 个 [param shape] 实例，统一使用 [param material]。返回 [param parent] 中名为 [param title] 的批次。
## [param data] 开启实例参数，[param layers] 为可见层掩码，空批次由调用者提交可见数量。
static func batch(parent: Node, title: String, shape: Mesh, material: Material, count: int, data: bool = false, layers: int = 1) -> MultiMesh:
	var group := MultiMesh.new() # 共享一次几何上传，不创建逐片叶子的节点。
	group.transform_format = MultiMesh.TRANSFORM_3D
	group.use_custom_data = data
	group.use_colors = true
	group.mesh = shape
	group.instance_count = count
	for i: int in count: # 兼容渲染器中实例乘色需显式初始化，保留网格顶点色。
		group.set_instance_color(i,Color.WHITE)
	var holder := MultiMeshInstance3D.new() # 批次按整个景深层裁切。
	holder.name = title
	holder.multimesh = group
	holder.layers = layers
	holder.material_override = material
	holder.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.extra_cull_margin = 1.3
	parent.add_child(holder)
	return group
