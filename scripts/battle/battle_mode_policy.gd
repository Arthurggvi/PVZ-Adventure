## 本局可选的模式策略；由关卡参数持有，未提供时保留原版及冒险生命周期。
extends RefCounted
class_name BattleModePolicy

## 是否沿用原生选卡、卡槽和费用协议。
func uses_native_cards() -> bool:
	return true

## 是否需要按真实背包预热并装配备选页。场内自行提供临时卡的模式仍可沿用原生出战栏。
func uses_inventory_candidates() -> bool:
	return true

## 本场是否展示并记录档案的首次战斗教学。
func allows_profile_tutorials() -> bool:
	return true

## 返回包含免槽卡的实际选卡上限；0 表示只按原生卡槽预算限制。
func native_card_selection_limit() -> int:
	return 0

## 是否允许本局直接产生档案掉落和进度事件。
func allows_profile_rewards() -> bool:
	return true

## [param game] 已初始化战场；策略负责准备自己的交互和运行时。
func prepare_battle(_game: MainGameManager) -> void:
	pass

## [param zombie] 已完成原生出生修饰的树外敌方角色；可选模式出生投影。
## 返回 false 拒绝本次创建，不改变旧玩法。
func prepare_enemy_spawn(_zombie: Zombie000Base) -> bool:
	return true

## [param _transport_tier] 为放飞时母舰的等阶。返回空值时沿用原生战斗机。
func transport_fighter_tier(_transport_tier: StringName) -> StringName:
	return &""

## [param game] 当前战场；是否允许统一胜利入口完成本局。
func can_accept_victory(_game: MainGameManager) -> bool:
	return false

## [param game] 已锁定结算的战场；[param victory] 为最终结果，禁止重复提交。
func finish_battle(_game: MainGameManager, _victory: bool) -> void:
	pass

## [param game] 当前战场；模式自行处理退出及其结算，不调用原版重开。
func request_exit(_game: MainGameManager) -> bool:
	return false

## [param game] 离树前撤销模式本局运行态，不能释放其他战场状态。
func release_battle(_game: MainGameManager) -> void:
	pass

## 独立模式是否需要原生选卡、卡槽、阳光及冒险战斗启动流程。
func uses_native_combat_flow() -> bool:
	return false

## 本模式提供的真实冒险战斗快照；空值保持已有主线和乱流行为。
func adventure_context() -> AdventureCombatContext:
	return null

## [param _cards] 为原生选卡确认的真实卡实例；独立模式自行执行入场事务。
func confirm_native_cards(_cards: Array[Card]) -> bool:
	return false

## [param _game] 已正式进入可种植状态；模式在此同步开启有效战斗计时。
func native_battle_started(_game: MainGameManager) -> void:
	pass

## 连续战斗重入可取消原版开场红字，而不改变其他模式。
func shows_native_opening_warning() -> bool:
	return true

## 目标场景按真实阵容恢复进度决定首帧交接时机。
func native_entry_visual_ready(_game: MainGameManager) -> bool:
	return true

## 是否允许宿主的全局倍速按钮与快捷键。
func allows_battle_speed() -> bool:
	return true

## 返回需要随战场演出暂停的有效战斗时钟；空值表示本模式无需额外处理。
func native_combat_clock() -> NativeModeBattleClock:
	return null

## 原生角色技能是否在正式开始时立即可用；默认保留现有初始冷却。
func native_skills_ready_on_start() -> bool:
	return false

## 胜利已锁定且仍在等待原生 Boss 死亡演出时返回 true。
func allows_defeat_presentation() -> bool:
	return false

## 独立模式是否采用战场为最终 Boss 准备的终场演出。
func uses_terminal_boss_presentation() -> bool:
	return false

## [param game] 收到实际进家失败，既有独立模式仍直接结束。
func request_breach(game: MainGameManager) -> void:
	game.finish_mode_battle(false)

## Optional cap on repeated stage events. Default leaves existing modes untouched.
func admit_stage_event(_event: StageEventDefinition) -> bool:
	return true

## Modes with independent continuous Boss aid must not also start a second native ambient source.
func owns_continuous_boss_support() -> bool:
	return false

## Explicit formation parameters; native modes retain their authored tier.
func boss_formation_tier(default_tier: StringName) -> StringName:
	return default_tier

## Positive token means reserved; zero means unrestricted native path; negative means deny whole batch.
func reserve_enemy_formation(_species: int, _tier: StringName, _count: int, _mandatory: bool) -> int:
	return 0

func release_enemy_formation(_token: int) -> void:
	pass
