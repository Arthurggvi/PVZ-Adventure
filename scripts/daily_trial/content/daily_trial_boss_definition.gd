## 每日试炼的独立 Boss 内容契约。未登记的主线 Boss 不会自动进入池。
extends Resource
class_name DailyTrialBossDefinition

## 永久稳定 ID；不能使用显示名称或资源数组下标。
@export var trial_id: String = ""
## 强化方案的内容版本；发布后保持稳定，改版使用新版本。
@export var revision: String = "1"
## 入口显示名称。
@export var title: String = ""
## 选卡前显示的强化情报。
@export_multiline var description: String = ""
## 原生战场来源关卡。
@export var stage_number: int = 0
## 原生地形、背景和音乐的来源阶段。
@export var phase_kind: StagePhaseDefinition.Kind = StagePhaseDefinition.Kind.NIGHTMARE
## 复用已核对适用于本场试炼的原生阶段天气时间轴。
@export var use_stage_weather: bool = false
## 圣堂备战常亮，Boss 登场后永久熄灯，雕像沿用原生刷新频率及试炼等阶。
@export var hold_church_lights_until_boss: bool = false
## 由 Boss 技能额外召唤的物种，补进开场预览和本局资源准备名单。
@export var skill_reinforcement_types: Array[CharacterRegistry.ZombieType] = []
## 专属遭遇资源，独立持有强化数值和周期援军配置。
@export var encounter: BossEncounterDefinition

## 检查独立遭遇的接入条件，不加载战场。
func is_available() -> bool:
	return not trial_id.is_empty() and not revision.is_empty() and not title.is_empty() \
		and not AdventureStageRegistry.stage_id(stage_number).is_empty() \
		and phase_kind in [StagePhaseDefinition.Kind.NORMAL, StagePhaseDefinition.Kind.NIGHTMARE, StagePhaseDefinition.Kind.TERMINAL] \
		and encounter != null and encounter.timing == BossEncounterDefinition.Timing.EVENT_ONLY \
		and encounter.require_defeat and not encounter.retreat_after_phase_two \
		and encounter.parallel_group == &"" and encounter.validate(0, AdventureZombieTierCatalog.tier_ids()).is_empty()
