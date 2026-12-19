## 选关与奖励共用的铜制等级徽记。经验刻度只读当前等级的累计阈值。
extends Control

## 小徽记在线路状态区显示，领奖时抬到桌上的同一记号。
var _compact: bool
## 唯一可见的文字为等级数字。
var _number: Label
## 当前级别内的经验比例，0 到 1。
var _fraction := 0.0
## 等级翻到新面时的一次性压印进度，1 表示光已经散尽。
var _imprint := 1.0

## [param at] 等级徽记的左上位置，[param compact] 是否并排显示经验尺。
func setup(at: Vector2,compact: bool) -> void:
	_compact=compact
	position=at
	size=Vector2(184,58) if compact else Vector2(128,128)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	var center: Vector2 = _center() # 数字跟随徽面几何中心而非字体基线。
	var width: float = 43.0 if compact else 112.0 # 容纳高等级时可缩小字号。
	var area := Vector2(width,52.0 if compact else 92.0) # 大号数字仍沿圆心对齐。
	_number=RiftRouteConfig.caption(self,"",center-area*.5,area,27 if compact else 62)
	_number.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	_number.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	_number.add_theme_color_override("font_color",Color("fff0c8"))
	_number.add_theme_color_override("font_shadow_color",Color("211910"))
	_number.add_theme_constant_override("shadow_offset_y",2)

## [param state] 当前存档，左端是已领取等级的门槛，满级保留完整刻度。
func show_progress(state: RiftRunState) -> void:
	var level: int = int(state.data.level) # 从游戏真实零级开始。
	var from_xp: int = maxi(0,state.rules.level_threshold(level)) # 旧规则的零级门槛可为负。
	var span: int = state.rules.level_threshold(level+1)-from_xp # 已满级时没有下一档。
	var earned: int = clampi(int(state.data.xp)-from_xp,0,maxi(0,span)) # 奖励排队时进度不会越过刻线。
	_fraction=float(earned)/float(span) if span>0 else 1.0
	show_level(level)
	if span>0:
		accessibility_name=Global.localization.revision_text("ui.rift.ui.production.rift_level_mark.show_progress", "等级 %d，经验 %d / %d")%[level,earned,span]

## [param level] 当前已领等级或从战果升起的下一枚等级印记。
func show_level(level: int) -> void:
	var digits: String = str(level) # 不使用罗马数字或额外的等级标题。
	var points: int = 27 if _compact else 62 # 小徽记保持与阳光读数相近的字高。
	if digits.length()>2:
		points=roundi(points*2.1/digits.length())
	_number.add_theme_font_size_override("font_size",points)
	_number.text=digits
	accessibility_name=Global.localization.revision_text("ui.rift.ui.production.rift_level_mark.show_level", "等级 ")+digits
	queue_redraw()

## [param progress] 压印的真实秒归一化进度。光只在大徽记附近扩开。
func imprint(progress: float) -> void:
	_imprint=progress
	queue_redraw()

## 小徽记中心刻意靠左，完整等级印留在桌面正中。
func _center() -> Vector2:
	return Vector2(28,29) if _compact else size*.5

## 仅在显示实际经验或等级变化时更新铜纹和刻度。
func _draw() -> void:
	var at: Vector2 = _center() # 绘墨与位于控件中的文字同轴。
	var radius: float = 23.0 if _compact else 58.0 # 设计像素。
	draw_circle(at+Vector2(1,3),radius+1,Color("191814c5"),true,-1,true)
	draw_circle(at,radius,Color("b7995b"),true,-1,true)
	draw_circle(at,radius-2,Color("504734"),true,-1,true)
	draw_circle(at,radius*.78,Color("333827"),true,-1,true)
	draw_arc(at,radius-1,3.35,5.40,28,Color("ffe1a1"),1.6,true)
	draw_arc(at,radius*.81,0,TAU,36,Color("d1b476a2"),1.12,true)
	if not _compact:
		for side: float in [-1.0,1.0]: # 大徽面的两束叶片用同一个轮廓反射。
			for index: int in 3:
				var pin: Vector2 = at+Vector2(side*(43+index*1.2),float(index-1)*9) # 压到铜环内缘。
				draw_line(pin,pin+Vector2(side*8,-5),Color("e3bf7e"),1.3,true)
		if _imprint<1.0:
			var falloff: float = pow(1.0-_imprint,2.0) # 压下后迅速衰减，不让亮边悬停。
			draw_arc(at,radius+25.0*_imprint,0,TAU,48,Color(1.0,.79,.40,falloff*.81),2.1,true)
			draw_arc(at,radius-5,PI+_imprint*TAU,PI+_imprint*TAU+1.55,18,Color(1.0,.94,.72,falloff),2.0,true)
		return
	var start := Vector2(65,30) # 与等级数字对齐，从阴刻底中延伸。
	var end := Vector2(176,30) # 右端为下一档等级门槛。
	draw_line(start-Vector2(2,0),end+Vector2(2,0),Color("221f16eb"),11,true)
	draw_line(start,end,Color("b2ad89"),7.0,true)
	draw_line(start,end,Color("403b2a"),4.6,true)
	for index: int in range(1,4): # 隔出四小段，灰阶下也可扫到填充位置。
		var notch: Vector2 = start.lerp(end,index*.25) # 与同一真实比例共用基准。
		draw_line(notch-Vector2(0,3),notch+Vector2(0,3),Color("c3b58e98"),1.0,true)
	var reached: Vector2 = start.lerp(end,_fraction) # 高对比的铜色进度与终点。
	if _fraction>0.0:
		draw_line(start,reached,Color("ecc47f"),5.8,true)
	draw_circle(reached,3.7,Color("ffe7ad"),true,-1,true)
