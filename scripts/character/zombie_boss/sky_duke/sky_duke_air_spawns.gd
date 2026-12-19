## 苍穹公爵的飞行兵种出场位置和强制停靠。伤害与单位行为由原生工厂维护。
extends RefCounted

## 编队及全力进攻均使用正式战斗机僵尸。
const FIGHTER := CharacterRegistry.ZombieType.Z034Fighter
## 三行仲裁者复用既有碾压、减伤和坠毁。
const ARBITER := CharacterRegistry.ZombieType.Z038ArbiterX
## 转场和强化编队召入的原生地面炮塔。
const TURRET := CharacterRegistry.ZombieType.Z039CannonTurret
## 空袭运输舰在远方发射接近结束时进入本局的近空。
const SupportTimeline := preload("res://scripts/character/zombie_boss/sky_duke/sky_duke_air_support_timeline.gd")
## 定点召唤的战斗机和开场仲裁者从第 4 列起部署，对应零起始列号 3。
const FIRST_UNPROTECTED_COLUMN := 3
## A11 交给花园飞艇的真弹体入口。
const A11_LANES := 2
## 发令先让玩家看清横线，再让由右向左的实弹逐次点火。
const FIRE_FIRST_IGNITION := 0.24
## 相邻攻击路的点火间隔，单位为战斗秒。
const FIRE_IGNITION_GAP := 0.13
## 第一架仲裁者在首弹点火后闪现，第二架与后续弹接续。
const FIRE_ARBITER_DELAY := 0.33
const FIRE_ARBITER_GAP := 0.19


## 用 [param game] 登记每路一架战斗机。
## [param tier] 为遭遇的等阶覆盖，返回成功召唤的单位数。
static func opening_fighters(game: MainGameManager,tier: StringName,caster: ZB000Base=null) -> int:
	var manager: ZombieManager = game.zombie_manager # 敌方计数与绘制继承正式工厂。
	var count := 0 # 入场号令实际生成的单位。
	for lane: int in manager.all_zombie_rows.size(): # 每路都走普通战斗机的行入口。
		if caster!=null and count>=caster.skill_int("opening_fighters",manager.all_zombie_rows.size()):
			break
		if manager.is_lane_open(lane) and _allowed(caster,manager,FIGHTER,tier) and manager.create_skill_zombie(FIGHTER,lane,_entry_x(manager,lane),tier)!=null:
			count += 1
	return count


## 从 [param game] 第 4 列起的有效偶数列用 [param random] 各选一个开场落位，由右向左返回目标格。
static func opening_arbiter_cells(game: MainGameManager, random: RandomNumberGenerator) -> Array[PlantCell]:
	var columns: Dictionary[int, Array] = _columns(game.board, 0, FIRST_UNPROTECTED_COLUMN) # 浮台纵向移动不会改变逻辑列。
	var indices: Array[int] = [] # 由右到左跟随领机尾流。
	indices.assign(columns.keys())
	indices.sort()
	indices.reverse()
	var targets: Array[PlantCell] = [] # 每个合法偶数列最多选一格。
	for column: int in indices: # 只遍历保护区外的偶数列。
		var open_cells: Array = columns[column].filter(func(cell: PlantCell) -> bool:
			return game.zombie_manager.is_lane_open(cell.combat_lane)) # 只从当下可用的攻防行选择。
		if not open_cells.is_empty():
			targets.append(_choose(open_cells, random))
	return targets


## 领机过后在 [param cell] 登记一架真实仲裁者，[param tier] 沿用本次遭遇覆盖。
static func deploy_opening_arbiter(game: MainGameManager,cell: PlantCell,tier: StringName,caster: ZB000Base=null) -> bool:
	tier=_heavy_tier(caster,tier)
	return _allowed(caster,game.zombie_manager,ARBITER,tier) and game.zombie_manager.create_skill_zombie(ARBITER, cell.combat_lane,
		cell.get_global_rect().get_center().x, tier, null, _prepare_opening_arbiter) != null


## [param unit] 在入树前绑定开场俯冲。其它召唤和自然刷新的仲裁者使用原入口。
static func _prepare_opening_arbiter(unit: Zombie000Base) -> void:
	(unit as Zombie038ArbiterX).prepare_sky_duke_entry()


## 在 [param game] 从第 4 列起按奇偶 [param parity] 抽取最多 [param count] 个不同列的真实出生点。
## [param random] 固定本波抽样，[param tier] 沿用遭遇覆盖，[param caster] 提供可选的召唤许可，返回实际登记数。
static func fighters(game: MainGameManager,parity: int,count: int,random: RandomNumberGenerator,tier: StringName,caster: ZB000Base=null) -> int:
	var columns: Dictionary[int, Array] = _columns(game.board, parity, FIRST_UNPROTECTED_COLUMN) # 仅对保护区外的候选分列抽样。
	var available: Array = columns.keys() # 每次成功抽取后从本波的列池移除。
	var spawned := 0 # 工厂可能因全场名额等原因拒绝个别召唤。
	for index: int in mini(count, available.size()): # 顺序不改变偶、奇、偶、奇的波次归属。
		var column: int = available.pop_at(random.randi_range(0, available.size() - 1)) # 同波不重复列。
		var cell: PlantCell = _choose(columns[column], random) # 浮台跨行后使用当前攻击行。
		if _allowed(caster,game.zombie_manager,FIGHTER,tier) and _spawn_at_cell(game.zombie_manager,FIGHTER,cell,tier):
			spawned += 1
	return spawned


## 在 [param game] 正数第七列、倒数第六列的首末行分别登记运输舰。
## 两列由远及近错峰入场，同列下层先行，空位也按指定行高部署。
static func transports(game: MainGameManager,caster: ZB000Base=null) -> int:
	var board: BoardRuntime = game.board # 逻辑列号包含浮台和缺格。
	var columns: Dictionary[int, Array] = _columns(board, -1) # -1 收集全部列的稳定 X 锚点。
	var last: int = game.zombie_manager.all_zombie_rows.size() - 1 # 最后一条进攻线的零起始编号。
	var count := 0 # 四个停靠点中实际获准的原生舰体。
	for column: int in [6, board.extent.y - 6]: # 第七列和倒数第六列。
		var cells: Array = columns.get(column, []) # 该列任意有效格均可提供世界 X 及格距。
		if cells.is_empty():
			continue
		var reference: PlantCell = cells[0] # 通道保持在指定列，纵向由实际攻击行提供。
		var center_x: float = reference.get_global_rect().get_center().x # 浮台只改变进攻行和 Y。
		var pitch: float = board.local_pitch(reference).x # 舰体仍然采用原定四格比例。
		var approach_delay: float = SupportTimeline.REAL_ENTRY - (0.36 if column == 6 else 0.58) # 舰体破云先后错开，延续第一轮升空。
		for lane: int in [last, 0]: # 最低一架先下降，顶部一架随后进来。
			var delay: float = approach_delay + (0.44 if lane == 0 else 0.0) # 交错切入飞弹波次留下的空隙。
			if caster!=null and count>=caster.skill_int("transports",4):
				return count
			var tier: StringName = _heavy_tier(caster, caster.encounter_summon_tier(&"")) if caster != null else &"" # 定点舰也使用遭遇等阶。
			if _allowed(caster,game.zombie_manager,CharacterRegistry.ZombieType.Z040TransportAirship,tier) and game.zombie_manager.create_skill_transport_airship(lane,center_x,pitch,delay,tier)!=null:
				count += 1
	return count


## 在 [param game] 每条开放的路额外调一辆炮车，[param tier] 沿用本次遭遇。返回成功数。
static func turrets(game: MainGameManager,tier: StringName,caster: ZB000Base=null) -> int:
	tier=_heavy_tier(caster,tier)
	var manager: ZombieManager = game.zombie_manager # 保留原地形和在场名额校验。
	var count := 0 # 已登记的真实炮塔数。
	for lane: int in manager.all_zombie_rows.size(): # 每条路线最多提交一次调度。
		if caster!=null and count>=caster.skill_int("turrets",manager.all_zombie_rows.size()):
			break
		if manager.is_lane_open(lane) and _allowed(caster,manager,TURRET,tier) and manager.create_skill_zombie(TURRET,lane,_entry_x(manager,lane),
				tier, null, Callable(), {}, true) != null:
			count += 1
	return count


## 由 [param random] 从 [param game] 随机选路发射 A11。
## [param launcher] 只负责伤害来源，[param tier] 沿用遭遇覆盖。
## [param strong] 改发三枚并在偶数路部署仲裁者；默认两枚及中路仲裁者。
static func fire_now(game: MainGameManager, launcher: ZB000Base, random: RandomNumberGenerator, tier: StringName,
		strong: bool) -> int:
	var manager: ZombieManager = game.zombie_manager # 使用固定进攻线，不跟随上下移动的近邻浮台。
	var lanes: Array[int] = [] # 候选是尚未关闭的攻击行。
	for lane: int in manager.all_zombie_rows.size(): # 每行至多被抽取一次。
		if manager.is_lane_open(lane):
			lanes.append(lane)
	var board_edge: float = BoardQueries.bounds(game.board.cells()).end.x # 在最右地块外点火。
	var count := 0 # 成功生成的实弹与仲裁者。
	var shots: int = launcher.skill_int("missiles",A11_LANES+int(strong)) # 二阶段增加一枚，仍然每路最多一枚。
	for index: int in mini(shots, lanes.size()): # 无放回抽样。
		var lane: int = lanes.pop_at(random.randi_range(0, lanes.size() - 1)) # 选择一条当下可用的路。
		var spawn: Vector2 = manager.all_zombie_rows[lane].zombie_create_position.global_position # 行脚点用于确定水平弹道。
		var muzzle := Vector2(minf(spawn.x, board_edge + 98.0), spawn.y - 39.0) # 弹头从右侧进入该行实际受击高度。
		if game.launch_a11_missile(lane, muzzle, false, launcher,
				FIRE_FIRST_IGNITION + index * FIRE_IGNITION_GAP) != null:
			count += 1
	var middle: int = floori(manager.all_zombie_rows.size() * 0.5) # 准确使用中路。
	var serial := 0 # 各次闪现的延迟和横向位置依次错开。
	var viewport: Viewport = game.get_viewport() # 把落点选在镜头内的同一条战斗行。
	var view: Rect2 = viewport.get_visible_rect() # 视口边缘可能还有黑边或场地相机位移。
	var from_view: Transform2D = (viewport.get_global_canvas_transform() * viewport.get_canvas_transform()).affine_inverse()
	for lane: int in manager.all_zombie_rows.size(): # 二阶段按玩家看到的 2、4 等偶数路。
		var selected: bool = lane % 2 == 1 if strong else lane == middle # 两阶段互用各自分路规则。
		if not selected or not manager.is_lane_open(lane):
			continue
		var point: Vector2 = from_view * (view.position + view.size * Vector2(0.79 - 0.065 * serial, 0.5)) # 把两架的实体落点分开。
		var prepare: Callable = _prepare_fire_arbiter.bind(FIRE_ARBITER_DELAY + serial * FIRE_ARBITER_GAP) # 和本批 A11 使用同一命令时钟。
		var heavy: StringName=_heavy_tier(launcher,tier)
		if _allowed(launcher,manager,ARBITER,heavy) and manager.create_skill_zombie(ARBITER,lane,point.x,heavy,null,prepare)!=null:
			count += 1
			serial += 1
	return count


## [param unit] 在固定行高接受 [param delay] 秒后的闪现。
static func _prepare_fire_arbiter(unit: Zombie000Base, delay: float) -> void:
	(unit as Zombie038ArbiterX).prepare_sky_duke_flash(delay)


## 在 [param cell] 的当前投影行和格心部署 [param kind]。[param tier] 沿用已有等阶。
static func _spawn_at_cell(manager: ZombieManager, kind: CharacterRegistry.ZombieType, cell: PlantCell, tier: StringName) -> bool:
	return manager.create_skill_zombie(kind, cell.combat_lane, cell.get_global_rect().get_center().x, tier) != null


## 返回 [param manager] 的 [param lane] 原生行出生点横坐标。
static func _entry_x(manager: ZombieManager, lane: int) -> float:
	return manager.all_zombie_rows[lane].zombie_create_position.global_position.x


## 按 [param board] 稳定列归集现存格。[param parity] 使用一起始奇偶编号，-1 表示不筛奇偶。
## [param first_column] 是可纳入的最小零起始列号。
static func _columns(board: BoardRuntime, parity: int, first_column: int = 0) -> Dictionary[int, Array]:
	var columns: Dictionary[int, Array] = {} # 同一列的格子拥有共同的世界横坐标。
	for cell: PlantCell in board.cells(): # 不能在缺失、隐藏或刚移除的地块定锚。
		var column: int = cell.row_col.y # 零起始逻辑列。
		if column < first_column or (parity >= 0 and (column + 1) % 2 != parity) \
				or not cell.is_visible_in_tree() or board.cell_by_id(cell.cell_id) != cell:
			continue
		if not columns.has(column):
			columns[column] = []
		columns[column].append(cell)
	return columns


## 从同一列的 [param candidates] 用本局的 [param random] 等权选择一个甲板格。
static func _choose(candidates: Array, random: RandomNumberGenerator) -> PlantCell:
	return candidates[random.randi_range(0, candidates.size() - 1)]

## [param caster] 可选遭遇来源，[param tier] 普通援军等阶。重型援军低一阶，原冒险不改。
static func _heavy_tier(caster: ZB000Base,tier: StringName) -> StringName:
	if caster==null or caster.encounter_tuning==null:
		return tier
	var tiers: Array[StringName]=AdventureZombieTierCatalog.tier_ids()
	return tiers[maxi(0,tiers.find(tier)-1)]

## [param caster] 本体，[param manager] 原生登记，[param species] 物种，[param tier] 实际等阶。
static func _allowed(caster: ZB000Base,manager: ZombieManager,species: int,tier: StringName) -> bool:
	if caster==null or caster.encounter_tuning==null:
		return true
	if species==ARBITER:
		var count: int=0
		for unit: Zombie000Base in manager.all_zombies_1d:
			if is_instance_valid(unit) and not unit.is_death and not unit.is_hypno and unit.zombie_type==ARBITER:
				count+=1
		if count>=caster.skill_int("arbiter_limit",6):
			return false
	return caster.admits_skill_summon(manager,species,tier)
