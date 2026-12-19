## 仅证明无未知同步监听的普通无甲命中可复用本物理步几何。
## 不预结算伤害；真实生命组件依然独立处理每一颗弹。
extends RefCounted

var _known: Dictionary[int, bool] = {}

func reset() -> void:
	_known.clear()

func can_reuse(target: Zombie000Base, game: MainGameManager) -> bool:
	var hp := target.hp_component as HpComponentZombie
	var stage: HpStageChangeComponent = target.hp_stage_change_component
	if not is_instance_valid(hp) or not is_instance_valid(stage):
		return false
	if hp.curr_hp_armor1 != 0 or hp.curr_hp_armor2 != 0 or hp.bonus_armor != 0 or hp.hit_barrier_charges != 0 or hp.is_visible_in_tree() or hp._resolving_hit or hp._handling_transferred_hit:
		return false
	if hp.damage_transfer == null or hp.damage_block == null or hp.damage_reduction == null or hp.damage_transfer.has_sources():
		return false
	var identity: int = target.get_instance_id()
	if not _known.has(identity):
		_known[identity] = _only_native_observers(target, hp, stage, game)
	return _known[identity]

static func _only_native_observers(target: Zombie000Base, hp: HpComponentZombie, stage: HpStageChangeComponent, game: MainGameManager) -> bool:
	if target.get_script() != Zombie001Norm or hp.get_script() != HpComponentZombie or stage.get_script() != HpStageChangeComponent:
		return false
	if hp.owner_character != target or hp.owner != target or hp.damage_transfer.get_script() != DamageTransferEffect or hp.damage_block.get_script() != DamageBlockEffect or hp.damage_reduction.get_script() != DamageReductionEffect:
		return false
	if hp.received_attack.has_connections() or hp.combat_health_lost.has_connections() or hp.combat_damage_resolved.has_connections() or hp.combat_hp_damaged.has_connections() or hp.combat_attack_received.has_connections() or stage.signal_hp_stage_change.has_connections():
		return false
	if not _only(hp.signal_hp_loss, stage.judge_body_change) or not _only(hp.signal_zombie_hp_loss, target._relay_zombie_hp_loss):
		return false
	if not target.signal_zombie_hp_loss.has_connections():
		return true
	var manager: ZombieWaveRefreshManager = game.zombie_manager.zombie_wave_manager.zombie_wave_refresh_manager
	return is_instance_valid(manager) and manager.get_script() == ZombieWaveRefreshManager and manager.zombie_manager == game.zombie_manager and _only(target.signal_zombie_hp_loss, manager.judge_half_refresh)

static func _only(hook: Signal, listener: Callable) -> bool:
	for connection: Dictionary in hook.get_connections():
		if connection["callable"] != listener:
			return false
	return true
