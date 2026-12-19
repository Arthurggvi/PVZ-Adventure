## 将一帧内的加法特效几何合并为单次画布绘制，减少零散粒子节点的开销。
## 几何内容随帧重建、随动作清空，不分配 GPU 贴图或视口。
extends RefCounted

## 合并后的角色局部顶点。
var vertices:=PackedVector2Array()
## 合并后的三角形顶点索引。
var indices:=PackedInt32Array()
## 各顶点的颜色与透明度。
var colors:=PackedColorArray()

## 柔光保留原来的十六个周向采样，不降低轮廓精度。
const GLOW_STEPS: int = 16
## 柔光保留原来的四个径向环，包括重复中心点和完全透明外环。
const GLOW_RINGS: int = 4
## 与旧 Vector2(cos(a), sin(a)) 完全同精度的单位方向，只计算一次。
var _glow_directions := PackedVector2Array()
## 使用64位浮点保留原GDScript的环半径，不能预乘进方向改变舍入顺序。
var _glow_radials := PackedFloat64Array()
## 原 exp(-u*u*6) 的64位权重；每次仍先乘gain，再把外环归零。
var _glow_alphas := PackedFloat64Array()
## 原三角形提交顺序的相对索引，每个批次实例只建立一次。
var _glow_indices := PackedInt32Array()

## 缓存完全不变的方向、径向权重和拓扑，不持有纹理、节点或跨场景资源。
func _init() -> void:
	_glow_directions.resize(GLOW_STEPS)
	_glow_radials.resize(GLOW_RINGS)
	_glow_alphas.resize(GLOW_RINGS)
	_glow_indices.resize((GLOW_RINGS - 1) * GLOW_STEPS * 6)
	for sample_index: int in range(GLOW_STEPS): # 与旧采样相同的零起始周向编号。
		var angle: float = TAU * float(sample_index) / float(GLOW_STEPS) # 保留原乘法再除法的计算顺序。
		_glow_directions[sample_index] = Vector2(cos(angle), sin(angle))
	var cursor: int = 0 # 下一组三角形在相对索引表中的写入位置。
	for ring_index: int in range(GLOW_RINGS): # 按原始从中心到外缘的顺序缓存。
		var radial: float = float(ring_index) / float(GLOW_RINGS - 1) # 原64位归一化半径。
		_glow_radials[ring_index] = radial
		_glow_alphas[ring_index] = exp(-radial * radial * 6.0)
		if ring_index == 0:
			continue
		for sample_index: int in range(GLOW_STEPS): # 原每个环段的两个三角形，不移除退化中心三角形。
			var first: int = (ring_index - 1) * GLOW_STEPS + sample_index # 内环当前顶点的相对索引。
			var following: int = (ring_index - 1) * GLOW_STEPS + (sample_index + 1) % GLOW_STEPS # 内环下一顶点，末尾绕回。
			_glow_indices[cursor] = first
			_glow_indices[cursor + 1] = first + GLOW_STEPS
			_glow_indices[cursor + 2] = following
			_glow_indices[cursor + 3] = following
			_glow_indices[cursor + 4] = first + GLOW_STEPS
			_glow_indices[cursor + 5] = following + GLOW_STEPS
			cursor += 6

## 清空当前几何的顶点、索引和颜色内容，准备构建下一批次。
func clear()->void:
	vertices.clear();indices.clear();colors.clear()

## 提供动作生命周期统一使用的清空入口，委托 [method clear] 处理。
func reset()->void:
	clear()

## 追加局部顶点 [param points]、对应颜色 [param tints] 及三角形索引 [param order]。
## 索引以传入顶点数组为基准，加入批次时自动平移；颜色数量须与顶点数量一致。
func triangles(points:PackedVector2Array,order:PackedInt32Array,tints:PackedColorArray)->void:
	var offset:=vertices.size();vertices.append_array(points);colors.append_array(tints) # 当前图元在合并顶点中的起始位置。
	for index in order:indices.append(offset+index) # 将当前图元的局部顶点索引平移到合并批次。

## 将局部多边形 [param points] 按扇形拆成三角形，所有顶点使用 [param color]。
## 调用方须提供顺序一致的凸多边形，至少包含三个顶点。
func polygon(points:PackedVector2Array,color:Color)->void:
	var offset:=vertices.size();vertices.append_array(points) # 当前图元在合并顶点中的起始位置。
	for _i in points.size():colors.append(color) # 当前待写入统一颜色的顶点序号。
	for i in range(1,points.size()-1):indices.append_array(PackedInt32Array([offset,offset+i,offset+i+1])) # 当前扇形三角形的第二个顶点索引。

## 追加连接局部点 [param a]、[param b] 的光带，颜色为 [param color]。
## [param width_a] 与 [param width_b] 是两端的半宽像素；两点几乎重合时跳过。
func ribbon(a:Vector2,b:Vector2,width_a:float,width_b:float,color:Color)->void:
	var d:=b-a # 光带从起点到终点的未归一化方向。
	if d.length_squared()<.001:return
	var n:=Vector2(-d.y,d.x).normalized() # 弹道横向单位法线。
	polygon(PackedVector2Array([a+n*width_a,a-n*width_a,b-n*width_b,b+n*width_b]),color)

## 以局部位置 [param center] 为中心追加柔光椭圆，最外环完全透明。
## [param radius] 指定横纵半径像素，[param color] 指定光色，[param gain] 指定中心强度。
## 使用径向顶点透明度插值；强度低于 0.004 时跳过，不分配柔光贴图。
func glow(center:Vector2,radius:Vector2,color:Color,gain:float)->void:
	if gain<.004:return
	var vertex_offset: int = vertices.size() # 本光晕追加顶点的起点，不改动已有图元。
	var color_offset: int = colors.size() # 保持颜色数组原来的追加语义。
	var vertex_count: int = GLOW_STEPS * GLOW_RINGS # 原64个顶点，包括16个重复中心点。
	vertices.resize(vertex_offset + vertex_count)
	colors.resize(color_offset + vertex_count)
	for ring_index: int in range(GLOW_RINGS): # 与旧代码一致的顶点和颜色顺序。
		var radial: float = _glow_radials[ring_index] # 原u，不与radius交换相乘顺序。
		var alpha: float = _glow_alphas[ring_index] * gain # 同一个exp结果先乘当前强度。
		if ring_index == GLOW_RINGS - 1:
			alpha = 0.0
		var tint: Color = Color(color, alpha) # 同环颜色是值类型，重复写入不改变RGBA舍入。
		var ring_offset: int = ring_index * GLOW_STEPS # 当前环在新增顶点中的偏移。
		for sample_index: int in range(GLOW_STEPS): # 仍先方向乘radius，再乘u，最后加center。
			vertices[vertex_offset + ring_offset + sample_index] = center + _glow_directions[sample_index] * radius * radial
			colors[color_offset + ring_offset + sample_index] = tint
	var index_offset: int = indices.size() # 保持此前图元的索引及提交顺序。
	indices.resize(index_offset + _glow_indices.size())
	for index: int in range(_glow_indices.size()): # 直接填充288个索引，不创建每段的小PackedInt32Array。
		indices[index_offset + index] = vertex_offset + _glow_indices[index]

## 将当前几何一次提交给 [param canvas] 的画布绘制队列；无三角形时跳过。
func flush(canvas:CanvasItem)->void:
	if indices.is_empty():return
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(),indices,vertices,colors)

## 供特效驱动使用的绘制入口，将合并批次提交到 [param canvas]。
func draw(canvas:CanvasItem)->void:
	flush(canvas)
