## 以回转截面、切边轮廓及连续钢丝生成可近看的小型工装铸件。
extends RefCounted
class_name RiftForgeCast

## [param m] 材料库，[param parent] 轴座，[param title] 部件名，[param at] 铸件中心，[param outline] 逆时针或顺时针 XY 截面，[param depth] 厚度，[param color] 表面。
static func casting(m:RiftForgeMetal,parent:Node3D,title:String,at:Vector3,outline:PackedVector2Array,depth:float,color:Color)->MeshInstance3D:
	var st:=SurfaceTool.new() # 单件成型的两面和厚壁。
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if Geometry2D.is_polygon_clockwise(outline): outline.reverse()
	var indices:=Geometry2D.triangulate_polygon(outline) # 处理自由形状及凹形铸口。
	for j:int in range(0,indices.size(),3): # 两侧盖板共享截面。
		var a:=Vector3(outline[indices[j]].x,outline[indices[j]].y,0) # 截面三角形第一角。
		var b:=Vector3(outline[indices[j+1]].x,outline[indices[j+1]].y,0) # 第二角。
		var c:=Vector3(outline[indices[j+2]].x,outline[indices[j+2]].y,0) # 第三角。
		if (b-a).cross(c-a).z<0:
			var swap:=b # 统一面向 +Z。
			b=c
			c=swap
		tri(st,a+Vector3.BACK*depth*.5,b+Vector3.BACK*depth*.5,c+Vector3.BACK*depth*.5)
		tri(st,c+Vector3.FORWARD*depth*.5,b+Vector3.FORWARD*depth*.5,a+Vector3.FORWARD*depth*.5)
	for i:int in outline.size(): # 沿全轮廓挤出厚壁。
		var v:=outline[i] # 左邻轮廓点。
		var u:=outline[(i+1)%outline.size()] # 右邻轮廓点。
		var a:=Vector3(v.x,v.y,-depth*.5) # 后面边缘。
		var b:=Vector3(u.x,u.y,-depth*.5) # 后面下一点。
		var h:=Vector3.BACK*depth # 指向正面的深度。
		tri(st,a,b,b+h)
		tri(st,a,b+h,a+h)
	var piece:=m.part(parent,st.commit(),at,color) # 在所属枢轴下保留唯一命名。
	piece.name=title
	return piece

## [param st] 网格，[param a]、[param b]、[param c] 为外法线顺序的三个顶点。
static func tri(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3)->void:
	var normal:=(b-a).cross(c-a).normalized() # 受力铣面保持平法线。
	for p:Vector3 in [a,c,b]: # Godot 以顺时针为外侧。
		st.set_normal(normal)
		st.add_vertex(p)

## [param m] 材料库，[param parent] 轴，[param title] 名称，[param at] 基准，[param rings] 截面从下到上，X 半径、Y 高度，[param color] 材质。
static func lathe(m:RiftForgeMetal,parent:Node3D,title:String,at:Vector3,rings:PackedVector2Array,color:Color)->Node3D:
	var st:=SurfaceTool.new() # 台阶、倒角、轴肩、轴头一体回转。
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j:int in range(rings.size()-1): # 相邻两级车削截面。
		for i:int in 32: # 单圈三十二段足以呈现近景轮廓。
			var u:=Vector3(cos(TAU*i/32.0),0,sin(TAU*i/32.0)) # 起始径向。
			var v:=Vector3(cos(TAU*(i+1)/32.0),0,sin(TAU*(i+1)/32.0)) # 终止径向。
			var a:=u*rings[j].x+Vector3.UP*rings[j].y # 下起点。
			var b:=v*rings[j].x+Vector3.UP*rings[j].y # 下终点。
			var c:=v*rings[j+1].x+Vector3.UP*rings[j+1].y # 上终点。
			var d:=u*rings[j+1].x+Vector3.UP*rings[j+1].y # 上起点。
			if not a.is_equal_approx(b): tri(st,a,c,b)
			if not c.is_equal_approx(d): tri(st,a,d,c)
	var obj:=m.part(parent,st.commit(),at,color) # 真实车床零件。
	obj.name=title
	return obj

## [param m] 铸件工厂，[param parent] 弹簧座；钢丝截面真实绕轴，压缩时节点只改变节距。
static func spring(m:RiftForgeMetal,parent:Node3D)->Node3D:
	var st:=SurfaceTool.new() # 不用叠环冒充螺旋。
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i:int in 96: # 六圈，每圈十六段。
		for j:int in 6: # 受光钢丝六边截面。
			var a:=_wire(i,j) # 本圈前沿。
			var b:=_wire(i+1,j) # 下一个中心线点。
			var c:=_wire(i+1,j+1) # 下一个周边点。
			var d:=_wire(i,j+1) # 同一中心线的第二角。
			tri(st,a,d,c)
			tri(st,a,c,b)
	var helix:=m.part(parent,st.commit(),Vector3(0,.19,0),m.STEEL) # 下端锚在压盘。
	helix.name="CompressionSpring"
	return helix

## [param i] 纵向采样，[param j] 环截面采样，返回钢丝表面的单点。
static func _wire(i:int,j:int)->Vector3:
	var a:=TAU*i/16.0 # 绕主柱轴线的角度。
	var b:=TAU*j/6.0 # 钢丝截面角。
	return Vector3(cos(a),0,sin(a))*(.100+.014*cos(b))+Vector3.UP*(.25*i/96.0+.014*sin(b))

## [param m] 工装库，[param p] 父件，[param at] 中心，[param radius] 外接半径，[param color] 星坯表层；星面在 XY 平面。
static func star(m:RiftForgeMetal,p:Node3D,at:Vector3,radius:float,color:Color)->Node3D:
	var outline:=PackedVector2Array() # 高低交替给出完整的五角负形或坯件。
	for i:int in 10: # 五尖五谷。
		var a:=PI*.5+TAU*i/10.0 # 上尖作为模具的定位方向。
		outline.append(Vector2(cos(a),sin(a))*radius*(1.0 if i%2==0 else .47))
	return casting(m,p,"StarBlank",at,outline,.023,color)

## [param m] 工装库，[param p] 机架，[param at] 轴心，[param rad] 齿顶半径，[param count] 齿数。
static func ratchet(m:RiftForgeMetal,p:Node3D,at:Vector3,rad:float,count:int)->Node3D:
	var teeth:=PackedVector2Array() # 锁止面与斜坡构成单向锯齿。
	for i:int in count: # 机械制动时棘爪卡入齿谷。
		for j:float in [0.0,.22,.94]: # 陡直工作侧和长回退斜面。
			var a:=TAU*(i+j)/count # 齿尖极角。
			teeth.append(Vector2(cos(a),sin(a))*rad*(.80 if j==0 else 1.0))
	return casting(m,p,"Ratchet",at,teeth,.042,m.COPPER)
