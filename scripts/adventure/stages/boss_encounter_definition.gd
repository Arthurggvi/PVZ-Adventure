## Boss 遭遇元数据，与普通僵尸池分离；不实例化 Boss、不暂停波次、不执行召唤。
extends Resource
class_name BossEncounterDefinition

## 遭遇时机；EVENT_ONLY 只允许由静态事件引用，不猜测默认波次。
enum Timing { UNSET, PHASE_START, WAVE_BEFORE, WAVE_STARTED, WAVE_CLEARED, EVENT_ONLY }
## 自然波次可以继续，也可以挂起到 Boss 离场。
enum NaturalWaves { UNSET, CONTINUE, PAUSE_UNTIL_BOSS_EXIT }
## 是否持续周期召唤，NONE 与未配置不同。
enum SummonRule { UNSET, NONE, PERIODIC }
## 自然波次暂停时周期召唤是否继续，必须显式决定。
enum SummonWhilePaused { UNSET, CONTINUE, PAUSE_WITH_WAVES }
## 周期召唤生命周期终点。
enum SummonEnd { UNSET, BOSS_EXIT, PHASE_END }
## 遭遇稳定 ID，供阶段事件引用。
@export var encounter_id: StringName = &""
## Boss 专用枚举，不以普通僵尸物种池代替。
@export var boss_type: CharacterRegistry.ZombieBossType = CharacterRegistry.ZombieBossType.Null
## 显式遭遇触发时机。
@export var timing: Timing = Timing.UNSET
## 波次型触发的目标波次；非波次型必须为 0。
@export var wave: int = 0
## 同一触发批次中，共用此非空 ID 的遭遇会同帧登场；其余遭遇依次运行。
@export var parallel_group: StringName = &""
## 本次遭遇使用的最大生命倍率，乘以 Boss 场景中的本体最大生命。
@export var max_health_multiplier: float = 1.0
## 可选独立遭遇基础生命；0沿用原生场景。倍率仍由遭遇/试炼统一应用。
@export var max_health_override: int=0
## 仅主线冒险使用的基础生命；0沿用通用遭遇生命。独立模式复用资源时不继承此调整。
@export var mainline_max_health_override: int = 0
## 主线遭遇专属技能配置；空值回退通用技能配置，独立模式仍使用通用配置。
@export var mainline_skill_configuration: Resource
## 主线遭遇本体承伤倍率；1 保持原伤害，独立模式不继承。
@export_range(0.01, 10.0, 0.01) var mainline_damage_taken_factor: float = 1.0
## 主线遭遇组开始后全场普通敌方僵尸的承伤倍率；同组取最大值，不叠乘，持续至下一组或阶段结束。
@export_range(1.0, 10.0, 0.01) var mainline_zombie_damage_taken_factor: float = 1.0
## 主线周期援军的批量倍率；1 保持原值，0.5 表示每批减半，不改变刷新间隔和存活上限。
@export_range(0.01, 1.0, 0.01) var mainline_periodic_summon_count_factor: float = 1.0
## 仅在主线遭遇停用独立计时援军，不干涉原生技能召唤或自然波次规则。
@export var mainline_disable_periodic_summons: bool = false
## Mainline-only reinforcement rate multiplier; 1.0 preserves the native interval.
@export_range(0.01, 10.0, 0.01) var mainline_periodic_summon_rate_factor: float = 1.0
## 主线必杀遭遇的最后一名成员实际死亡时同步处决剩余敌方僵尸，并关闭本阶段后续敌方出生。
@export var mainline_clear_zombies_on_defeat: bool = false
## 可选原生物种技能配置副本，由角色自身验证后安装。
@export var skill_configuration: Resource
## 运行时可选援军许可；资源默认不携带战场引用。
var skill_summon_admission: Callable
## 单次灰烬基础伤害上限占最大生命比例；0保持原生规则。
@export var ash_damage_fraction_cap: float=0.0
## 登场时占最大血量的比例；低于或等于阶段门槛时静默进入二阶段。
@export_range(0.01, 1.0, 0.01) var initial_health_ratio: float = 1.0
## 完成二阶段转换演出后撤离，仅适用于黑将军和白爵士。
@export var retreat_after_phase_two: bool = false
## 必须击败本次遭遇的 Boss 才能结算阶段。
@export var require_defeat: bool = false
## 实际击败本次遭遇时掉落的钻石数量，默认为一颗。
@export var defeat_diamond_count: int = 1
## 角色主动召唤的统一等阶；空值沿用 Boss 技能自身的等阶。
@export var skill_summon_tier: StringName = &""
## 自然波次在遭遇期间的行为。
@export var natural_waves: NaturalWaves = NaturalWaves.UNSET
## 周期召唤规则，不沿用 Boss AI 内部默认值。
@export var summon_rule: SummonRule = SummonRule.UNSET
## 是否等死亡演出结束后才结束遭遇；默认保持旧 Boss 的死亡即结束行为。
@export var wait_for_death_presentation: bool = false
## 自然波次暂停期间是否继续召唤。
@export var summon_while_paused: SummonWhilePaused = SummonWhilePaused.UNSET
## 召唤终止边界。
@export var summon_end: SummonEnd = SummonEnd.UNSET
## 周期秒数，-1 表示未配置或未启用周期召唤。
@export var summon_interval_seconds: float = -1.0
## 每批召唤数量，启用周期召唤时必须为正整数。
@export var summon_count: int = 0
## 二阶段每批数量；0 表示沿用一阶段数量，间隔与存活上限仍共用。
@export var phase_two_summon_count: int = 0
## 仅本遭遇控制器周期援军的存活上限；Boss AI 的技能召唤由 Boss 技能资源独立管理。
@export var max_alive_periodic_summons: int = 0
## 召唤物只使用普通僵尸物种，不混入 Boss。
@export var summon_zombie_weights: Dictionary[CharacterRegistry.ZombieType, int] = {}
## 主线专属周期援军物种权重池；空池沿用通用权重，独立模式始终使用通用权重。
@export var mainline_summon_zombie_weights: Dictionary[CharacterRegistry.ZombieType, int] = {}
## 召唤物等阶需由调用方提供已定义 ID 目录。
@export var summon_tier_weights: Dictionary[StringName, int] = {}
## 每隔这些批次额外出一只援军，0 表示关闭；普通援军存活上限不计入该额外单位。
@export var extra_summon_every: int = 0
## 额外援军的物种，沿用本遭遇的援军等阶权重。
@export var extra_summon_type: CharacterRegistry.ZombieType = CharacterRegistry.ZombieType.Null

## 将角色场景的 [param base_health] 换算为本次遭遇的整数最大生命，最低为 1。
## [param mainline] 仅在冒险会话实际拥有本场战斗时为真；独立模式和通用图鉴沿用原基准。
func resolve_max_health(base_health: int, mainline: bool = false) -> int:
	var health: int = max_health_override if max_health_override > 0 else base_health # 通用遭遇生命基准。
	if mainline and mainline_max_health_override > 0:
		health = mainline_max_health_override
	return maxi(1, roundi(health * max_health_multiplier))

## [param phase] 为存活成员当前阶段；[param mainline] 指所属主线会话。
## 返回本次周期援军批量，独立模式沿用通用配置，整数批量至少保留一只。
func resolve_periodic_summon_count(phase: int, mainline: bool = false) -> int:
	var count: int = phase_two_summon_count if phase >= 2 and phase_two_summon_count > 0 else summon_count # 原生阶段批量。
	return maxi(1, roundi(count * mainline_periodic_summon_count_factor)) if mainline and count > 0 else count

## Resolve the periodic reinforcement interval without modifying the encounter resource.
func resolve_periodic_summon_interval(mainline: bool = false) -> float:
	return summon_interval_seconds / mainline_periodic_summon_rate_factor if mainline else summon_interval_seconds

## [param mainline] 为当前主线战斗身份；返回周期援军使用的物种权重，不修改资源。
func resolve_periodic_summon_weights(mainline: bool = false) -> Dictionary[CharacterRegistry.ZombieType, int]:
	return mainline_summon_zombie_weights if mainline and not mainline_summon_zombie_weights.is_empty() else summon_zombie_weights

## [param wave_count] 为阶段总波数，[param known_tier_ids] 为真实存在的等阶目录；只返回错误。
func validate(wave_count: int = 0, known_tier_ids: Array[StringName] = []) -> PackedStringArray:
	var errors := PackedStringArray() # 遭遇本身与召唤池的静态错误。
	if str(encounter_id).strip_edges().is_empty():
		errors.append("Boss 遭遇缺少稳定 ID。")
	if defeat_diamond_count < 1:
		errors.append("Boss 击败奖励的钻石数量必须为正数。")
	if boss_type == CharacterRegistry.ZombieBossType.Null or not CharacterRegistry.ZombieBossType.values().has(boss_type):
		errors.append("Boss 遭遇类型未配置或无效。")
	if timing == Timing.UNSET or not Timing.values().has(timing):
		errors.append("Boss 遭遇触发时机未配置或无效。")
	if timing in [Timing.WAVE_BEFORE, Timing.WAVE_STARTED, Timing.WAVE_CLEARED]:
		if wave < 1 or wave > wave_count:
			errors.append("Boss 遭遇触发波次越界。")
	elif wave != 0:
		errors.append("非波次 Boss 遭遇不能填写 wave。")
	if max_health_override<0 or mainline_max_health_override < 0 or not is_finite(ash_damage_fraction_cap) or ash_damage_fraction_cap<0.0 or ash_damage_fraction_cap>1.0:
		errors.append("Boss 独立生命或灰烬上限无效。")
	if not is_finite(max_health_multiplier) or max_health_multiplier <= 0.0:
		errors.append("Boss 最大生命倍率必须为正数。")
	if not is_finite(mainline_damage_taken_factor) or mainline_damage_taken_factor <= 0.0:
		errors.append("Boss 主线承伤倍率必须为正数。")
	if not is_finite(mainline_zombie_damage_taken_factor) or mainline_zombie_damage_taken_factor < 1.0:
		errors.append("主线遭遇的敌方僵尸承伤倍率不能小于一。")
	if not is_finite(mainline_periodic_summon_count_factor) or mainline_periodic_summon_count_factor <= 0.0 or mainline_periodic_summon_count_factor > 1.0:
		errors.append("主线周期援军批量倍率必须大于零且不超过一。")
	if not is_finite(mainline_periodic_summon_rate_factor) or mainline_periodic_summon_rate_factor <= 0.0:
		errors.append("Mainline periodic summon rate must be positive.")
	if not is_finite(initial_health_ratio) or initial_health_ratio <= 0.0 or initial_health_ratio > 1.0:
		errors.append("Boss 登场血量比例必须大于零且不超过一。")
	if mainline_clear_zombies_on_defeat and not require_defeat:
		errors.append("死亡清场仅可用于必须击败的主线遭遇。")
	if retreat_after_phase_two and (require_defeat or initial_health_ratio <= 0.5 \
			or boss_type not in [CharacterRegistry.ZombieBossType.ZB002BlackGeneral, CharacterRegistry.ZombieBossType.ZB003WhiteDuke]):
		errors.append("转阶段撤退要求黑将军或白爵士从一阶段登场，并且不能要求击败。")
	if skill_summon_tier != &"" and not known_tier_ids.has(skill_summon_tier):
		errors.append("Boss 技能召唤引用了未定义的等阶。")
	if natural_waves not in [NaturalWaves.CONTINUE, NaturalWaves.PAUSE_UNTIL_BOSS_EXIT]:
		errors.append("冒险 Boss 必须显式配置自然波次继续或挂起。")
	if summon_rule not in [SummonRule.PERIODIC, SummonRule.NONE]:
		errors.append("Boss 必须显式配置周期援军或仅由自身技能召唤。")
	if extra_summon_every < 0 or ((extra_summon_every > 0) != (extra_summon_type != CharacterRegistry.ZombieType.Null)) \
			or (extra_summon_every > 0 and (summon_rule != SummonRule.PERIODIC or not CharacterRegistry.ZombieInfo.has(extra_summon_type))):
		errors.append("额外援军需使用已登记的物种及有效的周期批次间隔。")
	if summon_rule == SummonRule.PERIODIC:
		if not is_finite(summon_interval_seconds) or summon_interval_seconds <= 0.0 or summon_count < 1 or max_alive_periodic_summons < summon_count:
			errors.append("周期召唤的间隔、批量或存活上限无效。")
		if phase_two_summon_count < 0 or phase_two_summon_count > max_alive_periodic_summons:
			errors.append("二阶段周期召唤数量无效。")
		if summon_while_paused != SummonWhilePaused.CONTINUE:
			errors.append("Boss 存活时援军必须独立于自然波次持续刷新。")
		if summon_end != SummonEnd.BOSS_EXIT:
			errors.append("Boss 死亡或撤退后必须终止援军刷新。")
		errors.append_array(WaveBandDefinition.validate_pool(summon_zombie_weights, summon_tier_weights, known_tier_ids))
		if not mainline_summon_zombie_weights.is_empty():
			errors.append_array(WaveBandDefinition.validate_pool(mainline_summon_zombie_weights, summon_tier_weights, known_tier_ids))
	elif summon_rule == SummonRule.NONE:
		if summon_interval_seconds != -1.0 or summon_count != 0 or phase_two_summon_count != 0 \
			or max_alive_periodic_summons != 0 \
			or not summon_zombie_weights.is_empty() or not summon_tier_weights.is_empty() \
			or not mainline_summon_zombie_weights.is_empty() \
			or summon_while_paused != SummonWhilePaused.UNSET or summon_end != SummonEnd.UNSET:
			errors.append("不召唤的遭遇不能残留周期召唤参数。")
	return errors
