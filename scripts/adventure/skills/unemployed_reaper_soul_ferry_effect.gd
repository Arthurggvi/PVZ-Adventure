## 灵魂摆渡的资源适配。等级数值与每把实际飞行的镰刀在同一处装配。
extends CharacterSkillEffect

## 只在进入莫伊技能时使用的顺时针轨迹控制器。
const Ferry = preload("res://scripts/adventure/skills/unemployed_reaper_soul_ferry.gd")
## 战场临时效果入口。
const Hit = preload("res://scripts/adventure/skills/unemployed_reaper_hit.gd")

## 返回 [param rank] 可用的残影、伤害和状态规则。
func rank_description(rank: int) -> String:
	return "投出顺时针绕棋盘飞行的镰刀，带有 %d 道可独立命中的残影。每把对同一目标切割一次，造成 %d 点基础伤害并灼烧 5 秒。对僵王的切伤减半。开战时进入冷却。" % [
		_echoes(rank), _damage(rank)]

## 返回 [param rank] 的残影数量与单把基础伤害。
func rank_metrics(rank: int) -> Dictionary[String, String]:
	return {"残影": "%d道" % _echoes(rank), "单次伤害": str(_damage(rank))}

## [param context] 必须有实际棋盘和可用的临时效果层。
func can_execute(context: CharacterSkillContext) -> bool:
	return Hit.visual_host(context) != null and context.board.extent.x > 0 and context.board.extent.y > 0

## 为 [param context] 开启一次完整的顺时针投掷，目标可在飞行过程中入场。
func execute(context: CharacterSkillContext) -> bool:
	var host: Node2D = Hit.visual_host(context) # 场景接纳前不消耗冷却。
	if host == null:
		return false
	var battle: RepeaterShotContext = context.state_source() # 同一来源为每把镰刀和附带灼烧提供阶段边界。
	if battle == null:
		return false
	var bounds: Rect2 = BoardQueries.bounds(context.board.cells()) # 轨道在施放时按棋盘实际世界范围定标。
	if not bounds.has_area():
		return false
	var ferry: Script = load("res://scripts/adventure/skills/city_life/moi_ferry.gd") if context.outfit_id() == EquipmentCatalog.MOI_COURIER else Ferry # 外观随本次施法冻结。
	host.add_child(ferry.new(battle, context, bounds, _echoes(context.rank), _damage(context.rank)))
	return true

## [param rank] 每隔两级增加一道残影，满级从三道增加至六道。
static func _echoes(rank: int) -> int:
	@warning_ignore("integer_division")
	return 3 + (clampi(rank, 1, CharacterSkillRoster.MAX_RANK) - 1) / 2

## 返回 [param rank] 每把镰刀的基础切伤。
static func _damage(rank: int) -> int:
	return roundi(CharacterSkillRoster.rank_value(600.0, 1000.0, rank))
