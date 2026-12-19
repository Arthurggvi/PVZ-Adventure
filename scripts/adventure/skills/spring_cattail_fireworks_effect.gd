## 小璐两种新主动的等级资源，沿用角色技能目录和独立冷却。
extends CharacterSkillEffect

## 区分直线触碰爆炸和升空落火。
enum Mode { CRACKER, RAIN }
## 本资源对应的主动机制。
@export var mode: Mode = Mode.CRACKER
## 独立的战场时间轴仅在装配对应技能时加载。
const Rocket = preload("res://scripts/adventure/skills/spring_cattail_rocket.gd")
const Rain = preload("res://scripts/adventure/skills/spring_cattail_rain.gd")

## [param rank] 级覆盖的实战行数，不超过 [param lanes]。
static func lane_count(rank: int, lanes: int) -> int:
	return mini(lanes, roundi(CharacterSkillRoster.rank_value(2.0, float(maxi(2, lanes)), rank)))

## [param rank] 级爆炸基础伤害。
static func rocket_damage(rank: int) -> int:
	return roundi(CharacterSkillRoster.rank_value(1800.0, 2500.0, rank))

## [param rank] 级最多同时瞄准的不同敌人。
static func target_count(rank: int) -> int:
	return roundi(CharacterSkillRoster.rank_value(7.0, 10.0, rank))

## [param rank] 级每个落点的实际伤害段数。
static func hit_count(rank: int) -> int:
	return roundi(CharacterSkillRoster.rank_value(4.0, 7.0, rank))

## [param rank] 级每段基础伤害。
static func rain_damage(rank: int) -> int:
	return roundi(CharacterSkillRoster.rank_value(300.0, 600.0, rank))

## [param rank] 级标准灼烧时长。
static func burn_seconds(rank: int) -> float:
	return CharacterSkillRoster.rank_value(4.0, 7.0, rank)

## [param rank] 级说明与战斗使用同一数值来源。
func rank_description(rank: int) -> String:
	if mode == Mode.CRACKER:
		var rows: String = "所有有效行" if rank == CharacterSkillRoster.MAX_RANK else ("随机选择战场行（覆盖随等级成长，初级两行）") # 中间等级按真实行数计算。
		return "在%s发射烟花，向右飞行并在首次碰到敌人时引爆，对周围3×3格造成%d点伤害。" % [rows, rocket_damage(rank)]
	return "从左下方发射烟花，随机瞄准至多%d个不同僵尸；每个落点3×3格受到%d段伤害，每段%d点并施加%s秒灼烧。" % [target_count(rank), hit_count(rank), rain_damage(rank), String.num(burn_seconds(rank), 1)]

## [param rank] 级研究所指标。
func rank_metrics(rank: int) -> Dictionary[String, String]:
	if mode == Mode.CRACKER:
		return {"覆盖行": "全部" if rank == 7 else ("%s%%成长" % String.num(float(rank - 1) * 100.0 / 6.0, 0) if rank > 1 else "2"), "爆炸伤害": str(rocket_damage(rank))}
	return {"瞄准上限": str(target_count(rank)), "伤害段数": str(hit_count(rank)), "每段伤害": str(rain_damage(rank)), "灼烧时长": "%ss" % String.num(burn_seconds(rank), 1)}

## [param context] 必须在合法实战，落火需要至少一名盘内普通敌人。
func can_execute(context: CharacterSkillContext) -> bool:
	if context == null or not context.is_active() or not is_instance_valid(context.game.bombs):
		return false
	if mode == Mode.CRACKER:
		return not context.board.cells().is_empty()
	return not Rain.candidates(context).is_empty()

## [param context] 提交一次独立演出，命中由战场时间轴驱动。
func execute(context: CharacterSkillContext) -> bool:
	if not can_execute(context):
		return false
	var battle: RepeaterShotContext = context.state_source() # 复用现有跨阶段状态门禁。
	if battle == null:
		return false
	var cast: Node2D # 当前施放仅持有一种时间轴。
	if mode == Mode.CRACKER:
		var lanes: Array[int] = Rocket.active_lanes(context.board) # 真实可用行。
		if lanes.is_empty():
			return false
		lanes.shuffle()
		lanes.resize(lane_count(context.rank, lanes.size()))
		cast = Rocket.new(context, battle, lanes, rocket_damage(context.rank))
	else:
		var targets: Array[Character000Base] = Rain.candidates(context) # 无放回抽样；不足时不制造虚假敌人。
		targets.shuffle()
		targets.resize(mini(target_count(context.rank), targets.size()))
		cast = Rain.new(context, battle, targets, hit_count(context.rank), rain_damage(context.rank), burn_seconds(context.rank))
	context.game.bombs.add_child(cast)
	return true
