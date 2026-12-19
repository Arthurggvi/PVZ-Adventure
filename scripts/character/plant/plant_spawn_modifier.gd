## Typed pre-tree plant spawn configuration. Keeps generic planting independent
## from adventure cards, research rules and other game modes.
extends RefCounted
class_name PlantSpawnModifier

func apply(_plant: Plant000Base, _snapshot: Dictionary) -> bool:
	return false

## Optional card presentation values calculated from original registry values.
func card_stats(_snapshot: Dictionary, base_sun_cost: int, base_cooldown: float) -> Dictionary:
	return {"sun_cost": base_sun_cost, "cooldown": base_cooldown}

## 返回 [param _snapshot] 对应卡片占用的选卡名额；普通卡默认占1格。
func selection_slot_cost(_snapshot: Dictionary) -> int:
	return 1

## 由 [param _snapshot] 投影 [param base_condition]；默认原样返回，不修改共享注册资源。
func placement_condition(_snapshot: Dictionary, base_condition: ResourcePlantCondition) -> ResourcePlantCondition:
	return base_condition

## 模式可让 [param _snapshot] 用卡作用于 [param _cell] 的原株。
## [param _condition] 为本卡原生种植条件；[param _commit] 为真才执行，否则只预检。默认没有可叠种的对象。
func reinforce_placement(_snapshot: Dictionary, _cell: PlantCell, _condition: ResourcePlantCondition,
		_commit: bool) -> Plant000Base:
	return null

## 玩家主种植成功后接收一次通知；默认无附加效果，不负责费用或冷却结算。
## [param _cell] 为已成功占用的中心格；[param _profile] 是本次使用的冻结配置。
func player_placement_committed(_cell: PlantCell, _profile: PlantSpawnProfile) -> void:
	pass

## [param plant] 原生占格与状态恢复均成功的实体；[param _snapshot] 出生配方。
## 不负责费用，不在预检或 ready 时调用；复生和临时生成均共享此通知。
func placement_committed(_plant: Plant000Base,_snapshot: Dictionary) -> void:
	pass
