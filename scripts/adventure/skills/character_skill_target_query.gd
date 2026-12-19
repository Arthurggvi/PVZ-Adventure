## 主动技能的敌方目标读取门面；重用 ZombieManager 的登记，不重新维护名单。
extends RefCounted
class_name CharacterSkillTargetQuery

## 读取 [param context] 当前棋盘全部存活植物。一个实体跨多个地块登记时仍只返回一次。
static func friendly_plants(context: CharacterSkillContext) -> Array[Plant000Base]:
	var results: Array[Plant000Base] = [] # 只拷贝本次施放需要的节点引用。
	if context == null or not context.is_active():
		return results
	var seen: Dictionary[int, bool] = {} # 多格单位和伴生植物统一按真实实例去重。
	for cell: PlantCell in context.board.cells(): # 以当前棋盘为准，包含移动平台。
		if not is_instance_valid(cell) or cell.is_queued_for_deletion():
			continue
		for plant: Plant000Base in cell.living_plants(): # 占位层与伴生层由种植格合并。
			var identity: int = plant.get_instance_id() # 多格植物共用同一血池。
			if not seen.has(identity):
				seen[identity] = true
				results.append(plant)
	return results

## [param context] 必须仍属于有效战局；[param bosses] 和 [param structures] 控制敌人类别。
## 仅在施放时生成快照。[param require_hurt_box] 为 true 时要求受击框开放。
static func all_hostiles(context: CharacterSkillContext,
		bosses: bool = true, structures: bool = false, require_hurt_box: bool = true) -> Array[Character000Base]:
	var results: Array[Character000Base] = [] # 单次施放的去重目标。
	if context == null or not context.is_active():
		return results
	var manager: ZombieManager = context.game.zombie_manager # 当前战场权威敌人注册。
	var seen: Dictionary[int, bool] = {} # 同个实体跨行登记时也不能重复结算。
	for row: Array in manager.all_zombies_2d: # 只读取当前行的快照，不修改管理器数组。
		for zombie: Zombie000Base in row.duplicate():
			_append(context, zombie, seen, results, require_hurt_box)
	if bosses:
		for boss: ZB000Base in manager.get_living_bosses(): # Boss 不属于普通僵尸行。
			_append(context, boss, seen, results, require_hurt_box)
	if structures:
		for structure: Node in context.game.get_tree().get_nodes_in_group(EnemyStructureBase.GROUP):
			_append(context, structure as Character000Base, seen, results, require_hurt_box)
	return results

## [param context] 是本局身份，[param candidate] 是待检实体；[param seen] 避免同击重复命中。
## [param results] 只追加敌方实体。[param require_hurt_box] 控制是否检查受击框。
static func _append(context: CharacterSkillContext, candidate: Character000Base,
		seen: Dictionary[int, bool], results: Array[Character000Base], require_hurt_box: bool) -> void:
	if not is_valid_hostile(context, candidate, require_hurt_box):
		return
	var identity: int = candidate.get_instance_id() # 复生是新实例，不与旧实体混淆。
	if not seen.has(identity):
		seen[identity] = true
		results.append(candidate)

## [param context] 必须有效。[param target] 仍属本局敌方且存活；[param require_hurt_box] 控制是否要求可受击。
static func is_valid_hostile(context: CharacterSkillContext, target: Character000Base,
		require_hurt_box: bool = true) -> bool:
	return is_valid_unit(context, target, require_hurt_box) and (not target is Zombie000Base or not target.is_hypno)

## 校验 [param context] 中仍在正式参战的 [param target]，保留其阵营。
## [param require_hurt_box] 为 true 时要求受击框已开放。
static func is_valid_unit(context: CharacterSkillContext, target: Character000Base,
		require_hurt_box: bool = true) -> bool:
	if context == null or not context.is_active() or not is_instance_valid(target) \
			or target.is_queued_for_deletion() or target.is_death or not target.is_inside_tree() \
			or not context.game.is_ancestor_of(target) \
			or target.character_init_type != Character000Base.E_CharacterInitType.IsNorm:
		return false
	return not require_hurt_box or (is_instance_valid(target.hurt_box_component) and target.hurt_box_component.can_be_hit())

## 返回 [param context] 已登记且受击框开放的魅惑单位，供明确作用双方的技能使用。
static func allied_zombies(context: CharacterSkillContext) -> Array[Zombie000Base]:
	var results: Array[Zombie000Base] = [] # 不把临时展示或已离场的同阵营单位带入技能。
	if context == null or not context.is_active():
		return results
	for zombie: Zombie000Base in context.game.zombie_manager.all_zombies_be_hypno: # 管理器持有真实阵营名单。
		if is_valid_unit(context, zombie) and zombie.is_hypno:
			results.append(zombie)
	return results

## 返回 [param target] 的索敌位置。普通僵尸用脚点，僵王和设施用真实受击框。
static func grid_target_point(target: Character000Base) -> Vector2:
	return target.global_position if target is Zombie000Base else ElectricPeaFlightQuery.target_position(target)

## 返回 [param target] 在 [param board] 上实际命中的格子。盘外或棋盘空洞返回空。
static func grid_target_cell(board: BoardRuntime, target: Character000Base) -> PlantCell:
	var point: Vector2 = grid_target_point(target) # 空中普通僵尸仍按所属地面行落格。
	var cell: PlantCell = board.cell_at_ground_point(point, target.lane) if target is Zombie000Base else board.pick_cell(point)
	return cell if is_live_grid_cell(board, cell) else null

## 判断 [param cell] 是否仍是 [param board] 当前可见且已登记的物理地块。
static func is_live_grid_cell(board: BoardRuntime, cell: PlantCell) -> bool:
	return is_instance_valid(cell) and not cell.is_queued_for_deletion() and cell.is_visible_in_tree() \
		and cell.board == board and board.cell_by_id(cell.cell_id) == cell \
		and cell.size.x > 0.0 and cell.size.y > 0.0

## 返回 [param board] 以 [param center] 为中心、逻辑半径为 [param radius] 的方格集合。
## 缺格或已拆除位置不参与覆盖。
static func grid_footprint(board: BoardRuntime, center: PlantCell, radius: int = 1) -> Array[PlantCell]:
	var cells: Array[PlantCell] = [] # 无中心时取消整次落点，不向邻格吸附。
	if not is_live_grid_cell(board, center):
		return cells
	for row: int in range(-radius, radius + 1): # 规则棋盘和稀疏棋盘都使用实际逻辑地址。
		for column: int in range(-radius, radius + 1): # 包含实际存在的斜邻格。
			var cell: PlantCell = board.cell_at(center.row_col + Vector2i(row, column)) # 无效格不吞并成包围盒。
			if is_live_grid_cell(board, cell):
				cells.append(cell)
	return cells

## [param context] 和 [param target] 必须有效且目标允许接收负面状态。
static func can_receive_negative(context: CharacterSkillContext, target: Character000Base) -> bool:
	return is_valid_hostile(context, target) and target.can_receive_negative_effects()

## [param complete_freeze] 需要真正完全冻结时校验物种额外免疫。
## Boss 和设施默认拒绝寒冷，不允许新技能绕过它们的受击窗口和行为树。
static func can_receive_cold(context: CharacterSkillContext,
		target: Character000Base, complete_freeze: bool = true) -> bool:
	return can_receive_negative(context, target) and target.can_receive_cold() \
		and (not complete_freeze or target.can_cold_freeze())
