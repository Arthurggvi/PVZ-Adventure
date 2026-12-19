## 炮塔导弹共用的弹体资源、基础伤害与四格锁定规则。
extends RefCounted

## 原炮塔导弹，保留原有的受击框、追踪、预警和爆炸逻辑。
const Targets = preload("res://scripts/battle/combat_target_query.gd")
const FactionRules = preload("res://scripts/battle/combat_relations.gd")
const MISSILE_SCENE: PackedScene = preload("res://scenes/bullet/cannon_turret_missile.tscn")
## 原炮塔导弹对命中范围内每株植物的默认基础伤害。
const DEFAULT_DAMAGE: int = 1000


## 同一时刻读取的实际合法方块，保留炮塔优先攻击植物的分组。
class TargetGroups:
	## 至少一格有活植物的完整 2×2 方块。
	var planted: Array[Array] = []
	## 没有活植物时仍可锁定的完整 2×2 方块。
	var vacant: Array[Array] = []


## 枚举 [param game] 中可锁定的双行双列；只允许同平台且仍可见、攻击行开启的真实格。
## 按植物占用分别返回候选。保留稳定格对象，平台平移后仍可由导弹继续跟踪。
static func collect_targets(game: MainGameManager, side: int = FactionRules.Side.HOSTILE, source_id: int = 0) -> TargetGroups:
	var board: BoardRuntime = game.board # 本战局的权威格地址。
	var result := TargetGroups.new() # 两组均可为空，例如狭窄棋盘或部分平台已失效。
	var occupied: Dictionary[StringName, bool] = {} # Reuse each cell result across overlapping candidate footprints.
	for origin: PlantCell in board.cells(): # 每个方块按起始逻辑地址只枚举一次。
		if not is_instance_valid(origin) or origin.board_definition == null:
			continue
		var address: Vector2i = origin.row_col # X 为逻辑行，Y 为逻辑列。
		var surface: StringName = origin.board_definition.surface_id # 独立运动的平台不能拼成同一方块。
		var cells: Array[PlantCell] = [origin, board.cell_at(address + Vector2i(0, 1)),
			board.cell_at(address + Vector2i(1, 0)), board.cell_at(address + Vector2i(1, 1))] # 同平台候选的四格。
		if not cells.all(func(cell: PlantCell) -> bool: # 每格必须仍处于实际战场。
			return is_instance_valid(cell) and not cell.is_queued_for_deletion() \
				and cell.is_visible_in_tree() and cell.board_definition != null \
				and cell.board_definition.surface_id == surface \
				and game.zombie_manager.is_lane_open(cell.combat_lane)):
			continue
		var has_target: bool = false
		for cell: PlantCell in cells:
			if not occupied.has(cell.cell_id):
				var single: Array[PlantCell] = [cell]
				occupied[cell.cell_id] = not Targets.areas_in_cells(game, single, side, source_id).is_empty()
			if occupied[cell.cell_id]:
				has_target = true
				break
		if has_target:
			result.planted.append(cells)
		else:
			result.vacant.append(cells)
	return result


## 返回 [param game] 内每格受到的在途锁定次数；被拦截或已处置的导弹自行退出统计。
static func collect_pressure(game: MainGameManager, side: int = FactionRules.Side.HOSTILE) -> Dictionary[StringName, int]:
	var pressure: Dictionary[StringName, int] = {} # 稳定格 ID 到在途锁定数。
	for missile: CannonTurretMissile in ProjectileRuntime.select_native(game.bullets, CannonTurretMissile):
		if missile.combat_faction() == side:
			missile.collect_target_pressure(pressure)
	return pressure


## 从 [param candidates] 中选择与 [param pressure] 重叠最少的四格。
## [param random] 为 null 时使用原炮塔的全局抽样；相同压力的候选等概率。无候选返回空数组。
static func pick_target(candidates: Array[Array], pressure: Dictionary[StringName, int],
		random: RandomNumberGenerator = null) -> Array[PlantCell]:
	var choices: Array[Array] = [] # 压力相同的最小值候选。
	var lowest: int = 2147483647 # 首个合法方块一定可以建立初始最低值。
	for cells: Array in candidates: # 每个候选四格权重相同。
		var overlap: int = 0 # 四个稳定格 ID 上的重叠次数之和。
		for cell: PlantCell in cells: # 平移不改变稳定标识。
			overlap += pressure.get(cell.cell_id, 0)
		if overlap < lowest:
			lowest = overlap
			choices.clear()
		if overlap == lowest:
			choices.append(cells)
	if choices.is_empty():
		return []
	return choices.pick_random() if random == null else choices[random.randi_range(0, choices.size() - 1)]
