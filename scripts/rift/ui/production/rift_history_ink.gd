## 旅程档案纸张上的压痕、印章和铜线。静态画布指令随书册释放。
extends RefCounted

## 左页票根的固定尺寸，单位为书册设计像素。
const SLIP := Vector2(432,86)
## 本册的铜箔受光色。
const BRASS := Color("a47740")
## 所有票根从打开的同一幅纸面取纹。
var _paper: Texture2D
## 计分印圈和工具阴影可共享的小幅柔光。
var _wash: GradientTexture2D
## 四个削角以及票根两头的撕口。
var _cut := PackedVector2Array([
	Vector2(7,0),Vector2(140,0),Vector2(145,4),Vector2(151,4),Vector2(156,0),Vector2(424,0),Vector2(432,8),
	Vector2(432,78),Vector2(424,86),Vector2(156,86),Vector2(151,82),Vector2(145,82),Vector2(140,86),Vector2(7,86),
	Vector2(0,79),Vector2(0,7),
])
## 票根外缘的闭合版本。
var _rim: PackedVector2Array
## 统一采样原册内页的纸纤维，避开边角和书脊。
var _uv := PackedVector2Array()

## [param paper] 原书册纸纹。只增加一幅可复用的微型柔光。
func _init(paper: Texture2D) -> void:
	_paper = paper
	_rim = _cut.duplicate()
	_rim.append(_cut[0])
	for point: Vector2 in _cut: # 让同一纸面跨过两侧撕口。
		_uv.append(Vector2(.09,.15)+(point/SLIP)*Vector2(.33,.25))
	var fade := Gradient.new() # 在中央显出暖墨，边缘完全退回纸纹。
	fade.offsets = PackedFloat32Array([0.0,.42,.78,1.0])
	fade.colors = PackedColorArray([Color.WHITE,Color(1,1,1,.68),Color(1,1,1,.18),Color(1,1,1,0)])
	_wash = GradientTexture2D.new()
	_wash.width = 112
	_wash.height = 64
	_wash.fill = GradientTexture2D.FILL_RADIAL
	_wash.fill_from = Vector2(.5,.5)
	_wash.fill_to = Vector2(1,.5)
	_wash.gradient = fade

## [param canvas] 票根画布，[param palette] 终止原因对应的纸色与印色，
## [param picked] 当前选择，[param lit] 悬停或键盘聚焦。
func ticket(canvas: Control,palette: Dictionary,picked: bool,lit: bool) -> void:
	var dye: Color = palette.ink # 染料对应已有结束印记。
	var stock: Color = palette.stock # 底纸随结果有温和区分。
	var upper: Color = Color("3c6556") if picked else stock.lightened(.14) # 上缘承接窗光。
	var lower: Color = Color("203f35") if picked else stock.darkened(.06) # 下缘更贴近纸页。
	if lit:
		upper = upper.lightened(.1)
		lower = lower.lightened(.035)
	canvas.draw_set_transform(Vector2(1.4,3.6))
	canvas.draw_colored_polygon(_cut,Color("50452a37") if picked else Color("50452a25"))
	canvas.draw_set_transform(Vector2.ZERO)
	var pigment := PackedColorArray() # 直接在同一张纸上混上、下两个墨阶。
	for point: Vector2 in _cut: # 按票根纵向深度调光。
		pigment.append(upper.lerp(lower,point.y/SLIP.y))
	canvas.draw_polygon(_cut,pigment)
	if _paper!=null:
		var glaze: Color = Color(.52,.61,.48,.21) if picked else Color(.99,.96,.85,.26) # 透出原画的纤维。
		canvas.draw_polygon(_cut,PackedColorArray([glaze]),_uv,_paper)
	var edge: Color = Color("d5b57f") if picked else Color(dye,.44) # 铜箔或着色押线。
	canvas.draw_polyline(_rim,edge,1.25 if picked else .95,true)
	canvas.draw_line(Vector2(12,3),Vector2(135,3),Color(Color.WHITE,.22),.8,true)
	canvas.draw_line(Vector2(162,3),Vector2(414,3),Color(Color.WHITE,.23),.8,true)
	var perforation: Color = Color(edge,.51) if picked else Color(dye,.3) # 日期存根靠同一条撕线分界。
	for y: float in [12.0,19.0,26.0,33.0,40.0,47.0,54.0,61.0,68.0,75.0]: # 纸上斩点，去掉实体分隔栏。
		canvas.draw_line(Vector2(148,y),Vector2(148,y+3.2),perforation,1.0,true)
	var emblem := Vector2(29,42.5) # 小圆框和已有语义图形同心。
	var medallion: Color = Color("e4c599") if picked else dye # 实心印纹和薄边同时区分状态。
	canvas.draw_circle(emblem,22.4,Color(medallion,.12),true,-1,true)
	canvas.draw_arc(emblem,22.4,0,TAU,34,Color(medallion,.58),1.05,true)
	canvas.draw_arc(emblem,19.1,deg_to_rad(202),deg_to_rad(329),16,Color(medallion,.38),.8,true)
	if picked or lit:
		_diamond(canvas,Vector2(416,13),3.4,Color(edge,.92))

## [param canvas] 页内刻线层。为页名和现有日期留出清晰界线。
func index_rule(canvas: Control) -> void:
	canvas.draw_line(Vector2(0,2),Vector2(394,2),Color("f6ebbe80"),1.25,true)
	canvas.draw_line(Vector2(0,0),Vector2(393,0),Color(BRASS,.54),1.15,true)
	_diamond(canvas,Vector2(403,0),3.5,Color(BRASS,.79))
	_sprig(canvas,Vector2(412,-2),.91,.51,Color("597053aa"))

## [param canvas] 分数背衬，[param dye] 右页沿用当前票根的染料。
func score_print(canvas: Control,dye: Color) -> void:
	canvas.draw_texture_rect(_wash,Rect2(0,-6,414,175),false,Color("c8994e4f"))
	canvas.draw_texture_rect(_wash,Rect2(36,29,342,104),false,Color(dye,.085))
	var center := Vector2(207,81) # 钢印的中心落在分数基线上方。
	canvas.draw_set_transform(center+Vector2(.65,1.6),0,Vector2(1,.395))
	canvas.draw_arc(Vector2.ZERO,196,deg_to_rad(200),deg_to_rad(340),38,Color("fff0c999"),1.75,true)
	canvas.draw_arc(Vector2.ZERO,196,deg_to_rad(20),deg_to_rad(160),38,Color("fff0c98c"),1.75,true)
	canvas.draw_set_transform(center,0,Vector2(1,.395))
	canvas.draw_arc(Vector2.ZERO,196,deg_to_rad(200),deg_to_rad(340),38,Color(BRASS,.66),1.5,true)
	canvas.draw_arc(Vector2.ZERO,196,deg_to_rad(20),deg_to_rad(160),38,Color(dye,.43),1.5,true)
	canvas.draw_arc(Vector2.ZERO,187,deg_to_rad(224),deg_to_rad(316),31,Color(BRASS,.38),1.15,true)
	canvas.draw_arc(Vector2.ZERO,187,deg_to_rad(43),deg_to_rad(137),31,Color(dye,.27),1.15,true)
	canvas.draw_set_transform(Vector2.ZERO)
	_diamond(canvas,Vector2(17,82),4.4,Color(BRASS,.84))
	_diamond(canvas,Vector2(396,82),4.4,Color(BRASS,.84))
	_sprig(canvas,Vector2(51,124),-.58,.84,Color(dye,.39))
	_sprig(canvas,Vector2(364,37),2.55,.84,Color(dye,.39))

## [param canvas] 盖章画布，[param dye] 终止印色。两道不同压力的收墨线保留纸纹。
func stamp(canvas: Control,dye: Color) -> void:
	var shape := PackedVector2Array([Vector2(4,1),Vector2(130,1),Vector2(137,7),Vector2(137,35),Vector2(131,41),Vector2(5,41),Vector2(0,36),Vector2(0,7)]) # 压印四角略收。
	canvas.draw_colored_polygon(shape,Color(dye,.13))
	canvas.draw_texture_rect(_wash,Rect2(-4,-9,145,61),false,Color(dye,.20))
	shape.append(shape[0])
	canvas.draw_polyline(shape,Color(dye,.88),1.45,true)
	canvas.draw_line(Vector2(8,5),Vector2(128,5),Color(dye,.42),.75,true)
	canvas.draw_line(Vector2(8,37),Vector2(128,37),Color(dye,.39),.75,true)
	_diamond(canvas,Vector2(7,20),2.4,Color(dye,.74))
	_diamond(canvas,Vector2(130,20),2.4,Color(dye,.74))

## [param kind] 现有机制图名。每类读数具有自己的压印染料。
func metric_ink(kind: String) -> Color:
	match kind:
		"speed": return Color("395c52")
		"defense": return Color("80493c")
		"capacity": return Color("514e71")
		"economy": return Color("775220")
		_: return Color("4e634e")

## [param canvas] 读数画布，[param dye] 该指标的印色。
func metric_mark(canvas: Control,dye: Color) -> void:
	var at := Vector2(19,30) # 让符号实际落在下陷的纸印中心。
	canvas.draw_circle(at+Vector2(0,1),21.5,Color("66533432"),true,-1,true)
	canvas.draw_circle(at,20.8,Color("ede5c2"),true,-1,true)
	canvas.draw_circle(at,19.4,Color(dye,.16),true,-1,true)
	canvas.draw_arc(at,20.3,deg_to_rad(197),deg_to_rad(331),24,Color("fff2cda0"),1.2,true)
	canvas.draw_arc(at,19.4,0,TAU,36,Color(dye,.56),1.0,true)
	canvas.draw_line(Vector2(53,74),Vector2(183,74),Color(dye,.25),.9,true)

## [param canvas] 路线画布，[param room] 真实到达的房间，[param boss] 第十一房是否属于守关战。
func route(canvas: Control,room: int,boss: bool) -> void:
	var last: int = 10 if boss else 9 # 已冻结的房间索引上限。
	var distance: float = canvas.size.x/last # 紧凑布局中的实际格间距。
	var reached: Vector2 = Vector2((room-1)*distance,18) # 铜边只钉在当前房间。
	var end: Vector2 = Vector2(canvas.size.x,18) # 右端为本层终点。
	canvas.draw_line(Vector2(0,19.65),end+Vector2(0,1.65),Color("f7edbf"),1.3,true)
	canvas.draw_line(Vector2(0,18),end,Color("7d795e"),1.25,true)
	canvas.draw_line(Vector2(0,18),reached,Color("446856"),2.6,true)
	for index: int in range(last+1): # 圆点、终点菱形和当前铜圈具有不同轮廓。
		var at := Vector2(index*distance,18) # 路径中一个位置。
		var filled: bool = index<room # 按实际抵达进度画明暗。
		if boss and index==last:
			_diamond(canvas,at,7.3,Color("995b4c"))
			_diamond(canvas,at,3.2,Color("e3b47b"))
		elif filled:
			canvas.draw_circle(at,4.8,Color("3f6854"),true,-1,true)
			canvas.draw_circle(at-Vector2(.55,.7),1.75,Color("b7c293"),true,-1,true)
		else:
			canvas.draw_circle(at,4.65,Color("e5dbb4"),true,-1,true)
			canvas.draw_circle(at,4.65,Color("7f8165"),false,1.05,true)
	canvas.draw_texture_rect(_wash,Rect2(reached-Vector2(17,17),Vector2(34,34)),false,Color("bc8b474d"))
	canvas.draw_circle(reached,9.2,Color("956730"),false,1.75,true)
	canvas.draw_arc(reached,9.8,deg_to_rad(194),deg_to_rad(333),18,Color("f3dfa8"),1.35,true)

## [param canvas] 所在纸面，[param at] 点位，[param radius] 半径，[param ink] 压角墨色。
func _diamond(canvas: Control,at: Vector2,radius: float,ink: Color) -> void:
	canvas.draw_colored_polygon(PackedVector2Array([at-Vector2(0,radius),at+Vector2(radius,0),at+Vector2(0,radius),at-Vector2(radius,0)]),ink)

## [param canvas] 所在纸面，[param at] 枝根，[param angle] 方向，[param factor] 压纹大小，[param ink] 低对比颜料。
func _sprig(canvas: Control,at: Vector2,angle: float,factor: float,ink: Color) -> void:
	canvas.draw_set_transform(at,angle,Vector2.ONE*factor)
	canvas.draw_polyline(PackedVector2Array([Vector2(0,0),Vector2(6,-7),Vector2(12,-17),Vector2(14,-29),Vector2(13,-41)]),ink,1.1,true)
	var leaves := [Vector2(6,-8),Vector2(10,-15),Vector2(13,-23),Vector2(14,-30)] # 四片小叶刻在分数主体之外。
	for index: int in leaves.size(): # 相邻叶片疏密有别。
		var joint: Vector2 = leaves[index] # 固定的出枝点。
		var side: float = -1.0 if index%2==0 else 1.0 # 保持不规则的压花轮廓。
		var tip: Vector2 = joint+Vector2(side*(14-index),-10.0) # 较细叶尖。
		var seam := PackedVector2Array([joint,joint.lerp(tip,.41)+Vector2(side*2,-4),tip,joint.lerp(tip,.64)+Vector2(0,3),joint]) # 折线模拟浅印的叶缘。
		canvas.draw_polyline(seam,ink,.9,true)
	canvas.draw_set_transform(Vector2.ZERO)
