## 矿工等阶能力：速度及免眩晕配置可撤销；行为、方向和攻击资格由本体状态机管理。
extends AdventureZombieTierAbility
class_name AdventureZombieDiggerTier

## 能力绑定的矿工实例。
var _miner: Zombie018Digger
## 地下掘进的等阶速度倍率。
var _dig_speed: float = 1.0
## 地面行走的等阶速度倍率。
var _walk_speed: float = 1.0
## 上次提交的独立速度通道值；负数表示强制重算。
var _last_speed: float = -1.0

## [param miner] 是能力所属矿工，[param rule] 为等阶配置。
func setup(miner: Zombie018Digger, rule: Dictionary) -> void:
	bind_tier(miner)
	_miner = miner
	_dig_speed = float(rule.get("dig_speed", 1.0))
	_walk_speed = float(rule.get("walk_speed", 1.0))
	set_tier_property(miner, &"instant_rear_walk", bool(rule.get("instant_walk", false)))
	var death_damage: int = int(rule.get("death_blast", 0)) # 五阶死亡爆炸。
	if death_damage > 0:
		var blast := AdventureZombieDeathBurst.new() # 沿用原有亡语能力。
		miner.add_child(blast)
		blast.setup(miner, death_damage, AdventureZombieTierExplosionGeometry.small_radius(miner, 1))
	_sync_speed()

## 每帧仅在阶段变化时更新速度通道。
func _process(_delta: float) -> void:
	if not is_instance_valid(_miner) or _miner.is_death:
		set_process(false)
		return
	_sync_speed()

## 不直接操作移动组件、动画或朝向。
func _sync_speed() -> void:
	if not is_instance_valid(_miner):
		return
	var factor: float = _dig_speed if _miner.is_mining() else _walk_speed # 当前阶段倍率。
	if not is_equal_approx(_last_speed, factor):
		_last_speed = factor
		set_tier_speed(factor)

## [param active] 恢复时按本体当前阶段重算动作倍率。
func _tier_state_changed(active: bool) -> void:
	if active:
		_last_speed = -1.0
		_sync_speed()
