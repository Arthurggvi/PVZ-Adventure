## 木桌上的路线刻度与资源状态。只读取已保存的进度，随选关界面一起进入和收起。
extends Control

## 路线和领奖桌使用同一枚等级铜印。
const LevelMark := preload("res://scripts/rift/ui/production/rift_level_mark.gd")

## 桌面上缘的同一条刻线，普通层和守关层占用相同宽度。
const TRACK_ORIGIN := Vector2(647,193)
## 左右端点之间的设计像素。
const TRACK_SPAN := 626.0
## 阳光读数的右边界，图标紧跟实际字宽。
const SUN_EDGE := 1607.0
## 阳光数字的设计字号。
const SUN_FONT_SIZE := 33
## 第一颗心的中心；空心位置也固定显示。
const LIFE_ORIGIN := Vector2(1653,88)
## 生命位之间的间距，单位为设计像素。
const LIFE_GAP := 34.0
## 刻线内侧的暗底，用来隔开较亮的木纹。
const RECESS := Color("222a23")
## 尚未到达的刻度。
const DISTANT := Color("979f8bc0")
## 已走过的刻度，采用和牌缘相近的银绿。
const TRAVERSED := Color("c1c6a8")
## 当前位置的一道暖铜细边。
const BEACON := Color("dfc68f")
## 守关节点的暗锈和生命的暖色轮廓。
const DANGER := Color("df9d87")
## 贴合木桌线描的心形轮廓，以中心为原点。
const HEART := [Vector2(0,-5),Vector2(-4,-9),Vector2(-8,-9),Vector2(-11,-6),
	Vector2(-11,-2),Vector2(-9,2),Vector2(0,10),Vector2(9,2),Vector2(11,-2),
	Vector2(11,-6),Vector2(8,-9),Vector2(4,-9)]

## 当前实际节点，一基数，与存档中的房间编号一致。
var _current: int = 1
## 层内节点总数；守关层在常规节点后追加一站。
var _node_count: int = RiftRunRules.ROOMS_PER_FLOOR
## 实际剩余生命数，满量由正式规则决定。
var _lives: int = RiftRunRules.INITIAL_LIVES
## 层数保留简短的数字和单位。
var _floor: Label
## 只标注当前位置，避免给整条刻线写满数字。
var _marker: Label
## 阳光保留原数量，不缩写为近似值。
var _sun: Label
## 沿用构筑展示的阳光图形。
var _sun_glyph: RiftAssemblyGlyph
## 阳光左侧的等级及本级经验，随阳光数字宽度移动。
var _level: LevelMark

## [param state] 已保存的快照；无交互的状态层随上方工具一起收起。
func setup(state: RiftRunState) -> void:
	size = RiftRouteConfig.DESIGN
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_floor = RiftRouteConfig.caption(self,"",Vector2(850,129),Vector2(220,43),Global.mobile.font_size(29,32,37))
	_floor.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_floor.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_marker = RiftRouteConfig.caption(self,"",Vector2.ZERO,Vector2(44,36),Global.mobile.font_size(22,26,28))
	_marker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_marker.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_marker.add_theme_color_override("font_color",Color("f3e6c7"))
	_sun = RiftRouteConfig.caption(self,"",Vector2.ZERO,Vector2(1,52),Global.mobile.font_size(SUN_FONT_SIZE,36,43))
	_sun.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_sun.add_theme_color_override("font_color",Color("ecd6a7"))
	_sun_glyph = RiftAssemblyGlyph.icon(self,"economy",37.0)
	_sun_glyph.size = Vector2(37,37)
	_sun_glyph.tint = BEACON
	_level = LevelMark.new()
	_level.name = &"LevelMark"
	add_child(_level)
	_level.setup(Vector2.ZERO,true)
	update_state(state)
	# 从桌面上轻轻归位；入场后完全静止，翻牌时沿用原工具层退场。
	var settle := create_tween().set_parallel().set_ignore_time_scale(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT) # 一次性的短揭示。
	settle.tween_property(self,"modulate:a",1.0,.28).from(0.0)
	settle.tween_property(self,"position:y",0.0,.28).from(4.0)

## [param state] 当前已保存快照；首次构筑结束也用这条路径更新阳光、生命及节点。
func update_state(state: RiftRunState) -> void:
	var floor_index := int(state.data.floor) # 只用实际层数推导守关资格，提前标记尚未进入的 Boss 站。
	var has_guardian := state.rules.cycle != null and floor_index % RiftCycleRules.FLOORS_PER_CYCLE == 0 # 与正式三层循环边界一致。
	_node_count = RiftRunRules.ROOMS_PER_FLOOR + int(has_guardian)
	_current = clampi(int(state.data.room),1,_node_count)
	_lives = int(state.data.lives)
	_floor.text = Global.localization.revision_text("ui.rift.ui.production.rift_route_status.update_state", "%d 层") % floor_index
	_marker.text = str(_current)
	_marker.position = _at(_current-1)-_marker.size*.5
	_sun.text = str(state.data.sun)
	var number_width := ceilf(_sun.get_theme_font("font").get_string_size(_sun.text,HORIZONTAL_ALIGNMENT_LEFT,-1,_sun.get_theme_font_size("font_size")).x) # 长读数往左伸展，生命位不动。
	_sun.size.x = number_width+3.0
	_sun.position = Vector2(SUN_EDGE-_sun.size.x,62)
	_sun_glyph.position = Vector2(_sun.position.x-42.0,69.5)
	if Global.mobile.enabled:
		_level.scale=Vector2.ONE*clampf(1.2*Global.mobile.ui_scale,1.1,1.34)
	_level.position = Vector2(_sun_glyph.position.x-_level.size.x*_level.scale.x-26.0,88.0-_level.size.y*_level.scale.y*.5)
	_level.show_progress(state)
	accessibility_name = Global.localization.revision_text("ui.rift.ui.production.rift_route_status.update_state", "第 %d 层，第 %d 个节点，共 %d 个，阳光 %s，生命 %d/%d") % [
		floor_index,_current,_node_count,_sun.text,_lives,RiftRunRules.INITIAL_LIVES]
	accessibility_description = Global.localization.revision_text("ui.rift.ui.production.rift_route_status.update_state", "末站为守关者") if has_guardian else ""
	queue_redraw()

## [param index] 零基刻度序号；守关站也占一个实际位置。
func _at(index: int) -> Vector2:
	return TRACK_ORIGIN+Vector2(TRACK_SPAN*float(index)/float(_node_count-1),0)

## 线刻和资源图标只在收到新快照时重画。
func _draw() -> void:
	var end := _at(_node_count-1) # 两种长度的刻线固定在木桌同一处。
	draw_line(TRACK_ORIGIN+Vector2.DOWN,end+Vector2.DOWN,Color("192019a8"),2.8,true)
	draw_line(TRACK_ORIGIN,end,DISTANT,1.25,true)
	if _current > 1:
		draw_line(TRACK_ORIGIN,_at(_current-1),TRAVERSED,1.65,true)
	for index: int in range(_node_count): # 连已走过的点也保留，便于一眼读出整层长度。
		var at := _at(index) # 一次计算刻度中心。
		var current := index == _current-1 # 当前点由大小、铜边和编号同时标记。
		if index == RiftRunRules.ROOMS_PER_FLOOR:
			_guardian(at,current)
		elif current:
			draw_circle(at,16.0,RECESS,true,-1.0,true)
			draw_circle(at,16.0,BEACON,false,1.75,true)
		else:
			var passed := index < _current-1 # 实心代表已经越过的房间。
			draw_circle(at,5.0,TRAVERSED if passed else RECESS,true,-1.0,true)
			if not passed:
				draw_circle(at,5.0,DISTANT,false,1.4,true)
	draw_line(Vector2(1628,73),Vector2(1628,103),Color("b8b6a170"),1.25,true)
	for index: int in range(RiftRunRules.INITIAL_LIVES): # 缺失部分保留空心轮廓。
		_heart(LIFE_ORIGIN+Vector2(LIFE_GAP*index,0),index<_lives)

## [param at] 真正第十一站，[param current] 位于该站时保留现有节点数字。
func _guardian(at: Vector2,current: bool) -> void:
	var width := 20.0 if current else 13.0 # 守关站使用菱形，不依赖颜色区分。
	var height := 21.0 if current else 15.0 # 警示短线留在菱形中心。
	var shape := PackedVector2Array([at+Vector2(0,-height),at+Vector2(width,0),
		at+Vector2(0,height),at-Vector2(width,0)]) # 封闭锈铜牌。
	draw_colored_polygon(shape,Color("57362e"))
	shape.append(shape[0])
	draw_polyline(shape,DANGER,1.8,true)
	if not current:
		draw_line(at+Vector2(0,-6),at+Vector2(0,2),Color("f0c6aa"),1.8,true)
		draw_circle(at+Vector2(0,6),1.25,Color("f0c6aa"),true,-1.0,true)

## [param at] 心形中心，[param filled] 当前仍可消耗的生命位。
func _heart(at: Vector2,filled: bool) -> void:
	var shape := PackedVector2Array() # 以同一个轮廓绘制满心和空心。
	for offset: Vector2 in HEART: # 生命位不新建交互节点。
		shape.append(at+offset)
	draw_colored_polygon(shape,Color("ba806d") if filled else Color("272b24b0"))
	shape.append(shape[0])
	draw_polyline(shape,DANGER if filled else Color("b6ab9b96"),1.55,true)
