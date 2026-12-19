## 乔独立遭遇的狂暴和电压释放参数。
extends Resource

## 自身生命跌破半血时启动原生接管演出。
@export var enrage_below_half_health: bool = false
## 电压释放单次命中额外增加的眩晕秒数。
@export_range(0.0, 60.0, 0.1) var voltage_stun_bonus: float = 0.0
## 一阶段电压释放每次命中的真实伤害。
@export_range(0, 100000) var voltage_damage: int = 0
## 狂暴交接完成后，电压释放每次命中的真实伤害。
@export_range(0, 100000) var phase_two_voltage_damage: int = 800

## 在原生工厂装配前验证数值，零表示额外眩晕或对应阶段伤害为空。
func is_valid() -> bool:
	return is_finite(voltage_stun_bonus) and voltage_stun_bonus >= 0.0 \
		and voltage_damage >= 0 and phase_two_voltage_damage >= 0
