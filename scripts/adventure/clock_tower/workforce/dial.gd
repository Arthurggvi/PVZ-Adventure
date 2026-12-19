## 黄铜盒表、尖拱落地钟和七齿棘爪。每个刻度绕真实表芯绘制。
extends Node2D

## 与战场秒针共用原生画布的圆面和抗锯齿边缘。
const Disc := preload("res://scripts/fx/canvas_disc.gd")

## 外壳最暗的咬边颜色。
const INK := Color("1a1419")
## 金属背光。
const BRONZE := Color("763626")
## 齿面中间调。
const GOLD := Color("dc8937")
## 刃口反光。
const BURNISH := Color("ffdf82")
## 象牙白釉。
const WHITE := Color("fff2c3")
## 靛蓝内表盘。
const BLUE := Color("153054")
## 外缘蓝釉。
const TURQUOISE := Color("51e4ec")
## 危险读秒。
const RUBY := Color("db343c")
## 计时器随实体采样的位置比例。
var hand := .0
## 承载的齿轮编号。
var kind := 0
## 投出时第一个短促的光斑由同一物件承担。
var flash := .0
## 末三秒启动红色读秒。
var alarm := false
## 表盖与链条沿用本节点的矢量绘制指令。独立的针层仍随骨骼运动和隐藏。
var _hands: Node2D
## 同一战场上的固定金属件。每种几何只建一次，单独展示的图鉴按需自持。
class Fittings:
	## 怀表的八节铜链或投表的单个吊环。
	var chains: Dictionary[bool, ArrayMesh] = {}
	## 发条钥匙的两套金属颜色。翻转与缩放由实际齿位控制。
	var handles: Dictionary[bool, ArrayMesh] = {}
	## 表镜上方两条高光始终在指针前方。
	var reflections: Dictionary[float, ArrayMesh] = {}
	## 随钟柜运动的固定包角、立柱和顶端销轴。
	var frame: ArrayMesh
	## 以表盖半径和釉色区分怀表、座钟及手持钟。
	var faces: Dictionary[Vector2, ArrayMesh] = {}
	## 以主销半径查找三层销轴。
	var studs: Dictionary[float, ArrayMesh] = {}
	## 吊耳下的偏心钟锤。
	var hammer: ArrayMesh
	## 门内的四层摆锤。
	var weight: ArrayMesh
	## 其余只需一层的金属圆盘。
	var disks: Dictionary[float, ArrayMesh] = {}

## 进场后接入同一组零件，骨骼、摆动和掉落仍由单个实体控制。
var fittings := Fittings.new()


## 表种在挂上骨骼前确定，拆钟和图鉴重新挂载不会重复添加针层。
func _ready() -> void:
	if kind in [59, 60, 61] or is_instance_valid(_hands):
		return
	_hands = Node2D.new()
	_hands.draw.connect(_draw_hands)
	add_child(_hands)

## 图鉴的构图需计入手绘钟壳、表链与转动的发条。返回附件本地边界，随原生骨骼一起变换。
func illustration_bounds() -> Rect2:
	match kind:
		59: return Rect2(-32,-4,37,45)
		60: return Rect2(-19,-6,38,57)
		61: return Rect2(-26,-43,71,70)
		62: return Rect2(-25,-31,56,57)
		63,66: return Rect2(-36,-62,72,117)
		_: return Rect2(-25,-32,50,57)

## [param angle] 是距离正午的顺时针弧度，[param glow] 为瞬时应答，[param hot] 驱动指针与剩余格颜色。
func read(angle: float, glow := .0, hot := false) -> void:
	var step := snappedf(angle,.033) # 画布刷新限于肉眼可辨的角度变化。
	var strength := snappedf(glow,.055) # 余辉只在抬锤时有一小段动画。
	if step!=hand or strength!=flash or hot!=alarm:
		if _hands == null or (strength != flash and kind in [63, 66]):
			# 尖拱钟的铜锤位于表盖之后，敲击时下层才需要跟着更新。
			queue_redraw()
		if _hands != null:
			_hands.queue_redraw()
		hand = step
		flash = strength
		alarm = hot

## 在 [param a] 和 [param b] 之间加一条带墨线的凸肋，[param ink] 为正面配色，[param width] 为笔宽。
## [param layer] 缺省绘制在钟壳，也可指定前方的摆锤层。
func ridge(a: Vector2, b: Vector2, ink: Color, width: float, layer: CanvasItem = null) -> void:
	if layer == null:
		layer = self
	layer.draw_line(a,b,INK,width+3.2,true)
	layer.draw_line(a,b,ink,width,true)

## 在 [param layer] 的局部 [param point] 处绘制固定半径 [param radius] 的一层金属。
## 颜色 [param ink] 在原来的顺序逐层调制，整块表的朝向与显隐仍随骨骼。
func _cap(layer: CanvasItem, point: Vector2, radius: float, ink: Color) -> void:
	if not fittings.disks.has(radius):
		fittings.disks[radius] = Disc.light_mesh(radius)
	layer.draw_mesh(fittings.disks[radius], null, Transform2D(.0, point), ink)

## [param p] 是销轴中心，[param r] 控制螺帽半径。
## [param layer] 决定销轴位于表盘前方的针层，或默认的外壳层。
func stud(p: Vector2, r: float, layer: CanvasItem = null) -> void:
	if layer == null:
		layer = self
	if not fittings.studs.has(r):
		fittings.studs[r] = Disc.stacked_mesh(
				PackedVector2Array([Vector2.ZERO, Vector2.ZERO, -Vector2.ONE*r*.29]),
				PackedFloat32Array([r+1.1, r, r*.57]), PackedColorArray([INK, GOLD, BURNISH]))
	layer.draw_mesh(fittings.studs[r], null, Transform2D(.0, p))

## [param p] 为齿轮心，[param r] 为齿根半径，[param count] 为齿数，[param angle] 给出实际角位移。
func wheel(p: Vector2,r: float,count: int,angle: float) -> void:
	var outline := PackedVector2Array() # 四点形成一枚外廓齿。
	for tooth: int in range(count): # 每个齿槽都有反射的黄铜边。
		for index: int in range(4): # 两段斜切面留在齿廓两侧。
			outline.append(p+Vector2.from_angle(angle+TAU*(tooth+index*.25)/count)*r*(1.28 if index==1 or index==2 else 1.))
	draw_colored_polygon(outline,GOLD)
	outline.append(outline[0])
	draw_polyline(outline,INK,1.94,true)
	_cap(self, p, r*.76, BRONZE)
	draw_arc(p,r*.898,angle+2.25,angle+4.62,14,BURNISH,1.62,true)
	for arm: int in range(3): # 同轴三根轮辐。
		draw_line(p,p+Vector2.from_angle(angle+TAU*arm/3.)*r*.68,BURNISH,2.21,true)
	stud(p,r*.264)

## [param r] 为表盖半径，[param light] 为白磁底。表盘周围的四枚蓝宝石和中心针帽共享尺寸。
func watch(r: float, light: bool) -> void:
	var key := Vector2(r, float(light)) # 实际半径和釉色共同决定刻线与反光。
	if not fittings.faces.has(key):
		fittings.faces[key] = _make_face(r, light)
	draw_mesh(fittings.faces[key], null)


## 把表壳、釉面和刻线按实际叠放次序写进一张网格。只在本局首次出现某种表盘时使用。
class Plate:
	## 壳体、凹槽与刻线共用同一画布坐标系。
	var vertices := PackedVector2Array()
	## 釉色和抗锯齿外缘跟随手腕的照明调制。
	var colors := PackedColorArray()
	## 重叠时仍按原来的透明顺序混合。
	var indices := PackedInt32Array()
	## 同一表盘的圆面都保留原有的 64 段。
	var disk := Disc.copy_disc_indices()

	## 追加圆心为 [param at]、半径为 [param radius] 的 [param ink] 色实心釉面。
	func dot(at: Vector2, radius: float, ink: Color) -> void:
		var offset := vertices.size() # 本层起点。
		for corner: int in disk: # 沿用圆面及抗锯齿边缘的绘制次序。
			indices.append(offset + corner)
		vertices.append_array(Disc.disc_vertices(at, radius))
		colors.append_array(Disc.disc_colors(ink))

	## 从 [param a] 到 [param b] 依次写入墨边和宽 [param width] 的 [param ink] 色梁。
	func beam(a: Vector2, b: Vector2, ink: Color, width: float) -> void:
		mark(a, b, INK, width + 3.2)
		mark(a, b, ink, width)

	## 在 [param center] 添加半径 [param r] 的固定三层销轴，亮面略偏向左上。
	func pin(center: Vector2, r: float) -> void:
		dot(center, r + 1.1, INK)
		dot(center, r, GOLD)
		dot(center - Vector2.ONE * r * 0.29, r * 0.57, BURNISH)

	## 九个四边形依次为线芯、左右边、首尾及四角。角点与原生线条使用相同对角线。
	const TICK := [
		5, 6, 10, 10, 9, 5,
		5, 4, 8, 8, 9, 5,
		6, 7, 11, 11, 10, 6,
		5, 1, 2, 2, 6, 5,
		9, 13, 14, 14, 10, 9,
		5, 1, 0, 0, 4, 5,
		6, 2, 3, 3, 7, 6,
		9, 13, 12, 12, 8, 9,
		10, 14, 15, 15, 11, 10
	]

	## 从 [param a] 到 [param b] 添加宽 [param width] 的刻线，颜色是 [param ink]。
	func mark(a: Vector2, b: Vector2, ink: Color, width: float) -> void:
		var first := vertices.size() # 四排各四个顶点。
		for corner: int in TICK: # 复用线芯与四角的顶点。
			indices.append(first + corner)
		var size := _core(width) # 抗锯齿后的不透明宽度。
		var edge := Disc.DISC_FEATHER * minf(size, 1.0) # 细线透明边也缩窄。
		var normal := (a - b).orthogonal().normalized() # 沿端面张开。
		var margin := normal * edge # 轮廓两侧的透明边界。
		var cap := (a - b).normalized() * edge # 首尾封口。
		var half := normal * size * 0.5 # 实心侧边到中线的距离。
		var clear := Color(ink, 0.0) # 外缘透明。
		for row: int in 4: # 先展开截面，再沿轴线扩出两行端帽。
			var center := a if row < 2 else b # 起点或终点截面。
			var push := cap if row == 0 else (-cap if row == 3 else Vector2.ZERO) # 只有端帽离开截面。
			vertices.append(center + half + margin + push)
			vertices.append(center + half + push)
			vertices.append(center - half + push)
			vertices.append(center - half - margin + push)
			var tint := ink if row == 1 or row == 2 else clear # 首尾截面保留底色。
			colors.append(clear)
			colors.append(tint)
			colors.append(tint)
			colors.append(clear)

	## 保留正线宽 [param width] 的原生画布补偿，返回中央色带宽度。
	static func _core(width: float) -> float:
		var original := Vector2(width, 0.0).x # 线宽以画布精度传入。
		var edge := Disc.DISC_FEATHER # 厚线扣除外缘贡献。
		var t := clampf((original - edge * 2.0) / (edge * 2.0), 0.0, 1.0) # 中等宽度平滑过渡。
		return Vector2(lerpf(original * 0.5, original - edge * 0.5, t), 0.0).x

	## 将 [param at] 周围半径 [param radius] 的圆弧按 [param start] 和 [param finish] 两个角取样。
	## [param count] 包含两个端点，使用原来的 [param ink] 和 [param width]。只接收正向且不超过一圈的弧。
	func band(at: Vector2, radius: float, start: float, finish: float, count: int, ink: Color, width: float) -> void:
		var centers := PackedVector2Array() # 每一截面在轮廓上的中心位置。
		var normals := PackedVector2Array() # 每个采样点对应的偏移法线。
		var first := Vector2(start, 0.0).x # 与画布传入的起始角使用同一精度。
		var span := Vector2(finish, 0.0).x - first # 表壳在每段高光上有独立起点。
		var sweep := Vector2(span, 0.0).x # 末端角也采用原来的单精度步长。
		for sample: int in count: # 开口两端保留原始端点。
			var phase := Vector2(float(sample) / (count - 1), 0.0).x # 弧内的插值系数。
			var angle := first + Vector2(phase * sweep, 0.0).x # 旋转从实际起始角开始。
			centers.append(at + Vector2.from_angle(angle) * radius)
		var closed := centers[0].is_equal_approx(centers[-1]) # 完整釉面圆环不需要端帽。
		var tail := centers[-2].direction_to(centers[-1]) # 末段朝向。
		var head := centers[0].direction_to(centers[1]) # 首段朝向。
		var before := tail # 闭合时最后一段连接第一段。
		for sample: int in count: # 使用相邻线段的真实方向，减少负缩放下的接缝偏移。
			var after := centers[sample].direction_to(centers[sample + 1]) if sample < count - 1 else tail # 当前线段。
			if closed and sample == count - 1:
				before = head
			var normal := after.orthogonal() # 开口处与首末线段垂直。
			if closed or (sample > 0 and sample < count - 1):
				var bisector := (before * after.length() - after * before.length()).normalized() # 圆弧相邻段均非平行。
				var theta := Vector2(bisector.angle_to(before), 0.0).x # 从斜接线转到入射段。
				normal = bisector * (1.0 / Vector2(sin(theta), 0.0).x)
			normals.append(normal)
			before = after
		_ribbon(centers, normals, ink, width, closed)

	## 以 [param centers] 和 [param normals] 铺开原线宽 [param width] 的 [param ink] 色带。
	## [param closed] 表示首尾重合，两行端帽在各自端点处收拢。
	func _ribbon(centers: PackedVector2Array, normals: PackedVector2Array, ink: Color, width: float, closed := false) -> void:
		var feather := Disc.DISC_FEATHER # 原画布外侧的透明边宽。
		var solid := _core(width) # 与原画布相同的宽线补偿。
		var edge := feather * minf(1.0, solid) # 细刻线随线芯收窄。
		var half := solid * 0.5 # 线芯半宽。
		ink = Color.hex(ink.to_rgba32())
		var clear := Color(ink, 0.0) # 淡出至同一颜色的透明边。
		var count := centers.size() # 首尾各增加一行透明端帽。
		var offset := vertices.size() # 已经写入表盘的层数由首顶点位置表示。
		var start := 1 if closed else 0 # 闭环的端帽只参与顶点布局。
		var stop := count if closed else count + 1 # 终点为右开界。
		var cursor := indices.size() # 每条色带的每个区间正好两个三角形。
		indices.resize(cursor + 18 * (stop - start))
		for strip: int in [1, 2, 0]: # 先填线芯，再按原生圆弧顺序绘外缘和内缘。
			for interval: int in range(start, stop): # 同一段的六个索引直接写入最终位置。
				var first := offset + interval * 4 + strip # 截面在当前色带内的第一个点。
				var flipped := (strip == 2 and interval != count) or (strip == 0 and interval == count) # 外缘与末端的对角线相反。
				indices[cursor] = first
				indices[cursor + 1] = first + 1
				indices[cursor + 2] = first + (4 if flipped else 5)
				indices[cursor + 3] = indices[cursor + 2]
				indices[cursor + 4] = first + (1 if flipped else 4)
				indices[cursor + 5] = first + (5 if flipped else 0)
				cursor += 6
		for row: int in range(-1, count + 1): # 相邻截面按同样的四列连接。
			var index := clampi(row, 0, count - 1) # 端帽起点在首末截面。
			var n := normals[index] # 已含曲线斜接补偿。
			var p := centers[index] # 截面中心。
			var cap := row != index # 端帽上的线芯也透明。
			if cap and not closed:
				p += n.orthogonal() * (edge if row < 0 else -edge)
			vertices.append(p - n * half - n * edge)
			vertices.append(p - n * half)
			vertices.append(p + n * half)
			vertices.append(p + n * half + n * edge)
			colors.append(clear)
			colors.append(clear if cap else ink)
			colors.append(clear if cap else ink)
			colors.append(clear)

	## 提交完整表盘。调用方在本战场内按样式保存返回值，临时构建数组随本对象释放。
	func complete() -> ArrayMesh:
		var arrays := [] # 各段使用相同的不透明核心和透明边缘。
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_INDEX] = indices
		arrays[Mesh.ARRAY_COLOR] = colors
		var mesh := ArrayMesh.new() # 显示只经过原生画布变换。
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh


## 生成半径为 [param r] 的完整表盖。[param light] 选择浅色釉面，指针与报警仍在独立层上实时绘制。
static func _make_face(r: float, light: bool) -> ArrayMesh:
	var plate := Plate.new() # 本局每种固定表盖只需构建一次。
	plate.dot(Vector2.ZERO,r+2.26,INK)
	plate.dot(Vector2.ZERO,r,BRONZE)
	# 两次不同方向的高光分别落在外包边和内凹沟槽。
	for index: int in range(20): # 同一面板不会随秒针一起变换光照。
		var a := index*TAU/20. # 金属光泽沿表壳弧面分布。
		var sheen := absf(cos(a+.65)) # 对向的窗光和熔炉反光。
		var band := BRONZE.lerp(BURNISH,sheen*sheen).lerp(WHITE,pow(sheen,14.)*.88) # 只在窄带形成镜面。
		plate.band(Vector2.ZERO,r*.936,a,a+.334,5,band,r*.124)
	plate.dot(Vector2.ZERO,r*.858,INK)
	plate.band(Vector2.ZERO,r*.81,.106,4.61,31,GOLD,r*.087)
	plate.dot(Vector2.ZERO,r*.728,Color("ad7144") if light else Color("0a1427"))
	plate.dot(Vector2(.031,.046)*r,r*.681,Color("f9d797") if light else BLUE)
	plate.dot(Vector2(.012,.018)*r,r*.521,Color("f6ebc0") if light else Color("1d4460"))
	if r>23.:
		plate.band(Vector2.ZERO,r*.5,.0,TAU,40,Color("c4a164"),1.)
		plate.band(Vector2.ZERO,r*.369,.0,TAU,40,Color("d9bd86"),1.)
		for tick: int in range(60): # 每五小格留出时标的接口。
			if tick%5!=0:
				var spoke := Vector2.from_angle(TAU*tick/60.) # 非正点黄铜刻线。
				plate.mark(spoke*r*.636,spoke*r*.677,BRONZE,.703)
	var tint := INK if light else WHITE # 小尺寸提高指针和表盘对比度。
	for j: int in range(12): # 正点有加长的刻度。
		var v := Vector2.UP.rotated(j*TAU/12.) # 从十二点方向开始。
		plate.mark(v*r*.647,v*r*(.44 if j%3==0 else .556),tint,r*(.096 if j%3==0 else .055))
		if j%3==0 and r>23.:
			plate.dot(v*r*.873,1.69,TURQUOISE)
	return plate.complete()


## 按原有顺序覆盖指针、轴帽和镜面反光。[param r] 为同一表盖半径，[param light] 标明白瓷底。
func _pointers(r: float, light: bool) -> void:
	var tint := INK if light else WHITE # 与时标采用相同反差。
	var pointer := Vector2.UP.rotated(hand) # 秒针经过正午位置即报时。
	var hour := Vector2.UP.rotated(.511+hand/12.) # 短针不与秒针完全平行。
	_hands.draw_line(Vector2.ZERO,hour*r*.408,tint,r*.143,true)
	if alarm or flash>.0:
		_hands.draw_arc(Vector2.ZERO,r*.786,-PI*.5,-PI*.5+fposmod(hand+.025,TAU),36,RUBY if alarm else WHITE,2.22+flash*1.2,true)
	_hands.draw_line(-pointer*r*.18,pointer*r*.63,RUBY if light or alarm else TURQUOISE,r*.10,true)
	stud(Vector2.ZERO,r*.098, _hands)
	if not fittings.reflections.has(r):
		var plate := Plate.new() # 两条方向固定的高光覆盖指针，不能并入底釉。
		plate.band(Vector2.ZERO, r * 0.578, -2.83, -1.538, 18, Color(1., 1., .9, .31), r * 0.098)
		plate.band(Vector2.ZERO, r * 0.787, -2.87, -2.493, 6, WHITE, 1.49)
		fittings.reflections[r] = plate.complete()
	_hands.draw_mesh(fittings.reflections[r], null)


## 背带和落地共用的尖拱钟柜。钟锤在拱顶镂空处回弹，表盘下方留出摆锤行程。
func cabinet() -> void:
	var mahogany := Color("482131") # 红木阴面，与背负时的灰外套区分。
	var cage := PackedVector2Array([Vector2(-32,48),Vector2(-33,-26),Vector2(-21,-35),Vector2(0,-59),Vector2(21,-35),Vector2(33,-26),Vector2(32,48),Vector2(-32,48)]) # 两侧铜柱镶在木柜边缘。
	draw_colored_polygon(cage,mahogany)
	draw_polyline(cage,INK,4.,true)
	draw_rect(Rect2(-19,15,38,33),Color("091722"))
	if fittings.frame == null:
		fittings.frame = _casework()
	draw_mesh(fittings.frame, null)
	var striker := Vector2(flash*8.9,-46.) # 铜锤向拱顶右侧敲响。
	ridge(Vector2(0,-32),striker,GOLD,2.1)
	stud(striker,3.6)
	watch(31.,true)

## 摆锤在表盖前方摆动，报时光环最后覆盖。
func _pendulum() -> void:
	var bob := Vector2(12.6*sin(hand),37.3) # 摆锤压在表盘下缘之前。
	ridge(Vector2(0,25),bob,GOLD,2.5, _hands)
	stud(bob,6.5, _hands)
	_cap(_hands, bob, 3., BRONZE)
	if flash>.0:
		_hands.draw_arc(Vector2.ZERO,32.,.0,TAU,46,Color(1.,.87,.45,flash*.7),3.,true)

## 带两环把手的黄铜发条。储能时顺时针，冲程中快速反向。
func winding_key() -> void:
	var coil := Vector2(-13.,14.) # 红铜背架固定在上衣绑带上。
	var hilt := Vector2(18.,-17.) # 钥匙和弹簧沿同一根轴相接。
	var reach := coil.direction_to(hilt) # 轴线的方向。
	ridge(coil,hilt,BRONZE,9.6)
	draw_line(coil+reach.orthogonal()*2.7,hilt+reach.orthogonal()*2.7,BURNISH,1.71,true)
	for i: int in range(5): # 从上到下的钢片随上弦挤紧，达到满程后迅速回弹。
		var center := coil+reach*(10.+i*(5.4-2.8*flash)) # 一道弹片。
		var bar := reach.orthogonal()*(6.878+flash*1.371) # 压紧时直径加大。
		draw_line(center-bar,center+bar,INK,4.19,true)
		draw_line(center-bar,center+bar,BURNISH if alarm else Color("e4d5ab"),2.24,true)
	wheel(coil,11.25,9,-hand)
	draw_set_transform(hilt,-.785,Vector2(1.,.19+.81*absf(cos(hand))))
	_handle()
	draw_set_transform(Vector2.ZERO,.0)
	stud(hilt,4.7)

## 吊环和表链位于表盖后、制服前。[param links] 区分怀表和投表。
func _chain(links: bool) -> void:
	if not fittings.chains.has(links):
		var plate := Plate.new() # 每种背面与原表盖保持独立。
		if links:
			for link: int in 8: # 链条沿手腕与衣袋之间的弧线下垂。
				var t := link / 7.0 # 从手腕到表扣。
				var pos := Vector2(26.0 * t, -26.0 + 31.0 * t - 10.0 * t * t) # 单个链环中心。
				plate.band(pos, 2.637, 0.0, TAU, 9, INK, 2.492)
				plate.band(pos, 2.637, 0.0, TAU, 9, BURNISH, 1.09)
			plate.band(Vector2(0.0, -24.0), 5.368, 0.0, TAU, 16, INK, 6.0)
			plate.band(Vector2(0.0, -24.0), 5.368, 0.0, TAU, 16, BURNISH, 2.663)
		else:
			plate.band(Vector2(0.0, -22.0), 5.8, 0.0, TAU, 16, INK, 5.7)
			plate.band(Vector2(0.0, -22.0), 5.8, 0.0, TAU, 16, BURNISH, 2.16)
		fittings.chains[links] = plate.complete()
	draw_mesh(fittings.chains[links], null)


## 钥匙双耳共用下方的一段黄铜梁。只有冲程中表面才切换到白色反光。
func _handle() -> void:
	if not fittings.handles.has(alarm):
		var plate := Plate.new() # 只保留未旋转、未压缩的几何。
		for side: int in [-1, 1]: # 钥匙轴两侧分别有一枚铜环。
			var center := Vector2(4.0, side * 11.21) # 当前铜环中心。
			plate.band(center, 10.18, 0.0, TAU, 22, INK, 9.11)
			plate.band(center, 10.18, 0.0, TAU, 22, BRONZE, 5.627)
			plate.band(center + Vector2(1.1, -0.78), 10.18, 0.0, TAU, 22, WHITE if alarm else GOLD, 3.868)
			plate.band(center, 10.24, -2.0, -0.38, 8, BURNISH, 2.051)
		plate.mark(Vector2(-1, -14), Vector2(-1, 14), INK, 6.2)
		plate.mark(Vector2(-1, -14), Vector2(-1, 14), BURNISH, 3.0)
		fittings.handles[alarm] = plate.complete()
	draw_mesh(fittings.handles[alarm], null)


## 返回尖拱座钟的固定铜柱和镶边。随敲击而移动的锤头仍留在原画布。
static func _casework() -> ArrayMesh:
	var plate := Plate.new() # 木柜与动态敲钟机构之间的金属构件。
	plate.beam(Vector2(-36, 46), Vector2(36, 46), BRONZE, 7.0)
	plate.mark(Vector2(-35, 44), Vector2(35, 44), GOLD, 1.62)
	for side: int in [-1, 1]: # 拱顶在左右立柱处与金属脚相接。
		var x := 30.0 * side # 相对表盘中心的横距。
		plate.beam(Vector2(x, 44), Vector2(x, -39), BRONZE, 7.0)
		plate.mark(Vector2(x-2, 42), Vector2(x-2, -37), GOLD, 2.2)
		plate.beam(Vector2(x-5, 39), Vector2(x+5, 39), GOLD, 4.0)
		plate.beam(Vector2(x-5, -32), Vector2(x+5, -32), GOLD, 4.0)
		plate.beam(Vector2(x, -34), Vector2(0, -57), GOLD, 3.0)
		plate.beam(Vector2(x, -36), Vector2(x, -46), GOLD, 2.0)
		plate.pin(Vector2(x, -42), 3.0)
		plate.mark(Vector2(x * 0.71, 41), Vector2(x * 0.71, 14), GOLD, 2.0)
	plate.pin(Vector2(0, -56), 3.3)
	return plate.complete()


## 按实际设备绘制固定件与游标。0 号供投掷物使用。
func _draw() -> void:
	match kind:
		59:
			# 每次加速都是外侧钟锤敲到钟口的一端。钟锤从左肩擦过，不挡眼睛。
			var swing := Vector2.DOWN.rotated(.457+.262*cos(hand)) # 随整秒摆到相反方向。
			var lower := swing*31. # 锻铁锤落在吊耳左侧。
			ridge(Vector2.ZERO,lower,BRONZE,3.296)
			draw_line(Vector2(-1.,.0),lower-Vector2(1.,.0),GOLD,1.,true)
			if fittings.hammer == null:
				fittings.hammer = Disc.stacked_mesh(
						PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2(-.92, -1.24), Vector2(-2., -2.)]),
						PackedFloat32Array([7.193, 5.518, 4.15, 1.893]), PackedColorArray([INK, Color("623126"), GOLD, WHITE]))
			draw_mesh(fittings.hammer, null, Transform2D(.0, lower))
			stud(Vector2.ZERO,3.46)
		60:
			# 门框上的重锤悬挂在肩部，摆杆保持匀速的一秒半摆。
			var fall := Vector2.DOWN.rotated(cos(hand)*.226)*38. # 钟柜内部可容纳约九个像素的横摆。
			ridge(Vector2.ZERO,fall,BRONZE,4.41)
			draw_line(Vector2.ZERO,fall,BURNISH,1.95,true)
			stud(Vector2.ZERO,4.13)
			if fittings.weight == null:
				fittings.weight = Disc.stacked_mesh(
						PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]),
						PackedFloat32Array([10.685, 9.013, 7.457, 5.923]), PackedColorArray([INK, GOLD, BURNISH, Color("945024")]))
			draw_mesh(fittings.weight, null, Transform2D(.0, fall))
			var drop := PackedVector2Array([fall-Vector2(0.,5.4),fall+Vector2(3.69,.0),fall+Vector2(0.,5.4),fall-Vector2(3.69,.0)]) # 祖母绿切面反射在玻璃上。
			draw_colored_polygon(drop,Color("7ffadf"))
			draw_line(drop[0],drop[3],WHITE,1.25,true)
		61:
			winding_key()
		62:
			# 怀表由盘顶的吊环接上口袋，红弧累积至破裂。最后三秒从右缘开始裂开。
			_chain(true)
			watch(22.,false)
		63,66:
			cabinet()
		_:
			_chain(false)
			watch(22.,true)


## 只在指针角度、闪光或警报变化时重画表盖上方的活动部件。
func _draw_hands() -> void:
	match kind:
		62:
			_pointers(22.,false)
			_hands.draw_arc(Vector2.ZERO,17.15,-PI*.5,-PI*.5+hand,36,RUBY if alarm else BURNISH,2.176,true)
			if alarm:
				_hands.draw_polyline(PackedVector2Array([Vector2(15.,-6.),Vector2(8.,-3.),Vector2(9.,-1.),Vector2(6.,2.)]),WHITE,1.45,true)
		63, 66:
			_pointers(31.,true)
			_pendulum()
		_:
			_pointers(22.,true)
