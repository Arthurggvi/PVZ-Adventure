## 从正式冒险地图截取的实景相片。边框、收益倍率和复访印只来自本张主题。
extends Button

## 相纸的真实尺寸，交接时路线牌接住同一个外缘。
const PRINT_SIZE := Vector2(656,406.72)
## 地名与读数随实体摆位，触区完整包含相片和铭签。
const EXTENT := PRINT_SIZE+Vector2(0,108)
## 原地图图块的轻量印刷副本，不在本页打开地图场景。
const ROOT := "res://assets/rift/ui/theme_photos/"
## 按正式关卡号确定框料、压纹和铜印颜色。
const FOIL := {2:Color("e6c795"),4:Color("c9afd2"),101:Color("a3d3cf"),103:Color("d7edf3"),105:Color("eacd89")}
## 从角位沿双轴展开的实物边框刻纹。帆布缝线、尖拱、洋流回纹、银棱、飞艇叶端。
const CORNERS := {
	2: [[[3,0],[10,0]],[[15,0],[21,0]],[[26,0],[33,0]],[[0,3],[0,8]],[[0,12],[0,16]]],
	4: [[[0,17],[7,7],[17,0],[30,0]],[[1,13],[7,12],[12,7],[13,1]],[[7,3],[11,7],[7,11],[3,7],[7,3]]],
	101: [[[0,17],[0,9],[4,4],[10,2],[18,3],[24,7],[20,10],[13,9],[10,6]],
		[[3,15],[3,11],[8,8],[12,10]],[[24,3],[30,0],[37,0]]],
	103: [[[0,17],[3,10],[12,3],[26,0]],[[4,13],[17,2],[16,7],[8,15],[4,13]],
		[[20,1],[25,3],[31,0]]],
	105: [[[0,17],[7,9],[20,4],[32,0]],[[8,9],[7,4],[14,1],[16,5],[8,9]],
		[[16,6],[22,10],[29,4],[16,6]],[[25,3],[32,6],[39,0]]],
}
## 同一位置的角托截面。不同世界不共用一套装订轮廓。
const MOUNTS := {
	2: [[0,0],[36,0],[31,7],[15,9],[10,19],[0,19]],
	4: [[0,0],[38,0],[28,8],[19,7],[9,18],[8,26],[0,31]],
	101: [[0,0],[41,0],[30,7],[22,6],[15,12],[8,13],[0,23]],
	103: [[0,0],[40,0],[21,9],[15,17],[0,31],[0,22],[8,9]],
	105: [[0,0],[42,0],[34,7],[27,8],[23,15],[13,13],[6,20],[0,23]],
}

## 已冻主题身份。
var id: String
## 未修改像素构图的原地图读出及物理外框。
var art: Texture2D
## 短地名供移交后的下一页及可访问的确认键使用。
var place: String
## 主题独占的真实压印色。
var ink: Color
## 实体离桌的归一化抬升量，0 为贴桌，1 为试阅时的高度。
var lift := 0.0
## 标题与风险读数，实物影像交接前单独收起。
var readout: Control
## 正式关卡编号。
var _stage_id: int
## 原光源方向的投影。
var _shadow: Texture2D
## 已选相片在原位受光。
var _selected := false
## 悬停只抬亮触碰到的照片。
var _hot := false
## 桌面实体就绪后，本节点仅绘制二维刻纹、铭签及焦点。
var _physical_print := false
## 需要在换桌前收起的金属角花。
var _trim: Control
## 只有入场、拿起和放行期间才绘制的四条流光边。
var _sweep: Control
## 同一批照片共用的纵向亮度采样。
var _foil: Texture2D
## 当前流光时间和强度；只在有限的 Tween 驱动时用到。
var _glint_time := 0.0
var _glint_power := 0.0
## 历史已访问次数；0 表示无需复访印。
var _visits: int

## [param state] 冻结选择，[param key] 主题身份。没有对应原画的旧定义继续使用中性封皮。
static func path_for(state: RiftRunState,key: String) -> String:
	var stage: int = int(state.rules.cycle.themes[key].stage) # 原画路径由正式关卡身份决定。
	return ROOT+"stage_%d.webp"%stage if FOIL.has(stage) else ""

## [param state] 当前真实批次，[param key] 本相片身份，[param fallback] 通用封皮，[param shadow] 原桌影。
## [param foil] 一批实体共用的窄条高光。
func setup(state: RiftRunState,key: String,fallback: Texture2D,shadow: Texture2D,foil: Texture2D) -> void:
	id=key
	var definition: Dictionary=state.rules.cycle.themes[key] # 地名保持既有玩法名称。
	_stage_id=int(definition.stage)
	place=str(definition.label)
	ink=FOIL.get(_stage_id,Color("dccba0"))
	var path: String=path_for(state,key) # 每组只使用确实抽到的两张原画。
	art=load(path) as Texture2D if not path.is_empty() else fallback
	_shadow=shadow
	_foil=foil
	size=EXTENT
	pivot_offset=PRINT_SIZE*.5
	mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	var empty := StyleBoxEmpty.new() # 相纸自绘，保留原生按钮键盘与触摸语义。
	for style: String in ["normal","hover","pressed","disabled","focus"]:
		add_theme_stylebox_override(style,empty)
	mouse_entered.connect(_light.bind(true))
	mouse_exited.connect(_light.bind(false))
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	_trim=Control.new()
	_trim.size=PRINT_SIZE
	_trim.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_trim.draw.connect(_draw_trim)
	add_child(_trim)
	_build_glint()
	_build_caption(state)

## [param state] 只显示用户作选择所需的倍率；辅助技术可读到实际属性名。
func _build_caption(state: RiftRunState) -> void:
	_visits=RiftThemeHistory.prior_visits(state,id)
	readout=Control.new()
	readout.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(readout)
	_label(readout,place,Rect2(0,PRINT_SIZE.y+7,PRINT_SIZE.x,49),36,Color("eee7d1"))
	var catalog: RiftThemeCatalog=state.rules.cycle.theme_catalog # 旧规则没有单独风险投影。
	var description := PackedStringArray([place]) # 不把指标名称堆到可见牌面上。
	if catalog!=null:
		var plan: Dictionary=catalog.projection(id,_visits) # 真实复访强度、首领和敌军生命。
		var metrics: Array[Array]=[["damage","敌军威胁",plan.budget_factor],["crown","首领生命",plan.boss_factor]] # 顺序固定便于横向比较。
		if float(plan.health_factor)>1.0:
			metrics.append(["heal","敌军生命",plan.health_factor])
		var left: float=PRINT_SIZE.x*.5-63.0*metrics.size() # 所有数字围绕本主题地名居中。
		for index: int in metrics.size():
			var stat: Array=metrics[index] # 同一条业务倍率只格式化一次。
			var amount: String="×"+String.num(float(stat[2]),2) # 保持倍率短而精确。
			var at := Vector2(left+index*126+9,PRINT_SIZE.y+61) # 图标与数字同字号基线。
			_metric(str(stat[0]),at,amount,ink if _visits>0 else Color("c3c7b3"))
			description.append(str(stat[1])+amount)
	if _visits>0:
		_label(_trim,str(_visits+1),Rect2(PRINT_SIZE.x-42,29,27,32),23,Color("f6dcb6"))
		description.append("第%d次到访"%(_visits+1))
	accessibility_name="，".join(description)

## [param key] 指标图形，[param at] 图形左上，[param amount] 实际倍率，[param color] 与复访风险相符的墨色。
func _metric(key: String,at: Vector2,amount: String,color: Color) -> void:
	if key=="crown":
		var glyph := Control.new() # 三尖首领冠独立于敌军攻击和生命。
		glyph.position=at
		glyph.size=Vector2(27,27)
		glyph.mouse_filter=Control.MOUSE_FILTER_IGNORE
		readout.add_child(glyph)
		glyph.draw.connect(func():
			glyph.draw_polyline(PackedVector2Array([Vector2(2,6),Vector2(9,12),Vector2(13,3),Vector2(18,12),
				Vector2(25,6),Vector2(22,21),Vector2(5,21),Vector2(2,6)]),color,1.65,true))
	else:
		var glyph := RiftAssemblyGlyph.icon(readout,key,27.0) # 标准剑和生命图案。
		glyph.position=at
		glyph.size=Vector2(27,27)
		glyph.tint=color
	var value: Label=_label(readout,amount,Rect2(at+Vector2(33,-3),Vector2(89,34)),24,color) # 狭长倍率不改变另一张相片的位置。
	value.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT

## [param active] 当前试阅状态，仅调整反光和聚焦轮廓。
func set_selected(active: bool) -> void:
	_selected=active
	queue_redraw()

## [param active] 鼠标是否接触此牌。
func _light(active: bool) -> void:
	_hot=active
	queue_redraw()

## 相纸交给实体渲染器，仍沿用原来整个触区和文字。
func use_physical_print() -> void:
	_physical_print=true
	queue_redraw()

## [param frame] 角花、边光的墨色，[param caption] 同一张地图的铭签曝光。
func set_lit_ink(frame: Color,caption: Color) -> void:
	self_modulate=Color(frame,self_modulate.a)
	_trim.modulate=Color(frame,_trim.modulate.a)
	_sweep.self_modulate=frame
	readout.modulate=Color(caption,readout.modulate.a)

## 换桌时纹饰先从视线收束，只留相同原图和已烘焙的外框。
func trim_layer() -> Control:
	return _trim

## 每批地图共享一张窄条高光。边缘的实际位置由四个小四边形裁剪。
static func make_foil() -> GradientTexture2D:
	var profile := Gradient.new() # 中央为窄铜光，两侧保留宽一点的柔边。
	profile.offsets=PackedFloat32Array([0.0,.28,.47,.56,.75,1.0])
	profile.colors=PackedColorArray([Color(1,1,1,0),Color(1,1,1,.12),Color(1,1,1,.72),
		Color(1,1,1,.69),Color(1,1,1,.16),Color(1,1,1,0)])
	var foil := GradientTexture2D.new() # 仅采样 96 个位置，不生成整张相纸特效缓冲。
	foil.gradient=profile
	foil.width=96
	foil.height=2
	return foil

## 刮光不需要 ShaderMaterial 或额外全屏绘制。
func _build_glint() -> void:
	_sweep=Control.new()
	_sweep.size=PRINT_SIZE
	_sweep.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_sweep.draw.connect(_draw_glint)
	add_child(_sweep)
	_sweep.hide()

## [param progress] 从左上到右下的相对位置，[param power] 仅抬起时的铜纹亮度。
func sweep(progress: float,power: float) -> void:
	if progress>=1.0 or (Global.config_service!=null and Global.config_service.optional_rendering_disabled):
		clear_glint()
		return
	_sweep.show()
	_glint_time=progress
	_glint_power=power
	_sweep.queue_redraw()

## 结束刮光后释放实际绘制，原地图保持静止。
func clear_glint() -> void:
	_sweep.hide()

## 用同一个斜向光位与四条纸边相交，只画相交的铜面。
func _draw_glint() -> void:
	var crossing: float=lerpf(-.18,1.42,_glint_time) # 归一化斜光位置，首末在图外。
	var hue: Color=Color(ink.lerp(Color("fff4d5"),.64),_glint_power) # 高光颜色由真实框料给出。
	var across := Vector2(0,13) # 横边9至13设计像素的窄反光带。
	var along := Vector2(13,0) # 竖边沿实体轮廓收束。
	_band(Vector2.ZERO,Vector2.RIGHT,across,PRINT_SIZE.x,crossing*PRINT_SIZE.x,65.0,hue)
	_band(Vector2(0,PRINT_SIZE.y-13),Vector2.RIGHT,across,PRINT_SIZE.x,(crossing-.22)*PRINT_SIZE.x,65.0,hue)
	_band(Vector2.ZERO,Vector2.DOWN,along,PRINT_SIZE.y,crossing*PRINT_SIZE.y/.22,116.0,hue)
	_band(Vector2(PRINT_SIZE.x-13,0),Vector2.DOWN,along,PRINT_SIZE.y,(crossing-1)*PRINT_SIZE.y/.22,116.0,hue)

## [param origin] 边缘起点，[param axis] 沿边单位方向，[param width] 反光跨越的实体厚度。
## [param length] 边缘全长，[param center] 本帧光斑中心，[param radius] 光斑半长，[param hue] 框料光色。
func _band(origin: Vector2,axis: Vector2,width: Vector2,length: float,center: float,radius: float,hue: Color) -> void:
	var start: float=maxf(0.0,center-radius) # 负值落在照片外。
	var end: float=minf(length,center+radius) # 相纸之外没有遮罩成本。
	if end<=start: return
	var from: Vector2=origin+axis*start # 与同一真实边框平行。
	var to: Vector2=origin+axis*end # 光斑在进入和离开角位时正确截短。
	var u0: float=(start-center+radius)/(2*radius) # 裁切后仍采样原高光相位。
	var u1: float=(end-center+radius)/(2*radius) # 从两侧的羽化边衔接。
	_sweep.draw_colored_polygon(PackedVector2Array([from,to,to+width,from+width]),hue,
		PackedVector2Array([Vector2(u0,0),Vector2(u1,0),Vector2(u1,1),Vector2(u0,1)]),_foil)

## 同一桌面真实受光方向和保留的原图。
func _draw() -> void:
	if art==null: return
	var focused: bool=_hot or _selected or has_focus() # 悬停、键盘、明确选定都能识别。
	if not _physical_print:
		draw_texture_rect(_shadow,Rect2(Vector2(-24,-19),PRINT_SIZE+Vector2(70,71)),false,Color(1,1,1,.82))
		draw_rect(Rect2(Vector2(2,4),PRINT_SIZE),Color("413b2c"))
		draw_texture_rect(art,Rect2(Vector2.ZERO,PRINT_SIZE),false,Color.WHITE if focused else Color("e9e6db"))
	if focused:
		draw_rect(Rect2(Vector2(2,2),PRINT_SIZE-Vector2(4,4)),Color(ink,.86),false,1.5,true)

## 角位小纹饰压在相纸框料内，只画形状也能识别材质差别。
func _draw_trim() -> void:
	if CORNERS.has(_stage_id):
		for side_y: float in [1.0,-1.0]: # 四角沿原照片边缘镜像纸书工艺。
			for side_x: float in [1.0,-1.0]:
				var origin := Vector2(11 if side_x>0 else PRINT_SIZE.x-11,10 if side_y>0 else PRINT_SIZE.y-10) # 避开地图图心。
				var sign := Vector2(side_x,side_y) # 压纹的指向顺着纸角。
				var cap := PackedVector2Array() # 同一画布压出漆皮、铜角与纸面的高度差。
				for edge: Array in MOUNTS[_stage_id]:
					cap.append(origin+Vector2(edge[0]-7,edge[1]-6)*sign)
				_trim.draw_colored_polygon(cap,Color(ink.darkened(.69),.89))
				cap.append(cap[0])
				_trim.draw_polyline(cap,Color(ink,.79),1.30,true)
				for trace: Array in CORNERS[_stage_id]:
					var points := PackedVector2Array() # 小纹饰只在建立照片时栅格化。
					for segment: Array in trace:
						points.append(origin+Vector2(segment[0],segment[1])*sign)
					_trim.draw_polyline(points,Color(ink,.95),1.25,true)
				if _stage_id in [2,105]:
					var rivet: Vector2=origin+Vector2(3,5)*sign # 帆布和飞艇都有实际铆点。
					_trim.draw_circle(rivet+Vector2(1,2),3.7,ink.darkened(.80),true,-1,true)
					_trim.draw_circle(rivet,2.8,ink,true,-1,true)
	if _visits>0:
		var at := Vector2(PRINT_SIZE.x-53,45) # 复访印位于原照片角，不盖住地名。
		_trim.draw_rect(Rect2(at-Vector2(26,18),Vector2(70,36)),Color("493525ed"))
		at.x-=7
		_trim.draw_arc(at,11,-.93,4.13,23,Color("e0a37e"),1.65,true)
		_trim.draw_colored_polygon(PackedVector2Array([at+Vector2(-8,-9),at+Vector2(-13,-5),at+Vector2(-12,-14)]),Color("e6af89"))

## [param host] 标签宿主，[param text] 必须的可见短名或数字，[param area] 牌面位置，[param points] 设计字号，[param color] 纸上墨色。
func _label(host: Control,text: String,area: Rect2,points: int,color: Color) -> Label:
	var label: Label=RiftRouteConfig.caption(host,text,area.position,area.size,points) # 与温室木桌使用同一衬线。
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color",color)
	label.add_theme_color_override("font_shadow_color",Color("171814d0"))
	label.add_theme_constant_override("shadow_offset_y",2)
	return label
