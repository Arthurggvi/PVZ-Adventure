## 单层轻量定义：不持有场景、纹理、波次运行时或玩家状态。
extends RefCounted
class_name LadderFloorDefinition

## 内容版本，用于记录成绩的规则身份；调参后显式提升。
const RULES_REVISION: String = "ladder_v6"
## 本层编号，从 1 开始。
var number: int
## 真实 AdventureStageRegistry 编号。
var stage_number: int
## 难度区间，0 为第一轮。
var band: int
## 普通层自然波数；Boss 层恒为零，绝不创建伪波次。
var waves: int
## 本层要求击败的原生 Boss 类型，普通层为空。
var bosses: Array[CharacterRegistry.ZombieBossType] = []
## 战斗时限，单位毫秒；包含正式开战后的准备期。
var limit_ms: int
## 初始阳光，不含人物与装备加成。
var initial_sun: int
## 不含竞速与首通奖励的基础积分。
var base_points: int
## Boss 开场保护有效战斗秒数。
const BOSS_DELAY_SECONDS: float = 10.0

## 本层是否为独立讨伐遭遇。
func is_boss() -> bool:
	return not bosses.is_empty()

## 本层来源地图是否仍为已登记的正式关卡。
func is_available() -> bool:
	return AdventureStageRegistry.stage_id(stage_number) != &""

## [param elapsed_ms] 为最终锁定的有效战斗毫秒，超时不评级。
func grade(elapsed_ms: int) -> String:
	if elapsed_ms <= 0 or elapsed_ms > limit_ms:
		return ""
	if elapsed_ms * 100 <= limit_ms * 35:
		return "S"
	if elapsed_ms * 100 <= limit_ms * 55:
		return "A"
	if elapsed_ms * 100 <= limit_ms * 80:
		return "B"
	return "C"
