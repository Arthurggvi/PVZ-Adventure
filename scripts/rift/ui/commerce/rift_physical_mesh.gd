## 有圆角、斜肩、纸芯或木芯的封闭实体。正背 UV 独立，反面文字不会镜像。
extends RefCounted
class_name RiftPhysicalMesh

## 活动实例持有几何；弱引用允许最后一件实物离场时回收模型。
static var _shapes:Dictionary={}

## [param key] 含几何类型和尺寸的模具标识，[param build] 未命中时才在主线程生成无材质的网格。
## 返回可由多个实体安全挂载的几何，表面材料仍由各实例覆盖。
static func shared(key:Variant,build:Callable)->Mesh:
	var held:WeakRef=_shapes.get(key) # 同形模型可能仍在货架、工位或飞行中。
	var mesh:Mesh=held.get_ref() if held else null # 缓存自身不延长实际资源生命周期。
	if mesh!=null: return mesh
	for old:Variant in _shapes.keys(): # 只在造新模具时回收失效记录。
		if _shapes[old].get_ref()==null: _shapes.erase(old)
	mesh=build.call()
	if mesh!=null: _shapes[key]=weakref(mesh)
	return mesh

## [param w] 宽，[param h] 高，[param thick] 厚，[param rad] 转角尺度，[param bevel] 封边倒角，[param clipped] 是否使用切角冲模。
## 返回三材质面的网格，顺序为正面、背面和边缘，可供同一房间的实例共用。
static func slab(w:float,h:float,thick:float,rad:float,bevel:float,clipped:bool=false)->ArrayMesh:
	return shared([&"slab",w,h,thick,rad,bevel,clipped],_build_slab.bind(w,h,thick,rad,bevel,clipped)) as ArrayMesh

## [param w] 宽，[param h] 高，[param thick] 厚，[param rad] 转角尺度，[param bevel] 肩宽，[param clipped] 是否使用切角轮廓。
static func _build_slab(w:float,h:float,thick:float,rad:float,bevel:float,clipped:bool)->ArrayMesh:
	var mesh:=ArrayMesh.new() # 三个表面共用一个空间实例。
	var inner:=clipped_ring(w-2*bevel,h-2*bevel,rad*1.55-bevel*(2.-sqrt(2.))) if clipped else _ring(w-2*bevel,h-2*bevel,maxf(.004,rad-bevel)) # 倒角两侧保持相同法向间距。
	var outer:=clipped_ring(w,h,rad*1.55) if clipped else _ring(w,h,rad) # 切面与平行侧边同属封闭坯体。
	for side in [1.0,-1.0]: # 正面和反面分别使用不同的印花。
		var face:=SurfaceTool.new() # 用独立三角扇覆盖圆角中心。
		face.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in inner.size(): # 按顺序连接每条轮廓边。
			var j:=(i+1)%inner.size() # 最后一边回到起点。
			var seq:Array=[Vector2.ZERO,inner[j],inner[i]] if side>0 else [Vector2.ZERO,inner[i],inner[j]] # 朝向对应的顺时针序。
			for p:Vector2 in seq: # 背面沿 X 反向取样，模拟真正翻过纸张。
				_vertex(face,Vector3(p.x,p.y,side*thick*.5),Vector3(0,0,side),Vector2(.5+side*p.x/w,.5-p.y/h))
		face.commit(mesh)
	var edge:=SurfaceTool.new() # 近看能分别辨认两个倒角与中间的纸芯。
	edge.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings:Array=[inner,outer,outer,inner] # 从背面到正面排列。
	var levels:Array=[-thick*.5,-thick*.5+bevel,thick*.5-bevel,thick*.5] # 轴向层位。
	for band in 3: # 底斜肩、平直的封边、上斜肩。
		for i in outer.size(): # 同步连接相邻两个环。
			var j:=(i+1)%outer.size() # 环上的下一点。
			var tangent:Vector2=outer[j]-outer[i] # 沿轮廓的切线。
			var n:=Vector3(tangent.y,-tangent.x,0).normalized() # 壁的外法线。
			n=(n+Vector3(0,0,float(band-1))).normalized()
			for pair:Vector2i in [Vector2i(i,band),Vector2i(j,band+1),Vector2i(j,band),Vector2i(i,band),Vector2i(i,band+1),Vector2i(j,band+1)]: # 两个顺时针三角形。
				var p:Vector2=rings[pair.y][pair.x] # 当前壁面角点。
				_vertex(edge,Vector3(p.x,p.y,levels[pair.y]),n,Vector2(float(pair.x)/outer.size(),float(pair.y)/3.0))
	edge.commit(mesh)
	return mesh

## [param w] 宽，[param h] 高，[param r] 转角半径；返回逆时针二维轮廓。
static func _ring(w:float,h:float,r:float)->PackedVector2Array:
	var result:=PackedVector2Array() # 每角分八段，用于近景平滑侧影。
	for k in 4: # 从右上圆角沿轮廓逆时针行走。
		var center:=Vector2((w*.5-r)*(1 if k==0 or k==3 else -1),(h*.5-r)*(1 if k<2 else -1)) # 圆角圆心。
		for j in 9: # 包含两端切点。
			var a:float=(k+j/8.0)*PI*.5 # 从圆心量起的极角。
			result.append(center+Vector2(cos(a),sin(a))*r)
	return result

## [param w] 坯宽，[param h] 坯高，[param cut] 每个角沿两条邻边削去的长度，返回逆时针八边形。
static func clipped_ring(w:float,h:float,cut:float)->PackedVector2Array:
	var x:float=w*.5 # 从中心到左右外沿。
	var y:float=h*.5 # 从中心到上下外沿。
	return PackedVector2Array([Vector2(x,y-cut),Vector2(x-cut,y),Vector2(-x+cut,y),Vector2(-x,y-cut),Vector2(-x,-y+cut),Vector2(-x+cut,-y),Vector2(x-cut,-y),Vector2(x,-y+cut)])

## [param st] 接收顶点，[param p] 位置，[param n] 法线，[param uv] 印刷坐标。
static func _vertex(st:SurfaceTool,p:Vector3,n:Vector3,uv:Vector2)->void:
	st.set_normal(n)
	st.set_uv(uv)
	st.add_vertex(p)

## [param parent] 挂点，[param mesh] 网格，[param at] 局部中心，[param mats] 表面覆盖材料。
static func mount(parent:Node3D,mesh:Mesh,at:Vector3,mats:Array)->MeshInstance3D:
	var part:=MeshInstance3D.new() # 材质覆盖保持共享网格不被单件改写。
	part.mesh=mesh
	part.position=at
	parent.add_child(part)
	for i in mini(mats.size(),mesh.get_surface_count()): # 只替换本模型已有的材质面。
		part.set_surface_override_material(i,mats[i])
	return part

## [param parent] 挂点，[param at] 中心，[param dims] 三轴尺寸，[param material] 表面材质。
static func block(parent:Node3D,at:Vector3,dims:Vector3,material:Material)->MeshInstance3D:
	var box:=BoxMesh.new() # 书页与独立五金件使用有厚度的实心小件。
	box.size=dims
	return mount(parent,box,at,[material])
