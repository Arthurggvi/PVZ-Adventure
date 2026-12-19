## 大肥鱼主动的单次世界层演出。幕布、接触帧和局部水花共用一条时间轴。
extends Node2D
class_name DeepseekWhaleFieldVisual

## 战场绘制的三个主题，数值和水纹材质对应。
enum Motif { FROST, TAIL, RICE }

## 对齐共用 Cut-in 的开始退场时刻。
const CutIn = preload("res://scripts/adventure/skills/character_skill_cut_in.gd")
## 水纹和暖光在同一局部矩形内计算，无须读取战场帧缓冲。
const FIELD_SHADER = preload("res://shaders/adventure/deepseek_whale_field.gdshader")
## 共用小图集，四格依次是冰晶、浪花、治疗光、星粒。
const STAMP_PATH: String = "res://assets/adventure/skills/deepseek_whale/field_stamps.webp"
## 摆尾额外加载的鲸尾原画。
const FLUKE_PATH: String = "res://assets/adventure/skills/deepseek_whale/tail_fluke.webp"
## 触地时的单道配音，僵尸受击数量不影响音量。
const IMPACT_SOUND: String = "res://assets/adventure/audio/skills/whale_tail_impact.ogg"
## 每个图集单元的边长，单位为原纹理像素。
const STAMP_SIZE: int = 96
## 定点光效上限；目标越多时均匀抽样，战斗命中不受此限制。
const MAX_ANCHORS: int = 18
## 世界层演出总长度，单位为实际秒。
const DURATION: float = 1.12
## 摆尾在世界层出现之后的触地时刻。
const TAIL_IMPACT: float = 0.30
## 幕布开始收拢后留出半拍，让接触落在已经露出的战场上。
const TAIL_REVEAL: float = 0.21

## 只在原场景、棋盘、轮次和阶段有效时兑现动作。
var _battle: RepeaterShotContext
## 当前演出主题。
var _motif: Motif
## 世界坐标中的施放区域，与地面波形和击退范围同源。
var _bounds: Rect2
## 入选位置使用世界坐标，跟随地面而不依附任何战斗实体。
var _anchors: PackedVector2Array
## 摆尾触地时调用一次，回传实际接触点。
var _impact: Callable
## 接触前战场退出时释放技能的在途槽位。
var _cancel: Callable
## 地面光的单个短时材质。
var _surface: ShaderMaterial
## 共享局部效果的图集。
var _stamps: Texture2D
## 仅摆尾会用到的鲸尾纹理。
var _fluke: Texture2D
## 仅摆尾会创建的接触音播放器，随本次演出回收。
var _impact_player: AudioStreamPlayer
## 从世界演出出现后经过的实际秒数。
var _elapsed: float = 0.0

## 在 [param battle] 的世界层播放 [param motif]、[param bounds] 和 [param anchors]。
## [param impact] 可在拍击点结算游戏操作，[param cancel] 在未接触即离场时兑现。
## 返回是否成功挂载到原战场。
static func play(battle: RepeaterShotContext, motif: Motif, bounds: Rect2,
		anchors: PackedVector2Array, impact: Callable = Callable(), cancel: Callable = Callable()) -> bool:
	if battle == null or not battle.is_active() or not bounds.has_area():
		return false
	var host: Node2D = battle.game.bombs # 沿用原生战场临时效果的世界层。
	if not is_instance_valid(host) or not host.is_inside_tree() or host.is_queued_for_deletion():
		return false
	var shot := DeepseekWhaleFieldVisual.new() # 每次施放一个短寿节点，各目标不额外挂演出节点。
	shot._battle = battle
	shot._motif = motif
	shot._bounds = bounds
	shot._impact = impact
	shot._cancel = cancel
	shot._set_anchors(anchors)
	host.add_child(shot)
	return true

## 以原世界坐标绘制。使用暂停感知的实际秒时间轴，和 Cut-in 在倍速下也保持一致。
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	global_transform = Transform2D.IDENTITY
	_stamps = load(STAMP_PATH) as Texture2D
	_surface = ShaderMaterial.new()
	_surface.shader = FIELD_SHADER
	_surface.set_shader_parameter(&"motif", int(_motif))
	_surface.set_shader_parameter(&"impact_at", TAIL_IMPACT)
	var plane := ColorRect.new() # 仅铺到施放区域附近，不覆盖整个视口。
	var area: Rect2 = _bounds.grow(28.0) # 波尖与粒子在棋盘边缘自然散开。
	if _motif == Motif.TAIL:
		area.size.x += _bounds.size.x * 0.25
		_fluke = load(FLUKE_PATH) as Texture2D
		_impact_player = AudioStreamPlayer.new()
		_impact_player.bus = SoundManager.spatial_sfx_bus()
		_impact_player.volume_db = -4.0
		_impact_player.stream = load(IMPACT_SOUND) as AudioStream
		add_child(_impact_player)
	plane.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plane.material = _surface
	plane.position = area.position
	plane.size = area.size
	plane.z_index = -1
	add_child(plane)
	TreePauseManager.pause_factors_changed.connect(_on_pause_factors_changed)
	hide()
	var timing: Tween = create_tween().set_ignore_time_scale(true) # 本节点被暂停时，等待与绘制同时暂停。
	timing.tween_interval(CutIn.EXIT_START + (TAIL_REVEAL - TAIL_IMPACT if _motif == Motif.TAIL else -0.04))
	timing.tween_callback(show)
	timing.tween_method(_advance, 0.0, DURATION, DURATION)
	timing.finished.connect(queue_free)

## 推进到 [param seconds] 并在第一次跨过触地帧时兑现接触。
func _advance(seconds: float) -> void:
	if not _battle.is_active():
		queue_free()
		return
	_elapsed = seconds
	if _elapsed >= TAIL_IMPACT and _impact.is_valid():
		var contact: Callable = _impact # 结算前先清除，避免同步回调重复命中。
		_impact = Callable()
		_cancel = Callable()
		var points: PackedVector2Array = contact.call() # 整次施放使用同一批水花位置。
		_set_anchors(points)
		_impact_player.play()
	_surface.set_shader_parameter(&"age", _elapsed)
	queue_redraw()

## 结算和续战会先暂停场景；在下一帧之前回收原阶段画面。
func _on_pause_factors_changed() -> void:
	if not _battle.is_active():
		hide()
		queue_free()

## 提前离场只取消尚未兑现的接触；已经完成的命中继续留在原生结算中。
func _exit_tree() -> void:
	if _cancel.is_valid():
		_cancel.call()

## 对 [param points] 做有界的等距采样，密集波次也保留各行的命中反馈。
func _set_anchors(points: PackedVector2Array) -> void:
	if points.size() <= MAX_ANCHORS:
		_anchors = points
		return
	_anchors.resize(MAX_ANCHORS)
	for index: int in MAX_ANCHORS: # 包含首尾，避免反馈集中在登记靠前的一行。
		_anchors[index] = points[roundi(float(index * (points.size() - 1)) / float(MAX_ANCHORS - 1))]

## 单画布绘制鲸尾、定点反馈和稀疏余辉；不创建逐植物或逐僵尸的演出对象。
func _draw() -> void:
	if _stamps == null:
		return
	if _motif == Motif.TAIL:
		_draw_fluke()
	var phase: float = _elapsed - (TAIL_IMPACT if _motif == Motif.TAIL else 0.0) # 浪花必须等到撞击以后。
	if phase < 0.0:
		return
	for index: int in _anchors.size(): # 同一图集与材质允许相邻纹理命令批处理。
		var point: Vector2 = _anchors[index] # 落点随战斗对象的命中时刻冻结。
		var offset: float = fposmod(float(index) * 0.618, 1.0) # 固定错峰，不消耗战斗随机序列。
		var age: float = phase - offset * 0.09 # 避免整场光效同帧闪白。
		if age < 0.0:
			continue
		var reveal: float = smoothstep(0.0, 0.16, age) # 光由脚点向上展开。
		var alpha: float = reveal * (1.0 - smoothstep(0.23, 0.68, age)) # 快速退至地面可见。
		if alpha <= 0.0:
			continue
		var direction: Vector2 = Vector2(36.0, -12.0) if _motif == Motif.TAIL else Vector2(0.0, -34.0) # 横拍或直升。
		var center: Vector2 = point + Vector2(0.0, -23.0) + direction * age # 四个图章均以中心定位。
		var span: float = 66.0 + reveal * 26.0 # 从脚边迸开的大块形状。
		_stamp(int(_motif), center, span, alpha * 0.90)
		_stamp(3, center + Vector2(16.0 - offset * 30.0, -18.0 - age * 53.0),
			27.0, alpha * 0.66)

## 鲸尾先抬高、再横拍触地，最后翻入浪中。
func _draw_fluke() -> void:
	if _fluke == null:
		return
	var strike: float = smoothstep(0.06, TAIL_IMPACT, _elapsed) # 拍击加速贴近脚点。
	var sink: float = smoothstep(TAIL_IMPACT + 0.04, 0.76, _elapsed) # 触地姿势只停留一瞬。
	var entry: float = smoothstep(0.0, 0.14, _elapsed) # 在切入仍遮挡时从海面抬起。
	var width: float = clampf(_bounds.size.x * 1.13, 172.0, 500.0) # 动势覆盖前半场但不吞掉 HUD。
	var height: float = width * float(_fluke.get_height()) / float(_fluke.get_width()) # 保持原画比例。
	var center: Vector2 = _bounds.position + _bounds.size * Vector2(0.30 + strike * 0.31 + sink * 0.26,
		0.60 - entry * 0.31 + strike * 0.31 + sink * 0.28) # 从左上抬向右下水面。
	var roll: float = -0.56 + strike * 0.74 + sink * 0.34 # 击中时翻过水平，露出尾部轮廓。
	draw_set_transform(center, roll, Vector2(1.0 + strike * 0.16 - sink * 0.14, 1.0 - sink * 0.64))
	draw_texture_rect(_fluke, Rect2(-width * 0.5, -height * 0.54, width, height),
		false, Color(1.0, 1.0, 1.0, entry * (1.0 - sink)))
	draw_set_transform(Vector2.ZERO)

## 按 [param center]、[param span] 及 [param alpha] 绘制 [param slot] 的图集单元。
func _stamp(slot: int, center: Vector2, span: float, alpha: float) -> void:
	var size_px := Vector2.ONE * span # 统一 UV 无须为每个落点生成材质。
	draw_texture_rect_region(_stamps, Rect2(center - size_px * 0.5, size_px),
		Rect2(slot * STAMP_SIZE, 0.0, STAMP_SIZE, STAMP_SIZE), Color(1.0, 1.0, 1.0, alpha))
