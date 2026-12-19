## 冥镰裂地的两个方向共用刀锋、地裂、落刀音效和时钟。
extends Node2D

## 原动画的 6×4 透明图集。保留峰值形状与既有命中几何对位。
const SLASH_ATLAS: Texture2D = preload("res://assets/adventure/environment_fx/reaper_slash.png")
## 主刃的钢面、冷辉与消散材质。
const SLASH_SHADER: Shader = preload("res://shaders/adventure/unemployed_reaper_slash.gdshader")
## 有体积的裂口、烟尘和飞石绘制。
const Art = preload("res://scripts/adventure/skills/unemployed_reaper_field_art.gd")
## 角色专用落地冲击与碎石声。
const Cues = preload("res://scripts/adventure/skills/unemployed_reaper_cues.gd")
## 原纵斩的峰值帧承伤轮廓。
const ImpactFootprint = preload("res://scripts/adventure/skills/unemployed_reaper_impact_footprint.gd")
## 中央三路的实格范围与承伤判定。
const ReaperArea = preload("res://scripts/adventure/skills/unemployed_reaper_area.gd")
## 共用原生伤害、代伤与灼烧。
const Hit = preload("res://scripts/adventure/skills/unemployed_reaper_hit.gd")
## Cut-in 露出下方战场的实际秒。
const WINDUP_START: float = 0.90
## 刀锋最亮的一帧。保持原有伤害帧。
const IMPACT_TIME: float = 1.25
## 纵斩的原始命中线倾角，以画面竖轴为基准。
const VERTICAL_LEAN: float = deg_to_rad(30.0)
## 横斩中，原图纵轴的正向指向刷怪侧，亮锋由右向左掠过。
const HORIZONTAL_ROTATION: float = -PI * 0.5
## 局部裂口从角色脚下透出。
const GROUND_Z_INDEX: int = 2
## 实体刀锋在余焰中收净的实际秒。
const BLADE_TAIL: float = 1.04
## 局部裂纹最后一缕烟消失的接触后秒数。
const TAIL: float = 2.24

## 允许普通暂停但禁止跨轮、棋盘和阶段兑现的来源。
var _battle: RepeaterShotContext
## 用于读取当前敌方目标及资格的主动技能上下文。
var _context: CharacterSkillContext
## 纵斩的落点列，或横斩从当前攻击路采集的真实承伤地块。
var _cells: Array[PlantCell]
## 横斩锁定的中央攻击路。空数组表示使用纵斩的落点列。
var _lanes: Array[int]
## 横斩各路的世界跨度，供地裂与真正的横斩承伤共用。
var _lane_bounds: Dictionary[int, Rect2] = {}
## 本次落刀的原生伤害等级参数。
var _damage: int
## 本次落刀对实际承伤者的灼烧游戏秒。
var _burn_seconds: float
## 主刃和原始峰值轮廓共用的世界投影。
var _blade_to_world := Transform2D.IDENTITY
## 从角色前掠过的实体主刃。
var _blade: Sprite2D
## 脚下震波与裂口，可被角色遮挡。
var _ground: Node2D
## 新增的地裂、灰雾及余烬同图层共用的素材。
var _world_atlas: Texture2D
## 接触为零的世界演出时间；小于预兆起点时不绘制。
var _age: float = -1.0
## 即使跨过命中时点也只兑现一次。
var _struck: bool = false

## 绑定 [param battle] 与 [param context]。纵斩接收目标列 [param cells]，横斩接收目标路 [param lanes]。
## [param damage] 和 [param burn_seconds] 冻结本次落斩的等级参数。
func _init(battle: RepeaterShotContext, context: CharacterSkillContext, cells: Array[PlantCell],
		damage: int, burn_seconds: float, lanes: Array[int]) -> void:
	_battle = battle
	_context = context
	_cells = cells
	_lanes = lanes
	_damage = damage
	_burn_seconds = burn_seconds

## 建立实体刀刃与下方裂地。两个画布与一个时间轴都随战局释放。
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	global_transform = Transform2D.IDENTITY
	var shaded := ShaderMaterial.new() # 主刃投影材质与地面画布单独配置。
	_prepare_art(shaded)
	_ground = Node2D.new()
	_ground.z_as_relative = false
	_ground.z_index = GROUND_Z_INDEX
	_ground.material = material
	add_child(_ground)
	_ground.draw.connect(_draw_ground)
	_blade = Sprite2D.new()
	_blade.texture = SLASH_ATLAS
	_blade.rotation = 0.0 if _lanes.is_empty() else HORIZONTAL_ROTATION
	_blade.material = shaded
	_blade.hide()
	add_child(_blade)
	TreePauseManager.pause_factors_changed.connect(_retire_if_inactive)
	var timeline: Tween = create_tween().set_ignore_time_scale(true) # 施放与 Cut-in 共用实际秒。
	timeline.tween_interval(WINDUP_START)
	timeline.tween_method(_animate, WINDUP_START, IMPACT_TIME + TAIL, IMPACT_TIME + TAIL - WINDUP_START)
	timeline.parallel().tween_callback(_play_impact_sound).set_delay(IMPACT_TIME - WINDUP_START - Cues.IMPACT_LEAD)
	timeline.finished.connect(queue_free)

## 为 [param shaded] 选择主刃材质，并为前后两个画布装配同一套地表素材。投影和时间由父类统一驱动。
func _prepare_art(shaded: ShaderMaterial) -> void:
	_world_atlas = Art.prepare(self)
	shaded.shader = SLASH_SHADER

## [param elapsed] 是施放后实际秒。命中时锁定刀光几何，余效只读取这份投影。
func _animate(elapsed: float) -> void:
	_retire_if_inactive()
	if is_queued_for_deletion():
		return
	var raw_age: float = elapsed - IMPACT_TIME # 负值表示刀光尚在蓄势。
	var impacts_now: bool = not _struck and raw_age >= 0.0 # 整帧刚越过时仍保留斩中的正帧。
	if not _struck and (_lanes.is_empty() or _lane_bounds.is_empty() or impacts_now):
		if not _update_blade_geometry():
			if _lanes.is_empty() or impacts_now:
				queue_free()
			return
	_age = 0.0 if impacts_now else raw_age
	var charge: float = clampf(inverse_lerp(WINDUP_START, IMPACT_TIME, elapsed), 0.0, 1.0) # 随拉镰收紧的实体预兆。
	_blade.visible = _age < BLADE_TAIL
	if _blade.visible:
		var frame: int = mini(23, ImpactFootprint.ATLAS_FRAME + floori(maxf(0.0, _age) * 14.0)) # 亮刃立即沿原轮廓过渡到暗焰。
		if _age < 0.0:
			frame = mini(ImpactFootprint.ATLAS_FRAME - 1, 1 + floori(pow(charge, 2.0) * float(ImpactFootprint.ATLAS_FRAME - 1)))
		var shaded := _blade.material as ShaderMaterial # 只提交原像素帧和局部实际时间。
		shaded.set_shader_parameter(&"frame_tile", Vector2(frame % 6, floori(float(frame) / 6.0)))
		shaded.set_shader_parameter(&"windup", charge)
		shaded.set_shader_parameter(&"after_hit", _age)
	if impacts_now:
		_struck = true
		_strike()
	queue_redraw()
	_ground.queue_redraw()

## 纵斩在蓄势时追踪落点列，横斩在蓄势和接触时刷新各攻击路。
## 返回是否有实际落点，刀锋在自己的局部坐标里取图，再随斩击方向投到世界。
func _update_blade_geometry() -> bool:
	var horizontal: bool = not _lanes.is_empty() # 横斩以锁定的路号获取当前实格。
	var bounds := Rect2() # 两个方向都以现有世界地块合并取景。
	if horizontal:
		_cells.clear()
		_lane_bounds.clear()
		for lane: int in _lanes: # 处理活动平台当前映射的攻击路。
			var row_cells: Array[PlantCell] = ReaperArea.active_row(_battle.board, lane) # 已撤离的格不参与。
			var rect: Rect2 = BoardQueries.bounds(row_cells) # 同一路取连续跨度。
			if not rect.has_area():
				continue
			_cells.append_array(row_cells)
			_lane_bounds[lane] = rect
			bounds = bounds.merge(rect) if bounds.has_area() else rect
	else:
		for cell: PlantCell in _cells: # 保留倒数第三列的原始斩击定位。
			if not is_instance_valid(cell) or cell.is_queued_for_deletion() or not cell.is_visible_in_tree():
				continue
			var rect: Rect2 = cell.get_global_rect() # 以当前世界坐标对齐。
			bounds = bounds.merge(rect) if bounds.has_area() else rect
	if not bounds.has_area():
		return false
	var band_size: Vector2 = Vector2(bounds.size.y * 1.36, bounds.size.x * 1.16) if horizontal \
			else bounds.size * Vector2(4.25, 1.28) # 局部横轴是刀宽，纵轴是完整刀线。
	var lean_width: float = 0.0 if horizontal else band_size.y * tan(VERTICAL_LEAN) # 横刃对准真实攻击路。
	var canvas_size: Vector2 = band_size + Vector2(lean_width, 0.0) # 前景不截去刀身两端。
	var mapping: Vector2 = Vector2(canvas_size.x, lean_width) / band_size.x # 纹理单元与世界轴线共用该剪切。
	var pose := Transform2D(_blade.rotation, bounds.get_center()) # 先在局部取图，再围绕实际落点转向。
	_blade_to_world = pose * Transform2D(Vector2(band_size.x, 0.0), Vector2(-lean_width, band_size.y), Vector2.ZERO)
	_blade.global_position = _blade_to_world.origin
	_blade.scale = canvas_size / SLASH_ATLAS.get_size()
	var shaded := _blade.material as ShaderMaterial # 原像素取样使用不变投影。
	shaded.set_shader_parameter(&"blade_mapping", mapping)
	return true

## 略微提前播放共用的爆点与碎石录音，让瞬态贴在落刀帧。
func _play_impact_sound() -> void:
	if not is_queued_for_deletion() and _context.is_active():
		Cues.play(self, Cues.Cue.IMPACT)

## 刀光最强帧沿对应方向震动，并按实格或原刀锋轮廓结算。
func _strike() -> void:
	if not _context.is_active():
		queue_free()
		return
	var shake: Vector2 = Vector2(4.0, 9.0) if _lanes.is_empty() else Vector2(9.0, 4.0) # 震幅沿斩击轴线转向。
	EventBus.push_event(MainGameCamera.SHAKE_EVENT, [shake, 0.22, 23.0])
	if not _lanes.is_empty():
		ReaperArea.strike_rows(_context, _battle, _lane_bounds, _cells, _damage, _burn_seconds)
		return
	var footprint := ImpactFootprint.new(_blade_to_world) # 原峰值刀光的凸片，保持范围。
	var scope := CombatHitScope.new() # 同一实际承伤者和转伤者只处理一次。
	var receipt: Dictionary = {} # 每击复用真实受击回执。
	for target: Character000Base in _context.hostile_targets(): # 读取落刀瞬间的参战者。
		if not _battle.is_active():
			break
		if (not is_instance_valid(target) or not CharacterSkillTargetQuery.is_valid_hostile(_context, target)
				or not ElectricPeaFlightQuery.can_hit(target)):
			continue
		if footprint.overlaps(target.hurt_box_component.hurt_box_real):
			Hit.apply(_battle, target, _damage, _burn_seconds, scope, receipt)

## 刀风与轻量飞石叠在实体刀刃后，低处的裂口由另一层负责。
func _draw() -> void:
	if _world_atlas != null and _age >= WINDUP_START - IMPACT_TIME:
		Art.draw_slash_edge(self, _world_atlas, _blade_to_world, _age)

## 角色和草皮上的其他道具可遮住实际世界裂口。
func _draw_ground() -> void:
	if _world_atlas != null and _age >= WINDUP_START - IMPACT_TIME:
		Art.draw_slash_ground(_ground, _world_atlas, _blade_to_world, _age, _lane_bounds)

## 普通暂停停表，结束、续战和换阶段则撤出本次演出。
func _retire_if_inactive() -> void:
	if not _battle.is_active():
		hide()
		queue_free()
