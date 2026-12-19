## 潜水员落物技能。原版用明灯原生演出，制服在相同的下落、引信和命中帧替换茶具表现。
extends Node2D

## 真实友方灯条场景只提供生命与碰撞，表现仍实例化原明灯灯条。
const FriendlyRod: PackedScene = preload("res://scenes/adventure/skills/glass_sea_diver_friendly_rod.tscn")
## 明灯的原生水下声效，不生成或替换素材。
const SONAR: AudioStream = preload("res://resources/audio/sfx/ming_lantern_sonar.ogg")
const ROD_FLIGHT: AudioStream = preload("res://resources/audio/sfx/ming_lantern_rod_flight.ogg")
const ROD_INSERT: AudioStream = preload("res://resources/audio/sfx/ming_lantern_rod_insert.ogg")
const BLAST: AudioStream = preload("res://resources/audio/sfx/ming_lantern_blast.ogg")
const IMPACT: AudioStream = preload("res://resources/audio/sfx/ming_lantern_anchor.ogg")
## 与角色公共收幕同步。
const LEAD: float = 0.89
## 当前施放与阶段。
var _context: CharacterSkillContext
var _battle: RepeaterShotContext
## 施放冻结的真实落点及等级参数。
var _cells: Array[PlantCell]
var _rods: bool
var _health: int
var _damage: int
## 明灯同战场照明通道。
var _lighting: MingLanternLighting
## 首次落物队列结束后允许回收。
var _launched: bool = false
## 巨锚原生短屏闪的同一画布参数，仅在需要时存在。
var _flash_layer: CanvasLayer
## 施放瞬间绑定的茶具美术；原版与借用时为空。
var _cafe: Script

## [param context] 当前真实角色施放。[param battle] 持有原战局，[param cells] 为无放回抽取的格。
## [param rods] 区分落灯和落锚；[param health]、[param damage] 已按等级冻结。
func _init(context: CharacterSkillContext, battle: RepeaterShotContext, cells: Array[PlantCell], rods: bool, health: int, damage: int) -> void:
	_context = context
	_battle = battle
	_cells = cells
	_rods = rods
	_health = health
	_damage = damage
	if context.outfit_id() == EquipmentCatalog.BUBBLE_CAFE:
		_cafe = load(CharacterSkillCatalog.CAFE_VFX)

## [param board] 后三列中选择实际可见格，避开已经拥有本技能灯条的格。
static func rod_cells(board: BoardRuntime) -> Array[PlantCell]:
	var result: Array[PlantCell] = [] # 每个真实格只提供一个候选。
	var occupied: Dictionary[PlantCell,bool] = {} # 避免短间隔借用或续战导致同格重复灯条。
	for node: Node in Global.main_game.get_tree().get_nodes_in_group(FriendlyBattleBarrier.GROUP):
		if node is GlassSeaDiverFriendlyRod and not node.is_death:
			occupied[node.cell] = true
	for cell: PlantCell in board.cells():
		if CharacterSkillTargetQuery.is_live_grid_cell(board, cell) and cell.row_col.y >= board.extent.y - 3 and not occupied.has(cell):
			result.append(cell)
	return result

## [param context] 的每个可受击敌人占一个随机抽签名额；无实际敌人所在格时不消耗技能。
static func anchor_cells(context: CharacterSkillContext) -> Array[PlantCell]:
	var result: Array[PlantCell] = [] # 同格多敌人也保留各自抽签概率。
	for target: Character000Base in context.hostile_targets():
		var cell: PlantCell = CharacterSkillTargetQuery.grid_target_cell(context.board, target)
		if cell != null:
			result.append(cell)
	return result

## 原生世界层开始后等待 Cut-in 收幕。
func _ready() -> void:
	process_mode = PROCESS_MODE_PAUSABLE
	z_index = 4
	global_transform = Transform2D.IDENTITY
	_lighting = MingLanternLighting.for_host(_battle.game)
	var lead: Tween = create_tween().set_ignore_time_scale(true) # 实际秒只用于原生收幕对齐。
	lead.tween_interval(LEAD)
	lead.tween_callback(_launch)

## 按明灯原生错峰时间释放；伤害不由美术帧计算。
func _launch() -> void:
	if not _context.is_active():
		queue_free()
		return
	if _rods:
		if _cafe == null:
			_play_sound(SONAR, -2.0)
		var sequence: Tween = create_tween() # 明灯原生灯条时间轴同样使用战斗秒。
		for index: int in range(_cells.size()):
			sequence.tween_callback(_spawn_rod.bind(_cells[index], index))
			sequence.tween_interval(0.115 + float(index % 3) * 0.032)
		sequence.tween_callback(func(): _launched = true)
	else:
		_spawn_anchor(_cells[0])
		_launched = true

## [param cell] 和 [param index] 使用明灯相同的四种倾角、尾迹、投光及飞行音高。
func _spawn_rod(cell: PlantCell, index: int) -> void:
	if not _context.is_active() or not CharacterSkillTargetQuery.is_live_grid_cell(_context.board, cell):
		return
	var axis: Vector2 = Vector2.UP.rotated(deg_to_rad([-26.0, 26.0, 15.0, -19.0][index % 4]))
	var barrier: GlassSeaDiverFriendlyRod = FriendlyRod.instantiate() as GlassSeaDiverFriendlyRod # 既有友方拦截组件。
	barrier.prepare(_battle, cell, _health, axis)
	if _cafe != null:
		barrier.rod_scene = _cafe.SPOON
	barrier.planted.connect(_rod_landed)
	barrier.detonated.connect(_rod_burst, CONNECT_DEFERRED)
	add_child(barrier)
	var visual: MingLanternRod = barrier.rod # 茶匙自带金色尾迹，原版仍单独创建水光拖尾。
	_lighting.watch(visual, visual.draw_scene_light)
	if _cafe == null:
		var trail := MingLanternRodTrail.new() # 由原生灯身驱动的水迹。
		trail.rod = visual
		trail.position = to_local(visual.global_position)
		trail.z_index = -1
		add_child(trail)
		_lighting.watch(trail, trail.draw_scene_light)
	_play_sound(ROD_FLIGHT, -9.0, [1.04, 0.96, 1.09, 0.91][index % 4])

## [param rod] 的原生落地声；不复制Boss对植物的插入伤害。
func _rod_landed(rod: MingLanternRod) -> void:
	if _cafe != null:
		_cafe.play_chime(self, rod.address.x)
	else:
		_play_sound(ROD_INSERT, -6.0, 1.0 + rod.flight_axis.x * 0.106)

## [param cell] 的爆炸和茶花共用 [param point] 的水线；只攻击敌方。
func _rod_burst(cell: PlantCell, point: Vector2) -> void:
	if not _context.is_active() or not CharacterSkillTargetQuery.is_live_grid_cell(_context.board, cell):
		return
	var blast: MingLanternUnderwaterBlast = _cafe.burst() if _cafe != null else MingLanternUnderwaterBlast.new() # 同一爆心，只替换表现。
	blast.position = to_local(point)
	blast.extent = cell.get_global_rect().size * 1.5
	add_child(blast)
	_lighting.watch(blast, blast.draw_scene_light)
	var gain: float = -3.5 # 与明灯原版相同，叠爆压低后续尾音。
	for child: Node in get_children():
		if child is AudioStreamPlayer and child.stream == BLAST and child.playing:
			gain = -8.5
			break
	_play_sound(BLAST, gain)
	_shake(Vector2(3.0, 4.0), 0.14)
	_strike(cell, 1)

## [param cell] 的瓷壶继承巨锚触地信号，两种演出只触发同一笔伤害。
func _spawn_anchor(cell: PlantCell) -> void:
	if not CharacterSkillTargetQuery.is_live_grid_cell(_context.board, cell):
		return
	var anchor: MingLanternAnchor = _cafe.teapot() if _cafe != null else MingLanternAnchor.new() # 共用原下坠时钟。
	anchor.position = to_local(cell.get_global_rect().get_center())
	anchor.extent = cell.get_global_rect().size * Vector2(2.5, 1.5) # 适配用户指定的5×3范围。
	anchor.water_area = BoardQueries.bounds(_context.board.cells())
	anchor.anchor_landed.connect(_anchor_landed.bind(cell))
	add_child(anchor)
	_lighting.watch(anchor, anchor.draw_scene_light)

## [param cell] 原生触地事件同步音效、屏闪、震动和一次真实范围伤害。
func _anchor_landed(cell: PlantCell) -> void:
	if not _context.is_active():
		return
	_play_sound(IMPACT, -1.0)
	_shake(Vector2(24, 32), 0.56)
	_flash_layer = CanvasLayer.new() # 原明灯 ScreenFlash 的同样层级、颜色及衰减，不创建新材质。
	_flash_layer.layer = 12
	add_child(_flash_layer)
	var flash := ColorRect.new()
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash.color = Color(1.0, 0.83, 0.52, 0.19) if _cafe != null else Color(0.66, 0.95, 1.0, 0.23)
	_flash_layer.add_child(flash)
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var pulse: Tween = flash.create_tween()
	pulse.tween_property(flash, "color:a", 0.0, 0.15)
	pulse.tween_callback(_flash_layer.queue_free)
	_strike(cell, 2)

## [param center] 周围横向 [param horizontal]、纵向1格的实际地块。命中走原范围爆炸入口。
func _strike(center: PlantCell, horizontal: int) -> void:
	var cells: Array[PlantCell] = CharacterSkillTargetQuery.grid_footprint(_context.board, center, horizontal)
	if cells.is_empty():
		return
	cells = cells.filter(func(cell: PlantCell) -> bool: return absi(cell.row_col.x - center.row_col.x) <= 1)
	var scope: CombatHitScope = CombatHitScope.for_area() # 各爆点独立，同一保护者仅承伤一次。
	var receipt: Dictionary = {}
	for target: Character000Base in _context.hostile_targets():
		if not _context.is_active():
			break
		if not CharacterSkillTargetQuery.is_valid_hostile(_context, target):
			continue
		if cells.has(CharacterSkillTargetQuery.grid_target_cell(_context.board, target)) or (target is ZB000Base and CombatExplosion.overlaps_grid_hurtbox(target, cells, true)):
			receipt.clear()
			CombatExplosion.hit_plant_blast_target(target, _damage, false, 1.0, scope, receipt)

## [param stream]、[param gain]、[param pitch] 沿用明灯原生音源与叠音参数。
func _play_sound(stream: AudioStream, gain: float, pitch: float = 1.0) -> void:
	var audio := AudioStreamPlayer.new()
	audio.bus = &"SFX"
	audio.stream = stream
	audio.volume_db = gain
	audio.pitch_scale = pitch * maxf(Engine.time_scale, 0.01) if stream == ROD_FLIGHT else pitch
	audio.finished.connect(audio.queue_free)
	add_child(audio)
	audio.play()

## [param amplitude]、[param duration] 直接使用明灯原生相机震动入口。
func _shake(amplitude: Vector2, duration: float) -> void:
	var camera: MainGameCamera = get_viewport().get_camera_2d() as MainGameCamera
	if camera != null:
		camera.shake_once(amplitude, duration, 15.0)

## [param _delta] 不用于独立计时；所有原生子效果完成后释放整次施放。
func _process(_delta: float) -> void:
	if not _battle.is_active() or (_launched and get_child_count() == 0):
		queue_free()
