## 焦边契纸及风险压印。真实数值、鼠标和键盘焦点共用同一张牌。
extends Button

## 牌边与原生点击区共用的尺寸。
const EXTENT := Vector2(260,393)
## 正面阅读色及铜章版心。
const CREAM := Color("f1e4c7")
## 铜章所有印纹以这个局部坐标为准。
const CREST := Vector2(130,91)
## 试炼专用的敌军与首领铜印，延续共用图标的 32 像素线稿比例。
const HAZARD_MARKS := {
	"enemy": [[[16,2],[26,7],[29,15],[26,23],[20,27],[16,30],[12,27],[6,23],[3,15],[6,7],[16,2]],
		[[7,13],[14,16],[11,19],[7,17],[7,13]],[[25,13],[18,16],[21,19],[25,17],[25,13]],[[11,23],[16,25],[21,23]]],
	"crown": [[[3,8],[10,15],[16,4],[22,15],[29,8],[26,23],[6,23],[3,8]],[[7,27],[25,27]],[[16,16],[16,19]]],
}

## 仓库冻结候选的原身份。
var id: String
## 页脚按需展示的确切条件。
var record: Dictionary
## 五张契纸共享一张烘焙好的实物纸纹。
var _stock: Texture2D
## 原路线牌的接触影。
var _shadow: Texture2D
## 实际风险图标对应的铜印色。
var _seal_ink: Color
## 鼠标正在触及原牌。
var _hot := false
## 已选且等待确认的契约。
var _picked := false
## 只在事务已经接受后出现。
var _wax: Control

## [param item] 权威风险及适用条件，[param stock] 共享纸纹，[param shadow] 原桌接触影。
func setup(item: Dictionary,stock: Texture2D,shadow: Texture2D) -> void:
	id = str(item.id)
	record = item
	_stock = stock
	_shadow = shadow
	size = EXTENT
	pivot_offset = EXTENT*.5
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var empty := StyleBoxEmpty.new() # 原生按钮处理焦点，纸面展示自身边光。
	for key: String in ["normal","hover","pressed","focus","disabled"]:
		add_theme_stylebox_override(key,empty)
	mouse_entered.connect(_point.bind(true))
	mouse_exited.connect(_point.bind(false))
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)

	var metrics: Array = item.metrics # 最大的一项变化进入大字号区域。
	var crest: String = str(item.get("glyph",metrics[0].glyph if not metrics.is_empty() else "defense")) # 图章与实际机制或战场相连。
	var metal: Color = {"enemy":Color("c77a66"),"crown":Color("d8ac74")}.get(crest,RiftAssemblyTheme.color(crest)) # 两种警示章呈现不同铜色。
	_seal_ink = metal.lerp(Color("bb6150"),.44)
	_glyph(self,crest,Rect2(CREST-Vector2(29,26),Vector2(60,60)),Color("230e0b"))
	_glyph(self,crest,Rect2(CREST-Vector2(30,30),Vector2(60,60)),_seal_ink.lerp(CREAM,.68))
	_caption(self,str(item.name),Rect2(18,151,224,52),33,CREAM)
	if not metrics.is_empty():
		var main: Dictionary = metrics[0] # 直接显示配置里的实际变化。
		_caption(self,str(main.value),Rect2(12,218,236,73),61,Color("ffd0a5"))
		_caption(self,str(main.label),Rect2(16,290,228,36),26,Color("efdbbd"))
		if metrics.size()>1:
			var secondary: Dictionary = metrics[1] # 第二项用图标加数值。
			_glyph(self,str(secondary.glyph),Rect2(63,345,25,25),Color("d7a486"))
			_caption(self,str(secondary.value),Rect2(93,339,109,40),28,CREAM)
	var summary := PackedStringArray([str(item.name)]) # 辅助技术可直接读到整张契纸。
	for stat: Dictionary in metrics: # 实际可能有三项，底栏也可查具体影响。
		summary.append(str(stat.label)+" "+str(stat.value))
	if not str(item.note).is_empty(): summary.append(str(item.note))
	accessibility_name = "，".join(summary)

## [param selected] 当前试阅的实物保持原位。
func highlight(selected: bool) -> void:
	_picked = selected
	queue_redraw()

## [param active] 只在悬停变化时更新边光。
func _point(active: bool) -> void:
	_hot = active
	queue_redraw()

## 焦边和纸纤维一同烘焙，危险印随候选变化。静止时无需重绘。
func _draw() -> void:
	var lit: bool = _picked or _hot or has_focus() # 当前阅读和键盘焦点都能看到边光。
	var rim: Color = Color("e4ac81") if lit else _seal_ink # 顺着铜章的自然反光提高辨识度。
	var bounds := Rect2(Vector2.ZERO,EXTENT) # 与原生点击区共用几何。
	var tint: Color = Color(1.25,1.15,1.07) if lit else Color.WHITE # 加亮仍保留粗糙纤维的深浅。
	if record.has("glyph"): tint *= Color(.80,.92,.99) # 战场牌的光温退回温室。
	if _shadow!=null:
		draw_texture_rect(_shadow,Rect2(Vector2(-11,-6),EXTENT+Vector2(36,36)),false,Color(1,1,1,.76))
	if _stock!=null:
		draw_texture_rect(_stock,bounds,false,tint)
	else:
		draw_rect(bounds,Color("311d1a"))
	var pressed: Color = _seal_ink.darkened(.65) # 内凹阴影和铜沿形成高差。
	draw_circle(CREST+Vector2(2,5),53,Color("100a0c9d"),true,-1,true)
	draw_circle(CREST,53,pressed,true,-1,true)
	draw_circle(CREST,46,_seal_ink.darkened(.56),true,-1,true)
	draw_arc(CREST,52,0,TAU,52,Color(rim,.72),1.4,true)
	draw_arc(CREST,49,3.44,5.48,22,Color("f5bd8b9c"),1.1,true)
	draw_arc(CREST,44,.10,TAU-.10,44,Color("25100ee6"),1.1,true)
	_diamond(CREST+Vector2(0,-53),5.8,rim)
	_diamond(CREST+Vector2(0,53),5.8,rim)
	draw_line(Vector2(39,211),Vector2(221,211),Color(rim,.48),1.0,true)
	_diamond(Vector2(130,211),3.1,Color(rim,.86))
	if lit:
		draw_arc(CREST,57,.12,TAU-.12,48,Color(rim,.47),1.1,true)

## [param at] 压纹位置，[param width] 半径，[param ink] 铜色。
func _diamond(at: Vector2,width: float,ink: Color) -> void:
	draw_colored_polygon(PackedVector2Array([at+Vector2(0,-width),at+Vector2(width,0),at+Vector2(0,width),at+Vector2(-width,0)]),ink)

## 保存成功后才提供原纸上的蜡印，供时间轴压下。
func wax() -> Control:
	if is_instance_valid(_wax): return _wax
	_wax = Control.new()
	_wax.position = Vector2(185,14)
	_wax.size = Vector2(61,61)
	_wax.pivot_offset = _wax.size*.5
	_wax.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_wax)
	_wax.draw.connect(_draw_wax)
	_glyph(_wax,"defense",Rect2(16,16,29,29),Color("ffdab3"))
	return _wax

## 略微不规整的朱砂蜡边，盖完之后静止留在纸面。
func _draw_wax() -> void:
	var at: Vector2 = _wax.size*.5 # 略偏下的接触影将蜡印压在纸上。
	_wax.draw_circle(at+Vector2(1,3),29,Color("160e0bd9"),true,-1,true)
	var edge := PackedVector2Array() # 细小蜡滴集中在外轮廓。
	for index: int in 40:
		var angle: float = index*TAU/40.0 # 角度以弧度均匀取样。
		edge.append(at+Vector2.RIGHT.rotated(angle)*(27.6+1.7*cos(7*angle)+.8*sin(11*angle)))
	_wax.draw_colored_polygon(edge,Color("911f22"))
	_wax.draw_circle(at,23,Color("a12e29"),true,-1,true)
	_wax.draw_arc(at,26,3.49,5.79,19,Color("fac193"),1.1,true)
	_wax.draw_arc(at,21,0,TAU,34,Color("eb926b"),1.1,true)

## [param host] 当前纸片，[param value] 必要短句，[param bounds] 印刷位置，[param points] 字号，[param ink] 文字墨色。
func _caption(host: Control,value: String,bounds: Rect2,points: int,ink: Color) -> void:
	var label: Label = RiftRouteConfig.caption(host,value,bounds.position,bounds.size,points) # 与路线桌共用中文衬线。
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color",ink)
	label.add_theme_color_override("font_shadow_color",Color("13080bc0"))
	label.add_theme_constant_override("shadow_offset_x",0)
	label.add_theme_constant_override("shadow_offset_y",2)

## [param host] 当前纸片，[param kind] 现有语义图标，[param bounds] 局部位置，[param ink] 受光色。
func _glyph(host: Control,kind: String,bounds: Rect2,ink: Color) -> void:
	if HAZARD_MARKS.has(kind):
		var mark := Control.new() # 专用铜印与其余语义图形共用同一位置和尺度。
		mark.position = bounds.position
		mark.size = bounds.size
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		host.add_child(mark)
		mark.draw.connect(_draw_mark.bind(mark,kind,ink))
		return
	var glyph := RiftAssemblyGlyph.icon(host,kind,bounds.size.x) # 与背包和契约簿沿用相同符号。
	glyph.tint = ink
	glyph.position = bounds.position
	glyph.size = bounds.size

## [param mark] 图章画布，[param kind] 敌军或首领，[param ink] 当前层的光色。
func _draw_mark(mark: Control,kind: String,ink: Color) -> void:
	var scale_factor: float = mark.size.x/32.0 # 和共用线稿的尺寸完全一致。
	for segment: Array in HAZARD_MARKS[kind]:
		var line := PackedVector2Array() # 打印后的静态线稿只在图章重绘时生成。
		for point: Array in segment:
			line.append(Vector2(point[0],point[1])*scale_factor)
		mark.draw_polyline(line,ink,1.75*scale_factor,true)
