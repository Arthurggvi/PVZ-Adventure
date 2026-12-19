## 苍穹公爵「听我号令」的真实俯冲。每架专用飞行对象只检测一次预定世界落点。
extends Node2D

## [param point] 是预定世界坐标，[param lane] 为命中时真实攻击行，悬空时为 -1。
## [param affected] 为该架爆炸结算的植物数，死亡弹幕回报处决的僵尸数。
signal dive_resolved(point: Vector2, lane: int, affected: int)
## 传送先于末轮实爆预卷，保证人物消隐落在轰炸期间。
signal finale_departure_due
## 临终机群已全部撞击或飞出视野，随后交付清场与传送结算。
signal finale_impacts_finished

## 正式花园飞艇的稀疏移动甲板。
const AIRSHIP_BOARD := &"wonderland.garden_airship"
## 二阶段同次号令最多十六架自毁机，和常规机队使用各自的攻击入口。
const MAX_PLANES: int = 16
## 死亡轰炸的批次数。
const FINALE_BATCHES := 12
## 死亡轰炸各批的真实飞机数。
const FINALE_BATCH_SIZE := 10
## 首架预计到达落点的时间，保留先俯冲再接反馈的间隔。
const FINALE_FIRST_ARRIVAL := 1.03
## 相邻两轮的首架到达间隔，单位为战斗秒。
const FINALE_BATCH_GAP := 0.67
## 同轮相邻两架的到达间隔，单位为战斗秒，使真正接触的亮峰错开。
const FINALE_PLANE_GAP := 0.057
## 每簇到达的时间偏差上限，单位为战斗秒，破开等间隔的节奏。
const FINALE_CLUSTER_JITTER := 0.040
## 单架到达的时间偏差上限，单位为战斗秒，仍给各次撞击留出独立反馈。
const FINALE_PLANE_JITTER := 0.011
## 来袭全部排入后的最晚落点时刻，供演出意外中断时检查。
const FINALE_LAST_ARRIVAL := FINALE_FIRST_ARRIVAL + (FINALE_BATCHES - 1) * FINALE_BATCH_GAP \
	+ (FINALE_BATCH_SIZE - 1) * FINALE_PLANE_GAP + FINALE_CLUSTER_JITTER + FINALE_PLANE_JITTER
## 传送需要预卷，令消隐关键帧落在最后一批的实爆时段。
const FINALE_DEPARTURE_AT := FINALE_FIRST_ARRIVAL + (FINALE_BATCHES - 1) * FINALE_BATCH_GAP - 1.56
## 每次触地爆炸的基础伤害，仍消费植物各自的防御和爆炸归因。
const DAMAGE: int = 500
## 俯冲轮廓和落点预警高于普通战斗行，HUD 沿用原有独立图层。
const AIR_Z: int = 260
## 轻量俯冲对象只持有轨迹和外观，不登记为常规飞行单位。
const DivePlane := preload("res://scripts/character/zombie_boss/sky_duke/sky_duke_crash_plane.gd")
## 纯演出机群的轨道及与母波共用的烟迹时钟。
const DiveRain := preload("res://scripts/adventure/garden_airship/sky_duke/sky_duke_dive_rain.gd")
## 原载具击毁入口提供本场共享音效、局部爆炸与世界粒子池。
const VehicleBlast := preload("res://scripts/character/zombie/vehicle_death_blast.gd")
## 临终撞击需要与真实爆点一对一的闪屏和震屏。
const FinaleImpact := preload("res://scripts/adventure/garden_airship/sky_duke/sky_duke_finale_impact.gd")

## 技能出手时的真实战局身份。
var _game: MainGameManager
## 本波覆盖的实际棋盘，新一局的格子不会接收旧飞机的伤害。
var _board: BoardRuntime
## 准确区分原场景的不同轮次。
var _round: int
## 单独记录冒险阶段，续战交接后作废本波未结算落点。
var _phase: StagePhaseDefinition
## 出手者只用于原生伤害归因，已发出的飞机独立于身体动画。
var _launcher_id: int
## 发令时冻结的实际伤害，死亡轰炸另走原清场。
var _damage: int=DAMAGE
## 读取本场原版战斗机击毁美术的入口。
var _blasts: Node
## 整个编队共用一张原机身和一张原旋翼纹理。
var _body: Texture2D
## 近景编队和真实战斗机也使用同张旋翼原图。
var _rotor: Texture2D
## 有界波次槽位，已经触地或飞离的成员不再绘制。
var _planes: Array[DivePlane] = []
## 仅受真实战斗进度和倍速驱动的发令后秒数。
var _seconds: float = 0.0
## 由一次正式出手创建的远近装饰队列。
var _rain := DiveRain.new()
## 天空与近景的一对临时画笔，只在当前波次有效。
var _far_layer: Node2D
var _near_layer: Node2D
## 同波使用出手处的世界风，烟团的历史位置不会随采样抖动。
var _drift := Vector2.ZERO
## 兼容画质降低非碰撞飞机密度和烟团采样。
var _reduced := false
## 死亡弹幕依靠已登记的死亡演出许可，不走常态技能的伤害。
var _finale := false
## 发出传送预卷通知后不再重复触发。
var _finale_departure_sent := false
## 最后一架爆炸或离屏后，完成清场并发出一次结算通知。
var _finale_finished := false
## 等待死亡编队完成的短促曝光层。
var _impact_feedback: FinaleImpact
## 发令帧固定的可见范围和棋盘包围盒，供各类编队建立航迹。
var _view: Rect2
var _bounds: Rect2


## 在 [param game] 中按 [param random] 抽取 [param amount] 个包含空洞在内的棋盘落点。
## [param launcher] 供命中归因，[param show_formation] 控制背景及近景编队。返回实际排入的飞机数。
static func launch(game: MainGameManager, amount: int, launcher: Character000Base, random: RandomNumberGenerator,
		show_formation: bool = true) -> int:
	if random == null or amount <= 0:
		return 0
	var wave := _prepare(game, launcher, false) # 常规技能沿用原来的空洞判定及伤害。
	if wave == null:
		return 0
	var count: int = mini(amount, MAX_PLANES) # 保留原两阶段机数和随机流。
	for order: int in count: # 每架抽取真实棋盘内未经吸附的位置。
		var plane := DivePlane.new()
		var point: Vector2 = wave._bounds.position + wave._bounds.size * Vector2(random.randf(), random.randf())
		plane.configure(point, wave._view.position.y, wave._bounds.size.x, order, random)
		wave._planes.append(plane)
	if show_formation:
		var strong: bool = launcher is ZB000Base and (launcher as ZB000Base).boss_phase >= 2 # 装饰层独立于真实机数。
		wave._rain.configure(wave._view, hash(wave._planes[0].point), strong, wave._reduced)
	ProjectileRuntime.attach(game.bullets, wave)
	return count


## 为 [param launcher] 在 [param game] 建立 120 架真俯冲机，[param random] 仅用于本次航迹。
static func launch_finale(game: MainGameManager, launcher: ZB000Base, random: RandomNumberGenerator) -> Node2D:
	var wave := _prepare(game, launcher, true) # 死亡后仍保有独立的正式演出许可。
	if wave == null:
		return null
	var field: Rect2 = wave._bounds.intersection(wave._view.grow(-36.0)) # 爆点要落在真实可见的甲板与空档之间。
	if not field.has_area():
		field = wave._view
	for batch: int in FINALE_BATCHES: # 每簇同时从甲板两端和中间落下，飞行时间互相叠搭。
		var slots: Array[int] = [] # 每段宽度内有一架，撞击顺序从剩余宽度里抽取。
		for band: int in FINALE_BATCH_SIZE: # 先覆盖整个战场，避免随机堆在同一边。
			slots.append(band)
		var beat: float = FINALE_FIRST_ARRIVAL + batch * FINALE_BATCH_GAP \
			+ random.randf_range(-FINALE_CLUSTER_JITTER, FINALE_CLUSTER_JITTER) # 本簇开始接触甲板的时间。
		for index: int in FINALE_BATCH_SIZE: # 错峰落下，落点不吸到平台上。
			var pick: int = random.randi_range(0, slots.size() - 1) # 本架随机取尚未使用的宽度段。
			var column: float = (slots[pick] + random.randf_range(0.08, 0.92)) / FINALE_BATCH_SIZE # 在段内继续抖散位置。
			slots.remove_at(pick)
			var row: float = random.randf_range(0.03, 0.97) # 纵向独立抽样，破坏可见的网格对齐。
			var arrival: float = beat + index * FINALE_PLANE_GAP \
				+ random.randf_range(-FINALE_PLANE_JITTER, FINALE_PLANE_JITTER) # 同簇仍为逐架接触。
			var point: Vector2 = field.position + field.size * Vector2(column, row) # 保留真实平台与空隙。
			var plane := DivePlane.new() # 和普通技能共用真正带喷烟、转切线的战斗机。
			plane.configure(point, wave._view.position.y, wave._bounds.size.x, index, random, arrival)
			wave._planes.append(plane)
	wave.name = &"SkyDukeFinaleBarrage"
	ProjectileRuntime.attach(game.bullets, wave)
	return wave


## 从 [param game] 和 [param launcher] 快照本轮；[param finale] 可使用合法的死亡结算窗口。
static func _prepare(game: MainGameManager, launcher: Character000Base, finale: bool) -> Node2D:
	if not is_instance_valid(game) or not is_instance_valid(game.bullets) or not is_instance_valid(game.zombie_manager) \
			or not game.bullets.is_inside_tree() or game.bullets.is_queued_for_deletion():
		return null
	var board: BoardRuntime = game.board # 仅在花园飞艇的真实稀疏棋盘装配完毕后发令。
	if board == null or not board.configured or board.board_id != AIRSHIP_BOARD:
		return null
	var phase: StagePhaseDefinition = AdventureSession.get_active_phase(game.game_para) # 命中前重新校验同一战局。
	if finale:
		if not game.zombie_manager.allows_boss_defeat_presentation(launcher as ZB000Base):
			return null
	elif not AdventureZombieTierAbility.battle_context_active(game, game.curr_game_round, phase):
		return null
	var bounds: Rect2 = BoardQueries.bounds(board.cells()) # 连续覆盖五行十七列实际边界，内部空洞不受筛除。
	if not bounds.has_area():
		return null
	var viewport: Viewport = game.get_viewport() # 从当前视野顶部以外建立俯冲路径。
	var to_view: Transform2D = viewport.get_global_canvas_transform() * viewport.get_canvas_transform() # 主战斗画布，不使用 HUD。
	var view: Rect2 = to_view.affine_inverse() * viewport.get_visible_rect() # 世界空间中的可见矩形。
	var wave := new() # 一波共享绘制和纹理，飞机使用有界记录。
	wave.name = &"SkyDukeCrashWave"
	wave.process_mode = Node.PROCESS_MODE_PAUSABLE
	wave.z_index = AIR_Z
	wave._game = game
	wave._board = board
	wave._round = game.curr_game_round
	wave._phase = phase
	wave._finale = finale
	wave._view = view
	wave._bounds = bounds
	wave._launcher_id = launcher.get_instance_id() if is_instance_valid(launcher) else 0
	wave._damage=(launcher as ZB000Base).skill_int("crash_damage",DAMAGE) if launcher is ZB000Base else DAMAGE
	var flight: Node = game.world_wind # 读取正式关卡画质和出手处风向。
	var quality: int = int(flight.get("quality_mode")) if is_instance_valid(flight) else 0 # 0 沿用平台建议。
	wave._reduced = quality == 1 or (quality == 0 and OS.has_feature("mobile")) \
		or (is_instance_valid(Global.config_service) and Global.config_service.optional_rendering_disabled)
	if is_instance_valid(flight) and flight.has_method("wind_for_visual"):
		wave._drift = flight.call("wind_for_visual", view.get_center())
	return wave


## 共享之前近景已经使用的原机身，并找回本局正式载具击毁效果。
func _ready() -> void:
	_body = load(DivePlane.Art.BODY_PATH) as Texture2D
	_rotor = load(DivePlane.Art.ROTOR_PATH) as Texture2D
	_blasts = VehicleBlast.find_airship(self)
	if _finale:
		_impact_feedback = FinaleImpact.new()
		_impact_feedback.name = &"FinaleImpactFeedback"
		_impact_feedback.reduced = _reduced
		add_child(_impact_feedback)
		return # 临终每架都有真实航迹，不重复生成普通技能的装饰编队。
	if _rain.end_at <= 0.0:
		return # 单架俯冲只使用自己的原画、烟迹和预警。
	var sky: Node = _game.get_node_or_null("CanvasLayerSky/Backdrop") # 船身与云前保留原遮挡关系。
	if sky != null:
		_far_layer = _attach_rain_layer(sky, &"SkyDukeCrashBackdrop", false)
		var skybox: Node = sky.get_node_or_null("Skybox") # 远机位于天幕前、所有云和甲板后。
		if skybox != null:
			sky.move_child(_far_layer, skybox.get_index() + 1)
	var air: CanvasLayer = _game.get_node_or_null("CanvasLayerAir") as CanvasLayer # 近掠镜头前，HUD 在更高画层。
	if air != null:
		_near_layer = _attach_rain_layer(air, &"SkyDukeCrashForeground", true)


## 为 [param parent] 挂入同波画笔。[param front] 控制所属景深，[param layer_name] 便于场景定位。
func _attach_rain_layer(parent: Node, layer_name: StringName, front: bool) -> Node2D:
	var pen := Node2D.new() # 同层所有装饰机共用一个画笔。
	pen.name = layer_name
	pen.draw.connect(_draw_rain.bind(pen, front))
	parent.add_child(pen)
	return pen


## 在 [param pen] 中绘制 [param front] 对应的景深段。额外画布继续使用真实镜头变换。
func _draw_rain(pen: Node2D, front: bool) -> void:
	var from_world: Transform2D = pen.get_global_transform_with_canvas().affine_inverse() \
		* get_viewport().get_canvas_transform() # 只转换绘制坐标，两层轨道固定在同一世界。
	_rain.draw_layer(pen, from_world, front, _seconds, _drift, _reduced, _body, _rotor)


## 波次清场时回收挂在外部画布的两个画笔。
func _exit_tree() -> void:
	for pen: Node2D in [_far_layer, _near_layer]: # 随场景整体离树时也允许已经释放。
		if is_instance_valid(pen) and not pen.is_queued_for_deletion():
			pen.hide()
			pen.queue_free()


## [param delta] 用于同一波全部成员的轨迹时钟。每架跨过时刻时只判定一次。
func _physics_process(delta: float) -> void:
	if not _same_battle():
		queue_free()
		return
	_seconds += delta
	if _finale and not _finale_departure_sent and _seconds >= FINALE_DEPARTURE_AT:
		_finale_departure_sent = true
		finale_departure_due.emit()
	var viewport: Viewport = get_viewport() # 同时处理窗口大小或可见画幅的变化。
	var view: Rect2 = viewport.get_visible_rect() # 悬空飞机完整离开后才回收。
	var to_view: Transform2D = viewport.get_global_canvas_transform() * viewport.get_canvas_transform() # 由世界转到画布。
	var raining: bool = _seconds < _rain.end_at # 装饰烟仍在消退时也刷新画布。
	var pending: bool = raining # 真实飞行结束后允许遗留烟消散。
	var flying := false # 空坠需要完整飞出画面，不能在到达预定空坠坐标时回收。
	var retained := 0 # Compact only completed records, preserving original resolution and draw order.
	for index: int in _planes.size(): # 一帧允许多架越过各自的时刻，但彼此不重复。
		var plane: DivePlane = _planes[index]
		if plane.active and plane.advance(_seconds, view, to_view):
			if not _same_battle():
				queue_free()
				return
			_resolve_dive(plane)
		flying = flying or plane.active
		var live: bool = plane.active or plane.has_wake(_seconds)
		if live:
			if retained != index:
				_planes[retained] = plane
			retained += 1
			pending = true
	# Once both the flight and its wake are finished, release the record and its cache.
	if retained != _planes.size():
		_planes.resize(retained)
	if _finale and not _finale_finished and not flying:
		_finale_finished = true
		clear_finale_zombies(_game.zombie_manager, _launcher_id, Vector2.ZERO, true)
		finale_impacts_finished.emit()
	if pending:
		queue_redraw()
		for pen: Node2D in [_far_layer, _near_layer]: # 超过时限也提交一次空画面以清除尾迹。
			if is_instance_valid(pen):
				pen.queue_redraw()
	else:
		queue_free()


## 预警与机体分别绘制，实际植物与操作层不接收任何额外输入节点。
func _draw() -> void:
	var from_world: Transform2D = global_transform.affine_inverse() # 在战场子弹画布投影固定世界坐标。
	for plane: DivePlane in _planes: # 已击中平台的飞机依旧保留落点上方的旧烟。
		plane.draw_smoke(self, from_world, _seconds, _drift, _reduced)
	for plane: DivePlane in _planes: # 真实机体遮住临近喷口的烟。
		if plane.active:
			plane.draw_fighter(self, from_world, _body, _rotor)
	if not _finale: # 死亡轮只攻击僵尸，沿用的植物预警会暗示错误的目标。
		for plane: DivePlane in _planes: # 预警留在同一战场画层的最上面。
			if plane.active:
				plane.draw_warning(self, from_world)
	draw_set_transform_matrix(Transform2D.IDENTITY)


## [param plane] 经过预定落点时查本帧实际平台。悬空不中断轨迹，也不触发爆炸。
func _resolve_dive(plane: DivePlane) -> void:
	var hit: PlantCell = _board.pick_cell(plane.point) # 读取真实随动甲板命中区域，禁止回退最近格。
	if hit == null or not _game.zombie_manager.is_lane_open(hit.combat_lane):
		dive_resolved.emit(plane.point, -1, 0)
		return
	plane.stop_at_impact()
	var lane: int = hit.combat_lane # 以命中格当时的投影攻防行为中心。
	if _finale:
		_resolve_finale_hit(plane, lane)
		return
	var targets: Array[Area2D] = _impact_areas(lane, hit.row_col.y) # 在任何伤害副作用前快照周围实际受击框。
	var source := instance_from_id(_launcher_id) as Character000Base if is_instance_id_valid(_launcher_id) else null # 发射者离树后仍以已发出的飞机为爆炸来源。
	var affected: int = CombatExplosion.resolve_targets(targets, get_instance_id(), lane, -1, false,
		_damage,false,false,source) # 原生入口按实例去重，保护壳、承托和多格植物分别走自己的状态。
	if is_instance_valid(_blasts):
		_blasts.start_burst(&"fighter", plane.point, 0.54, plane.arrival_velocity * 0.24, z_index + 2)
	dive_resolved.emit(plane.point, lane, affected)


## [param plane] 在确认有甲板的 [param lane] 才爆炸、闪屏、震屏并处决近处僵尸。
func _resolve_finale_hit(plane: DivePlane, lane: int) -> void:
	if is_instance_valid(_blasts):
		_blasts.start_burst(&"fighter", plane.point, 0.70,
			plane.arrival_velocity * 0.27, z_index + 2)
	_impact_feedback.strike(plane.point)
	var cleared: int = clear_finale_zombies(_game.zombie_manager, _launcher_id, plane.point, false)
	dive_resolved.emit(plane.point, lane, cleared)


## 由 [param manager] 清理 [param point] 周围所有活僵尸；[param terminal] 清扫整场，跳过 [param launcher_id]。
## 通过原生非掉落死亡入口注销，允许亡体接自己的动画。
static func clear_finale_zombies(manager: ZombieManager, launcher_id: int, point: Vector2, terminal: bool) -> int:
	var count := 0 # 单次击中的实际僵尸数。
	for zombie: Zombie000Base in manager.all_zombies_1d.duplicate(): # 逐个处决会同步改动原索引。
		if not is_instance_valid(zombie) or zombie.is_death or zombie.is_queued_for_deletion():
			continue
		if terminal or zombie.global_position.distance_squared_to(point) <= 147.0 * 147.0:
			zombie.retire_from_battle(true)
			if not zombie.is_death and not zombie.is_queued_for_deletion():
				zombie.retire_from_battle() # 特殊退场先收姿势的物种也必须解除登记。
			count += 1
	if terminal:
		for boss: ZB000Base in manager.get_living_bosses(): # 其它已在场僵王也纳入本次全场清扫。
			if is_instance_valid(boss) and boss.get_instance_id() != launcher_id:
				boss.force_defeat(&"sky_duke_finale")
				count += 1
	return count


## 返回 [param lane] 的相邻攻击行及 [param column] 的相邻逻辑列交叉形成的实际植物受击区。
func _impact_areas(lane: int, column: int) -> Array[Area2D]:
	var areas: Array[Area2D] = [] # 近邻空格不补向更远的行列。
	for neighbor: int in range(maxi(0, lane - 1), mini(_board.extent.x, lane + 2)): # 当前投影的相邻攻击行。
		if not _game.zombie_manager.is_lane_open(neighbor):
			continue
		for cell: PlantCell in _board.row_cells(neighbor): # 实际浮台可能已离开初始逻辑行。
			if not is_instance_valid(cell) or not cell.is_visible_in_tree() or _board.cell_by_id(cell.cell_id) != cell \
					or absi(cell.row_col.y - column) > 1:
				continue
			for plant: Plant000Base in cell.living_plants(): # 多格植株可在数格被看到，由伤害管线统一去重。
				if is_instance_valid(plant.hurt_box_component) and is_instance_valid(plant.hurt_box_component.hurt_box_real):
					areas.append(plant.hurt_box_component.hurt_box_real)
	return areas


## 复用战斗身份门禁，新的战场、棋盘、阶段或轮次都不会吃到旧波伤害。
func _same_battle() -> bool:
	if _finale:
		var boss := instance_from_id(_launcher_id) as ZB000Base if is_instance_id_valid(_launcher_id) else null
		return is_instance_valid(_game) and is_instance_valid(_game.zombie_manager) and _game.board == _board \
			and _game.curr_game_round == _round and AdventureSession.get_active_phase(_game.game_para) == _phase \
			and _game.zombie_manager.allows_boss_defeat_presentation(boss)
	return AdventureZombieTierAbility.battle_context_active(_game, _round, _phase) \
		and _game.board == _board and is_instance_valid(_game.zombie_manager)
