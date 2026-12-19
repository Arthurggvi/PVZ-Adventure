## 港口与航海图共用的取景。真实城镇负责离岸，外海与俯瞰机位共用一张原画。
extends Control

## 只绘制相机已经驶过的外海，以及升高后看到的整张海图。
const Offshore := preload("res://shaders/adventure/harbor_chart_reveal.gdshader")
## 航海图的原色底衬。
const Style := preload("res://scripts/adventure/ui/adventure_atlas_style.gd")
## 此时镜头已经回到正式海图的精确位置。
const ATLAS_REST := 0.90
## 航海图和码头之间的参考开合秒数，镜头在 [member ATLAS_REST] 落稳。
const DURATION := Vector2(1.16, 0.96)
## 海滨城镇外海无遮挡的深水中心和可用的画幅高度，使用海图 UV。
const OPEN_WATER_CENTER := Vector2(0.24, 0.924)
const OPEN_WATER_HEIGHT := 0.124

## 港口宿主掌管实时渲染和窗口调度。
var _source: Control
## 正式海图给出画幅及原生尾帧的位置。
var _atlas: Control
## 真实海图上港湾的归一化坐标。
var _port := Vector2.ZERO
## 只在取景阶段绘制的原图色面。
var _surface: ColorRect
## 取景结束后不再提交的海面材质。
var _paint: ShaderMaterial
## 实景边缘使用的本帧合成输入，不生成截图或新的纹理。
var _edge_texture: Texture2D
## 码头外出港的一小道水纹。
var _wake: Node2D
## 实际已呈现的正反向取景进度。
var _travel := 0.0
## 投影中港湾的位置，最后交给原生图钉。
var _projected_port := Vector2.ZERO

## [param source] 是海滨主城，[param atlas] 是窗口的实际海图。
## [param art] 和 [param port] 来自已准备好的原画及正式港湾配置。
func setup(source: Control, atlas: Control, art: Texture2D, port: Vector2) -> void:
	_source = source
	_atlas = atlas
	_port = port
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_surface = ColorRect.new()
	_surface.mouse_filter = MOUSE_FILTER_IGNORE
	_paint = ShaderMaterial.new()
	_paint.shader = Offshore
	_paint.set_shader_parameter("chart_art", art)
	_paint.set_shader_parameter("matte", Style.SHELL)
	_surface.material = _paint
	add_child(_surface)
	_surface.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_wake = Node2D.new()
	_wake.draw.connect(_draw_wake)
	add_child(_wake)
	resized.connect(fit_view)

## [param travel] 是同一段取景的绝对位置，反向时连续经过同一实景和水域。
func seek(travel: float) -> void:
	# 海图就位期间只更新界面；窗口改尺寸时仍由缩放回调重新取景。
	if travel == ATLAS_REST and _travel == ATLAS_REST:
		return
	_travel = travel
	var signs := 1.0 - smoothstep(0.04, 0.24, travel) # 只让城镇的浮动牌匾和工具退出取景。
	if is_instance_valid(_source):
		_source.set_navigation_camera(travel, signs)
	fit_view()
	_wake.visible = (travel > 0.05 and travel < 0.34) or (travel > 0.72 and travel < ATLAS_REST)
	if _wake.visible:
		_wake.queue_redraw()

## 完全离岸才暂停城镇合成，回港时提前恢复被盖住的水面和建筑。
func covers_harbor() -> bool:
	return _travel >= 0.66

## 强制关窗或换档也把实际港口还给宿主。
func restore_source() -> void:
	if is_instance_valid(_source) and _source.is_inside_tree():
		_source.set_navigation_camera(0.0, 1.0)

## 由实景位置决定外海从何处接入，由实际海图矩形给出结束机位。
func fit_view() -> void:
	if not is_instance_valid(_source) or size.x <= 1.0 or size.y <= 1.0:
		_surface.hide()
		return
	var origin: Vector2 = get_global_rect().position # 所有位置换算到当前窗口。
	var town: Rect2 = _source.navigation_canvas_rect() # 城镇仍走本身的取景和渲染。
	town.position -= origin
	var sheet: Rect2 = _atlas.get_global_rect() # 正式海图允许窗口留边。
	sheet.position -= origin
	var offshore_visible := _travel > 0.51 or town.end.x < sheet.end.x - 0.5 # 实景仍覆盖整幅时无需提交外海。
	_surface.visible = _travel > 0.23 and _travel < ATLAS_REST and offshore_visible
	if not _surface.visible:
		return
	var chart: Rect2 = _atlas.chart.get_global_rect() # 原生图幅随窗口等比缩放。
	chart.position -= origin
	var rise := smoothstep(0.48, ATLAS_REST, _travel) # 镜头先看到近水，再抬高到地图的比例。
	var exit := rise + 0.47 * rise * (1.0 - rise) # 较早见到岸线，最后在正式图框回到零速度。
	var near_zoom: float = sheet.size.y / (OPEN_WATER_HEIGHT * chart.size.y) # 贴近水面时只取无遮挡的海区。
	var visible_size: Vector2 = chart.size * exp(lerpf(log(near_zoom), 0.0, exit)) # 拉高机位时岛屿仍保持原画比例。
	var drift := Vector2(0.022, -0.008) * (0.5 - _travel) # 两段共用外海水纹的推进方向。
	var focus := (OPEN_WATER_CENTER + drift).lerp(Vector2(0.5, 0.5), exit) # 海平线下的水域升为整幅地图中心。
	var center := sheet.get_center().lerp(chart.get_center(), exit) # 尾帧居中于真实图框，情报栏随之就位。
	var shifted := Rect2(center - visible_size * focus, visible_size) # 通过统一的纹理坐标视野取景。
	_projected_port = shifted.position + shifted.size * _port
	if _travel < 0.69:
		var texture: Texture2D = _source.navigation_texture() # 直接读取城镇合成现有输入。
		if _edge_texture != texture:
			_edge_texture = texture
			_paint.set_shader_parameter("harbor_edge", texture)
		var hour: float = _source.clock.current_hour # 海水延续实际港口时段。
		_paint.set_shader_parameter("deck_light", smoothstep(-0.08, 0.42, sin((hour - 6.0) * TAU / 24.0)))
	_paint.set_shader_parameter("viewport_ratio", Vector2(size.x / size.y, 1.0))
	_paint.set_shader_parameter("town_frame", _normalised(town))
	_paint.set_shader_parameter("chart_frame", _normalised(shifted))
	_paint.set_shader_parameter("sheet_frame", _normalised(sheet))
	_paint.set_shader_parameter("travel", _travel)

## 将处在视口内的 [param bounds] 转为色面的归一化矩形。
func _normalised(bounds: Rect2) -> Vector4:
	return Vector4(bounds.position.x / size.x, bounds.position.y / size.y, bounds.size.x / size.x, bounds.size.y / size.y)

## 船桩旁留下两道短波，随实景机位远去。
func _draw_wake() -> void:
	if not is_instance_valid(_source):
		return
	if _travel > 0.72:
		_draw_port()
		return
	var wave := smoothstep(0.05, 0.34, _travel) # 近水的波峰向外推开的行程。
	var presence := sin(PI * wave) # 水面上的光泽随波纹散去。
	var pixel_scale := size.y / 900.0 # 尾迹在设计画幅下的基准尺度。
	var center: Vector2 = _source.navigation_water_point() - get_global_rect().position # 与画中水纹同一地理位置。
	for crest: int in range(2): # 两条错开的浅水边。
		var points := PackedVector2Array() # 绘制固定数量的弧段。
		var offset := (8.0 + 17.0 * wave + crest * 9.0) * pixel_scale # 每条波纹逐渐展开。
		for index: int in range(8): # 只画局部弧线，留住原画的水面边界。
			var angle := lerpf(0.12, 2.76, index / 7.0) # 朝港外的椭圆弧。
			points.append(center + Vector2(cos(angle), sin(angle) * 0.36) * offset)
		_wake.draw_polyline(points, Color(0.77, 0.94, 0.88, presence * (0.54 - 0.17 * crest)),
			maxf(1.0, 1.8 * pixel_scale), true)

## 港湾随海图升高缩到原生图钉大小，收稳时圆心与实物地标重合。
func _draw_port() -> void:
	var presence := smoothstep(0.73, 0.86, _travel) # 足够接近正式画幅才画出当前位置。
	var factor: float = _atlas.scale.x # 真图钉的设计像素采用同一窗口倍率。
	var radius := (9.0 + 4.0 * (1.0 - presence)) * factor # 随镜头回正收至实际描边半径。
	var width := maxf(1.0, 1.4 * factor) # 和正式港湾小圆点同线宽。
	_wake.draw_circle(_projected_port, radius, Color(Color("143235"), presence), true, -1, true)
	_wake.draw_arc(_projected_port, radius, 0.0, TAU, 24, Color(Style.MINT, presence), width, true)
	_wake.draw_circle(_projected_port, factor * 2.5, Color(Style.MINT, presence), true, -1, true)
