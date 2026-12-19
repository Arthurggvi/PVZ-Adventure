## 冥镰的格与路判定。从实时棋盘读布局，让斩痕与实际受击范围共享同一组格。
extends RefCounted

## 批量攻击和真实承伤入口。
const Hit = preload("res://scripts/adventure/skills/unemployed_reaper_hit.gd")

## 返回 [param board] 当前有实格的中央至多三条攻击路，偶数路时取偏上方的一组。
static func middle_lanes(board: BoardRuntime) -> Array[int]:
	var lanes: Array[int] = [] # 仅考虑至少留有一个实际地块的攻击路。
	for lane: int in board.extent.x: # 逻辑行序由当前布局决定。
		for cell: PlantCell in board.row_cells(lane): # 兼容移动平台映射到的当前战斗路。
			if is_instance_valid(cell) and CharacterSkillTargetQuery.is_live_grid_cell(board, cell):
				lanes.append(lane)
				break
	@warning_ignore("integer_division")
	var first: int = maxi(0, (lanes.size() - 3) / 2) # 偶数布局取更靠上的那组三路。
	return lanes.slice(first, first + 3)

## 返回 [param board] 中 [param lane] 当前仍可承载横斩的实格。
static func active_row(board: BoardRuntime, lane: int) -> Array[PlantCell]:
	var cells: Array[PlantCell] = [] # 同步跳过拆除、隐藏或切换身份的格。
	for cell: PlantCell in board.row_cells(lane): # 每行只处理本行的真实登记。
		if is_instance_valid(cell) and CharacterSkillTargetQuery.is_live_grid_cell(board, cell):
			cells.append(cell)
	return cells

## 在 [param context] 的 [param rows] 内横斩；普通僵尸以原生攻击路与横向范围判定，僵王读真实受击框。
## [param cells] 供僵王实际受击形状查询，[param battle] 保留结算事件边界。
## [param damage] 和 [param burn_seconds] 为本次等级参数。
static func strike_rows(context: CharacterSkillContext, battle: RepeaterShotContext,
		rows: Dictionary[int, Rect2], cells: Array[PlantCell], damage: int, burn_seconds: float) -> void:
	var scope := CombatHitScope.new() # 单次横斩每个真实承伤身份只处理一次。
	var receipt: Dictionary = {} # 所有单位复用同一回执。
	for target: Character000Base in context.hostile_targets(): # 以真正触地时的目标为准。
		if not battle.is_active():
			return
		if not is_instance_valid(target) or not CharacterSkillTargetQuery.is_valid_hostile(context, target):
			continue
		var covered: bool = false # 普通目标按路，巨大目标则按实际受击形状。
		if target is ZB000Base:
			covered = CombatExplosion.overlaps_grid_hurtbox(target, cells, true)
		else:
			var span: Rect2 = rows.get(target.lane, Rect2()) # 同一路的连续横扫不会漏过两格之间的缝。
			var x: float = target.global_position.x # 普通僵尸的画面脚点经原生行归属确认。
			covered = span.has_area() and x >= span.position.x and x <= span.end.x
		if covered:
			Hit.apply(battle, target, damage, burn_seconds, scope, receipt, 0.5)

## 从 [param context] 的 [param targets] 里锁定最靠屋子且能实际落格的敌人。
## 返回落点同列至多三格；边缘把范围移向棋盘内。无可用目标时返回空。
static func lock_vertical(context: CharacterSkillContext, targets: Array[Character000Base]) -> Array[PlantCell]:
	var board: BoardRuntime = context.board # 与真实受击共用正式棋盘映射。
	var center: PlantCell # 当前离屋子最近的合法落点。
	var nearest: float = INF # 以世界 X 比较进攻位置。
	for target: Character000Base in targets: # 目标由正式登记提供，已排除友军、死亡及关闭受击框的单位。
		var cell: PlantCell = CharacterSkillTargetQuery.grid_target_cell(board, target) # 普通目标由真实所在行与格子决定落点。
		if cell == null and target is ZB000Base:
			cell = _boss_vertical_anchor(board, target)
		if cell == null:
			continue
		var x: float = CharacterSkillTargetQuery.grid_target_point(target).x # 受击框中心在盘外时，用真实相交格比较。
		if target is ZB000Base:
			x = minf(x, cell.get_global_rect().get_center().x)
		if x < nearest:
			nearest = x
			center = cell
	var cells: Array[PlantCell] = [] # 同一列内的实格，空洞不参与伤害。
	if center == null:
		return cells
	var from_row: int = clampi(center.row_col.x - 1, 0, maxi(0, board.extent.x - 3)) # 短棋盘或边线优先保住锁定格。
	for row: int in range(from_row, from_row + 3): # 从合法范围首行向下取同列实格。
		var cell: PlantCell = board.cell_at(Vector2i(row, center.row_col.y)) # 缺格不补造受击节点。
		if CharacterSkillTargetQuery.is_live_grid_cell(board, cell):
			cells.append(cell)
	return cells

## 当 [param boss] 的中心在 [param board] 盘外时，取最靠屋子的真实受击框相交格。
static func _boss_vertical_anchor(board: BoardRuntime, boss: ZB000Base) -> PlantCell:
	var anchor: PlantCell # 没有受击部分进入实格时保持为空。
	var closest: float = INF # 只遍历一次实际存在的格。
	for cell: PlantCell in board.cells(): # 只从当前实格中找真正相交的落点。
		if not CharacterSkillTargetQuery.is_live_grid_cell(board, cell):
			continue
		var x: float = cell.get_global_rect().get_center().x # 盘面上从左到右进攻优先级递减。
		if x < closest and CombatExplosion.overlaps_grid_hurtbox(boss, [cell], true):
			closest = x
			anchor = cell
	return anchor

## 在 [param context] 的 [param cells] 中对敌人结算 [param damage]，返回是否真实受击。
## [param battle] 提供落刀的阶段门禁。[param targets] 为锁定时的同一份目标名单；不附带灼烧。
static func strike_cells(context: CharacterSkillContext, battle: RepeaterShotContext, cells: Array[PlantCell],
		targets: Array[Character000Base], damage: int) -> bool:
	var scope := CombatHitScope.new() # 周期切口内的代伤去重。
	var receipt: Dictionary = {} # 供同一次切割复用。
	var cut: bool = false # 实际血池损失决定短斩的音效强度。
	for target: Character000Base in targets: # 复用锁定名单并逐个复核，避免二次读取全部敌人。
		if not battle.is_active():
			break
		if not is_instance_valid(target) or not CharacterSkillTargetQuery.is_valid_hostile(context, target):
			continue
		var covered: bool = cells.has(CharacterSkillTargetQuery.grid_target_cell(context.board, target)) # 普通目标沿真实种植格切割。
		if target is ZB000Base and not covered:
			covered = CombatExplosion.overlaps_grid_hurtbox(target, cells, true)
		if covered:
			cut = Hit.apply(battle, target, damage, 0.0, scope, receipt) or cut
	return cut
