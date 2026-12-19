## 明灯独立遭遇参数，复用原生技能入口和演出。
extends Resource

## 普通行动间隔，单位为战斗秒。
@export_range(1.0, 60.0) var action_interval: float = 10.0
## 首道浪越过僵尸，仍在首个植物处停下。
@export var pierce_zombies: bool = true
## 灯条生命上限。0 使用原生灯条的上限。
@export_range(0, 100000) var rod_hp: int = 0
## 友方僵尸受到的技能伤害倍率。魅惑僵尸沿用原生结算。
@export_range(0.0, 1.0, 0.01) var friendly_damage_ratio: float = 0.5
## 首道浪对可推移的僵尸施加的横向格数。
@export_range(0.0, 9.0, 0.1) var wave_zombie_push_cells: float = 1.0
## 震荡对植物施加的冻结战斗秒数。冻后仍走原生减速。
@export_range(0.0, 30.0, 0.1) var plant_freeze_seconds: float = 3.0
## 开启海啸从左向右的第二批浪，只结算植物推移。
@export var tide_return_wave: bool = false

## 校验可从外部资源写入的数值，防止无效计时、伤害或位移进入战斗。
func is_valid() -> bool:
	return is_finite(action_interval) and action_interval > 0.0 and rod_hp >= 0 and rod_hp <= 100000 \
		and friendly_damage_ratio >= 0.0 and friendly_damage_ratio <= 1.0 \
		and is_finite(wave_zombie_push_cells) and wave_zombie_push_cells >= 0.0 \
		and is_finite(plant_freeze_seconds) and plant_freeze_seconds >= 0.0
