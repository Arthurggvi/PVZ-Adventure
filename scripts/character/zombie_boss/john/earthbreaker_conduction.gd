## 按原场景钢梁描出的固定传导图；GPU 根据最短路径推进，一张网格完成整栋建筑的光流。
extends MeshInstance2D

## 固定钢梁传导材质。
const SHADER:=preload("res://shaders/character/john/earthbreaker_conduction.gdshader")
## 原图四层钢梁的节点横坐标和上下边界。
const ROWS:=[
	[[245,294,371,475,585,695,843,955,1062,1170,1260,1308],136,206],
	[[231,360,467,578,693,842,957,1071,1181,1323],263,330],
	[[213,341,460,576,692,846,962,1080,1190,1341],391,462],
	[[196,341,455,570,684,847,966,1086,1204,1352],519,594]]
## 钢梁节点的世界坐标。
var _points:=PackedVector2Array()
## 节点连通关系及导电权重。
var _edges:Array[Vector3]=[]
## 落脚点到各节点的最短传导距离。
var _distance:=PackedFloat32Array()
## 本次动作独占的钢梁材质。
var _shader:ShaderMaterial

## 建立与原图钢梁一致的连通图，并绑定借用的钢板遮罩。
## [param platform] 正式场景已加载的钢板纹理，不复制像素数据。
func setup(platform:Texture2D)->void:
	_shader=ShaderMaterial.new();_shader.shader=SHADER
	_shader.set_shader_parameter("platform",platform);material=_shader
	var rows:Array=[] # rows：各层钢梁的上下沿节点索引集合。
	for row:Array in ROWS: # row 为一层原图钢梁的横坐标与上下沿定义。
		var upper:Array[int]=[];var lower:Array[int]=[] # upper：当前层钢梁上沿的节点索引；lower：当前层钢梁下沿的节点索引。
		for x:int in row[0]: # x 为当前节点在平台原图中的横坐标。
			upper.append(_node(x,row[1]));lower.append(_node(x-7,row[2]))
		for i in range(upper.size()): # i 为当前上下沿节点及交叉支撑的配对编号。
			_edge(upper[i],lower[i],.85)
			if i>0:
				_edge(upper[i-1],upper[i],1.);_edge(lower[i-1],lower[i],1.)
				_edge(upper[i-1],lower[i],.70);_edge(lower[i-1],upper[i],.70)
		rows.append([upper,lower])
	for side:int in [0,-1]: # side 分别选取左、右服务栈桥。
		for r in range(3):_edge(rows[r][1][side],rows[r+1][0][side],1.) # r 为当前与下一平台之间的层间连接编号。
	hide()

## 把原图节点换算成世界坐标并返回节点索引。
## [param x] 1536 像素宽平台原图中的横坐标。
## [param y] 768 像素高平台原图中的纵坐标。
func _node(x:float,y:float)->int:
	_points.append(Vector2(x,y)*.9765625-Vector2(200.,0.));return _points.size()-1

## 保存一条双向钢梁连接及其相对导电强度。
## [param a] 钢梁首端的节点索引。
## [param b] 钢梁末端的节点索引。
## [param weight] 主梁、立柱或斜撑对应的导电权重。
func _edge(a:int,b:int,weight:float)->void:
	_edges.append(Vector3(a,b,weight))

## 每次落脚只计算一次最短传导距离并重建固定网格。
## [param foot] 冲击瞬间锁定的足底世界接触点。
func start(foot:Vector2)->void:
	_distance.resize(_points.size());_distance.fill(INF)
	var origin:=0;var nearest:=INF # origin：距离落脚点最近的钢梁节点索引；nearest：目前找到的最近节点距离，单位世界像素。
	for i in range(_points.size()): # i 为搜索最近接触节点时的候选索引。
		var d:=_points[i].distance_to(foot) # d：当前候选钢梁节点到落脚点的世界空间距离。
		if d<nearest:nearest=d;origin=i
	_distance[origin]=nearest
	var visited:Dictionary={} # visited：已经确定最短传导距离的节点索引集合。
	for _iteration in range(_points.size()): # _iteration 为最短路径收敛轮次，上限等于节点数。
		var current:=-1;var shortest:=INF # current：本轮最短路径搜索选择的节点索引；shortest：当前尚未确认节点中的最短距离。
		for i in range(_points.size()): # i 为尚未确定最短距离的候选节点索引。
			if not visited.has(i) and _distance[i]<shortest:current=i;shortest=_distance[i]
		if current<0:break
		visited[current]=true
		for edge:Vector3 in _edges: # edge 为搜索当前邻接节点的一条双向连接。
			var other:=int(edge.y) if int(edge.x)==current else (int(edge.x) if int(edge.y)==current else -1) # other：当前钢梁边连接到的另一节点索引。
			if other<0:continue
			_distance[other]=minf(_distance[other],shortest+_points[current].distance_to(_points[other]))
	_build_mesh();show()

## 把钢梁写成单张网格，UV 保存边编号，颜色保存距离与导电权重。
func _build_mesh()->void:
	var vertices:=PackedVector3Array();var uv:=PackedVector2Array() # vertices：当前批次的几何顶点缓冲；uv：保存钢梁边编号、沿边位置和横向位置的网格坐标。
	var colors:=PackedColorArray();var indices:=PackedInt32Array() # colors：逐顶点编码的两端最短距离、钢梁长度与导电权重，不是显示颜色；indices：当前批次的三角形顶点索引。
	for id in range(_edges.size()): # id 为当前钢梁边的固定编号。
		var edge:=_edges[id];var ia:=int(edge.x);var ib:=int(edge.y) # edge：当前钢梁边的首端索引、末端索引和导电权重；ia：当前钢梁首端节点索引；ib：当前钢梁末端节点索引。
		var a:=_points[ia];var b:=_points[ib];var normal:=(b-a).orthogonal().normalized()*13. # a：当前钢梁首端的世界坐标；b：当前钢梁末端的世界坐标；normal：垂直钢梁方向、长度为十三世界像素的绘制半宽。
		var offset:=vertices.size() # offset：本段几何写入前的顶点数量，用作索引基址。
		for p:Vector2 in [a+normal,a-normal,b-normal,b+normal]:vertices.append(Vector3(p.x,p.y,0.)) # p 为当前钢梁绘制矩形的一个世界坐标角点。
		uv.append_array(PackedVector2Array([Vector2(id*4.,1.),Vector2(id*4.,-1.),Vector2(id*4.+1.,-1.),Vector2(id*4.+1.,1.)]))
		for _i in range(4):colors.append(Color(_distance[ia]/10000.,_distance[ib]/10000.,a.distance_to(b)/2048.,edge.z)) # _i 为写入相同控制数据的四个顶点计数。
		indices.append_array(PackedInt32Array([offset,offset+1,offset+2,offset,offset+2,offset+3]))
	var arrays:Array=[];arrays.resize(Mesh.ARRAY_MAX) # arrays：提交给 Godot ArrayMesh 的属性数组。
	arrays[Mesh.ARRAY_VERTEX]=vertices;arrays[Mesh.ARRAY_TEX_UV]=uv
	arrays[Mesh.ARRAY_COLOR]=colors;arrays[Mesh.ARRAY_INDEX]=indices
	var result:=ArrayMesh.new();result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays) # result：本次落脚构建的固定钢梁 ArrayMesh。
	mesh=result

## 在落脚后的有限时间内更新传导材质时钟。
## [param t] 完整震击动作的物理时间，单位秒。
func advance(t:float)->void:
	visible=t>=8.4 and t<13.4 and mesh!=null
	if visible:_shader.set_shader_parameter("age",t-8.4)
