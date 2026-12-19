## 向日葵娘的世界演出时钟。一个战场节点跟踪固定落点和真实天降阳光。
extends Node2D
class_name SunflowerGirlFieldVisual

## 三种主动的世界演出。
enum Motif { FIREWORKS, CONVERSION, HOLY_LIGHT }

## 花火中一枚原生阳光的镜头信息；阳光的移动和归属仍由掉落系统管理。
class FallingLight:
	## 实际可拾取的阳光，提前拾取或离场即撤下尾焰。
	var sun: Sun
	## 原生下落时间轴，用于读取当前飞行比例。
	var flight: Tween
	## 从入场位置指向真实落点的单位方向。
	var direction: Vector2
	## 阳光抵达的世界坐标，用于落点飞溅。
	var landing: Vector2
	## 预计下落的游戏秒数。
	var seconds: float
	## 以本节点时钟记录的落地时间；负值表示尚未落地。
	var landed_at: float = -1.0

## 共用 Cut-in 收幕的基准时刻。
const CutIn = preload("res://scripts/adventure/skills/character_skill_cut_in.gd")
## 单图集的世界空间分镜，不读取战斗画面或建立粒子节点。
const Art = preload("res://scripts/adventure/skills/sunflower_girl_field_art.gd")
## 同一张图集在普通颜色和发光之间混合，保留棱镜的暗面。
const FIELD_SHADER = preload("res://shaders/adventure/sunflower_girl_field.gdshader")
## 首次进入角色技能演出时加载，随后与同场 Cut-in 共用纹理。
const ATLAS_PATH: String = "res://assets/adventure/skills/sunflower_girl/cast_fx_atlas.webp"
## 棱镜与圣光的接触音；一批落点只播一次。
const IMPACT_SOUNDS: Dictionary = {
	Motif.CONVERSION: "res://assets/adventure/audio/skills/sunflower_conversion_impact.ogg",
	Motif.HOLY_LIGHT: "res://assets/adventure/audio/skills/sunflower_holy_impact.ogg",
}
## 密集生产时最多表现的植株数，实际生产完整结算。
const MAX_HARVEST_ORIGINS: int = 10
## 棱镜与圣光的世界起手在 Cut-in 开始退出前露出局部光纹。
const IMPACT_LEAD: float = CutIn.EXIT_START - 0.29
## 世界起手后的真实接触时间，维持按下技能后 1.10 秒结算。
const IMPACT_AT: float = 0.50
## 花火从切入到棋盘的交接时刻。
const HARVEST_LEAD: float = 0.77
## 花火和下落流光可见的实际秒数，容纳满级最后一枚阳光完成触地回落。
const HARVEST_DURATION: float = 3.45
## 各命中技能一次演出的实际秒数，包括接触后的回落。
const IMPACT_DURATION: float = 1.96

## 带轮次和阶段身份的施放来源。
var _battle: RepeaterShotContext
## 决定渲染主题和时长。
var _motif: Motif
## 花火采用当前棋盘的实际世界边界以适配画幅。
var _harvest_bounds: Rect2
## 参与花火绽放的真实生产位置。
var _harvest_origins: PackedVector2Array
## 花火实际从天而落的阳光；满级十二份。
var _falling_lights: Array[FallingLight] = []
## 爆炸与圣光跟踪已锁定的实格，移动平台也刷新触地位置。
var _sites: Array[PlantCell] = []
## 所有演出共用的透明特效图集。
var _atlas: Texture2D
## 一次施放的接触音。
var _sound: AudioStreamPlayer
## 真实接触时兑现的技能事务。
var _impact: Callable
## 尚未接触便离场时释放在途槽位。
var _cancel: Callable
## 世界演出当前经过的实际秒数。
var _age: float = 0.0
## 按实际命中结果开放接触后的特效。
var _landed: bool = false

## 为 [param battle] 的棋盘 [param bounds] 和实际产光 [param origins] 挂载花火，离场时返回空。
static func play_harvest(battle: RepeaterShotContext, bounds: Rect2,
		origins: PackedVector2Array) -> SunflowerGirlFieldVisual:
	var host: Node2D = _host_for(battle) # 沿用战场的短时效果层。
	if host == null or not bounds.has_area():
		return null
	var visual := SunflowerGirlFieldVisual.new() # 全场绽放与流光合在一个批绘制节点上。
	visual._battle = battle
	visual._motif = Motif.FIREWORKS
	visual._harvest_bounds = bounds
	visual._harvest_origins = _sample_origins(origins)
	host.add_child(visual)
	return visual

## 在 [param battle] 按 [param motif] 为 [param centers] 播放起手。
## [param impact] 返回实际接触结果，[param cancel] 释放在途预约。成功挂载才返回 true。
static func play_impact(battle: RepeaterShotContext, motif: Motif, centers: Array[PlantCell],
		impact: Callable, cancel: Callable) -> bool:
	var host: Node2D = _host_for(battle) # 只允许在原阶段的世界层挂载。
	if host == null or centers.is_empty():
		return false
	var visual := SunflowerGirlFieldVisual.new() # 整批落点共享时钟、图集和声音。
	visual._battle = battle
	visual._motif = motif
	visual._sites = centers
	visual._impact = impact
	visual._cancel = cancel
	host.add_child(visual)
	return true

## 跟随原生 [param sun] 到 [param landing] 的飞行，按 [param seconds] 游戏秒归一化进度。
## 阳光被提前拾取时尾迹自动消失，抵达后留一个短暂的触地光纹。
func track_harvest_sun(sun: Sun, landing: Vector2, seconds: float) -> void:
	var light := FallingLight.new() # 保留位置、方向和时间轴，避免复制掉落动画。
	light.sun = sun
	light.flight = sun.spawn_sun_tween
	light.direction = (landing - sun.global_position).normalized()
	light.landing = landing
	light.seconds = seconds
	_falling_lights.append(light)
	light.flight.finished.connect(_mark_landing.bind(_falling_lights.size() - 1), CONNECT_ONE_SHOT)

## 返回 [param battle] 的有效世界层；旧战局或离场节点返回空。
static func _host_for(battle: RepeaterShotContext) -> Node2D:
	if battle == null or not battle.is_active():
		return null
	var host: Node2D = battle.game.bombs # 原生爆炸层在阳光之下、角色之上。
	return host if is_instance_valid(host) and host.is_inside_tree() and not host.is_queued_for_deletion() else null

## 对真实产光 [param origins] 等距取样，保留两侧边缘。
static func _sample_origins(origins: PackedVector2Array) -> PackedVector2Array:
	if origins.size() <= MAX_HARVEST_ORIGINS:
		return origins
	var sampled := PackedVector2Array() # 密集阵容只增加可见反馈，不增加渲染层。
	for index: int in MAX_HARVEST_ORIGINS: # 包括首尾两个位置。
		sampled.append(origins[roundi(float(index * (origins.size() - 1)) / float(MAX_HARVEST_ORIGINS - 1))])
	return sampled

## 初始化演出。普通菜单使时钟暂停，战斗结束则立即回收。
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	global_transform = Transform2D.IDENTITY
	_atlas = load(ATLAS_PATH) as Texture2D
	var blend := ShaderMaterial.new() # 所有帧共用同一材质，无逐帧着色器参数。
	blend.shader = FIELD_SHADER
	material = blend
	var harvest: bool = _motif == Motif.FIREWORKS # 花火的尾迹持续至实际掉落结束。
	if not harvest:
		_sound = AudioStreamPlayer.new()
		_sound.bus = SoundManager.spatial_sfx_bus()
		_sound.volume_db = -4.5
		_sound.stream = load(IMPACT_SOUNDS[_motif]) as AudioStream
		add_child(_sound)
	TreePauseManager.pause_factors_changed.connect(_on_pause_factors_changed)
	hide()
	var duration: float = HARVEST_DURATION if harvest else IMPACT_DURATION # 包含最后一阶段的回落。
	var timeline: Tween = create_tween().set_ignore_time_scale(true) # 与 Cut-in 同步使用实际时间。
	timeline.tween_interval(HARVEST_LEAD if harvest else IMPACT_LEAD)
	timeline.tween_callback(show)
	timeline.tween_method(_advance, 0.0, duration, duration)
	timeline.finished.connect(queue_free)

## 推进 [param seconds]。真实接触只兑现一次，且只在原战场仍存活时执行。
func _advance(seconds: float) -> void:
	if is_queued_for_deletion() or not _battle.is_active():
		queue_free()
		return
	_age = seconds
	if _age >= IMPACT_AT and _impact.is_valid():
		var contact: Callable = _impact # 先撤掉预约引用，防止同步伤害回调重入。
		_impact = Callable()
		_cancel = Callable()
		_landed = bool(contact.call())
		if _landed and not is_queued_for_deletion():
			if _sound.stream != null:
				_sound.play()
			if _motif == Motif.CONVERSION and _battle.is_active():
				EventBus.push_event(MainGameCamera.SHAKE_EVENT, [Vector2(2.4, 4.3), 0.15, 25.0])
	queue_redraw()

## 标记 [param index] 对应的阳光已随其原生动画触地，生成一次光纹。
func _mark_landing(index: int) -> void:
	_falling_lights[index].landed_at = _age

## 以单批绘制渲染所有活动落点，不扫描全场角色。
func _draw() -> void:
	if _atlas == null or not _battle.is_active():
		return
	if _motif == Motif.FIREWORKS:
		_draw_harvest()
		return
	for index: int in _sites.size(): # 只查询已锁定的格，移动平台也可正确落地。
		var cell: PlantCell = _sites[index] # 部分棋盘会在演出中拆除格子。
		if not is_instance_valid(cell) or not CharacterSkillTargetQuery.is_live_grid_cell(_battle.board, cell):
			continue
		var grid: Rect2 = cell.get_global_rect() # 当前格距决定爆面和投影的实际比例。
		if _motif == Motif.CONVERSION:
			Art.draw_conversion(self, _atlas, grid, _age - IMPACT_AT, _landed)
		else:
			Art.draw_holy(self, _atlas, grid, _age - IMPACT_AT, _landed, index)

## 批次花火包含实际植株上的绽放、原生掉落中的流光和局部触地。
func _draw_harvest() -> void:
	var scale_factor: float = clampf(_harvest_bounds.size.y / 462.0, 0.72, 1.25) # 适配非标准棋盘高度。
	for index: int in _harvest_origins.size(): # 生产密集时已等距抽样。
		Art.draw_bloom(self, _atlas, _harvest_origins[index], scale_factor, _age, index)
	for light: FallingLight in _falling_lights: # 满级最多十二份，拾取会立即撤下尾迹。
		if light.landed_at >= 0.0:
			Art.draw_sun_landing(self, _atlas, light.landing, scale_factor, _age - light.landed_at)
		elif is_instance_valid(light.sun) and not light.sun.collected:
			var progress: float = light.flight.get_total_elapsed_time() / light.seconds # 直接读取原生飞行进度。
			Art.draw_sun_trail(self, _atlas, light.sun.global_position, light.direction, scale_factor, progress)

## 胜败或换阶段当帧撤下旧画面，普通暂停只停止时钟。
func _on_pause_factors_changed() -> void:
	if not _battle.is_active():
		hide()
		queue_free()

## 销毁未命中的在途施放时归还预约，已命中的施放保留正式冷却。
func _exit_tree() -> void:
	if _cancel.is_valid():
		_cancel.call()
