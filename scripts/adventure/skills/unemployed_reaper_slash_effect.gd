## 两种冥镰裂地共用等级数据和演出，只选择本次实际落点的方向。
extends CharacterSkillEffect

## 选择保留原刀锋几何或切换中央三路的实际范围。
enum StrikeAxis { VERTICAL, HORIZONTAL }

## 从刷怪侧向内数第三列，逻辑地址从零起算。
const COLUMN_FROM_RIGHT: int = 3
## 两个方向共用的斩击节点。
const Slash = preload("res://scripts/adventure/skills/unemployed_reaper_slash.gd")
## 两个方向共用的战场入口。
const Hit = preload("res://scripts/adventure/skills/unemployed_reaper_hit.gd")
## 共用实格范围查询。
const ReaperArea = preload("res://scripts/adventure/skills/unemployed_reaper_area.gd")

## 本技能资源的斩击方向。旧竖斩资源默认保留原范围。
@export var axis: StrikeAxis = StrikeAxis.VERTICAL

## 按 [param rank] 显示基础伤害、灼烧与实际命中范围。
func rank_description(rank: int) -> String:
	var coverage: String = "沿倒数第三列的原有斜刀锋" if axis == StrikeAxis.VERTICAL else "横贯棋盘中央三路" # 表现与范围分别说明。
	var boss: String = "对僵王的切伤减半。" if axis == StrikeAxis.HORIZONTAL else "" # 只有横斩使用专门的基础伤害倍率。
	return "%s发动巨大斩击，造成 %d 点基础伤害，使实际承伤者灼烧 %s 秒。%s开战时进入冷却。" % [
		coverage, _damage(rank), String.num(_burn_seconds(rank), 2).trim_suffix(".0"), boss]

## 返回 [param rank] 的基础伤害与灼烧游戏秒。
func rank_metrics(rank: int) -> Dictionary[String, String]:
	return {"伤害": str(_damage(rank)), "灼烧": "%ss" % String.num(_burn_seconds(rank), 2).trim_suffix(".0")}

## [param context] 必须属于可施放战斗，且有相应方向的实际落点。
func can_execute(context: CharacterSkillContext) -> bool:
	if Hit.visual_host(context) == null:
		return false
	if axis == StrikeAxis.VERTICAL:
		return not _column_cells(context.board).is_empty()
	return not ReaperArea.middle_lanes(context.board).is_empty()

## 为 [param context] 启动本次斩击。预判空地也是已释放的有效技能。
func execute(context: CharacterSkillContext) -> bool:
	var host: Node2D = Hit.visual_host(context) # 离场或结算后无权挂载新演出。
	if host == null:
		return false
	var battle: RepeaterShotContext = context.state_source() # 延时刀锋与附加灼烧共用同一战场身份。
	if battle == null:
		return false
	var cells: Array[PlantCell] = [] # 纵斩使用原刀锋对应的实际逻辑列。
	var lanes: Array[int] = [] # 横斩只锁定攻击路，接触点再找当时的实格。
	if axis == StrikeAxis.VERTICAL:
		cells = _column_cells(context.board)
	else:
		lanes = ReaperArea.middle_lanes(context.board)
	if cells.is_empty() and lanes.is_empty():
		return false
	var slash: Script = load("res://scripts/adventure/skills/city_life/moi_slash.gd") if context.outfit_id() == EquipmentCatalog.MOI_COURIER else Slash # 共用投影与伤害。
	host.add_child(slash.new(battle, context, cells, _damage(context.rank), _burn_seconds(context.rank), lanes))
	return true

## 从 [param board] 读取真实存在的目标列，保留原刀锋在稀疏棋盘上的定位。
static func _column_cells(board: BoardRuntime) -> Array[PlantCell]:
	var cells: Array[PlantCell] = [] # 实格以原逻辑行序提供基础定位。
	var column: int = board.extent.y - COLUMN_FROM_RIGHT # 只计算倒数第三列。
	if column < 0:
		return cells
	for lane: int in range(board.extent.x): # 每个原有逻辑行最多一个格。
		var cell: PlantCell = board.cell_at(Vector2i(lane, column)) # 沿用原落点，缺格不补。
		if is_instance_valid(cell) and cell.is_visible_in_tree():
			cells.append(cell)
	return cells

## 返回 [param rank] 的单次落斩基础伤害。
static func _damage(rank: int) -> int:
	return roundi(CharacterSkillRoster.rank_value(3000.0, 7000.0, rank))

## 返回 [param rank] 的灼烧游戏秒。
static func _burn_seconds(rank: int) -> float:
	return CharacterSkillRoster.rank_value(2.0, 12.0, rank)
