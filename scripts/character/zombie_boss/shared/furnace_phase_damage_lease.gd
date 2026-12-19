## 熔炉狂暴的半血门槛及转场伤害保护。同伴死亡时仅放行触发该死亡的炸弹结算。
extends RefCounted

## 主线熔炉独有的幸存者回血规则。
const MainlineBalance = preload("res://scripts/character/zombie_boss/shared/furnace_mainline_balance.gd")

## 存活 Boss 的生命组件。
var _hp: HpComponent
## 安装前的原生本体伤害过滤器；释放时恢复，不覆盖其他来源。
var _previous: Callable
## 仅当同伴死于尚未结束的真实炸弹结算时才持有该事件。
var _blast: CombatHitScope
## 当前租约的回调身份。
var _filter: Callable
## 持有首阶段半血下限的原生生命组件，独立于转场伤害过滤器。
var _gate_hp: HpComponent
## 严格低于半血的第一个生命整数；零表示没有门槛。
var _half_health_gate: int = 0
## 门槛安装前的原生生命下限，交接时归还。
var _previous_minimum: int = 0


## 为 [param health] 拦住可能跨越整个狂暴阶段的单次伤害。
func hold_half_health_gate(health: HpComponent) -> void:
	release_half_health_gate()
	_gate_hp = health
	_half_health_gate = ceili(float(health.max_hp) * 0.5) - 1
	_previous_minimum = health.combat_minimum_hp
	health.combat_minimum_hp = maxi(_previous_minimum, _half_health_gate)


## [param hp] 为已经结算的剩余生命，仅存活角色可进入狂暴。
func reached_half_health_gate(hp: int) -> bool:
	return hp > 0 and hp <= _half_health_gate


## 转场完成或角色离场时只撤销本租约安装的生命下限。
func release_half_health_gate() -> void:
	if is_instance_valid(_gate_hp) and _gate_hp.combat_minimum_hp == maxi(_previous_minimum, _half_health_gate):
		_gate_hp.combat_minimum_hp = _previous_minimum
	_gate_hp = null
	_half_health_gate = 0
	_previous_minimum = 0


## [param survivor] 为转场中的存活者，[param peer] 可传入同一伤害事件内死亡的同伴。
func acquire(survivor: ZB000Base, peer: ZB000Base = null) -> void:
	release()
	_hp = survivor.hp_component
	_previous = _hp.combat_body_filter
	_blast = peer.hp_component.active_body_hit_scope if is_instance_valid(peer) else null
	if _blast != null and not _blast.plant_bomb_resolution_open:
		_blast = null
	_filter = _filter_damage
	_hp.combat_body_filter = _filter


## [param amount] 已经过原生减伤的本体伤害；[param scope] 是本次攻击事件。
## [param receipt] 为原生伤害回执；只允许同一真实炸弹事件通过，不按帧放行。
func _filter_damage(amount: int, scope: CombatHitScope, receipt: Variant) -> int:
	if _blast == null or scope != _blast or not scope.plant_bomb_resolution_open:
		return 0
	return int(_previous.call(amount, scope, receipt)) if _previous.is_valid() else amount


## 交接、取消、死亡及退出时只撤销自身的过滤器。
func release() -> void:
	if is_instance_valid(_hp) and _hp.combat_body_filter == _filter:
		_hp.combat_body_filter = _previous
	_hp = null
	_previous = Callable()
	_filter = Callable()
	_blast = null


## [param survivor] 完成转场时按 [param game] 的规则补足生命。高于下限或已经阵亡时不变。
static func recover_health_floor(survivor: ZB000Base, game: MainGameManager) -> void:
	if not is_instance_valid(survivor) or survivor.is_death:
		return
	var hp: HpComponent = survivor.hp_component
	var ratio: float = MainlineBalance.SURVIVOR_HEALTH_FLOOR if MainlineBalance.active(game) else 0.1 # 其他模式保留原下限。
	var minimum: int = ceili(float(hp.max_hp) * ratio) # 使用当前遭遇的真实最大生命。
	if hp.curr_hp < minimum:
		hp.heal(minimum - hp.curr_hp)
