## 南十字星及双子星共用有限落星时间轴；颜色、星图和结算都以实际落点为准。
extends Node2D

## 本次最多七颗主星与有限分裂粒的共享绘制批次。
const Art = preload("res://scripts/adventure/skills/eve_meteor_debug_visual.gd")
## 南十字星独立保存此前飞过的曲线；双子星继续使用原双星演出。
const CrossFlight = preload("res://scripts/adventure/skills/eve_cross_flight_art.gd")
## 触地声由实际爆点信号驱动。
const Cue = preload("res://scripts/adventure/skills/character_skill_world_cue.gd")
## 保留十字形释放到光痕消散的演出秒数。
const AFTERGLOW: float = 0.78
const Hit = preload("res://scripts/adventure/skills/eve_skill_hit.gd")
const CutIn = preload("res://scripts/adventure/skills/character_skill_cut_in.gd")
const FALL: float = 0.72
const SPACING: float = 0.14
const SPLIT_TIME: float = 0.28
const CROSS_RADIUS: int = 2

## 每发只持有落点、目标身份和有限时间轴，不持有敌人节点。
class Shot:
	var id: int
	var cell: PlantCell
	var launch: float
	var impact: float
	var origin: Vector2
	var landing: Vector2
	## 当前帧实际锁定格的世界中心与装饰相位种子。
	var aim: Vector2
	## 星屑取样种子在出生时固定。
	var art_seed: int
	## 只在南十字星创建的轨迹记录，与本发实际落点同寿命。
	var cross_flight: CrossFlight
	var done: bool = false
	var split_ids: PackedInt64Array = []
	var split_ends: PackedVector2Array = []
	## 仅记产生实际血池损失的子星序号及其最终承伤点，代伤时与锁定终点可不同。
	var split_recipients: Dictionary[int, Vector2] = {}
	var split_done: bool = false
	var impact_cells: Array[PlantCell] = []
	## 真实爆心的拓扑坐标；地块退场后也不用向失效对象取坐标。
	var impact_address: Vector2i

var _context: CharacterSkillContext
var _battle: RepeaterShotContext
var _shots: Array[Shot] = []
var _damage: int
var _charm: float
var _twin: bool
## 实际装备交警制服时，由本次施放持有的路口画材。
var _patrol: Script
## 南十字星的地面单独绘制，允许战斗单位遮挡人行道。
var _road: Node2D
## 一组落星仅鸣笛一次。
var _signaled := false
var _clock: float = 0.0
var _started: bool = false
var _random := RandomNumberGenerator.new()
## 同步通知期间指向本发星，其他同时施放的星不会抢占真实事件。
var _notifying: Shot
## 密集接触时控制短音的重叠预算。
var _next_cue: float = 0.0

## [param context] 当前真实棋盘上的可受击敌人，按实例无放回。
static func candidates(context: CharacterSkillContext) -> Array[Character000Base]:
	var result: Array[Character000Base] = []
	if context == null or not context.is_active():
		return result
	for target: Character000Base in context.hostile_targets():
		if CharacterSkillTargetQuery.grid_target_cell(context.board,target) != null:
			result.append(target)
	return result

## [param count] 只选择实际存在的不同敌人；[param twin] 为周期流星，不使用Cut-in。
static func launch(context: CharacterSkillContext, count: int, damage: int, charm: float, twin: bool) -> bool:
	var targets: Array[Character000Base] = candidates(context)
	if targets.is_empty() or not is_instance_valid(context.game.bombs):
		return false
	var source: RepeaterShotContext = context.state_source()
	if source == null:
		return false
	targets.shuffle()
	targets.resize(mini(count,targets.size()))
	var script: Script = load("res://scripts/adventure/skills/eve_meteor_cast.gd")
	var cast: Node2D = script.new(context,source,targets,damage,charm,twin)
	context.game.bombs.add_child(cast)
	return true

func _init(context: CharacterSkillContext, battle: RepeaterShotContext, targets: Array[Character000Base], damage: int, charm: float, twin: bool) -> void:
	_context = context
	_battle = battle
	_damage = damage
	_charm = charm
	_twin = twin
	if context.outfit_id() == EquipmentCatalog.EVE_TRAFFIC:
		_patrol = load("res://scripts/adventure/skills/city_life/eve_twins.gd") if twin else load("res://scripts/adventure/skills/city_life/eve_cross.gd")
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_random.randomize()
	for target: Character000Base in targets:
		var shot := Shot.new() # 仅保存真实格及敌人ID。
		shot.id = target.get_instance_id()
		shot.cell = CharacterSkillTargetQuery.grid_target_cell(context.board,target)
		shot.launch = _shots.size() * SPACING
		shot.impact = shot.launch + FALL
		_shots.append(shot)

func _ready() -> void:
	TreePauseManager.pause_factors_changed.connect(_retire_if_inactive)
	process_mode = PROCESS_MODE_PAUSABLE
	global_transform = Transform2D.IDENTITY
	z_as_relative = false
	z_index = 4001
	if _patrol != null and not _twin:
		_road = Node2D.new()
		_road.z_as_relative = false
		_road.z_index = 2
		add_child(_road)
		_road.draw.connect(_draw_road)
	var board_top: float = BoardQueries.bounds(_battle.board.cells()).position.y if not _twin else 0.0 # 上排仍有可见的飞行空间。
	for shot: Shot in _shots:
		shot.landing = shot.cell.get_global_rect().get_center()
		shot.origin = shot.landing + Vector2(-160.0,-400.0)
		shot.aim = shot.landing
		shot.art_seed = _random.randi()
		if not _twin:
			shot.cross_flight = CrossFlight.new(shot.landing, board_top, shot.art_seed)
	_context.game.character_skill_runtime.eve_meteor_impact.connect(_on_impact_visual)
	if _twin:
		_started = true
	else:
		var lead: Tween = create_tween().set_ignore_time_scale(true).set_pause_mode(Tween.TWEEN_PAUSE_STOP)
		lead.tween_interval(CutIn.DURATION - 0.04)
		lead.tween_callback(func(): _started = true)

## 阶段进入结算时同步退出，即使战斗树此时已暂停；菜单暂停只冻结当前帧。
func _retire_if_inactive() -> bool:
	if _battle.is_active():
		return false
	hide()
	queue_free()
	return true

## [param delta] 只推进实际战斗秒；单发命中与分裂均只提交一次。
func _process(delta: float) -> void:
	if _retire_if_inactive():
		return
	if not _started or get_tree().paused or not _context.is_active():
		return
	_clock += delta
	var finished: bool = true
	for shot: Shot in _shots:
		if _clock < shot.launch:
			finished = false
			continue
		if not shot.done:
			var target: Character000Base = instance_from_id(shot.id) as Character000Base
			if CharacterSkillTargetQuery.is_valid_hostile(_context,target):
				var cell: PlantCell = CharacterSkillTargetQuery.grid_target_cell(_context.board,target)
				if cell != null:
					shot.cell = cell
			if not CharacterSkillTargetQuery.is_live_grid_cell(_battle.board,shot.cell):
				shot.done = true
				shot.split_done = true
				continue
			var point: Vector2 = shot.cell.get_global_rect().get_center() # 给绘制批次同一个真实目标位置。
			shot.aim = point
			if shot.cross_flight != null:
				var touching: bool = _clock >= shot.impact # 仅决定是否把末端精确贴在本帧真实落点。
				var retarget_time: float = _clock - delta if touching else _clock # 接触帧从上一个可见位置补上最后的短段。
				shot.cross_flight.follow(point, maxf(0.0, (retarget_time - shot.launch) / FALL), touching)
			if _clock >= shot.impact:
				shot.done = true
				shot.landing = point
				_impact(shot)
		if _twin and shot.done and not shot.split_done:
			_track_split(shot)
			if _clock >= shot.impact + SPLIT_TIME:
				shot.split_done = true
				_split_hit(shot)
		if _clock < shot.impact + AFTERGLOW:
			finished = false
	queue_redraw()
	if _road != null:
		_road.queue_redraw()
	if finished:
		queue_free()

## [param center] 的5×5范围只保留十字九格；空洞不作虚假落点。
static func cross_cells(board: BoardRuntime, center: PlantCell) -> Array[PlantCell]:
	var result: Array[PlantCell] = []
	for offset: int in range(-CROSS_RADIUS,CROSS_RADIUS+1):
		for direction: Vector2i in [Vector2i(1,0),Vector2i(0,1)]:
			var cell: PlantCell = board.cell_at(center.row_col+direction*offset)
			if CharacterSkillTargetQuery.is_live_grid_cell(board,cell) and not result.has(cell):
				result.append(cell)
	return result

## 真正触地才提交一次主伤，中心双倍但不重复触发魅惑。
func _impact(shot: Shot) -> void:
	var scope: CombatHitScope = CombatHitScope.for_area()
	var cells: Array[PlantCell] = []
	if _twin:
		cells.append(shot.cell)
	else:
		cells = cross_cells(_battle.board,shot.cell)
	_notifying = shot
	_context.game.character_skill_runtime.eve_meteor_impact.emit(shot.cell,cells,_twin)
	_notifying = null
	if _twin:
		var victim: Character000Base = instance_from_id(shot.id) as Character000Base
		if CharacterSkillTargetQuery.is_valid_hostile(_context,victim):
			Hit.apply(_context,victim,_damage,scope,0.0,0.0,0.0,_random)
		_prepare_split(shot)
	else:
		for target: Character000Base in _context.hostile_targets():
			var cell: PlantCell = CharacterSkillTargetQuery.grid_target_cell(_context.board,target)
			if cells.has(cell):
				Hit.apply(_context,target,_damage*(2 if cell==shot.cell else 1),scope,_charm,0.0,8.0,_random)

## 四颗小星从同一落点发散，优先就近不同敌人；空方向只保留短暂表现。
func _prepare_split(shot: Shot) -> void:
	var nearby: Array[Character000Base] = []
	for target: Character000Base in candidates(_context):
		var cell: PlantCell = CharacterSkillTargetQuery.grid_target_cell(_context.board,target)
		var diff: Vector2i = cell.row_col-shot.cell.row_col
		if target.get_instance_id()!=shot.id and maxi(absi(diff.x),absi(diff.y))<=2:
			nearby.append(target)
	nearby.sort_custom(func(a: Character000Base,b: Character000Base): return a.global_position.distance_squared_to(shot.landing)<b.global_position.distance_squared_to(shot.landing))
	for i: int in range(4):
		if i<nearby.size():
			shot.split_ids.append(nearby[i].get_instance_id())
			shot.split_ends.append(ElectricPeaFlightQuery.target_position(nearby[i]))
		else:
			shot.split_ids.append(0)
			shot.split_ends.append(shot.landing+Vector2.from_angle(i*PI*0.5)*shot.cell.get_global_rect().size.x)

## 更新 [param shot] 四个已确定身份的绘制终点；失效目标只保留最后看到的方向。
func _track_split(shot: Shot) -> void:
	for index: int in range(shot.split_ids.size()): # 空分支和目标顺序仍由同一次分裂生成。
		var id: int = shot.split_ids[index] # 零表示本来没有选中敌人。
		if id == 0 or not is_instance_id_valid(id):
			continue
		var target: Character000Base = instance_from_id(id) as Character000Base # 只跟踪实际将承伤的单位。
		if CharacterSkillTargetQuery.is_valid_hostile(_context, target):
			shot.split_ends[index] = ElectricPeaFlightQuery.target_position(target)

## [param shot] 的真实子星接触只允许每个实际承伤者结算一次。
func _split_hit(shot: Shot) -> void:
	var scope := CombatHitScope.new() # 四颗小星不能重复打同一个实际承伤者。
	scope.exclude_identity(shot.id)
	var receipt: Dictionary = {} # 逐发复用的原生回执，承伤点可能是护卫而非锁定者。
	for index: int in shot.split_ids.size(): # 绘制序号与最初选定的分支一一对应。
		var id: int = shot.split_ids[index] # 出生时无目标的子星不提交命中。
		if id==0 or not is_instance_id_valid(id):
			continue
		var target: Character000Base = instance_from_id(id) as Character000Base # 从未改投其他目标。
		if Hit.apply(_context,target,roundi(_damage*0.1),scope,0.0,0.0,0.0,_random,receipt):
			var victim: Character000Base = receipt.get("recipient") as Character000Base # 从回执读实际扣损者。
			if is_instance_valid(victim) and is_instance_valid(victim.hurt_box_component) \
					and is_instance_valid(victim.hurt_box_component.hurt_box_real):
				shot.split_recipients[index] = ElectricPeaFlightQuery.target_position(victim)

## 监听真实 [param center]、[param cells] 和 [param split]；没有重新查询或应用伤害。
func _on_impact_visual(center: PlantCell, cells: Array[PlantCell], split: bool) -> void:
	if _notifying == null or _notifying.cell != center or split != _twin:
		return
	_notifying.impact_address = center.row_col
	_notifying.impact_cells = cells
	if _patrol != null and not _twin and not _signaled:
		_signaled = true
		Cue.play(self, "city_life/crossing", -4.0)
	if _clock >= _next_cue:
		Cue.play(self, "eve_twins_impact" if split else "eve_cross_impact", -4.0 if split else -2.5, 1.0 + float(_notifying.art_seed % 7) * 0.026)
		_next_cue = _clock + 0.24

## 真实落点和所有星屑只使用一次共享绘制；切场则由所属战场统一释放。
func _draw() -> void:
	if _patrol != null:
		if _twin:
			_patrol.draw(self, _shots, _clock, SPLIT_TIME)
		else:
			_patrol.draw(self, _shots, _clock)
	else:
		Art.draw(self, _shots, _clock, _twin, _battle.board, SPLIT_TIME)

## 与空中演出读取同一批实际落点和战斗秒，切场后随本轮落星一同释放。
func _draw_road() -> void:
	_patrol.draw_road(_road, _shots, _clock, _battle.board)
