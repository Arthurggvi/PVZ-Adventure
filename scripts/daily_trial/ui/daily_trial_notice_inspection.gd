## 告示栏的读报镜头。整张纸属于实际木板，插画窗口和城镇共用同一份透视，不单独移动纸面。
extends Control

## 共享钉位、城镇尺寸和近景资产。
const Pin := preload("res://scripts/daily_trial/ui/daily_trial_notice_pin.gd")
## 只在实际打开或关闭时使用的 GPU 近景合成材质。
const Lens := preload("res://shaders/adventure/daily_trial_notice_lens.gdshader")
## 海滨纪事左侧画框的内缘，按高清原印版的 UV 登记。
const PRINT_WINDOW := Rect2(0.024, 0.257, 0.674, 0.637)
## 插画全幅的四个采样角。
const UNIT := [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]

## 光栅合成材质，接管旧场景已经存在的等大暂存画幅。
var _lens: ShaderMaterial
## 一次 GPU 复制的城镇底图，不依赖新建或重启整棵渲染图。
var _town_view: SubViewport
## 配合窗口纵横比计算海报的居中取景范围。
var _art: Texture2D
## 正向取景值。归零为城镇，1 为正常大厅。
var _travel := 0.0
## 城镇原有按压镜头的倍率行程。
var _town_pressure := 1.0
## 最近提交的逻辑画幅，用于复用两幅母图的固定采样区。
var _layout_size := Vector2.ZERO
## 城镇按压发生变化才重新计算世界到印相的对应关系。
var _layout_pressure := -1.0
## 城镇上插画的四角，已经换算到视口 UV。
var _corners := PackedVector2Array()
## 印相开合前在视口中的中心点。
var _center := Vector2.ZERO
## 印相零位的宽高，以视口比例计。
var _scale_at_rest := Vector2.ONE

## [param town] 提供实际母图合成所用的贴图与材质。只复制成品，不重绘城镇的依赖图。
func capture_town(town: Node) -> void:
	var state: Dictionary = town.notice_picture() # 光照一致的快照状态。
	_town_view = SubViewport.new()
	_town_view.size = Vector2i(Pin.CANVAS)
	_town_view.disable_3d = true
	_town_view.gui_disable_input = true
	_town_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_town_view)
	var stage := TextureRect.new() # 重用主城出图所采样的现有 GPU 资源。
	stage.texture = state.terrain
	stage.material = state.material
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stage.size = Pin.CANVAS
	_town_view.add_child(stage)
	_town_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	RenderingServer.frame_post_draw.connect(stage.queue_free, CONNECT_ONE_SHOT | CONNECT_DEFERRED)
	set_meta(&"paper_light", state.tint)

## [param opening] 指定方向。[param source] 是已有的来源帧，[param hall] 提供原画与墨色。
func join(opening: bool, source: Texture2D, hall: Dictionary) -> void:
	_art = hall.get("art") as Texture2D
	_lens = ShaderMaterial.new()
	_lens.shader = Lens
	_lens.set_shader_parameter("opening", opening)
	_lens.set_shader_parameter("source_frame", source)
	_lens.set_shader_parameter("harbor", _town_view.get_texture())
	_lens.set_shader_parameter("broadside", load(Pin.CLOSE_PRINT))
	var tint: Color = get_meta(&"paper_light") # 与木板原版同一个时段，不将夜景变成白天。
	_lens.set_shader_parameter("paper_light", Vector3(tint.r, tint.g, tint.b))
	_lens.set_shader_parameter("poster", _art)
	_lens.set_shader_parameter("poster_side", hall.side)
	_lens.set_shader_parameter("poster_edge", hall.edge)
	_lens.set_shader_parameter("artwork_window", Vector4(PRINT_WINDOW.position.x, PRINT_WINDOW.position.y,
		PRINT_WINDOW.size.x, PRINT_WINDOW.size.y))
	var frame := ColorRect.new() # 与来源帧分开持有，剩余行程可以只读原画和印版。
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.material = _lens
	add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(_layout)
	_layout()

## 交接离开来源机位后，释放着色器对已冻结画面的引用。
func release_source() -> void:
	_lens.set_shader_parameter("source_frame", null)

## [param progress] 指示镜头在同一插画上的当前位置，[param pressure] 是城镇按压行程。
func seek(progress: float, pressure: float) -> void:
	_travel = progress
	_town_pressure = pressure
	_layout()

## 板上印版、街景和当前海报共用单应矩阵。远景平顺收向阅读区，近段保持插画连续。
func _layout() -> void:
	if _lens == null or size.x <= 0.0 or size.y <= 0.0:
		return
	if _layout_size != size or _layout_pressure != _town_pressure:
		_sync_view()
	var depth := smoothstep(0.0, 1.0, _travel) # 相机由原位置起步，在原生画幅处对齐。
	var zoom := Vector2(exp(lerpf(log(_scale_at_rest.x), 0.0, depth)),
		exp(lerpf(log(_scale_at_rest.y), 0.0, depth))) # 远近之间先按真实透视推进。
	var ease_at_frame := smoothstep(0.34, 0.65, _travel) * 0.24 # 提前分摊近处位移，避免印框出镜前集中放大。
	zoom = zoom.lerp(_scale_at_rest.lerp(Vector2.ONE, depth), ease_at_frame)
	var aim := _center.lerp(Vector2(0.5, 0.5), smoothstep(0.0, 0.81, _travel)) # 轴线从画框移到最终阅读位置。
	var yaw := smoothstep(0.08, 0.70, _travel) # 走近时沿木板法线摆正，正式画幅停在原方向。
	var observed := PackedVector2Array() # 当前照片框的四角，随实际镇上底图整体移动。
	for i: int in range(4): # 起始与最终位置均由同一组顶点给出。
		var local := (_corners[i] - _center) / _scale_at_rest # 初始纸面自身的斜率。
		observed.append(aim + local.lerp(UNIT[i] - Vector2(0.5, 0.5), yaw) * zoom)
	_lens.set_shader_parameter("view_to_print", _projective(observed).inverse())
	_lens.set_shader_parameter("travel", _travel)

## 城镇机位或窗口变动时才更新母图的采样投影。
func _sync_view() -> void:
	var fit := minf(size.x / Pin.CANVAS.x, size.y / Pin.CANVAS.y) # 母图维持城镇的正常留边。
	var push := Pin.LENS_PUSH * maxf(_town_pressure, 0.0) # 与实际按压镜头同尺度。
	var origin := (size - Pin.CANVAS * fit) * 0.5 - Pin.ANCHOR * fit * push # 按压后真实原点。
	var span := Pin.CANVAS * fit * (1.0 + push) # 取样所用城镇的逻辑画幅。
	_corners.clear()
	for point: Vector2 in UNIT: # 只沿画框内缘确定插画范围。
		var print_uv := PRINT_WINDOW.position + PRINT_WINDOW.size * point # 填满当前实物照片的矩形。
		var world: Vector2 = Pin.BROADSIDE[0] + (Pin.BROADSIDE[1] - Pin.BROADSIDE[0]) * print_uv.x \
			+ (Pin.BROADSIDE[3] - Pin.BROADSIDE[0]) * print_uv.y # 与实际纸边同一板面位置。
		_corners.append((origin + world * fit * (1.0 + push)) / size)
	_center = (_corners[0] + _corners[2]) * 0.5
	_scale_at_rest = Vector2(_corners[1].x - _corners[0].x, _corners[3].y - _corners[0].y)
	_lens.set_shader_parameter("print_to_town", _projective(_corners))
	_lens.set_shader_parameter("town_extent", Vector4(origin.x / size.x, origin.y / size.y, span.x / size.x, span.y / size.y))
	if _layout_size != size:
		var pixels := _art.get_size() # 原像素只供与正式页面一致的居中裁取。
		var cover := maxf(size.x / pixels.x, size.y / pixels.y) # 等同正式主视觉的填充倍率。
		var region := size / (pixels * cover) # 归一化的可见原画。
		var edge := (Vector2.ONE - region) * 0.5 # 居中裁切的偏移量。
		_lens.set_shader_parameter("artwork_sample", Vector4(edge.x, edge.y, region.x, region.y))
	_layout_size = size
	_layout_pressure = _town_pressure

## 将单位正方形投到 [param corners] 的四角，顺序为左上、右上、右下、左下。
func _projective(corners: PackedVector2Array) -> Basis:
	var left := corners[1] - corners[2] # 右侧纵边的反向向量。
	var right := corners[3] - corners[2] # 底边的反向向量。
	var error := corners[0] - corners[1] + corners[2] - corners[3] # 平行四边形时为零。
	var cross := left.cross(right) # 四角投影中唯一的透视系数分母。
	var a := error.cross(right) / cross # 局部横轴对应的透视量。
	var b := left.cross(error) / cross # 局部纵轴对应的透视量。
	var x_axis := corners[1] * (1.0 + a) - corners[0] # 齐次坐标第一列。
	var y_axis := corners[3] * (1.0 + b) - corners[0] # 齐次坐标第二列。
	return Basis(Vector3(x_axis.x, x_axis.y, a), Vector3(y_axis.x, y_axis.y, b),
		Vector3(corners[0].x, corners[0].y, 1.0))
