## 战场容量预览共用的铜刻尺。只展示正式候选的数值，不计算装备或部署规则。
extends Control

## 格边浮签和快装托盘共用的设计尺寸。
const EXTENT := Vector2(128,37)
## 刻尺最多分成十二段，超过时压缩刻度，数字仍显示真实用量。
const MAX_TICKS := 12
## 已占用和主动预览的色泽，沿用战备带的铜和苔绿。
const BRASS := Color("cdb68b")
const RESERVED := Color("819078")

## 当前占用、预计占用、有效上限和预检结果，末项为零或一。
var _quote := Vector4i.ZERO
## 动画只作用于预计的刻度位置，数字直接读取候选。
var _needle: float = 0.0
## 同一候选只拥有一条补间。
var _motion: Tween
## 与战备带和背包使用同一字面。
var _font: Font
## 同一块阴刻底衬，低对比度边缘在草地上也可读。
var _inset: StyleBoxFlat

## 构建一个不拦截拖放的读数件。
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = EXTENT
	size = EXTENT
	_font = RiftRouteConfig.font()
	_inset = RiftAssemblyTheme.flat(Color("202a21f4"),Color("9f957363"),4)
	_inset.shadow_size = 3
	_inset.shadow_offset = Vector2(0,2)
	_inset.shadow_color = Color("10140ead")
	var glyph := RiftAssemblyGlyph.icon(self,"capacity",16) # 同一容量印记也出现在战况和背包。
	glyph.position = Vector2(9,5)
	glyph.size = Vector2(16,16)
	glyph.tint = BRASS
	hide()

## [param used] 当前用量，[param after] 候选用量，[param limit] 候选有效上限，[param allowed] 原预检结果。
func present(used: int,after: int,limit: int,allowed: bool) -> void:
	var next := Vector4i(used,after,limit,int(allowed)) # 只在候选发生变化时刷新数字和动画。
	if is_visible_in_tree() and next==_quote:
		return
	if _motion!=null and _motion.is_valid():
		_motion.kill()
	if not is_visible_in_tree():
		_needle = float(used)
		modulate.a = 0.0
	_quote = next
	accessibility_name = Global.localization.revision_text("ui.rift.ui.battle.rift_battle_capacity_gauge.present", "容量 %d / %d") % [after,limit]
	accessibility_description = (Global.localization.revision_text("ui.rift.ui.battle.rift_battle_capacity_gauge.present", "当前占用 %d") % used) + (Global.localization.revision_text("ui.rift.ui.battle.rift_battle_capacity_gauge.present", "，无法放置") if not allowed else "")
	show()
	queue_redraw()
	_motion = create_tween().set_parallel().set_ignore_time_scale(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_motion.tween_property(self,"modulate:a",1.0,0.13)
	if not is_equal_approx(_needle,float(after)):
		_motion.tween_method(_set_needle,_needle,float(after),0.20)

## [param amount] 迹线当前的显示位置，以容量单位度量。
func _set_needle(amount: float) -> void:
	_needle = amount
	queue_redraw()

## 固定基线显示结果与上限，实刻和细描边分别表示保留与变动范围。
func _draw() -> void:
	if _inset==null:
		return
	var blocked: bool = _quote.w==0 # 允许状态由调用方给出，包括装配条件和真实地块。
	var ink: Color = RiftBattleSkin.NEGATIVE if blocked else BRASS.lightened(0.16) # 变更刻线与即时数字共用强调墨色。
	_inset.border_color = Color(ink,0.61 if blocked else 0.40)
	draw_style_box(_inset,Rect2(Vector2.ZERO,size))
	var delta: int = _quote.y-_quote.x # 保留增减方向，数值不用前后两个等重数字。
	var change: String = ("+%d" % delta if delta>0 else "−%d" % absi(delta)) if delta!=0 else "" # 负号与刻尺镂空一一对应。
	var total: String = "%d / %d" % [_quote.y,_quote.z] # 大容量依然按原余额显示。
	var change_width: float = _font.get_string_size(change,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x # 与左侧读数自然错开。
	var value_width: float = maxf(16,size.x-42.0-change_width) # 上限和变化量同时很大时缩小读数。
	var value_pixels: int = floori(16.0*minf(1.0,value_width/maxf(1.0,_font.get_string_size(total,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x))) # 按实际字宽缩排。
	draw_string(_font,Vector2(31,19),total,HORIZONTAL_ALIGNMENT_LEFT,-1,maxi(9,value_pixels),RiftBattleSkin.NEGATIVE if blocked else RiftBattleSkin.LIGHT)
	if not change.is_empty():
		draw_string(_font,Vector2(size.x-9-change_width,18),change,HORIZONTAL_ALIGNMENT_LEFT,-1,12,ink)
	var ticks: int = clampi(_quote.z,1,MAX_TICKS) # 无容量时仍显示空凹槽。
	var step: float = (size.x-20.0)/ticks # 此刻度的像素宽度，留出物理切缝。
	var per_tick: float = float(maxi(1,_quote.z))/ticks # 小容量逐一计，大容量按比例映射。
	for index: int in ticks:
		var rect := Rect2(10+index*step,27,step-2,4) # 凹槽与读数之间保留细留白。
		draw_rect(rect,Color("101710"))
		draw_line(rect.position+Vector2(0,4.5),rect.end+Vector2(0,0.5),Color("9d8a5e68"))
		var units: float = index*per_tick # 当前刻尺的下边界。
		var kept: float = clampf((minf(_quote.x,_needle)-units)/per_tick,0,1) # 真实保留段使用压低的苔绿。
		var changed: float = clampf((maxf(_quote.x,_needle)-units)/per_tick,0,1)-kept # 增减段共享变化范围。
		if kept>0.0:
			draw_rect(Rect2(rect.position,Vector2(rect.size.x*kept,4)),RESERVED)
		if changed>0.0:
			var mark := Rect2(rect.position+Vector2(rect.size.x*kept,0),Vector2(rect.size.x*changed,4)) # 新增实刻，释放刻成空心。
			if delta>=0:
				draw_rect(mark,ink)
			else:
				draw_rect(mark,ink,false,1.0)
