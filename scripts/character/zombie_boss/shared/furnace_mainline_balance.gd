## 主线噩梦熔炉的战斗数值。独立试炼及其他战场沿用各自的规则。
extends RefCounted

## 双 Boss 同场的原生冷却（完整动作结束后的战斗秒）。
const PAIR_COOLDOWN: float = 3.0
## 独存狂暴阶段冷却（完整动作结束后的战斗秒）。
const SOLO_COOLDOWN: float = 1.5
## 兄弟阵亡后，幸存者完成转场时补足的最低生命比例。
const SURVIVOR_HEALTH_FLOOR: float = 0.30
## 援军每批间隔（战斗秒）。
const SUPPORT_INTERVAL: float = 6.0
## 两名 Boss 存活时每批援军数量。
const PAIR_SUPPORT_COUNT: int = 4
## 单名 Boss 存活时每批援军数量。
const SOLO_SUPPORT_COUNT: int = 4
## 共享自然援军存活上限。
const SUPPORT_CAP: int = 16
## 共享自然援军中投篮车的存活上限。
const CATAPULT_CAP: int = 2
## 狂暴约翰的蓄力耗时比例，不缩短落点预警、弹幕发射和收势。
const CHARGE_DURATION_FACTOR: float = 0.65
## 狂暴过载每颗光弹的闪电伤害。
const BARRAGE_DAMAGE: int = 50
## 狂暴震击带来的移速倍率，随对应灼烧消失。
const EARTHBREAKER_SPEED: float = 2.0
## 重力砸击的固定范围伤害，不影响中心格秒杀。
const GRAVITY_SPLASH_DAMAGE: int = 2000
## 狂暴后常规电压释放每次命中的真实伤害。
const VOLTAGE_DAMAGE: int = 1000
## 权限接管逐格扫过全场，维持原有单株伤害。
const TAKEOVER_DAMAGE: int = 800
## 狂暴乔的单位支援使用四阶巨人。
const ENRAGED_GIANT_TIER: StringName = &"tier4"
## 能源融毁每秒直接扣除的阳光。
const STELLAR_DRAIN: int = 25
## 狂暴能源融毁每秒额外扣除25阳光。
const STELLAR_DRAIN_PHASE_TWO: int = STELLAR_DRAIN + 25
## 狂暴乔每秒被动扣除的阳光。
const PASSIVE_DRAIN: int = 40
## 狂暴屏障承伤倍率，保留弹道阻挡及原有持续时间。
const SHIELD_PHASE_TWO_MULTIPLIER: float = 0.2


## [param game] 为真实战场；仅熔炉主线使用本数值表，其他模式沿用原值。
static func active(game: MainGameManager) -> bool:
	return is_instance_valid(game) and AdventureSession.owns_battle(game.game_para) \
		and AdventureSession.active_phase_kind == StagePhaseDefinition.Kind.NIGHTMARE \
		and game.board != null and game.board.board_id == &"wonderland.john_furnace"
