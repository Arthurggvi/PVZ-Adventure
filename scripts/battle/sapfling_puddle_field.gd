## 树脂地表由战场统一持有：单格单表现、多来源独立有效期、同类效果取最强。
## 传播、累计接触和回声均使用同一战斗时钟及真实承伤入口。
extends Node2D

const Rules = preload("res://scripts/adventure/research/sapfling_promotion_rules.gd")
const SapShot = preload("res://scripts/bullet/sapfling_shot_context.gd")
## 显示环境中才建立独立地表表现服务。
const Visuals = preload("res://scripts/fx/sapfling_battle_visuals.gd")
const PUDDLE: PackedScene = preload("res://scenes/bullet/sapfling_puddle_visual.tscn")
const FRONT: PackedScene = preload("res://scenes/bullet/sapfling_puddle_front.tscn")
const IMPACT: PackedScene = preload("res://scenes/bullet/sapfling_impact_visual.tscn")
const SOUND: AudioStream = preload("res://assets/adventure/plants/sapfling/audio/impact.tres")
## 保留原版公开常量。
const DURATION: float = Rules.DURATION
const RATE: float = Rules.BASE_RATE
const APPEAR_SECONDS: float = 13.0 / 30.0
const FIELD_NAME: StringName = &"SapflingPuddles"

## 独立来源的一份树脂涂层。直接和派生树脂分别计时。
class Coating:
	## 冻结离手配方及来源身份；母株退场不撤销已落地树脂。
	var recipe: Rules
	var source_id: int = 0
	## 派生树脂不再授予传播资格。
	var derived: bool = false
	## 剩余有效战斗秒数。
	var remaining: float = DURATION

## 同一目标类别的最强效果视图，仅在涂层变化时重建。
class Exposure:
	## 移动倍率及临时承伤增量。
	var rate: float = 1.0
	var vulnerability: float = 0.0
	## 各类效果的权威来源。
	var trail: Coating
	var seal: Coating
	var echo: Coating

	## [param vehicle] 时仅消费明确支持车辆的配方。
	func offer(coating: Coating, vehicle: bool) -> void:
		var recipe: Rules = coating.recipe # 独立冻结配方。
		var movement: float = recipe.vehicle_rate if vehicle else recipe.rate
		if movement >= 1.0:
			return
		rate = minf(rate,movement)
		vulnerability = maxf(vulnerability,recipe.vulnerability)
		if not coating.derived and recipe.trail_cells > 0 and (trail == null or coating.source_id < trail.source_id):
			trail = coating
		if recipe.seal_dwell > 0.0 and (seal == null or coating.source_id < seal.source_id):
			seal = coating
		if recipe.echo_fraction > 0.0 and (echo == null or recipe.echo_fraction > echo.recipe.echo_fraction or (is_equal_approx(recipe.echo_fraction,echo.recipe.echo_fraction) and coating.source_id < echo.source_id)):
			echo = coating

## 单格地表及原版双层视觉。
class Puddle:
	## 实际地块及活跃来源最大剩余寿命。
	var cell: PlantCell
	var remaining: float = DURATION
	## 首次出现后的战斗年龄。
	var age: float = 0.0
	## 原版主体、前沿及动画播放器。
	var visual: Node2D
	var front: Node2D
	var players: Array[AnimationPlayer] = []
	## 来源编号和直接/派生身份组成唯一键。
	var coatings: Dictionary[String,Coating] = {}
	## 普通僵尸和载具的各自合成结果。
	var normal := Exposure.new()
	var vehicle := Exposure.new()
	## 真实组成派生的视觉状态及修订号，不参与效果计算。
	var promoted: bool = false
	var derived_only: bool = false
	var revision: int = 0

	## 刷新或过期后重建合成结果，保留地块实例与年龄。
	func refresh() -> void:
		normal = Exposure.new()
		vehicle = Exposure.new()
		remaining = 0.0
		promoted = false
		derived_only = true
		revision += 1
		for coating: Coating in coatings.values(): # 每份来源只贡献一次。
			remaining = maxf(remaining,coating.remaining)
			promoted = promoted or coating.recipe.has_promotion()
			derived_only = derived_only and coating.derived
			normal.offer(coating,false)
			vehicle.offer(coating,true)

	## 消费 [param delta] 战斗秒数，逐份清除到期涂层。
	func advance(delta: float) -> void:
		var changed: bool = false # 是否重建合成结果。
		remaining = 0.0
		for key: String in coatings.keys(): # 键快照允许安全删除。
			var coating: Coating = coatings[key]
			coating.remaining -= delta
			if coating.remaining <= 0.0:
				coatings.erase(key)
				changed = true
			else:
				remaining = maxf(remaining,coating.remaining)
		if changed:
			refresh()
		age += delta

	## 返回 [param zombie] 对应受效类别。
	func exposure(zombie: Zombie000Base) -> Exposure:
		return vehicle if zombie.is_vehicle() else normal

## 单只僵尸的地表接触、传播与封存账本。
class Contact:
	## 弱引用不会延长目标生命。
	var target: WeakRef
	## 上一次真实脚点格；空表示没有合法脚点。
	var cell_id: StringName = &""
	## 携带的直接配方、剩余传播格及尚处于直接树脂的标记。
	var trail: Coating
	var trail_left: int = 0
	var trail_armed: bool = false
	## 同一目标在封存树脂中的累计有效接触秒数，同步重叠的树脂只计一次。
	var dwell: float = 0.0
	## 本管理器已经登记的来源数值。
	var rate: float = 1.0
	var vulnerability: float = 0.0
	## 当前真实接触回声树脂时订阅的生命组件信号。
	var echo_callback: Callable

## 原生承伤已经确认的独立回声事务，下一物理步兑现。
class EchoEvent:
	## 不允许对原承伤者重复转发。
	var origin_id: int
	## 已确认原承伤脚点及格距，仅用于回声绘制。
	var visual_origin: Vector2
	var visual_pitch: Vector2
	## 原始实际损失计算得到的伤害预算。
	var amount: int
	## 命中时真实覆盖的相邻候选；死亡等失效会在兑现时复核。
	var targets: Array[WeakRef] = []
	## 已消费候选下标及共享去重群组。
	var cursor: int = 0
	var scope: CombatHitScope

## 战场及棋盘、轮次、相位的稳定身份。
var _game: MainGameManager
var _board: BoardRuntime
var _round: int
var _phase: StagePhaseDefinition
## 每个有效格唯一地表。
var _puddles: Dictionary[StringName,Puddle] = {}
## 每只角色只保留一个接触账本。
var _contacts: Dictionary[int,Contact] = {}
## 已确认的待兑现回声及战斗时钟。
var _echoes: Array[EchoEvent] = []
var _clock: float = 0.0
## 无显示环境不分配此画布。
var _presentation: Node2D

## [param cell] 必须为真实、可见的非水面地块。
static func accepts_cell(cell: PlantCell) -> bool:
	return is_instance_valid(cell) and not cell.is_queued_for_deletion() and cell.is_visible_in_tree() \
		and cell.get_spawn_terrain_type() != CharacterRegistry.ZombieRowType.Pool

## [param source] 携带离手配方；为空时保留原版单格树脂入口。
static func deposit(game: MainGameManager, cell: PlantCell, source: RepeaterShotContext = null) -> bool:
	if not is_instance_valid(game) or game != Global.main_game or game.board == null or not accepts_cell(cell) \
			or not game.board.contains_cell(cell) or not game.zombie_manager.is_lane_open(cell.combat_lane) \
			or game.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME \
			or not BattlePhasePolicy.execution_open(game) or (source != null and (source.game != game or not source.is_active())):
		return false
	var field: Node2D = game.bombs.get_node_or_null(NodePath(FIELD_NAME)) # 唯一战场管理器。
	if not is_instance_valid(field):
		field = load("res://scripts/battle/sapfling_puddle_field.gd").new()
		field.name = FIELD_NAME
		field._game = game
		field._board = game.board
		field._round = game.curr_game_round
		field._phase = AdventureSession.get_active_phase(game.game_para)
		game.bombs.add_child(field)
	var sap: SapShot = source as SapShot # 专用快照仍通过原生 AttackSource 传递。
	var recipe: Rules = sap.resin if sap != null else Rules.new()
	field._deposit(cell,recipe,source.source_id if source != null else 0)
	return true

## 一次真实落地生成冻结范围，显式拓扑及逻辑矩形共同限制扩展。
func _deposit(cell: PlantCell, recipe: Rules, source_id: int) -> void:
	if not _same_battle():
		_clear()
		_board = _game.board
		_round = _game.curr_game_round
		_phase = AdventureSession.get_active_phase(_game.game_para)
	var rows: int = recipe.row_radius # 纵向格数由泥沼提供。
	var columns: int = recipe.column_radius + recipe.extra_columns # 延展性额外横向扩展。
	var radius: int = maxi(rows,columns)
	var candidates: Array[PlantCell] = [cell] # 原版不必查询邻格。
	if radius > 0:
		candidates = _board.neighbors(cell,rows+columns if cell.board_definition.explicit_neighbors else radius)
	for target: PlantCell in candidates: # 仅中心播放松果撞击，其余复用地表出现动画。
		if not _valid_cell(target) or target.board_definition.surface_id != cell.board_definition.surface_id:
			continue
		var offset: Vector2i = target.row_col-cell.row_col # 真实逻辑地块坐标。
		if absi(offset.x)<=rows and absi(offset.y)<=columns:
			_deposit_one(target,recipe,source_id,false,target==cell)
	set_physics_process(true)

## [param derived] 表示一次派生传播，永远不会扩大覆盖范围或继续传播。
func _deposit_one(cell: PlantCell, recipe: Rules, source_id: int, derived: bool, splash: bool = false) -> void:
	if not _valid_cell(cell):
		return
	var id: StringName = cell.cell_id # 当前稳定地块身份。
	var zone: Puddle = _puddles.get(id)
	var created: bool = zone == null
	if created:
		zone = Puddle.new()
		zone.cell = cell
		zone.visual = PUDDLE.instantiate()
		zone.front = FRONT.instantiate()
		for part: Node2D in [zone.visual,zone.front]: # 一格仅有两层原版表现。
			part.z_as_relative = false
			add_child(part)
			var player: AnimationPlayer = part.get_node(^"AnimationPlayer") # 动画依战斗年龄手动推进。
			player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
			zone.players.append(player)
		_puddles[id] = zone
	var coating := Coating.new() # 替换同一来源，其他来源的寿命不变。
	coating.recipe = recipe
	coating.source_id = source_id
	coating.derived = derived
	zone.coatings["%d:%d" % [source_id,int(derived)]] = coating
	zone.refresh()
	_place_visual(zone)
	if zone.promoted:
		_ensure_presentation()
	var upgraded: bool = zone.promoted and is_instance_valid(_presentation) # 仅替换表现，不改变地表存在性。
	zone.visual.visible = not upgraded
	zone.front.visible = not upgraded
	if not upgraded:
		if created:
			_animate(zone,&"appear",0.0)
		elif zone.age >= APPEAR_SECONDS:
			_animate(zone,&"idle",0.0)
	elif splash or (derived and created):
		var at: Vector2 = cell.get_spawn_global_position() # 真实落点而非估算。
		_presentation.emit_pulse(Visuals.Kind.SPLASH if splash else Visuals.Kind.TRAIL,at,at,cell.get_global_rect().size)
	if splash:
		var splat: Node2D = IMPACT.instantiate() # 真实松果落点爆散。
		add_child(splat)
		splat.global_position = zone.visual.global_position
		splat.z_as_relative = false
		splat.z_index = cell.combat_lane*50+38
		var player: AnimationPlayer = splat.get_node(^"AnimationPlayer") # 原版一次性动画。
		player.animation_finished.connect(splat.queue_free.unbind(1),CONNECT_ONE_SHOT)
		player.play(&"impact")
		SoundManager.play_world_sfx(SOUND, self, splat.global_position, -3.0, 1.0, &"sapfling_impact")

## 当前管理器仍属于原战场、棋盘和阶段。
func _same_battle() -> bool:
	return is_instance_valid(_game) and _game == Global.main_game and not _game.is_queued_for_deletion() \
		and _board == _game.board and _round == _game.curr_game_round and _phase == AdventureSession.get_active_phase(_game.game_para) \
		and _game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME

## [param cell] 仍属于当前棋盘及开放战斗行。
func _valid_cell(cell: PlantCell) -> bool:
	return accepts_cell(cell) and _board != null and _board.contains_cell(cell) and _game.zombie_manager.is_lane_open(cell.combat_lane)

## 主体与前沿保留原版双层透视。
func _place_visual(zone: Puddle) -> void:
	var rect: Rect2 = zone.cell.get_global_rect() # 实时地块尺寸。
	for part: Node2D in [zone.visual,zone.front]:
		part.global_position = zone.cell.get_spawn_global_position()+Vector2(0,-4)
		part.global_scale = rect.size/Vector2(75.5,80.0)*Vector2(0.95,0.57)
	zone.visual.z_index = zone.cell.combat_lane*50+8
	zone.front.z_index = zone.cell.combat_lane*50+35

## 同步两层动画的 [param action] 与 [param seconds]。
func _animate(zone: Puddle, action: StringName, seconds: float) -> void:
	for player: AnimationPlayer in zone.players:
		if player.current_animation != action:
			player.play(action)
		player.seek(seconds,true)

## [param allow_vehicle] 只解除车辆分类限制，不绕过地面、免控和阵营约束。
static func eligible(zombie: Zombie000Base, allow_vehicle: bool = false) -> bool:
	return is_instance_valid(zombie) and not zombie.is_death and not zombie.is_queued_for_deletion() \
		and not zombie.is_hypno and zombie.curr_be_attack_status == Zombie000Base.E_BeAttackStatusZombie.IsNorm \
		and (allow_vehicle or not zombie.is_vehicle()) and not zombie.is_native_airborne() and not zombie.is_swimming \
		and zombie.can_receive_control_effects() and is_instance_valid(zombie.move_component) \
		and not zombie.move_component.is_forced_airborne()

## 获取实际脚点格，绝不吸附到最近树脂。
func _ground_cell(zombie: Zombie000Base) -> PlantCell:
	var cell: PlantCell = _board.cell_at_ground_point(zombie.global_position,zombie.lane)
	return cell if _valid_cell(cell) else null

## [param delta] 为战斗秒。衰减地表、核对接触、兑现派生事务依次执行。
func _physics_process(delta: float) -> void:
	if not _same_battle():
		_clear()
		set_physics_process(false)
		return
	if not BattlePhasePolicy.execution_open(_game) or get_tree().paused:
		# 闭合期间不累计停留或传播；重新开启后按真实脚点登记。
		for state: Contact in _contacts.values():
			_release(state)
			_clear_trail(state)
			state.cell_id = &""
		return
	_clock += delta
	var rows: Dictionary[int,Array] = {} # 有效树脂按战斗行索引。
	for id: StringName in _puddles.keys():
		var zone: Puddle = _puddles[id]
		zone.advance(delta)
		if zone.coatings.is_empty() or not _valid_cell(zone.cell):
			_erase(id)
			continue
		_place_visual(zone)
		var upgraded: bool = zone.promoted and is_instance_valid(_presentation)
		zone.visual.visible = not upgraded
		zone.front.visible = not upgraded
		if not upgraded:
			if zone.age < APPEAR_SECONDS:
				_animate(zone,&"appear",zone.age)
			elif zone.remaining <= 1.0:
				_animate(zone,&"fade",1.0-zone.remaining)
			else:
				_animate(zone,&"idle",0.0)
		var row: int = zone.cell.combat_lane
		if not rows.has(row):
			var cells: Array[PlantCell] = [] # 每行只分配一次类型化候选集合。
			rows[row] = cells
		rows[row].append(zone.cell)
	var actors: Array[Zombie000Base] = [] # 仅扫描有树脂的行与已有历史的角色。
	for row: int in rows:
		if row >= 0 and row < _game.zombie_manager.all_zombies_2d.size():
			actors.append_array(_game.zombie_manager.all_zombies_2d[row])
	for previous: Contact in _contacts.values(): # 携带树脂和封存接触进度可延续到其他行。
		var actor: Zombie000Base = previous.target.get_ref() as Zombie000Base
		if is_instance_valid(actor) and not rows.has(actor.lane):
			actors.append(actor)
	var visited: Dictionary[int,bool] = {} # 同一个实体只消费一个物理步。
	var seen: Dictionary[int,bool] = {} # 当前有效接触者。
	var deposits: Array[Dictionary] = [] # 一轮遍历结束后再生成传播地表，避免顺序依赖。
	for zombie: Zombie000Base in actors:
		if not is_instance_valid(zombie) or zombie.is_death or zombie.is_queued_for_deletion() or zombie.is_hypno:
			continue
		var id: int = zombie.get_instance_id()
		if visited.has(id):
			continue
		visited[id] = true
		var state: Contact = _contacts.get(id)
		if state == null and not rows.has(zombie.lane):
			continue
		if not eligible(zombie,true) or zombie.negative_effects_suppressed():
			if state != null:
				_release(state)
				_clear_trail(state)
				state.cell_id = &""
				if _has_history(state):
					seen[id] = true
			continue
		var cell: PlantCell # 携带树脂的单位也需核对未覆盖的格。
		if state != null and state.trail != null:
			cell = _ground_cell(zombie)
		elif rows.has(zombie.lane):
			var candidates: Array[PlantCell] = rows[zombie.lane] # 复用本行活跃地表。
			cell = BoardQueries.ground_cell_from(_board,zombie.global_position,zombie.lane,candidates)
		var zone: Puddle = _puddles.get(cell.cell_id) if is_instance_valid(cell) else null
		var exposure: Exposure = zone.exposure(zombie) if zone != null else null
		if exposure != null and exposure.rate >= 1.0:
			exposure = null
		if state == null:
			if exposure == null:
				continue
			state = Contact.new()
			state.target = weakref(zombie)
			_contacts[id] = state
		_update_contact(zombie,state,cell,exposure,delta,deposits)
		if exposure != null or _has_history(state):
			seen[id] = true
	for id: int in _contacts.keys(): # 离场、死亡及失效接触撤销本管理器来源。
		if not seen.has(id):
			_release(_contacts[id])
			_contacts.erase(id)
	for event: Dictionary in deposits: # 后代只生成一格。
		if not _same_battle() or not BattlePhasePolicy.execution_open(_game):
			break
		var coating: Coating = event["coating"]
		_deposit_one(event["cell"],coating.recipe,coating.source_id,true)
	_drain_echoes()
	if is_instance_valid(_presentation):
		_presentation.sync(_puddles,_contacts,_clock)
	if _puddles.is_empty() and _contacts.is_empty() and _echoes.is_empty():
		set_physics_process(false)

## 仅当 [param state] 仍携带树脂或有未满的接触时间时保留历史。
func _has_history(state: Contact) -> bool:
	return state.trail != null or state.dwell > 0.0

## 更新来源登记与累计接触，只在数值变化时写入组件。
func _update_contact(zombie: Zombie000Base, state: Contact, cell: PlantCell, exposure: Exposure, delta: float, deposits: Array[Dictionary]) -> void:
	var rate: float = exposure.rate if exposure != null else 1.0
	var vulnerability: float = exposure.vulnerability if exposure != null else 0.0
	if not is_equal_approx(state.rate,rate):
		zombie.move_component.set_surface_slow_source(get_instance_id(),rate)
		state.rate = rate
	if not is_equal_approx(state.vulnerability,vulnerability):
		zombie.hp_component.set_temporary_vulnerability_source(get_instance_id(),vulnerability)
		state.vulnerability = vulnerability
	_update_echo_listener(zombie,state,exposure!=null and exposure.echo!=null)
	_update_trail(zombie,state,cell,exposure,deposits)
	if is_instance_valid(cell):
		state.cell_id=cell.cell_id
	elif state.trail==null:
		state.cell_id=&"" # 真实间隙内仍携带树脂时保留上一格，但不授予任何地表效果。
	if exposure!=null and exposure.seal!=null:
		var seal: Coating = exposure.seal # 封存接触仅累计一次。
		var recipe: Rules = seal.recipe # 触发按真实接触积累，抗性由目标统一处理。
		state.dwell += delta
		if state.dwell + 0.00001 >= recipe.seal_dwell:
			state.dwell = maxf(0.0, state.dwell - recipe.seal_dwell)
			var applied: float = AdventurePlantNegativeEffects.stun(zombie, recipe.seal_seconds) # 只为实际新增的封存播放表现。
			if applied > 0.0 and is_instance_valid(_presentation) and is_instance_valid(zombie):
				_presentation.seal_target(zombie, cell.get_global_rect().size, applied)

## 只有实际进入新的相邻格才消费传播额度，原地到期或空中跳格不传播。
func _update_trail(zombie: Zombie000Base, state: Contact, cell: PlantCell, exposure: Exposure, deposits: Array[Dictionary]) -> void:
	if not is_instance_valid(cell):
		if not _crossing_trail_seam(zombie,state):
			_clear_trail(state)
		return
	if exposure!=null and exposure.trail!=null:
		state.trail=exposure.trail
		state.trail_left=state.trail.recipe.trail_cells
		state.trail_armed=true
		return
	if state.trail==null:
		return
	if zombie.is_vehicle() and state.trail.recipe.vehicle_rate>=1.0:
		_clear_trail(state)
		return
	if state.cell_id==cell.cell_id:
		if state.trail_armed:
			_clear_trail(state)
		return
	var old: PlantCell = _board.cell_by_id(state.cell_id) # 原生拓扑拒绝远距离传送传播。
	if not _valid_cell(old) or old.board_definition.surface_id!=cell.board_definition.surface_id or not _board.neighbors(old,1).has(cell):
		_clear_trail(state)
		return
	deposits.append({"cell":cell,"coating":state.trail})
	state.trail_armed=false
	state.trail_left-=1
	if state.trail_left<=0:
		_clear_trail(state)

## 判断 [param zombie] 的真实脚点是否位于上一格与拓扑相邻格之间的狭窄几何缝。
## 只维持已授予的携带额度，绝不将缝隙视作地表，也不会跨水面、缺格或远距离传送。
func _crossing_trail_seam(zombie:Zombie000Base,state:Contact)->bool:
	if state.trail==null or state.cell_id==&"":
		return false
	var old:PlantCell=_board.cell_by_id(state.cell_id)
	if not _valid_cell(old):
		return false
	var inverse:Transform2D=old.get_global_transform().affine_inverse() # 在上一格局部坐标中比较实际边界。
	var foot:Vector2=inverse*zombie.global_position
	for neighbor:PlantCell in _board.neighbors(old,1):
		if neighbor==old or not _valid_cell(neighbor) or neighbor.combat_lane!=zombie.lane or neighbor.board_definition.surface_id!=old.board_definition.surface_id:
			continue
		var offset:Vector2i=neighbor.row_col-old.row_col # 只处理真正共边的地块。
		if absi(offset.x)+absi(offset.y)!=1:
			continue
		var other:Transform2D=inverse*neighbor.get_global_transform()
		var corners:PackedVector2Array=PackedVector2Array([other*Vector2.ZERO,other*Vector2(neighbor.size.x,0),other*neighbor.size,other*Vector2(0,neighbor.size.y)])
		var bounds:=Rect2(corners[0],Vector2.ZERO)
		for corner:Vector2 in corners:
			bounds=bounds.expand(corner)
		var gap:Rect2
		if offset.y<0:
			gap=Rect2(Vector2(bounds.end.x,maxf(0.0,bounds.position.y)),Vector2(-bounds.end.x,minf(old.size.y,bounds.end.y)-maxf(0.0,bounds.position.y)))
		elif offset.y>0:
			gap=Rect2(Vector2(old.size.x,maxf(0.0,bounds.position.y)),Vector2(bounds.position.x-old.size.x,minf(old.size.y,bounds.end.y)-maxf(0.0,bounds.position.y)))
		elif offset.x<0:
			gap=Rect2(Vector2(maxf(0.0,bounds.position.x),bounds.end.y),Vector2(minf(old.size.x,bounds.end.x)-maxf(0.0,bounds.position.x),-bounds.end.y))
		else:
			gap=Rect2(Vector2(maxf(0.0,bounds.position.x),old.size.y),Vector2(minf(old.size.x,bounds.end.x)-maxf(0.0,bounds.position.x),bounds.position.y-old.size.y))
		var seam_width:float=gap.size.x if offset.y!=0 else gap.size.y
		var unit:float=minf(old.size.x,bounds.size.x) if offset.y!=0 else minf(old.size.y,bounds.size.y)
		if gap.size.x>=0.0 and gap.size.y>=0.0 and seam_width<=unit*0.25 and gap.grow(0.45).has_point(foot):
			return true
	return false

## 清除携带身份，不影响其他状态。
func _clear_trail(state: Contact) -> void:
	state.trail=null
	state.trail_left=0
	state.trail_armed=false

## 仅当前接触回声配方的生命组件订阅真实扣血信号。
func _update_echo_listener(zombie: Zombie000Base, state: Contact, enabled: bool) -> void:
	var hp: HpComponentZombie = zombie.hp_component as HpComponentZombie
	if not is_instance_valid(hp):
		return
	if enabled:
		if not state.echo_callback.is_valid():
			state.echo_callback=_on_echo_damage.bind(zombie.get_instance_id())
			hp.combat_damage_resolved.connect(state.echo_callback)
	elif state.echo_callback.is_valid():
		if hp.combat_damage_resolved.is_connected(state.echo_callback):
			hp.combat_damage_resolved.disconnect(state.echo_callback)
		state.echo_callback=Callable()

## [param amount] 是实际承伤损失；回声语义位确保派生伤害不会再次转发。
func _on_echo_damage(amount: int, _cause: CombatHitScope.DeathCause, tags: int, id: int) -> void:
	if amount<=0 or (tags & CombatHitScope.HitTag.SAP_ECHO)!=0 or not _same_battle() \
			or not BattlePhasePolicy.execution_open(_game) or not _contacts.has(id):
		return
	var state: Contact = _contacts[id] # 致死回执仍可使用真实脚点。
	var zombie: Zombie000Base = state.target.get_ref() as Zombie000Base
	if not is_instance_valid(zombie) or zombie.is_hypno or not is_instance_valid(zombie.hp_component):
		return
	# 致死一击在原生生命事务之后报告，不能因死亡标记而丢掉实际承伤。
	if not zombie.hp_component.is_death and (not eligible(zombie,true) or zombie.negative_effects_suppressed()):
		return
	var cell: PlantCell = _ground_cell(zombie)
	var zone: Puddle = _puddles.get(cell.cell_id) if is_instance_valid(cell) else null
	if zone==null:
		return
	var echo: Coating = zone.exposure(zombie).echo
	if echo==null:
		return
	var damage: int = floori(amount*echo.recipe.echo_fraction) # 已确认实际扣血，不再乘施法者倍率。
	if damage<=0:
		return
	var event := EchoEvent.new()
	event.origin_id=id
	event.visual_origin=zombie.global_position
	event.visual_pitch=cell.get_global_rect().size
	event.amount=damage
	event.scope=CombatHitScope.for_area()
	event.scope.attacker_id=echo.source_id
	event.scope.hit_tags |= CombatHitScope.HitTag.SAP_ECHO
	event.scope.exclude_identity(id)
	var rows: Dictionary[int,Array] = {} # 同格及直接相邻树脂，非整个连通区域。
	for neighbor: PlantCell in _board.neighbors(cell,1):
		if not _valid_cell(neighbor) or not _puddles.has(neighbor.cell_id):
			continue
		var row: int = neighbor.combat_lane
		if not rows.has(row):
			var cells: Array[PlantCell] = [] # 相邻地表按行复用。
			rows[row]=cells
		rows[row].append(neighbor)
	var seen: Dictionary[int,bool] = {}
	seen[id]=true
	for row: int in rows:
		if row<0 or row>=_game.zombie_manager.all_zombies_2d.size():
			continue
		var candidates: Array[PlantCell]=rows[row] # 本次命中的实际相邻格。
		for target: Zombie000Base in _game.zombie_manager.all_zombies_2d[row]:
			if not eligible(target,true) or target.negative_effects_suppressed():
				continue
			var target_id: int=target.get_instance_id()
			if seen.has(target_id):
				continue
			var foot: PlantCell=BoardQueries.ground_cell_from(_board,target.global_position,row,candidates)
			if foot==null or _puddles[foot.cell_id].exposure(target).rate>=1.0:
				continue
			seen[target_id]=true
			event.targets.append(weakref(target))
	if not event.targets.is_empty():
		_echoes.append(event)
		set_physics_process(true)

## 原始生命事务结束后逐个兑现回声；同批护卫代伤共享去重。
func _drain_echoes() -> void:
	if _echoes.is_empty():
		return
	var batch: Array[EchoEvent]=_echoes # 本轮独立已确认事务。
	_echoes=[]
	for index: int in range(batch.size()):
		var event: EchoEvent=batch[index]
		while event.cursor<event.targets.size():
			if not _same_battle():
				return
			if not BattlePhasePolicy.execution_open(_game) or get_tree().paused:
				_echoes.append_array(batch.slice(index))
				return
			var target: Zombie000Base=event.targets[event.cursor].get_ref() as Zombie000Base
			event.cursor+=1
			if not eligible(target,true) or target.negative_effects_suppressed() or target.get_instance_id()==event.origin_id:
				continue
			var hp: HpComponentZombie=target.hp_component as HpComponentZombie # 原生防具、格挡、减伤及死亡路由。
			if not is_instance_valid(hp):
				continue
			var receipt: Dictionary={}
			hp.apply_hit(event.amount,BulletRegistry.AttackMode.Norm,true,false,true,1.0,0,-1,receipt,event.scope)
			var recipient: Character000Base=receipt.get("recipient") as Character000Base
			if int(receipt.get("actual_loss",0))>0 and is_instance_valid(recipient) and is_instance_valid(recipient.body):
				recipient.body.body_light()
				if is_instance_valid(_presentation):
					_presentation.emit_pulse(Visuals.Kind.ECHO,event.visual_origin,recipient.global_position,event.visual_pitch)

## 只撤销本管理器登记的来源。
func _release(state: Contact) -> void:
	var zombie: Zombie000Base=state.target.get_ref() as Zombie000Base if state.target!=null else null
	if is_instance_valid(zombie):
		if is_instance_valid(zombie.move_component) and state.rate<1.0:
			zombie.move_component.set_surface_slow_source(get_instance_id(),1.0)
		if is_instance_valid(zombie.hp_component) and state.vulnerability>0.0:
			zombie.hp_component.set_temporary_vulnerability_source(get_instance_id(),0.0)
		_update_echo_listener(zombie,state,false)
	state.rate=1.0
	state.vulnerability=0.0
	state.echo_callback=Callable()

## 移除地块唯一表现。
func _erase(id: StringName) -> void:
	var zone: Puddle=_puddles[id]
	_puddles.erase(id)
	for part: Node2D in [zone.visual,zone.front]:
		if is_instance_valid(part):
			part.queue_free()

## 换板、换阶段或战斗结束清理所有来源及待兑现事务。
func _clear() -> void:
	for state: Contact in _contacts.values():
		_release(state)
	_contacts.clear()
	_echoes.clear()
	if is_instance_valid(_presentation):
		_presentation.hide()
		_presentation.queue_free()
	_presentation=null
	for id: StringName in _puddles.keys():
		_erase(id)
	_clock=0.0

## 按需创建表现层；战斗规则与无显示模式完全共用。
func _ensure_presentation() -> void:
	if is_instance_valid(_presentation) or DisplayServer.get_name()=="headless":
		return
	_presentation=Visuals.new()
	_presentation.name=&"ResinPresentation"
	_presentation.setup(_game)
	add_child(_presentation)

func _exit_tree() -> void:
	for state: Contact in _contacts.values():
		_release(state)
	_contacts.clear()
	_echoes.clear()
	_puddles.clear()
