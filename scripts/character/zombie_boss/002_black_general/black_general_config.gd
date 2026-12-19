## 黑将军战斗数值；动画时长由美术时间轴提供，不在技能代码内复制。
extends Resource
class_name BlackGeneralConfig

## 狂暴前动作结束至下一动作的等待秒数。
@export var phase_one_action_interval: float = 5.0
## 狂暴后动作结束至下一动作的等待秒数。
@export var phase_two_action_interval: float = 4.0
## 两次成功插旗之间的最短战斗秒数。
@export var flag_cooldown: float = 20.0
## 冲锋速度，单位像素/秒，受角色减速影响。
@export var charge_speed: float = 300.0
## 换行跑步速度，单位像素/秒。
@export var lane_change_speed: float = 140.0
## 每株植物每次冲锋受到的伤害。
@export var charge_damage: int = 1800
## 一阶段冲锋撞死植物上限；阶段二与转阶段不使用上限。
@export var phase_one_kill_limit: int = 2
## 乘以场地行数得到号令援军总量。
@export var command_per_lane: int = 2
## 按行编队时每行固定名额，旗帜僵尸也占用其中一个名额。
@export var command_in_formation: bool = false
## 可选整批上限及号令独立冷却；0保留原生。
@export var command_count_limit: int=0
@export var command_interval: float=0.0
## 原生入场/转阶段召唤配置。默认保留原全明星编队。
@export var opening_rows: Array[int]=[1,3]
@export var opening_species: CharacterRegistry.ZombieType=CharacterRegistry.ZombieType.Z026AllStar
@export var phase_summon_rows: Array[PackedInt32Array]=[PackedInt32Array([0,4]),PackedInt32Array([1,3]),PackedInt32Array([2])]
@export var phase_summon_species: CharacterRegistry.ZombieType=CharacterRegistry.ZombieType.Z026AllStar
@export var lead_species: CharacterRegistry.ZombieType=CharacterRegistry.ZombieType.Z008Football
## 号令使用的普通僵尸池，等阶可由独立遭遇覆盖。
@export var command_types: Array[CharacterRegistry.ZombieType] = [
	CharacterRegistry.ZombieType.Z001Norm, CharacterRegistry.ZombieType.Z003Cone,
	CharacterRegistry.ZombieType.Z004PoleVaulter, CharacterRegistry.ZombieType.Z005Bucket,
	CharacterRegistry.ZombieType.Z008Football]
## 令旗生命值。
@export var flag_health: int = 3000
## 第一阶段令旗格挡。
@export var phase_one_block: int = 5
## 第二阶段令旗格挡。
@export var phase_two_block: int = 10
## 第一阶段每只额外全明星的间隔，单位战斗秒；0 表示停用。
@export var phase_one_all_star_interval: float = 0.0
## 第二阶段每只额外全明星的间隔，单位战斗秒；0 表示停用。
@export var phase_two_all_star_interval: float = 0.0
## 二阶段普通非冲锋动作额外召出一名残影，并在其路径留下剪影。
@export var phase_two_action_shadow: bool = false
## 为本次试炼启用跟随本体的常驻烟焰。
@export var trial_presence_effect: bool = false
