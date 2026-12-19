## Reconstruct the four decks from original alpha. The deep well is a
## separate relief surface; underside strips are derived from actual art edges.
extends RefCounted
const BOUNDS:=Vector2(1500.,750.)
const START:=Vector2(-200.,0.)
## 与能量体共用的世界像素到透视空间换算。
const ProjectionMath=preload("relief_projection.gd")
var projector:RefCounted
var edge_points:Array[PackedVector2Array]=[]
var low:bool=false
var surfaces:Dictionary={}
## 每层固定UV/索引只构造一次；顶点投影仍按原画面每次完整更新。
var _surface_uv: Dictionary = {}
var _surface_indices: Dictionary = {}
## 破闸或终爆在钢桥上传播的时龄（秒）。负数表示桥面静止。
var pressure_age:float=-1.
## 爆心在桥面上的支撑点。乔站立的中心板和远离波头的钢板保持稳定。
var pressure_origin:=Vector2.ZERO
## 主爆比第一次开闸抬起更大的板面。
var pressure_gain:float=0.
func bind(p:RefCounted,_texture:Texture2D,reduced:bool=false)->void:
	projector=p;low=reduced
	var source:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://scripts/character/zombie_boss/joe/death/spatial/deck_edges.json"))
	if not source is Array:return
	for row:Array in source:
		var points:=PackedVector2Array()
		for xy:Array in row:points.append(Vector2(xy[0],xy[1]))
		edge_points.append(points)
func _world(uv:Vector2)->Vector2:return START+uv*BOUNDS

## 取 [param point] 所在桥跨的临时挠度（世界像素），返回平移和朝镜头的隆起深度。
## 同一变形用于顶面、桥底和遮挡。各跨在波头经过后有一次小幅回弹。
func deck_bend(point:Vector2)->Vector3:
	if pressure_age<0.:return Vector3.ZERO
	var span:Vector2=(point-pressure_origin)*Vector2(1.,1.9) # 将相隔数道的桥按纵深距离展开。
	var radius:float=span.length() # 从爆心到该处桥面的传播距离。
	var lag:float=pressure_age-radius/1260. # 波速固定，远处铆接板稍后才抬起。
	if lag<=0. or lag>=.63 or radius<52.:return Vector3.ZERO
	var hinge:float=.62+.38*absf(sin((point.x+point.y*.31)*.014)) # 桥跨的铆接处分担挠度。
	var crest:float=smoothstep(0.,.072,lag)*(1.-smoothstep(.08,.30,lag)) # 短促上拱，跟随并稍落后于高光。
	var return_swing:float=smoothstep(.21,.33,lag)*(1.-smoothstep(.34,.62,lag)) # 钢材卸载后的下摆。
	var lift:float=(crest-.24*return_swing)*hinge*smoothstep(52.,165.,radius)*pressure_gain
	return Vector3(signf(span.x)*lift*.18,-lift,lift*.74)

func _vertex(uv:Vector2,layer:int)->Vector2:
	var p:Vector2=_world(uv)
	if layer==0:
		var depth:float=-445.-112.*smoothstep(.25,1.,uv.y)
		return projector.point(p,depth)
	var bend:Vector3=deck_bend(p) # 使甲板外轮廓能真实挡住后面的能量体。
	return projector.point(p+Vector2(bend.x,bend.y),projector.deck_depth(p.y)+bend.z)

## 将视口四边反投影到远墙的前后两个深度，求出能填满画面的原画摆放范围。
## 远墙以完整的同一张原图等比平移、缩放，栈桥使用原世界坐标和 UV。
func _wall_coverage()->Rect2:
	var low_uv:=Vector2.INF # 当前视野能看到的最小墙面坐标。
	var high_uv:=-Vector2.INF # 当前视野能看到的最大墙面坐标。
	var size:Vector2=projector.size # 当前实际画幅，单位为像素。
	var focus:float=projector.neutral_distance # 与体积、栈桥共用的中性成像距离。
	var aspect:float=size.x/size.y # 拉伸及宽屏均使用真实视口宽高比。
	for corner:Vector2 in [Vector2(-1.,-1.),Vector2(1.,-1.),Vector2(1.,1.),Vector2(-1.,1.)]: # 四条边角射线包围视锥。
		var ray:Vector3=projector.basis*Vector3(corner.x*aspect*projector.tan_half,corner.y*projector.tan_half,-1.) # 从眼点射向炉壁。
		for depth:float in [-445.,-557.]: # 原炉壁的起伏位于这两平面之间。
			var z:float=clampf(depth*projector.zoom*ProjectionMath.UNIT,-focus*1.65,focus*.55) # 与 relief_position 使用相同的归一化深度。
			var hit:Vector3=projector.eye+ray*((z-projector.eye.z)/minf(-.02,ray.z)) # 与当前远墙平面的交点。
			var base_px:Vector2=size*.5+Vector2(hit.x,-hit.y)*(focus/((focus-z)*ProjectionMath.UNIT)) # 消除带深度图层原有的透视补偿。
			var source_uv:Vector2=(projector.inv*base_px-START)/BOUNDS # 交点回到原画尺寸。
			low_uv=low_uv.min(source_uv);high_uv=high_uv.max(source_uv)
	var pad:=Vector2(.024,.032) # 为折射、回冲及粗网格插值留少量画外空间。
	low_uv-=pad;high_uv+=pad
	var span:float=maxf(1.,maxf(high_uv.x-low_uv.x,high_uv.y-low_uv.y)+.001) # 统一等比扩展，保持远墙结构比例。
	var start:Vector2=(Vector2.ONE*(1.-span)*.5).clamp(high_uv-Vector2.ONE*span,low_uv) # 优先保留原构图，到边才移动墙面。
	return Rect2(start,Vector2.ONE*span)

func surface(layer:int)->ArrayMesh:
	var nx:int=12 if low and layer==0 else (20 if low else (18 if layer==0 else 30)) # 原横向网格精度。
	var ny:int=12 if low and layer==0 else (32 if low else (16 if layer==0 else 46)) # 原纵向网格精度。
	if not _surface_uv.has(layer):
		var coords:=PackedVector2Array() # 规范化原画网格，随本演出释放。
		var indices:=PackedInt32Array() # 固定三角形顺序。
		coords.resize((nx+1)*(ny+1));indices.resize(nx*ny*6)
		var cursor: int = 0 # 下一个六索引面。
		for y:int in range(ny+1): # 原采样行。
			for x:int in range(nx+1): # 原采样列。
				var k:int=y*(nx+1)+x # 顶点序号。
				coords[k]=Vector2(float(x)/nx,float(y)/ny)
				if x>0 and y>0:
					indices[cursor]=k-nx-2;indices[cursor+1]=k-nx-1;indices[cursor+2]=k-1
					indices[cursor+3]=k-1;indices[cursor+4]=k-nx-1;indices[cursor+5]=k;cursor+=6
		_surface_uv[layer]=coords;_surface_indices[layer]=indices
	var uv: PackedVector2Array = _surface_uv[layer] # 不再逐帧重建UV和三角形。
	var vertices:=PackedVector2Array() # 当前真实投影顶点。
	vertices.resize(uv.size())
	var cover:=_wall_coverage() if layer==0 else Rect2(Vector2.ZERO,Vector2.ONE) # 只调整远墙，桥跨与演员保留真实布置。
	for i:int in uv.size(): # 仅更新变化坐标；顺序及算式不变。
		vertices[i]=_vertex(cover.position+cover.size*uv[i],layer)
	return _mesh(layer,vertices,uv,_surface_indices[layer])

func underside()->ArrayMesh:
	var vertices:=PackedVector2Array() # 当前桥底投影。
	var build_topology: bool = not _surface_uv.has(2) # 固定桥底UV和索引仅初次生成。
	var uv: PackedVector2Array = _surface_uv.get(2, PackedVector2Array()) # 原画UV。
	var idx: PackedInt32Array = _surface_indices.get(2, PackedInt32Array()) # 原三角形顺序。
	for line:PackedVector2Array in edge_points:
		var base:int=vertices.size()
		for i:int in range(line.size()):
			var src:Vector2=line[i]
			var p:Vector2=_world(src)
			var z:float=projector.deck_depth(p.y)
			# Thickness is depth separation. At the neutral view the underside
			# is edge-on; the original deck surface retains its painted texture.
			var bend:Vector3=deck_bend(p) # 桥底、上缘和上表面沿同一股压力变形。
			var lip:Vector2=p+Vector2(bend.x,bend.y) # 上缘位置沿桥跨连续。
			vertices.append(projector.point(lip,z+bend.z))
			vertices.append(projector.point(lip+Vector2(0.,3.),z+bend.z-38.))
			if build_topology:
				uv.append(src-Vector2(0.,.006))
				uv.append(src-Vector2(0.,.013))
				if i>0:
					var k:int=base+i*2 # 原桥底条带索引。
					idx.append_array(PackedInt32Array([k-2,k-1,k,k,k-1,k+1]))
	if build_topology:
		_surface_uv[2]=uv;_surface_indices[2]=idx
	return _mesh(2,vertices,uv,idx)
## 平台与桥底拓扑固定；只更新投影位置，不每帧新建ArrayMesh。
func _mesh(layer:int,v:PackedVector2Array,u:PackedVector2Array,i:PackedInt32Array)->ArrayMesh:
	if surfaces.has(layer):
		var cached:ArrayMesh=surfaces[layer]
		cached.surface_update_vertex_region(0,0,v.to_byte_array())
		return cached
	var a:Array=[];a.resize(Mesh.ARRAY_MAX);a[Mesh.ARRAY_VERTEX]=v;a[Mesh.ARRAY_TEX_UV]=u;a[Mesh.ARRAY_INDEX]=i
	var m:=ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a,[],{},Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE)
	m.custom_aabb=AABB(Vector3(-4096.,-4096.,-1.),Vector3(8192.,8192.,2.))
	surfaces[layer]=m;return m
