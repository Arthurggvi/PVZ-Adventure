## 顺着水色底托描金的睡莲、草穗和太阳。静态细节只绘制一次，波次标记只在进度变化时重画。
extends Node2D

## 按原生控件的局部坐标选择纹样。
enum Kind { SUN, PORTRAIT, PAUSE, JOURNEY, CORNER, CREST, FORK }
## 银边高光和浅金叶脉。
const PEARL := Color("fff6c4")
## 黄铜的背光面。
const GOLD := Color("c69d48")
## 叶柄的暗面。
const INK := Color("133534")
## 当前挂饰。
var kind: Kind
## 对齐手势区域的尺寸。
var extent: Vector2
## 原生波次槽，仅行程挂饰读取。
var meter: FlagProgressBar
## 最近一次显示的进度，单位为逻辑像素。
var head := -1.
## 每面旗帜开始升起时也刷新叶芽，哪怕进度本身已经走到尽头。
var flags := -1
## 描金和珐琅统一用一个三角数组提交，避免每个细小叶尖都产生一次绘制。
var _vertices := PackedVector2Array()
## 透明边缘与向光面逐点传入。
var _tints := PackedColorArray()
## 相邻截面复用顶点。
var _indices := PackedInt32Array()
## 根据档案布局调整抗锯齿宽度。
var _feather := 1.

## 绑定 [param host] 的 [param motif]。非容器控件避免介入原生排版。
static func make(host: Control, motif: Kind) -> Node2D:
	var ornament := new() # 生命周期跟随原生控件。
	ornament.kind = motif
	ornament.name = "WaterLily"
	ornament.extent = host.size
	host.add_child(ornament)
	ornament.set_process(motif==Kind.JOURNEY)
	if motif==Kind.JOURNEY:
		ornament.meter = host as FlagProgressBar
	return ornament

## [param _delta] 不参与追赶，直接读取原生时间推进后的水标位置。
func _process(_delta: float) -> void:
	if not is_instance_valid(meter) or not is_visible_in_tree():
		return
	var state := meter.flag_arr.size() # 旗杆数量和各旗帜的升起状态。
	for flag: FlagProgressBarFlag in meter.flag_arr: # 直接读原生标记。
		state = state*2+int(flag.flag.position.y<0.)
	if state!=flags or absf(head-meter.curr_minizombie)>.18:
		flags = state
		head = meter.curr_minizombie
		queue_redraw()

## 从 [param root] 到 [param tip] 绘出半宽 [param width] 的兰叶。
## 向光侧用 [param color]，背面用 [param shade]，[param curved] 使花瓣沿中肋弯曲。
func _leaf(root: Vector2, tip: Vector2, width: float, color: Color, shade: Color, curved: float = 0.) -> void:
	var normal := (tip-root).normalized().orthogonal() # 横向截面。
	var middle := PackedVector2Array() # 中筋。
	var points := PackedVector2Array() # 叶的轮廓。
	var colors := PackedColorArray() # 从基部的暗色向叶尖过渡。
	for i: int in 10: # 平滑的近椭圆轮廓。
		var t := i/9. # 从基部到尖端。
		var bulge := sin(t*PI) # 轮廓包络。
		var v := root.lerp(tip,t)+normal*curved*bulge # 主脉中心线。
		middle.append(v)
		points.append(v+normal*bulge*width)
		colors.append(shade.lerp(color,pow(t,.59)))
	for i: int in range(8,0,-1): # 阴面从尖端回折。
		points.append(middle[i]-normal*width*sin(i*PI/9.))
		colors.append(shade.lerp(color,i/14.))
	_ribbon(points,colors)
	if width>2.:
		_polyline(middle,Color(PEARL,.64),minf(1.25,width*.19))

## 以 [param base] 为叶柄原点，按 [param scale_by] 绘制一对承光的睡莲。负号由左右两侧自己镜像。
func _cup(base: Vector2, scale_by: float) -> void:
	for side: float in [-1.,1.]: # 两侧对生的三层萼片。
		var axis := Vector2(side,1.)*scale_by # 保持左右对称。
		_leaf(base,base+Vector2(31.,-14.)*axis,4.66*scale_by,Color("cbef84"),Color("1f7564"),3.*scale_by*side)
		_leaf(base,base+Vector2(27.,-3.)*axis,2.85*scale_by,Color("98db9c"),Color("205c54"),1.*scale_by*side)
		_leaf(base,base+Vector2(22.,-20.)*axis,4.48*scale_by,Color("fffabb"),Color("cd7784"),1.3*scale_by*side)
		_leaf(base,base+Vector2(12.,-17.)*axis,4.12*scale_by,Color("fffefa"),Color("ef9f98"),1.5*scale_by*side)
	_leaf(base,base-Vector2(0.,14.)*scale_by,4.85*scale_by,Color.WHITE,Color("ffbd87"))
	_circle(base,2.08*scale_by,PEARL)

## 照着真实阳光回收目标 [param p] 绘出半径为 [param radius] 的向阳光轮。
func _sun(p: Vector2, radius: float) -> void:
	_arc(p,radius*1.51,-PI*.95,-.05*PI,41,Color(PEARL,.72),.95)
	for i: int in 16: # 珐琅底上的放射纹。
		var ray := Vector2.from_angle(TAU*i/16.) # 太阳光芒的方向。
		var length := radius*(1.33 if i%2==0 else 1.13) # 长短光束间隔。
		_leaf(p+ray*radius*.54,p+ray*length,radius*(.151 if i%2==0 else .086),PEARL,GOLD)
	for i: int in range(9,0,-1): # 琥珀色球面上缘反光。
		var k := i/9. # 半径比例。
		_circle(p-Vector2(1.,1.65)*(1.-k),radius*.768*k,Color("fffbc1").lerp(Color("f5a028"),k*k))
	_arc(p,radius*.765,.0,TAU,44,PEARL,1.4)
	_circle(p-Vector2(.28,.29)*radius,radius*.122,Color.WHITE)

## [param base] 为穗根，向 [param direction] 生长。宽度随 [param k] 适配档案框和小按钮。
func _stem(base: Vector2, direction: Vector2, k: float) -> void:
	var side := direction.normalized().orthogonal() # 两侧的枝叶。
	var path := PackedVector2Array() # 弯曲的草茎。
	for i: int in 17: # 轮廓分段。
		var t := i/16. # 茎端收细。
		var p := base+direction*t+side*sin(t*PI)*2.3*k # 主茎。
		path.append(p)
		if i in [4,8,12]:
			for sign_y: float in [-1.,1.]: # 叶片两侧交叠。
				_leaf(p,p+direction*.32+side*sign_y*4.78*k,1.62*k,PEARL,Color("73b279"),.72*k*sign_y)
	_polyline(path,Color(PEARL,.94),k*.91)
	_circle(path[-1],1.42*k,PEARL)

## 不截获任何原生事件或修改冷却值。
func _draw() -> void:
	_indices.clear()
	_vertices.clear()
	_tints.clear()
	_feather = 1.84 if kind==Kind.PORTRAIT else .89
	match kind:
		Kind.SUN:
			_sun(Vector2(39.,33.),17.6)
			_cup(Vector2(39.,59.),.94)
			for x: float in [10.,68.]: # 余额两边的珠点。
				_circle(Vector2(x,72.),1.58,PEARL)
		Kind.PORTRAIT:
			for s: float in [-1.,1.]: # 沿圆弧攀升的草穗。
				_stem(Vector2(200.+s*101.,182.),Vector2(37.*s,-84.),2.45)
				_stem(Vector2(200.+s*117.,179.),Vector2(62.*s,-42.),2.2)
			_cup(Vector2(200.,239.),.99)
		Kind.PAUSE:
			for s: float in [-1.,1.]: # 按键两侧的叶片。
				_stem(extent*.5+Vector2(25.*s,7.),Vector2(13.*s,-13.),.83)
		Kind.CORNER:
			_cup(Vector2(extent.x*.5,31. if Global.mobile.enabled else 46.),1.02 if Global.mobile.enabled else 1.54)
		Kind.FORK:
			var spring := Vector2(extent.x*.5,42.) # 叶座下左右各有一道金线，留出两侧视野。
			_cup(spring,1.12)
			for side: float in [-1.,1.]: # 两枝细穗指向下游。
				_stem(spring+Vector2(side*29.,-1.),Vector2(side*39.,-11.),1.03)
				_line(spring+Vector2(side*27.,.0),spring+Vector2(side*103.,.0),GOLD,.94)
				_circle(spring+Vector2(side*104.,.0),1.56,PEARL)
		Kind.CREST:
			for side: float in [-1.,1.]: # 叶尖朝向水流两端。
				var base := extent*.5+Vector2((extent.x*.38-39.)*side,8.) # 文字外的留白。
				_stem(base,Vector2(34.*side,-18.),1.47)
				_stem(base,Vector2(46.*side,-3.),1.19)
				_circle(base,3.4,GOLD)
				_circle(base-Vector2(.0,.51),2.74,PEARL)
		Kind.JOURNEY:
			_route()
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(),_indices,_vertices,_tints)

## 进度从右向左，金色叶芽与原旗帜图标的位置一一对应。
func _route() -> void:
	var y := 14. # 轨道中心。
	var x := head+10. # 与原有小头像的中心对齐。
	_line(Vector2(7.,y),Vector2(152.,y),INK,6.)
	_line(Vector2(7.,y),Vector2(152.,y),Color("699983"),1.3)
	_line(Vector2(x,y),Vector2(153.,y),Color("fff1a3"),3.15)
	for i: int in 10: # 只表示进度刻度，不额外设置波数。
		var p := Vector2(8.+16.*i,y) # 每个水标的位置。
		_circle(p,1.57,PEARL if p.x>=x else Color("b1c2a1"))
	for flag: FlagProgressBarFlag in meter.flag_arr: # 沿用波次定义中的实际大波位置。
		var bud := Vector2(flag.position.x+5.,y) # 主脉上的末站。
		if flag.flag.position.y<0.:
			_cup(bud-Vector2(0.,2.),.66)
		else:
			_stem(bud,Vector2(-.5,-10.),.94)
		_circle(bud,3.14,PEARL)
	_circle(Vector2(x,y),6.32,INK)
	_arc(Vector2(x,y),5.49,0.,TAU,24,PEARL,1.35)
	_circle(Vector2(x,y),3.58,Color("ffd88e"))
	_cup(Vector2(x,y-2.),.58)

## 连接从 [param a] 起相距 [param step] 的两对顶点。
func _join(a: int, step: int) -> void:
	_indices.append(a)
	_indices.append(a+1)
	_indices.append(a+step)
	_indices.append(a+1)
	_indices.append(a+step+1)
	_indices.append(a+step)

## [param pos] 沿 [param normal] 对称展开带羽化的截面。两侧颜色为 [param sun] 与 [param dark]。
func _section(pos: Vector2, normal: Vector2, sun: Color, dark: Color) -> void:
	var margin := normal.normalized()*_feather*.45 # 锐边两侧留半个像素。
	var inner := normal-margin if normal.length_squared()>margin.length_squared() else Vector2.ZERO # 避免细线交叉。
	_vertices.append(pos+normal+margin)
	_vertices.append(pos+inner)
	_vertices.append(pos-inner)
	_vertices.append(pos-normal-margin)
	_tints.append(Color(sun,0.))
	_tints.append(sun)
	_tints.append(dark)
	_tints.append(Color(dark,0.))

## 将 [param start] 处之后的四点截面连接成完整丝带。
func _sew(start: int) -> void:
	for k: int in range(start,_vertices.size()-4,4): # 外侧两条窄带向透明过渡。
		_join(k,4)
		_join(k+1,4)
		_join(k+2,4)

## 包含叶面和叶背的连续 [param path]，顶点对应 [param palette]。
func _ribbon(path: PackedVector2Array, palette: PackedColorArray) -> void:
	var start := _vertices.size() # 该片叶子的首个顶点。
	for k: int in range(1+(path.size()>>1)): # 轮廓的第一个和最后一个截面收拢。
		_section((path[k]+path[-k])*.5,(path[k]-path[-k])*.5,palette[k],palette[-k])
	_sew(start)

## 沿 [param path] 描绘宽 [param width] 的 [param tint] 曲线。
func _polyline(path: PackedVector2Array, tint: Color, width: float) -> void:
	var start := _vertices.size() # 独立曲线。
	for i: int in path.size(): # 中差分给弧线的法向。
		var tangent := path[mini(i+1,path.size()-1)]-path[maxi(0,i-1)] # 两端为单边差分。
		_section(path[i],tangent.normalized().orthogonal()*.5*width,tint,tint)
	_sew(start)

## 连接 [param a]、[param b] 的 [param tint] 色线段，宽 [param width]。
func _line(a: Vector2, b: Vector2, tint: Color, width: float) -> void:
	_polyline(PackedVector2Array([a,b]),tint,width)

## 以 [param p] 为圆心，[param r] 为半径，在 [param a] 到 [param b] 弧度之间用 [param n] 段描绘 [param tint] 色弧线，宽 [param width]。
func _arc(p: Vector2, r: float, a: float, b: float, n: int, tint: Color, width: float) -> void:
	var path := PackedVector2Array() # 沿圆周离散。
	for i: int in n+1: # 包含末端。
		path.append(p+Vector2.from_angle(lerpf(a,b,float(i)/n))*r)
	_polyline(path,tint,width)

## 在 [param p] 绘制半径 [param r] 的 [param tint] 色珐琅珠，合入同批三角形。
func _circle(p: Vector2, r: float, tint: Color) -> void:
	var start := _vertices.size() # 珠心索引。
	var n := clampi(ceili(r*2.75),10,37) # 小珠减少离散点。
	_vertices.append(p)
	_tints.append(tint)
	for i: int in n+1: # 末端与首段重叠。
		var dir := Vector2.from_angle(TAU*i/n) # 当前截面的径向量。
		_vertices.append(p+dir*(r-_feather*.44))
		_vertices.append(p+dir*(r+_feather*.44))
		_tints.append(tint)
		_tints.append(Color(tint,0.))
		if i>0:
			var a := start+i*2-1 # 前一对内外顶点。
			_indices.append(start)
			_indices.append(a)
			_indices.append(a+2)
			_join(a,2)
