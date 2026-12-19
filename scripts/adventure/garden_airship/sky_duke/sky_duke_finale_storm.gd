## 苍穹公爵临终磁暴。整个磁场挂在人物精灵上，前后两半在传送裂缝处一起闭合。
extends Node2D

## 风暴用作局部面片的原柔边光斑。
const QUAD: Texture2D = preload("res://assets/adventure/zombies/cannon_turret/fx_flare.png")
## 原 A11 烟云材质保存的可重复纹理。
const NOISE_SOURCE: ShaderMaterial = preload("res://scripts/bullet/a11/a11_explosion_v2_plume_material.tres")
## 把云纹卷进吸积场的局部材质。
const WIND: Shader = preload("res://scripts/adventure/garden_airship/sky_duke/sky_duke_finale_wind.gdshader")
## 复用能沿身体前后分层的羽边笔画。
const Batch := preload("res://scripts/adventure/garden_airship/sky_duke/sky_duke_storm_batch.gd")
## 临终发令沿用军号。
const HORN: AudioStream = preload("res://assets/adventure/wonderland/battle/garden_airship/audio/sky_duke_command.ogg")
## 用同一段低频气流衔接迸发和收束。
const RUPTURE: AudioStream = preload("res://assets/adventure/wonderland/battle/garden_airship/audio/flyby_r5.ogg")
## 胸口位于原画共同腰部轴心上方。传送裂缝回到同一精灵的零点。
const CHEST := Vector2(-24.0, -54.0)
## 直接使用传送原画的消隐事件。
const TELEPORT_CLIP := preload("res://resources/adventure/animations/sky_duke/teleport_out.tres")
## 以动作秒为单位，从原画消隐时刻倒推粒子收拢。
const COLLAPSE_DURATION := 0.43
## 发令后的广域冲击环可见时长，单位为战斗秒。
const OPENING_IMPULSE := 0.43
## 传送裂缝释放的短回弹可见时长，单位为战斗秒。
const CLOSING_IMPULSE := 0.20
## 远环是完整的圆盘，实际左右可见范围由人物位置和镜头裁切。
const FIELD_RADIUS := Vector2(0.89, 0.67)
## 磁场统一的盘面倾斜角，单位为弧度。
const DISK_TILT := -0.23
## 从内向外的近身环半径，单位为图集原画像素。
const BODY_RINGS: Array[Vector2] = [Vector2(130.0, 74.0), Vector2(190.0, 96.0), Vector2(242.0, 128.0)]
## 远风层按画幅比例缩放；近身环依然跟随本体实际尺寸。
const FAR_RADII: Array[float] = [0.32, 0.54, 0.76]
## 远处余烬的标准档预算，避免盖过人物。
const FAR_EMBERS := 34
## 沿近身轨道运动的余烬的标准档预算。
const BODY_EMBERS := 43

## 原角色负责真实动作时钟。
var _actor: ZB000Base
## 角色背后的风暴云层。
var _field: Sprite2D
## 本次演出独有的风暴时间、照度与收束状态。
var _material: ShaderMaterial
## 大环和远处粒子使用的后景批次。
var _outer: Batch
## 穿到披风后的半环及近身粒子。
var _rear: Batch
## 覆在精灵前的半环及近身粒子。
var _front: Batch
## 稳定的磁场初相以及近身粒子槽。
var _seeds := PackedVector3Array()
## 演出已经过去的有效战斗秒。
var _seconds := 0.0
## 实际发令的演出秒数，尚未发令时为无穷大。
var _release_at := INF
## 等待播放真正的传送后读取原画自己的时钟。
var _departing := false
## 一次收束只发出一记吸回裂缝的气流声。
var _collapse_sound := false
## 当前磁暴相对于完全成形半径的比例。
var _envelope := 0.0
## 云层和光带当前的可见强度。
var _power := 0.0
## 粒子向裂缝收束的进度，范围为 0 到 1。
var _collapse := 0.0
## 画幅换算到本帧精灵局部后的成形半径。
var _field_radii := Vector2.ONE
## 一屏幕像素在本帧精灵局部约占的长度。
var _pixel := 1.0
## 与关卡兼容画质共用密度选择。
var _reduced := false


## 将磁场绑定到 [param actor] 正式演出。调用方把本节点挂在实际绘图精灵上。
func configure(actor: ZB000Base) -> void:
	_actor = actor
	actor.connect(&"action_started", _on_action_started)
	position = CHEST
	var game: MainGameManager = Global.main_game # 读取本场实际的渲染预算。
	var wind: Node = game.world_wind if is_instance_valid(game) else null # 关卡当前的共享世界风。
	var quality: int = int(wind.get("quality_mode")) if is_instance_valid(wind) else 0 # 缺少风场时使用默认档。
	_reduced = quality == 1 or (quality == 0 and OS.has_feature("mobile")) \
		or (is_instance_valid(Global.config_service) and Global.config_service.optional_rendering_disabled)
	var rng := RandomNumberGenerator.new() # 风暴图案不使用兵种或航迹的随机流。
	rng.seed = actor.get_instance_id() ^ 73911
	for index: int in FAR_EMBERS + BODY_EMBERS: # 为近远两组粒子各填满固定的种子槽。
		_seeds.append(Vector3(rng.randf(), rng.randf(), rng.randf()))


## 磁暴和粒子继承实际精灵的全局变换。前后层分别与同一人的原画排序。
func _ready() -> void:
	process_priority = 12 # 原画与其父节点先更新，磁场取本帧的位置和动作秒。
	_field = Sprite2D.new()
	_field.name = &"MagneticVolume"
	_field.texture = QUAD
	_field.rotation = DISK_TILT
	_field.z_index = -3
	_material = ShaderMaterial.new()
	_material.shader = WIND
	_material.set_shader_parameter(&"wind_grain", NOISE_SOURCE.get_shader_parameter(&"noise_field"))
	_field.material = _material
	add_child(_field)
	_outer = _create_layer(&"OuterOrbit", -2)
	_rear = _create_layer(&"RearOrbit", -1)
	_front = _create_layer(&"FrontOrbit", 1)


## 在 [param layer_name] 下建立 [param depth] 相对于人物原画的批次。
func _create_layer(layer_name: StringName, depth: int) -> Batch:
	var batch := Batch.new() # 负深度的轨道真实在精灵后方。
	batch.name = layer_name
	batch.z_index = depth
	add_child(batch)
	return batch


## 发令帧激起整个吸积场并从人物处发声。
func release_command() -> void:
	if not is_inf(_release_at):
		return
	_release_at = _seconds
	var focus: Vector2 = global_position # 特效节点即为当前人物胸口，无独立屏幕偏移。
	SoundManager.play_world_sfx(HORN, self, focus, -5.0, 0.81, &"sky_duke_finale_horn", true, 2)
	SoundManager.play_world_sfx(RUPTURE, self, focus, -9.0, 0.67, &"sky_duke_finale_rip", true, 2)
	var game: MainGameManager = Global.main_game # 飞艇布面与空气也接受同一次风压。
	if is_instance_valid(game) and game.is_ancestor_of(self) and is_instance_valid(game.world_wind):
		game.world_wind.register_pressure_wave(focus, 0.98)


## [param action] 真正开播才开始监听传送秒数，预取期间保留完整风暴。
func _on_action_started(action: StringName) -> void:
	if action == &"teleport_out":
		_departing = true


## 按 [param delta] 推进风层，收束与实际动画标记共用时钟和坐标。
func _process(delta: float) -> void:
	_seconds += delta
	var departure_age: float = float(_actor.call(&"action_elapsed")) if _departing else 0.0 # 取实际显示动作已经过去的秒数。
	var hide_at: float = TELEPORT_CLIP.cue_seconds # 跟随原画消隐标记收尽贴身粒子。
	_collapse = pow(smoothstep(hide_at - COLLAPSE_DURATION, hide_at, departure_age), 1.42) # 先拉紧外环，末段陡然抽回。
	position = CHEST.lerp(Vector2.ZERO, _collapse) # 从胸口精确收进素材自身的纵向裂缝。
	if _collapse > 0.0 and not _collapse_sound:
		_collapse_sound = true
		SoundManager.play_world_sfx(RUPTURE, self, global_position, -11.0, 1.05, &"sky_duke_finale_collapse", true, 1)
	var gather: float = smoothstep(0.0, 0.39, _seconds) # 指令前只在胸口聚成短小暗核。
	var release_age: float = _seconds - _release_at if is_finite(_release_at) else -1.0 # 发令前尚未进入外扩时钟。
	var snap: float = smoothstep(0.0, 0.17, release_age) # 发令时迅速向外迸开。
	var recoil: float = smoothstep(0.035, 0.105, release_age) * (1.0 - smoothstep(0.11, 0.38, release_age)) # 扩张超过成形半径后回落。
	var surge: float = smoothstep(0.0, 0.40, release_age) # 外环稳定后仍然持续绕转。
	_envelope = (lerpf(0.13, 0.29, gather) + 0.71 * snap + 0.075 * recoil) * (1.0 - _collapse)
	_power = gather * minf(1.0, 0.45 + 0.55 * snap + 0.14 * recoil) * (1.0 - smoothstep(0.68, 1.0, _collapse))
	var canvas: Transform2D = get_global_transform_with_canvas() # 只换算画幅大小，不脱离父精灵坐标。
	var pixels_per_unit := Vector2(canvas.x.length(), canvas.y.length()).max(Vector2(0.01, 0.01)) # 每单位局部坐标所占的像素数。
	_field_radii = get_viewport_rect().size * FIELD_RADIUS / pixels_per_unit
	_pixel = 2.0 / (pixels_per_unit.x + pixels_per_unit.y)
	_field.visible = _power > 0.002
	_field.scale = _field_radii * (2.0 * _envelope) / QUAD.get_size()
	_material.set_shader_parameter(&"flow", Vector4(_seconds, _power, _collapse, surge))
	_outer.begin_frame()
	_rear.begin_frame()
	_front.begin_frame()
	if _field.visible:
		_draw_orbits()
		_draw_embers()
	_draw_impulses(release_age, departure_age - (hide_at - 0.098))
	_outer.end_frame()
	_rear.end_frame()
	_front.end_frame()


## 在 [param opening_age] 与 [param closing_age] 的爆发窗口提交真正绕身的短冲击环。
func _draw_impulses(opening_age: float, closing_age: float) -> void:
	if opening_age >= 0.0 and opening_age < OPENING_IMPULSE:
		var u: float = opening_age / OPENING_IMPULSE # 先高速冲出，扩散后只剩柔软边光。
		var travel: float = 1.0 - pow(1.0 - u, 3.1) # 随环向外扩张迅速减速。
		var strength: float = smoothstep(0.0, 0.037, opening_age) * (1.0 - smoothstep(0.16, 1.0, u)) # 先短促点亮，再缓慢吹散。
		_impulse_ring(_field_radii * lerpf(0.115, 0.87, travel), strength, 9.6 * lerpf(1.0, 0.40, u), u)
	if _departing and closing_age >= 0.0 and closing_age < CLOSING_IMPULSE:
		var u: float = closing_age / CLOSING_IMPULSE # 暗核打成一道短亮边，余光贴着原画裂缝散掉。
		var strength: float = smoothstep(0.0, 0.085, u) * (1.0 - smoothstep(0.22, 1.0, u)) # 余光短暂点亮裂缝两侧。
		_impulse_ring(_field_radii * lerpf(0.022, 0.14, sqrt(u)), strength, 5.9 * (1.0 - 0.62 * u), 1.0 - u)


## 用 [param radii]、[param strength]、[param width] 和 [param shift] 绕人物提交两侧的羽光。
func _impulse_ring(radii: Vector2, strength: float, width: float, shift: float) -> void:
	var halo := Color(0.76, 0.22, 0.43, strength * 0.71) # 回弹边缘的淡朱色。
	var heat := Color(1.0, 0.85, 0.68, strength * 0.91) # 白热只留在收束的短弧。
	for side: int in 2: # 让经过身体的正半圈与背后半圈维持同一投影。
		var segment := Vector2(side * PI + shift * 0.34, 2.92) # 每段接近半圆，端部留出过渡间隙。
		_rear.add_arc(Vector2.ZERO, radii, DISK_TILT, segment, shift, width * _pixel, halo, heat, false)
		_front.add_arc(Vector2.ZERO, radii, DISK_TILT, segment, shift, width * _pixel, halo, heat, true)


## 绘制完整吸积场的主要涡带和从披风前后经过的近身带。
func _draw_orbits() -> void:
	var bend: float = _seconds * 1.7 # 笔画羽边持续起伏而非逐帧抖色。
	for index: int in (2 if _reduced else FAR_RADII.size()): # 按画质逐个建立外圈。
		var radius: float = FAR_RADII[index] # 大环中心与全部发光轨道保持一致。
		var phase: float = _seconds * (0.73 - 0.15 * index) + 0.85 * index + 1.50 * _collapse # 收拢时一道加速卷入。
		var radii: Vector2 = _field_radii * radius * _envelope # 同一外扩比例应用到每条轨道。
		var edge := Color(0.49, 0.20, 0.38, _power * (0.31 - 0.07 * index)) # 外侧羽化逐圈减弱。
		var hot := Color(1.0, 0.54, 0.56, _power * (0.51 - 0.12 * index)) # 轨道内沿保留一层暖光。
		for side: int in 2: # 两条相隔半圈的长弧共同勾出整体。
			var angles := Vector2(phase + side * PI, 2.15 + index * 0.24) # 每圈沿相反方向放置两段，圈与圈之间错开弧长。
			_outer.add_arc(Vector2.ZERO, radii, DISK_TILT, angles, bend, 4.4 * _pixel, edge, hot, false)
			_outer.add_arc(Vector2.ZERO, radii, DISK_TILT, angles, bend, 4.4 * _pixel, edge, hot, true)
	for index: int in BODY_RINGS.size(): # 按从内到外的半径绘制贴身轨道。
		var radii: Vector2 = BODY_RINGS[index] * lerpf(0.58, 1.0, _envelope) * (1.0 - _collapse) # 贴身环保留靠近人物的比例。
		var phase: float = _seconds * (3.32 - 0.44 * index) + 1.21 * index + 2.41 * _collapse # 内圈转得更快，收紧时一起提速。
		var tilt: float = DISK_TILT + index * 0.15 # 身前身后的光带相切于同一个身体平面。
		var core := Color(1.0, 0.82 - 0.12 * index, 0.65 + 0.07 * index, _power * (0.93 - 0.10 * index)) # 内环光芯偏白，外环逐渐回暖。
		var rim := Color(0.65, 0.15, 0.30, _power * 0.89) # 红色羽边衔接原画披风。
		var angles := Vector2(phase, 2.34 + 0.19 * index) # 错开贴身亮边长度，避免同时挡住身体。
		_rear.add_arc(Vector2.ZERO, radii, tilt, angles, bend, 3.7 * _pixel, rim, core, false)
		_front.add_arc(Vector2.ZERO, radii, tilt, angles, bend, 3.7 * _pixel, rim, core, true)


## 粒子随场线绕转，进入传送时全部收束到精灵自身的裂缝。
func _draw_embers() -> void:
	var count: int = 21 if _reduced else FAR_EMBERS # 外圈后端只留沿切线移动的少量碎光。
	for index: int in count: # 每个远粒子沿外圈逐步向心。
		var seed: Vector3 = _seeds[index] # 固定粒子初相和速度。
		var life: float = fposmod(_seconds * (0.55 + seed.z * 0.52) + seed.x, 1.0) # 从外圈被卷入的归一化年龄。
		var phase: float = TAU * seed.y + 1.76 * _seconds + 1.35 * life # 随绕转和向心同时推进。
		var radius: float = lerpf(0.91, 0.20, life * life) # 越近内核聚得越紧，外侧环仍有方向。
		var p: Vector2 = (_field_radii * Vector2.from_angle(phase) * radius * _envelope).rotated(DISK_TILT) # 本帧余烬的椭圆轨迹坐标。
		var tangent: Vector2 = (_field_radii * Vector2.from_angle(phase + PI * 0.5)).rotated(DISK_TILT).normalized() # 远光沿场线方向拉长。
		var alpha: float = _power * 0.56 * sin(PI * life) * (0.50 + 0.50 * seed.z) # 余烬的起落都平滑淡化。
		_outer.add_ember(p, tangent, (6.0 + 20.0 * seed.z) * _pixel * _envelope, 1.1 * _pixel,
			Color(0.47, 0.17, 0.29, alpha), Color(1.0, 0.66, 0.55, alpha))
	for index: int in (24 if _reduced else BODY_EMBERS): # 贴身粒子沿三条近身通路交错。
		var seed: Vector3 = _seeds[FAR_EMBERS + index] # 近景使用独立于远圈的种子段。
		var phase: float = TAU * seed.x + (6.7 + 3.1 * seed.z) * _seconds + 2.41 * _collapse # 个体速度轻微不同，收束时一致提速。
		var radii: Vector2 = BODY_RINGS[index % BODY_RINGS.size()] * (0.72 + 0.41 * seed.y) * (1.0 - _collapse) # 附着在各自的环附近。
		var tilt: float = DISK_TILT + 0.15 * (index % BODY_RINGS.size()) # 与所在环共用斜度。
		var p: Vector2 = (radii * Vector2.from_angle(phase)).rotated(tilt) # 服从身体局部坐标的瞬时位置。
		var tangent: Vector2 = (radii * Vector2.from_angle(phase + PI * 0.5)).rotated(tilt).normalized() # 粒子沿环的切向留下光丝。
		var power: float = _power * (0.29 + 0.71 * pow(absf(sin(phase + seed.y)), 1.7)) # 绕转经过背面时光丝自然减弱。
		var side: Batch = _front if sin(phase) >= 0.0 else _rear # 依据轨道相位交给身体之前或之后的批次。
		side.add_ember(p, tangent, (6.0 + 15.0 * seed.y) * _pixel * (1.0 - _collapse), (1.1 + seed.z) * _pixel,
			Color(0.61, 0.18, 0.36, power), Color(1.0, 0.76, 0.61 + 0.24 * seed.z, power))
