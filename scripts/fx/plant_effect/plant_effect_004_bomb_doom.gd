## 毁灭菇的主爆表现。爆点走原有炸弹表现额度，离开战场或演出结束时随节点回收。
extends BombEffectBase
class_name BombEffectDoom

## 烟层和最长寿命的飞屑全部退场的时间，单位为战斗秒。
const LIFETIME: float = 1.78
## 单次主爆抛出的炭屑数，粗重碎块落得更快。
const FRAGMENT_COUNT: int = 15
## 单次主爆中发亮的细灰数量。
const EMBER_COUNT: int = 29
## 云冠成熟时距爆点的上沿高度，单位为本地像素。
const CROWN_HEIGHT: float = 315.0
## 闪屏挂在战场炸弹层下，同一时刻只保留一次曝光与震动。
const SCREEN_IMPACT_NAME: StringName = &"DoomScreenImpact"

## 从单次爆心铺开的极短曝光，挂在 HUD 下并随战场回收。
class ScreenImpact extends CanvasLayer:
	## 战场前景及掉落物之上、战斗卡槽和 HUD 之下。
	const SCREEN_LAYER: int = 7
	## 低开销的柔边曝光材质，无需拷贝屏幕。
	const FLASH_SHADER: Shader = preload("res://shaders/adventure/doom_impact_flash.gdshader")

	## 起爆时的视口 UV，曝光过程保持在同一屏幕位置。
	var _focus_uv: Vector2
	## 本次主爆的染料，透明色使用原有首闪。
	var _dye: Color

	## [param focus_uv] 由爆心转换而来，允许略超出画面边界。
	## [param dye] 为与云冠、飞屑一致的转职色。
	func _init(focus_uv: Vector2, dye: Color) -> void:
		_focus_uv = focus_uv
		_dye = dye
		layer = SCREEN_LAYER
		process_mode = Node.PROCESS_MODE_PAUSABLE

	## 首闪以实际秒衰减，快速引爆时仍留出一小段合并相邻冲击的时间。
	func _ready() -> void:
		visible = not get_tree().paused
		var flash_material := ShaderMaterial.new() # 爆心与曝光强度只属于本次首闪。
		flash_material.shader = FLASH_SHADER
		flash_material.set_shader_parameter(&"focus_uv", _focus_uv)
		flash_material.set_shader_parameter(&"promotion_dye", _dye)
		flash_material.set_shader_parameter(&"pulse", 1.0)
		var flash := ColorRect.new() # 随视口铺满战场画幅，并让鼠标直接穿过。
		flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
		flash.color = Color.TRANSPARENT # 曝光完全由材质生成，回退到普通绘制时保持透明。
		flash.material = flash_material
		add_child(flash)
		flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var exposure := create_tween().set_ignore_time_scale(true) # 单峰曝光及合并间隔不随战斗倍速压短。
		exposure.tween_interval(0.015)
		exposure.tween_property(flash_material, "shader_parameter/pulse", 0.0, 0.13).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		exposure.tween_callback(flash.hide)
		exposure.tween_interval(0.23)
		exposure.tween_callback(queue_free)

	## [param what] 为暂停或恢复通知。暂停菜单打开时让出画面，恢复时继续衰减。
	func _notification(what: int) -> void:
		if what == NOTIFICATION_PAUSED:
			hide()
		elif what == NOTIFICATION_UNPAUSED:
			show()

## 从爆心弹出的单颗飞屑，位置由发射时的数据直接求出。
class Ejecta:
	## 源点相对地面的偏移，单位为本地像素。
	var origin: Vector2
	## 发射时的抛射速度，单位为本地像素每秒。
	var velocity: Vector2
	## 从起爆到抛出的延迟，单位为战斗秒。
	var delay: float
	## 发射后的可见时间，单位为战斗秒。
	var lifetime: float
	## 炭块半径或火星线宽，单位为本地像素。
	var size: float
	## 每战斗秒的自转弧度，负数表示反向。
	var spin: float
	## 飞屑是否为有轮廓的炭块；细灰绘成短火星。
	var is_fragment: bool

## 透明底图只提供绘制区域，材质失效时不会用实色矩形遮住棋盘。
@onready var _plume: TextureRect = $Plume
## 本次引爆已过去的战斗秒。
var _age: float = 0.0
## 连续烟流和地面波纹共用的随机初相，范围为 0 到 1。
var _phase: float = 0.0
## 固定数量的飞屑，阵列只在起爆时生成。
var _ejecta: Array[Ejecta] = []


## 未起爆的毁灭菇不推进任何爆炸动画。
func _ready() -> void:
	set_process(false)


## 在原生炸弹组件确定起爆时启动演出及同帧的镜头冲击。
func _play_effect() -> void:
	var random := RandomNumberGenerator.new() # 特效随机数不影响战斗随机序列。
	random.randomize()
	_phase = random.randf()
	var pose: Transform2D = get_global_transform_with_canvas() # 爆点和烟冠的本地纵轴在视口坐标中的位置。
	var visible_height: float = pose.origin.y - get_viewport_rect().position.y - 16.0 # 从爆点至画面上缘的可用像素。
	var crown_height: float = CROWN_HEIGHT * maxf(absf(pose.y.y), 0.001) # 保留相机缩放后所需的实际纵向空间。
	_plume.set_instance_shader_parameter(&"headroom", clampf(visible_height / crown_height, 0.43, 1.0))
	_plume.set_instance_shader_parameter(&"motion", Vector2(0.0, _phase))
	var dye: Color = AdventureDoomShroomPromotionArt.dye_for(promotion_visual_rank) # 所有主爆画层在起爆时同步一次颜色。
	if dye.a > 0.0:
		_plume.set_instance_shader_parameter(&"promotion_dye", dye)
		AdventureDoomShroomPromotionArt.apply_blast_tint(self, dye)
	for index: int in range(FRAGMENT_COUNT + EMBER_COUNT): # 每次最多生成这一批飞屑。
		var fleck := Ejecta.new() # 炭块往两翼溅开，细灰可冲到更高处。
		fleck.is_fragment = index < FRAGMENT_COUNT
		fleck.origin = Vector2(random.randf_range(-19.0, 19.0), random.randf_range(-32.0, -7.0))
		fleck.delay = random.randf_range(0.006, 0.14)
		fleck.spin = random.randf_range(-12.0, 12.0)
		var side: float = -1.0 if index % 2 == 0 else 1.0 # 预留左右两侧各自的喷发宽度。
		if fleck.is_fragment:
			fleck.velocity = Vector2(side * random.randf_range(120.0, 430.0), -random.randf_range(110.0, 320.0))
			fleck.lifetime = random.randf_range(0.43, 0.88)
			fleck.size = random.randf_range(2.0, 5.1)
		else:
			fleck.velocity = Vector2(side * random.randf_range(55.0, 505.0), -random.randf_range(125.0, 505.0))
			fleck.lifetime = random.randf_range(0.34, 1.35)
			fleck.size = random.randf_range(0.8, 2.2)
		_ejecta.append(fleck)
	_play_screen_impact(pose * Vector2(0.0, -18.0), dye)
	queue_redraw()
	set_process(true)


## 从视口像素 [param focus] 触发一次柔边曝光和偏横向的低频回弹。同一战场的近时爆点共用这次冲击。
## [param dye] 与发起这次冲击的主爆一致。
func _play_screen_impact(focus: Vector2, dye: Color) -> void:
	var view: Rect2 = get_viewport_rect() # 只对实际入画及紧靠画面的爆点提交全景冲击。
	if not view.grow(32.0).has_point(focus):
		return
	var effects: Node = get_parent() # 普通战斗中，原炸弹基类已将主爆移到统一的炸弹层。
	if effects.has_node(NodePath(SCREEN_IMPACT_NAME)):
		return
	var impact := ScreenImpact.new((focus - view.position) / view.size, dye) # 爆心投影用于定位曝光，不参与相机偏移。
	impact.name = SCREEN_IMPACT_NAME
	effects.add_child(impact)
	var camera := get_viewport().get_camera_2d() as MainGameCamera # 只震动本视口允许战斗震动的活动镜头。
	if camera != null and camera.listen_for_battle_shake:
		# 常规草坪的背景在纵向贴齐视口边缘，横移使用背景留下的两侧余量。
		camera.shake_once(Vector2(11.0, 0.0), 0.24, 12.0)


## [param delta] 为一帧的战斗秒数。进入暂停时沿用场景树的处理模式。
func _process(delta: float) -> void:
	_age += delta
	if _age >= LIFETIME:
		queue_free()
		return
	_plume.set_instance_shader_parameter(&"motion", Vector2(_age, _phase))
	queue_redraw()


## 绘制高于烟层的炭屑与拖尾。飞屑位置不受渲染帧率影响。
func _draw() -> void:
	for fleck: Ejecta in _ejecta: # 每颗飞屑独立按发射延迟落地或冷却。
		var age: float = _age - fleck.delay # 本颗飞屑离开爆心后的时间，单位为战斗秒。
		if age <= 0.0 or age >= fleck.lifetime:
			continue
		var progress: float = age / fleck.lifetime # 用于控制发亮、转暗及淡出。
		var drag: float = 2.1 if fleck.is_fragment else 2.9 # 横向气阻，炭块惯性更强。
		var travel: float = (1.0 - exp(-drag * age)) / drag # 从起步到当前的横向速度积分，以秒计。
		var gravity: float = 520.0 if fleck.is_fragment else 230.0 # 下坠加速度，单位为本地像素每秒平方。
		var rise: float = (1.0 - exp(-1.6 * age)) / 1.6 # 纵向升速衰减，使细灰在烟边短暂停留。
		var point: Vector2 = fleck.origin + Vector2(fleck.velocity.x * travel, fleck.velocity.y * rise + gravity * 0.5 * age * age) # 由发射速度和重力得出当前位置。
		var opacity: float = smoothstep(0.0, 0.03, age) * (1.0 - smoothstep(0.36, 1.0, progress)) # 柔和滤掉突然出现和结束的单帧。
		if fleck.is_fragment:
			_draw_fragment(fleck, point, age, opacity)
		else:
			var velocity: Vector2 = Vector2(fleck.velocity.x * exp(-drag * age), fleck.velocity.y * exp(-1.6 * age) + gravity * age) # 计算拖尾该沿哪个方向衰减。
			_draw_ember(fleck, point, velocity, progress, opacity)


## 在 [param point] 绘制 [param fleck]，依据 [param age] 自转，并用 [param opacity] 淡出。
func _draw_fragment(fleck: Ejecta, point: Vector2, age: float, opacity: float) -> void:
	var edge: Vector2 = Vector2.from_angle(fleck.spin * (age + 0.21)) * fleck.size # 翻滚中的最宽切面。
	var cut: Vector2 = edge.orthogonal() * 0.62 # 不对称的截面高度。
	var outline := PackedVector2Array([point + edge, point + cut, point - edge * 0.78 + cut * 0.24, point - cut * 0.68]) # 以不等长边表现裂开的灰渣。
	draw_colored_polygon(outline, Color(0.16, 0.092, 0.19, opacity * 0.95))
	draw_line(point + edge, point - cut * 0.68, Color(0.73, 0.38, 0.68, opacity * (1.0 - smoothstep(0.05, 0.51, age))), 1.0, true)


## 在 [param point] 绘制细灰 [param fleck]，让拖尾沿 [param velocity] 展开。
## [param progress] 决定余火变色，[param opacity] 控制淡出。
func _draw_ember(fleck: Ejecta, point: Vector2, velocity: Vector2, progress: float, opacity: float) -> void:
	var trail: Vector2 = velocity.limit_length(360.0) * lerpf(0.056, 0.011, progress) # 出膛时拉长，冷却后只留下小亮点。
	var color: Color = Color(1.0, 0.83, 0.72).lerp(Color(0.57, 0.24, 0.63), progress) # 白金余火转为冷紫。
	draw_line(point - trail, point, Color(0.63, 0.21, 0.59, opacity * 0.48), fleck.size + 1.1, true)
	color.a = opacity
	draw_line(point - trail * 0.55, point, color, fleck.size, true)
