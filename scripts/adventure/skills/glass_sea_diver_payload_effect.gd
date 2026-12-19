## 潜水员两项新增主动：只配置友方结算与等级，表现直接引用明灯原生素材和节点。
extends CharacterSkillEffect

## 独立技能资源的类型。
enum Mode { RODS, ANCHOR }
## 本资源的主动类型。
@export var mode: Mode = Mode.RODS
## 本次原生落物演出的战场宿主。
const Payload = preload("res://scripts/adventure/skills/glass_sea_diver_payload.gd")

## [param rank] 的独立灯条数量，取整。
static func rod_count(rank: int) -> int:
	return roundi(CharacterSkillRoster.rank_value(2.0, 7.0, rank))

## [param rank] 的单根灯条生命。
static func rod_hp(rank: int) -> int:
	return roundi(CharacterSkillRoster.rank_value(3000.0, 6000.0, rank))

## [param rank] 的单根爆炸基础伤害。
static func rod_damage(rank: int) -> int:
	return roundi(CharacterSkillRoster.rank_value(1200.0, 2000.0, rank))

## [param rank] 的巨锚基础伤害。
static func anchor_damage(rank: int) -> int:
	return roundi(CharacterSkillRoster.rank_value(1800.0, 4500.0, rank))

## [param rank] 的研究所说明与真实结算共用读数。
func rank_description(rank: int) -> String:
	if mode == Mode.RODS:
		return "在倒数三列随机召唤最多%d根友方灯条，每根%d生命，可被啃食。死亡或落地10秒后爆炸，对周围3×3格敌人造成%d点伤害。" % [rod_count(rank), rod_hp(rank), rod_damage(rank)]
	return "随机瞄准一个在场敌人，巨锚着地对宽5×高3格内的敌人造成%d点伤害。" % anchor_damage(rank)

## [param rank] 的独立等级比较。
func rank_metrics(rank: int) -> Dictionary[String, String]:
	if mode == Mode.RODS:
		return {"灯条数量": str(rod_count(rank)), "灯条生命": str(rod_hp(rank)), "爆炸伤害": str(rod_damage(rank)), "引信": "10s"}
	return {"范围": "5×3", "伤害": str(anchor_damage(rank))}

## [param context] 必须在正式战场且具有可用落点。
func can_execute(context: CharacterSkillContext) -> bool:
	if context == null or not context.is_active() or not is_instance_valid(context.game.bombs):
		return false
	return not (Payload.rod_cells(context.board) if mode == Mode.RODS else Payload.anchor_cells(context)).is_empty()

## [param context] 冻结目标与等级，原生 Cut-in 结束后释放。
func execute(context: CharacterSkillContext) -> bool:
	if not can_execute(context):
		return false
	var source: RepeaterShotContext = context.state_source() # 本次效果不跨越原战局。
	if source == null:
		return false
	var cells: Array[PlantCell] = Payload.rod_cells(context.board) if mode == Mode.RODS else Payload.anchor_cells(context) # 只抽真实格；巨锚按敌人实例等概率。
	cells.shuffle()
	cells.resize(mini(cells.size(), rod_count(context.rank) if mode == Mode.RODS else 1))
	var cast := Payload.new(context, source, cells, mode == Mode.RODS, rod_hp(context.rank), rod_damage(context.rank) if mode == Mode.RODS else anchor_damage(context.rank))
	context.game.bombs.add_child(cast)
	return true
